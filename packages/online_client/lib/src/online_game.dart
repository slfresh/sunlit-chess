import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'online_api.dart';
import 'online_error.dart';
import 'online_state.dart';

/// How long things may take. Only tests need other values.
class OnlineTimings {
  const OnlineTimings({
    this.ping = const Duration(seconds: 15),
    this.connect = const Duration(seconds: 10),
    this.firstWait = const Duration(milliseconds: 500),
    this.longestWait = const Duration(seconds: 20),
  });

  /// Time between pings. A connection that has not answered one when the next is due is given up.
  final Duration ping;
  final Duration connect;
  final Duration firstWait, longestWait;

  /// The wait after [failures] earlier failures: doubling, spread between half and the full value so that phones do not
  /// all come back at the same moment.
  Duration wait(int failures) {
    final full = min(firstWait.inMilliseconds * pow(2, min(failures, 20)), longestWait.inMilliseconds);
    return Duration(milliseconds: (full * (0.5 + Random().nextDouble() / 2)).round());
  }
}

/// A command that the server has not answered yet.
class _Command {
  _Command(this.json, this.move);
  final Map<String, Object?> json;
  final Move? move;
  final done = Completer<void>();

  String get id => json['id'] as String;
}

/// One connection. A new one is made after every loss, and nothing that a lost one still reports counts.
class _Link {
  _Link(this.http, this.channel);
  final HttpClient http;
  final WebSocketChannel channel;
  final openedAt = Stopwatch();

  /// When commands went out on this connection, to measure the server's clock by the answers.
  final sentAt = <String, DateTime>{};
  Timer? pinger;
  bool awaitingPong = false;

  /// Every connection begins with the whole game. What was known before does not count: the server may have gone back to
  /// an older copy of its data.
  bool startOver = true;
}

/// A live game. It connects by itself, reconnects when the connection is lost, and keeps commands until the server has
/// answered them.
class OnlineGame {
  OnlineGame({
    required Uri server,
    required this.identity,
    required this.gameId,
    this.timings = const OnlineTimings(),
    this._now = DateTime.now,
  }) : _url = server.replace(scheme: server.isScheme('https') ? 'wss' : 'ws', path: '/v1/games/$gameId/socket') {
    unawaited(_connect());
  }

  static const _replaced = 4000, _gone = 4004, _tooFast = 4008;

  final OnlineIdentity identity;
  final String gameId;
  final OnlineTimings timings;
  final DateTime Function() _now;
  final Uri _url;
  final _updates = StreamController<OnlineGameState>.broadcast();
  final _waiting = <_Command>[];

  var _state = const OnlineGameState(connection: OnlineConnection.connecting);
  _Link? _link;
  Timer? _retry;
  int _failures = 0;

  /// The best measurement so far: the shorter the round trip, the closer the estimate.
  Duration _bestRoundTrip = _unmeasured;
  static const _unmeasured = Duration(days: 1);

  /// When a message seems to have taken this long, the phone's clock was probably changed: measure again.
  static const _clockChanged = Duration(seconds: 5);

  /// When a connection attempt was given up that may still reach the server.
  DateTime? _abandonedAt;

  OnlineGameState get state => _state;

  /// The current state first, then every change. Ends when the game is closed.
  Stream<OnlineGameState> get states => Stream.multi((listener) {
    listener.add(_state);
    if (_updates.isClosed) {
      listener.close();
      return;
    }
    final updates = _updates.stream.listen(listener.add, onDone: listener.close);
    listener.onCancel = updates.cancel;
  });

  // What the player can do. Each future completes when the server has agreed and fails with [OnlineException] when it
  // has not. While offline they wait, so there is no need to await them.

  Future<void> play(Move move) {
    final game = _state.game;
    final OnlineError? problem;
    if (game == null || game.status == OnlineStatus.open || game.status == OnlineStatus.starting) {
      problem = OnlineError.notStarted;
    } else if (game.status == OnlineStatus.finished) {
      problem = OnlineError.gameOver;
    } else if (!game.isYourTurn || _state.pendingMove != null) {
      problem = OnlineError.notYourTurn;
    } else {
      problem = _isAllowed(game.position, move) ? null : OnlineError.illegalMove;
    }
    if (problem != null) return Future<void>.error(OnlineException(problem))..ignore();
    final written = _kingsMove(game!.position, move);
    return _command('move', {'ply': game.moves.length, 'uci': written.uci}, written);
  }

  Future<void> resign() => _command('resign');
  Future<void> offerDraw() => _command('offerDraw');
  Future<void> acceptDraw() => _command('acceptDraw');
  Future<void> declineDraw() => _command('declineDraw');

  /// Threefold repetition or fifty moves; see [GameSnapshot.canClaimDraw].
  Future<void> claimDraw() => _command('claimDraw');

