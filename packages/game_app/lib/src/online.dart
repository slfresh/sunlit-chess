import 'dart:async';
import 'dart:convert';

import 'package:board_api/board_api.dart';
import 'package:chess_core/chess_core.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:online_client/online_client.dart';

import 'feedback.dart';
import 'game_controller.dart';
import 'moves.dart';
import 'settings.dart';
import 'store.dart';
import 'text/texts.dart';
import 'why_not.dart';

/// Keeps secrets where other apps and backups cannot read them.
abstract interface class SecretStore {
  Future<String?> read(String name);
  Future<void> write(String name, String value);
  Future<void> delete(String name);
}

/// A friend game this phone takes part in.
@immutable
class FriendGame {
  const FriendGame({required this.gameId, required this.started, this.link});
  final String gameId;

  /// Names the game in the list of past games.
  final DateTime started;

  /// The invite to send, while nobody has joined.
  final Uri? link;
}

/// Who the player is online, and the friend game that is open.
class OnlineAccount extends ChangeNotifier {
  OnlineAccount({required this.api, required this.secrets, required this.store});
  final OnlineApi api;
  final SecretStore secrets;
  final JsonStore store;

  static const _identity = 'online_identity',
      _profile = 'online_profile',
      _game = 'online_game',
      _keptGames = 'online_kept';

  OnlineIdentity? _me;
  String? _name, _avatar;
  FriendGame? _open;

  /// Finished games that are in the list of past games, or were: under which start time.
  var _kept = <String, int>{};
  Future<void>? _loading;
  bool _ready = false, _unreadable = false, _gone = false;

  OnlineIdentity? get me => _me;
  String? get name => _name;
  String? get avatar => _avatar;
  FriendGame? get open => _open;

  /// The friend game whose page is open. Only that [page] changes it: another one may still be sliding away.
  ({Object page, String gameId, OnlineStatus? status})? shown;

  /// [load] is done, so a missing player really is missing.
  bool get ready => _ready;

  /// The phone did not hand out the saved player. [load] tries again; [forgetMe] gives up on it.
  bool get unreadable => _unreadable;

  /// The server no longer knew the player of this phone. [saveProfile] makes a new one.
  bool get gone => _gone;

  Future<void> load() => _loading ??= () async {
    final String? kept;
    try {
      kept = await secrets.read(_identity);
    } on Object catch (e) {
      debugPrint('ONLINE identity not available: ${e.runtimeType}');
      _loading = null;
      _unreadable = true;
      return notifyListeners();
    }
    _unreadable = false;
    try {
      final j = jsonDecode(kept ?? 'null');
      if (j case {'playerId': final String id, 'secret': final String secret, 'deletionCode': final String code}) {
        _me = OnlineIdentity(playerId: id, secret: secret, deletionCode: code);
      }
    } on Object catch (e) {
      debugPrint('ONLINE identity unreadable: ${e.runtimeType}');
    }
    final p = await store.read(_profile);
    if (p case {'name': final String name, 'avatar': final String avatar}) {
      _name = name;
      _avatar = avatar;
    }
    final g = await store.read(_game);
    if (g case {'gameId': final String id, 'started': final int started}) {
      _open = FriendGame(
        gameId: id,
        started: DateTime.fromMillisecondsSinceEpoch(started),
        link: g['link'] is String ? Uri.tryParse(g['link']! as String) : null,
      );
    }
    if (await store.read(_keptGames) case final k?) {
      _kept = {
        for (final MapEntry(:key, :value) in k.entries)
          if (value is int) key: value,
      };
    }
    _ready = true;
    notifyListeners();
  }();

  /// When a finished game that is already kept began, or null.
  DateTime? keptSince(String gameId) =>
      _kept[gameId] == null ? null : DateTime.fromMillisecondsSinceEpoch(_kept[gameId]!);

  Future<void> markKept(String gameId, DateTime started) {
    _kept[gameId] = started.millisecondsSinceEpoch;
    if (_kept.length > 300) _kept.remove(_kept.keys.first); // The server forgets games after 30 days.
    return _write(_keptGames, _kept);
  }

  /// A full phone must not stop a game: all of this is also in memory.
  Future<void> _write(String name, Map<String, Object?> value) async {
    try {
      await store.write(name, value);
    } on Object catch (e) {
      debugPrint('ONLINE $name not written: ${e.runtimeType}');
    }
  }

  Future<void> saveProfile(String name, String avatar) async {
    if (_me case final me?) {
      try {
        await api.updateProfile(me, name: name, avatar: avatar);
      } on OnlineException catch (e) {
        if (e.error == OnlineError.unauthorized) await _playerGone(name, avatar);
        rethrow;
      }
    } else {
      await _makePlayer(name, avatar);
    }
    await _keepProfile(name, avatar);
    notifyListeners();
  }

  Future<void> _keepProfile(String name, String avatar) {
    _name = name;
    _avatar = avatar;
    return _write(_profile, {'name': name, 'avatar': avatar});
  }

  Future<void> _makePlayer(String name, String avatar) async {
    final made = await api.createGuest(name: name, avatar: avatar);
    try {
      await secrets.write(_identity, jsonEncode(made.toJson()));
    } on Object {
      // Without its secret nobody could ever delete it again.
      await api.deleteMyData(made).onError((_, _) {});
      rethrow;
    }
    _me = made;
    _gone = false;
  }

  /// Deleted on the web or not used for a long time. Only the player may decide to make a new one; the name and the
  /// picture stay as the first choice for it.
  Future<void> playerGone() => _playerGone(_name, _avatar);
  Future<void> _playerGone(String? name, String? avatar) async {
    await secrets.delete(_identity);
    _me = null;
    _gone = true;
    if (name != null && avatar != null) await _keepProfile(name, avatar);
    await leave(); // The open game was the old player's.
  }

  Future<T> _asMe<T>(Future<T> Function(OnlineIdentity me) ask) async {
    try {
      return await ask(_me!);
    } on OnlineException catch (e) {
      if (e.error == OnlineError.unauthorized) await playerGone();
      rethrow;
    }
  }

  Future<void> invite(OnlineTime time, Side? side) async {
    final made = await _asMe((me) => api.createInvite(me, time: time, side: side));
    await enter(made.gameId, link: made.link);
  }

  Future<InvitePreview> lookUp(String code) => _asMe((me) => api.lookUpInvite(me, code));

  Future<void> join(String code) async => enter(await _asMe((me) => api.joinInvite(me, code)));

  Future<void> enter(String gameId, {Uri? link}) async {
    _open = FriendGame(gameId: gameId, started: DateTime.now(), link: link);
    await _write(_game, {
      'gameId': gameId,
      'started': _open!.started.millisecondsSinceEpoch,
      'link': ?link?.toString(),
    });
    notifyListeners();
  }

  /// Forgets the open game on this phone. The game itself goes on or has ended.
  Future<void> leave([String? gameId]) async {
    if (gameId != null && _open?.gameId != gameId) return; // Another game has taken its place.
    _open = null;
    await store.delete(_game);
    notifyListeners();
  }

  Future<void> cancelInvite({bool onlyOpen = false}) async {
    final g = _open;
    if (g == null) return;
    try {
      await api.cancelInvite(_me!, g.gameId, onlyOpen: onlyOpen);
    } on OnlineException catch (e) {
      if (e.error != OnlineError.unauthorized) rethrow; // The invite went with the player.
    }
    await leave(g.gameId);
  }

  /// The end of the open game, when it ended while its page was closed. Null when the server does not answer in time.
  Future<GameSnapshot?> lastLook() async {
    final game = api.openGame(_me!, _open!.gameId);
    bool over(OnlineGameState s) => s.game?.status == OnlineStatus.finished;
    try {
      if (over(game.state)) return game.state.game;
      return (await game.states.firstWhere(over).timeout(const Duration(seconds: 5))).game;
    } on Object catch (e) {
      debugPrint('ONLINE no last look: ${e.runtimeType}');
      return null;
    } finally {
      unawaited(game.close());
    }
  }

  /// Somebody who asked for a rematch has gone: takes the offer back, or leaves the new game if it was just accepted.
  Future<void> withdrawRematch(OnlineGame game) async {
    try {
      await game.declineRematch().timeout(const Duration(seconds: 5));
    } on Object {
      try {
        final next = await _rematch(game).timeout(const Duration(seconds: 5));
        if (_me != null && _open?.gameId != next) await api.cancelInvite(_me!, next);
      } on Object catch (e) {
        debugPrint('ONLINE rematch not taken back: ${e.runtimeType}');
      }
    }
    await game.close();
  }

  static Future<String> _rematch(OnlineGame game) async =>
      game.state.game?.rematchGameId ??
      (await game.states.firstWhere((s) => s.game?.rematchGameId != null)).game!.rematchGameId!;

  Future<void> deleteEverything() async {
    if (_me case final me?) await api.deleteMyData(me);
    await forgetMe();
  }

  /// The player, the name and the friend games on this phone. For a player the server has lost: [playerGone].
  Future<void> forgetMe() async {
    await secrets.delete(_identity);
    await store.delete(_profile);
    await store.delete(_keptGames);
    _kept = {};
    _me = null;
    _name = _avatar = null;
    _unreadable = _gone = false;
    _ready = true;
    await leave();
  }
}