  /// Wins against an opponent who has been gone for a minute; see [OnlineGameState.untilClaim].
  Future<void> claimAbandoned() => _command('claimAbandoned');

  /// Offers another game with colours swapped, or accepts the offer. Then watch [GameSnapshot.rematchGameId].
  Future<void> offerRematch() => _command('offerRematch');
  Future<void> declineRematch() => _command('declineRematch');

  /// Call when the app comes to the front or the network is back: reconnects now, or checks the connection.
  void wake() {
    final link = _link;
    if (_state.connection == OnlineConnection.closed) return;
    if (link == null) {
      _failures = 0;
      unawaited(_connect());
    } else if (link.pinger != null && !link.awaitingPong) {
      // More than a ping: the state also shows whether the phone's clock was changed in the meantime.
      link.awaitingPong = true;
      _sync(link);
      _startPinging(link);
    }
  }

  /// Leaves the live game without ending it. Commands still waiting fail with [OnlineError.closed].
  Future<void> close() => _finish(OnlineError.closed);

  // The connection.

  Future<void> _connect() async {
    _retry?.cancel();
    final http = HttpClient()..connectionTimeout = timings.connect;
    final channel = IOWebSocketChannel.connect(_url, headers: identity.authorization, customClient: http);
    final link = _link = _Link(http, channel);
    try {
      await channel.ready.timeout(timings.connect);
    } on TimeoutException {
      _abandonedAt = _now();
      return _lost(link, null);
    } on WebSocketChannelException catch (e) {
      final status = switch (e.inner) {
        WebSocketException(:final httpStatusCode) => httpStatusCode,
        _ => null,
      };
      if (link != _link) return;
      if (status == HttpStatus.unauthorized) return _finish(OnlineError.unauthorized);
      if (status == HttpStatus.notFound) return _finish(OnlineError.notFound);
      return _lost(link, null);
    }
    if (link != _link) {
      unawaited(channel.sink.close());
      return;
    }
    channel.stream.listen(
      (data) => _received(link, data),
      onError: (Object _) {},
      onDone: () => _lost(link, channel.closeCode),
    );
    link.openedAt.start();
    _bestRoundTrip = _unmeasured;
    _startPinging(link);
    _sync(link);
    for (final command in _waiting) {
      _sendOn(link, command.json);
    }
  }

  void _sendOn(_Link link, Map<String, Object?> json) {
    link.sentAt[json['id'] as String] = _now();
    link.channel.sink.add(jsonEncode(json));
  }

  /// Asks for the moves this phone does not have yet, and for the time.
  void _sync(_Link link) => _sendOn(link, {
    't': 'cmd',
    'id': newRequestId(),
    'c': 'sync',
    'ply': link.startOver ? 0 : _state.game?.moves.length ?? 0,
  });

  void _startPinging(_Link link) {
    link.pinger?.cancel();
    link.pinger = Timer.periodic(timings.ping, (_) => _ping(link));
  }

  void _ping(_Link link) {
    if (link.awaitingPong) return _lost(link, null);
    link.awaitingPong = true;
    link.channel.sink.add('ping');
  }

  void _drop(_Link link) {
    // First, because closing can report the end of the connection at once.
    if (link == _link) _link = null;
    link.pinger?.cancel();
    link.http.close(force: true);
    unawaited(link.channel.sink.close());
  }

  void _lost(_Link link, int? closeCode) {
    if (link != _link) return;
    // A connection that breaks right after it was made is still a failure.
    final livedWell = link.openedAt.elapsed > timings.firstWait * 20;
    _drop(link);
    if (closeCode == _gone) return unawaited(_finish(OnlineError.notFound));
    if (closeCode == _replaced && !_wasReplacedByOurselves) return unawaited(_finish(OnlineError.replaced));
    if (livedWell) _failures = 0;
    if (closeCode == _tooFast) _failures = max(_failures, 4);
    _retry = Timer(timings.wait(_failures++), () => unawaited(_connect()));
    _show(connection: OnlineConnection.connecting);
  }

  /// An attempt that was given up can still reach the server late, and then takes the place of the newer connection.
  bool get _wasReplacedByOurselves =>
      _abandonedAt != null && _now().difference(_abandonedAt!) < const Duration(minutes: 1);

  Future<void> _finish(OnlineError problem) async {
    if (_state.connection == OnlineConnection.closed) return;
    _retry?.cancel();
    final link = _link;
    if (link != null) _drop(link);
    final waiting = [..._waiting];
    _waiting.clear();
    _state = OnlineGameState(
      connection: OnlineConnection.closed,
      problem: problem,
      game: _state.game,
      serverAhead: _state.serverAhead,
    );
    _updates.add(_state);
    for (final command in waiting) {
      command.done.completeError(OnlineException(problem));
    }
    await _updates.close();
  }