/// One live friend game on the board.
class FriendGameController extends ChangeNotifier {
  FriendGameController({
    required this.game,
    required this.settings,
    this.feedback = const SilentFeedback(),
    this.onFinished,
    this.now = DateTime.now,
  }) {
    _state = game.state;
    _listening = game.states.listen(_onState);
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
    _refresh();
  }

  final OnlineGame game;
  final ValueListenable<Settings> settings;
  final FeedbackPlayer feedback;

  /// Called once with the finished game, so that it can be kept for review.
  final void Function(GameSnapshot g)? onFinished;
  final DateTime Function() now;

  late OnlineGameState _state;
  late final StreamSubscription<OnlineGameState> _listening;
  late final Timer _ticker;
  final clockTick = ValueNotifier<int>(0);
  Square? _selected;
  (Square, Square)? _promoting;
  int? _ply;
  OnlineError? _refused;
  Refusal? _refusal;
  bool _finished = false, _lowTimeSaid = false, _closed = false, _jump = true;

  /// Whether [dispose] also ends the connection.
  bool closesGame = true;
  final _sans = <String>[];
  late BoardView _view;

  OnlineGameState get state => _state;
  GameSnapshot? get snapshot => _state.game;
  BoardView get view => _view;

  /// Why the last move was not possible, or why the last command was refused.
  String? get notice => _refusal != null
      ? texts.refusal(_refusal!)
      : _refused == null
      ? null
      : texts.onlineError(_refused!);
  (Square, Square)? get promoting => _promoting;
  Side get you => snapshot?.you ?? Side.white;
  int get _length => (snapshot?.moves.length ?? 0) + (_state.pendingMove == null ? 0 : 1);
  int get ply => _ply ?? _length;
  bool get lookingBack => _ply != null;
  bool get yourTurn => (snapshot?.isYourTurn ?? false) && _state.pendingMove == null;

  /// Every move as text, with the one that is on its way.
  List<String> get moves => _sans;

  Duration timeLeft(Side side) => _state.remaining(side, now: now());

  /// Whole seconds until a win can be claimed because the friend is gone. Null: the friend is here.
  int? get secondsUntilClaim => switch (_state.untilClaim(now: now())) {
    null => null,
    final d => (d.inMilliseconds / 1000).ceil(),
  };

  void _onState(OnlineGameState next) {
    if (_closed) return;
    final before = _state, first = before.game == null;
    _state = next;
    final g = next.game, old = before.game;
    if (g?.opponentAwaySince != old?.opponentAwaySince || next.connection != before.connection) _refusal = null;
    if (g?.status != old?.status || g?.moves.length != old?.moves.length || g?.drawOffer != old?.drawOffer) {
      _refused = null; // It spoke about something that is over.
      _refusal = null;
    }
    if (g != null) {
      // A refused move goes back; everything else only grows.
      _sans.clear();
      for (var i = 0; i < g.moves.length; i++) {
        _sans.add(g.positions[i].makeSan(g.moves[i]).$2);
      }
      if (next.pendingMove case final m?) _sans.add(g.position.makeSan(m).$2);
      if (!yourTurn) {
        _selected = null;
        _promoting = null;
        _refusal = null;
      }
      if (_ply != null && _ply! >= _length) _ply = null;
      // Many moves at once, such as after a break: show the result, not a parade.
      final from = (before.game?.moves.length ?? 0) + (before.pendingMove == null ? 0 : 1);
      _jump = first || (_length - from).abs() > 1;
      if (g.status == OnlineStatus.playing && before.game != null && before.game!.status != OnlineStatus.playing) {
        feedback.play(Cue.start);
      }
      if (g.status == OnlineStatus.finished && !_finished) {
        _finished = true;
        onFinished?.call(g);
        if (!first) feedback.play(_endCue(g));
      }
    }
    _refresh();
  }

  Cue _endCue(GameSnapshot g) => switch (g.result?.winner) {
    null => Cue.draw,
    final w when w == g.you => Cue.win,
    _ => Cue.lose,
  };

  void _tick() {
    final g = snapshot;
    if (g == null || g.status != OnlineStatus.playing) return;
    clockTick.value++;
    if (!_lowTimeSaid && yourTurn && timeLeft(g.you) < const Duration(seconds: 15)) {
      _lowTimeSaid = true;
      feedback.play(Cue.lowTime);
    }
    // The countdown until the win can be claimed is part of the page.
    if (g.opponentAwaySince != null && clockTick.value % 5 == 0) notifyListeners();
  }

  void tap(Square? square) {
    if (_ply != null) return goTo(_length);
    if (!yourTurn || _promoting != null) return;
    final from = _selected;
    if (from != null && square != null && (_view.legalMoves[from]?.has(square) ?? false)) return drag(from, square);
    final own = square != null && snapshot!.position.board.bySide(you).has(square);
    if (from != null && square != null && !own) return refuse(from, square);
    _selected = own && square != from ? square : null;
    _refusal = _selected == null ? null : whyStuck(snapshot!.position, _selected!);
    _refresh();
  }

  /// A move that is not possible: says why.
  void refuse(Square from, Square to) {
    if (!yourTurn || _ply != null || _promoting != null) return;
    if (castlesOnto(snapshot!.position, from, to) case final target?) return drag(from, target);
    _selected = null;
    _refusal = whyNot(snapshot!.position, from, to);
    feedback.play(Cue.illegal);
    _refresh();
  }

  void drag(Square from, Square to) {
    if (!yourTurn || _ply != null || _promoting != null) return;
    _refusal = null;
    if (!isPromotion(snapshot!.position, from, to)) return _play(NormalMove(from: from, to: to));
    if (settings.value.alwaysQueen) return _play(NormalMove(from: from, to: to, promotion: Role.queen));
    _promoting = (from, to);
    _refresh();
  }

  void promote(Role? role) {
    final waiting = _promoting;
    _promoting = null;
    if (waiting == null || role == null || !yourTurn) return _refresh();
    _play(NormalMove(from: waiting.$1, to: waiting.$2, promotion: role));
  }

  void _play(NormalMove move) {
    _selected = null;
    unawaited(run(() => game.play(move)));
  }

  /// Sends something to the server and shows a sentence when it is refused.
  Future<void> run(Future<void> Function() command) async {
    _refused = null;
    _refusal = null;
    final over = snapshot?.status == OnlineStatus.finished;
    try {
      await command();
    } on OnlineException catch (e) {
      // These explain themselves on the page.
      final clear = switch (e.error) {
        OnlineError.closed || OnlineError.stale => true,
        OnlineError.gameOver => !over,
        _ => false,
      };
      if (!clear) _refused = e.error;
    }
    if (!_closed) _refresh();
  }

  void goTo(int ply) {
    final p = ply.clamp(0, _length);
    _jump = (p - this.ply).abs() > 1;
    _ply = p == _length ? null : p;
    _selected = null;
    _refusal = null;
    _refresh();
  }

  void landed(BoardLanding l) {
    if (_finished && _ply == null) return; // The end has its own sound.
    final i = ply - 1, san = i >= 0 && i < _sans.length ? _sans[i] : '';
    feedback.play(
      l.check
          ? Cue.check
          : l.move.promotion != null
          ? Cue.promote
          : san.startsWith('O-O')
          ? Cue.castle
          : l.capture
          ? Cue.capture
          : Cue.move,
    );
  }

  void _refresh() {
    if (_closed) return;
    final g = snapshot;
    if (g == null) {
      _view = const BoardView(position: Chess.initial, animate: false);
    } else {
      final pending = _state.pendingMove, p = ply;
      final position = p < g.positions.length ? g.positions[p] : _state.shownPosition!;
      final last = p == 0 ? null : (p <= g.moves.length ? g.moves[p - 1] : pending);
      _view = BoardView(
        position: position,
        orientation: g.you,
        legalMoves: yourTurn && _ply == null && _promoting == null ? playerMoves(position) : const {},
        lastMove: last is NormalMove ? last : null,
        selected: _selected,
        arrows: [if (_ply == null) ?_refusal?.arrow],
        animate: !_jump,
        showTargets: settings.value.showTargets,
      );
    }
    _jump = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _ticker.cancel();
    unawaited(_listening.cancel());
    if (closesGame) unawaited(game.close());
    clockTick.dispose();
    super.dispose();
  }
}

/// The finished friend game in the form of every other game, or null if the two do not agree.
SavedGame? savedFriendGame(GameSnapshot g, DateTime started) {
  try {
    var game = ChessGame.start();
    for (final m in g.moves) {
      game = game.play(m);
    }
    final r = g.result!;
    if (!game.isOver) game = game.finish(GameResult(winner: r.winner, end: GameEnd.values.byName(r.end.name)));
    return SavedGame(
      GameSetup(
        id: started.toUtc().millisecondsSinceEpoch.toString().padLeft(15, '0'),
        human: g.you,
        friend: g.opponent?.name ?? '',
      ),
      game,
    );
  } on Object catch (e) {
    debugPrint('ONLINE game not kept: $e');
    return null;
  }
}