  // Messages.

  void _received(_Link link, Object? data) {
    if (link != _link) return;
    link.awaitingPong = false;
    if (data == 'pong') return;
    try {
      final json = jsonDecode(data as String) as Map<String, Object?>;
      switch (json['t']) {
        case 'state':
          _readState(link, json);
        case 'ack' || 'nack':
          _readAnswer(link, json);
      }
    } on Object catch (e) {
      // Not what the protocol says: a fresh connection brings a fresh state.
      if (e is! FormatException && e is! TypeError && e is! ArgumentError) rethrow;
      _lost(link, null);
    }
  }

  void _readState(_Link link, Map<String, Object?> json) {
    // One connection brings the states in order, so an older one can mean only that.
    if (!link.startOver && (json['version'] as int) < (_state.game?.version ?? 0)) {
      link.startOver = true;
      return _sync(link);
    }
    final known = link.startOver ? null : _state.game;
    final game = known.next(json);
    if (game == null) return _sync(link);
    link.startOver = false;
    // Good enough until the first answer has been timed.
    final roughlyAhead = game.serverTime.difference(_now());
    if (_state.game == null) {
      _show(connection: OnlineConnection.online, game: game, serverAhead: roughlyAhead);
    } else if ((roughlyAhead - _state.serverAhead).abs() > _clockChanged) {
      _show(connection: OnlineConnection.online, game: game, serverAhead: roughlyAhead);
      _bestRoundTrip = _unmeasured;
      link.sentAt.clear();
      _sync(link);
    } else {
      _show(connection: OnlineConnection.online, game: game);
    }
  }

  void _readAnswer(_Link link, Map<String, Object?> json) {
    final sentAt = link.sentAt.remove(json['id']);
    if (sentAt != null) _measure(sentAt, GameSnapshotReader.readDate(json['now'])!);
    final index = _waiting.indexWhere((command) => command.id == json['id']);
    if (index < 0) return _show();
    final command = _waiting.removeAt(index);
    _show();
    if (json['t'] == 'ack') {
      command.done.complete();
    } else {
      command.done.completeError(OnlineException(OnlineError.fromCode(json['error'])));
    }
  }

  /// The server read its clock about half-way between sending and answering.
  void _measure(DateTime sentAt, DateTime serverTime) {
    final now = _now();
    final roundTrip = now.difference(sentAt);
    // Old measurements slowly lose weight, because clocks drift.
    _bestRoundTrip += const Duration(milliseconds: 5);
    if (roundTrip.isNegative || roundTrip > _bestRoundTrip) return;
    _bestRoundTrip = roundTrip;
    _show(serverAhead: serverTime.difference(sentAt.add(roundTrip ~/ 2)));
  }

  Future<void> _command(String name, [Map<String, Object?> extra = const {}, Move? move]) {
    if (_state.connection == OnlineConnection.closed) {
      return Future<void>.error(OnlineException(_state.problem!))..ignore();
    }
    final command = _Command({'t': 'cmd', 'id': newRequestId(), 'c': name, ...extra}, move);
    _waiting.add(command);
    final link = _link;
    if (link != null && link.pinger != null) _sendOn(link, command.json);
    if (move != null) _show();
    // Nobody has to listen for the outcome; the state shows it as well.
    return command.done.future..ignore();
  }

  void _show({OnlineConnection? connection, GameSnapshot? game, Duration? serverAhead}) {
    final shown = game ?? _state.game;
    // The state with the move comes before its confirmation.
    final pending = _waiting.where((c) => c.move != null && c.json['ply'] == shown?.moves.length).firstOrNull;
    _state = OnlineGameState(
      connection: connection ?? _state.connection,
      game: shown,
      pendingMove: shown?.status == OnlineStatus.playing ? pending?.move : null,
      serverAhead: serverAhead ?? _state.serverAhead,
    );
    if (!_updates.isClosed) _updates.add(_state);
  }

  static bool _isAllowed(Position position, Move move) {
    // dartchess takes a king that stays where it is for castling.
    if (move is! NormalMove || move.from == move.to || !position.isLegal(move)) return false;
    // dartchess accepts a pawn on the last rank without a new piece.
    return move.promotion != null || !position.board.pawns.has(move.from) || !SquareSet.backranks.has(move.to);
  }

  /// Castling written as king takes rook becomes the king's own move, as the server writes it.
  static Move _kingsMove(Position position, Move move) {
    if (move is! NormalMove || !position.board.bySide(position.turn).has(move.to)) return move;
    final side = move.to > move.from ? CastlingSide.king : CastlingSide.queen;
    return NormalMove(from: move.from, to: kingCastlesTo(position.turn, side));
  }
}
