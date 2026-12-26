import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:game_app/src/online.dart';
import 'package:game_app/src/services.dart';
import 'package:online_client/online_client.dart';

const me = OnlineIdentity(playerId: 'p', secret: 's', deletionCode: 'AAAA-BBBB-CCCC-DDDD');

class RecordedPhone implements Phone {
  final awake = <bool>[];
  final opened = <Uri>[];
  final shared = <String>[];
  bool browser = true;
  Uri? _link;
  VoidCallback? _onLink;

  /// Somebody taps [link] in another app.
  void tapLink(String link) {
    _link = Uri.parse(link);
    _onLink?.call();
  }

  @override
  Future<Uri?> takeLink() async {
    final link = _link;
    _link = null;
    return link;
  }

  @override
  set onLink(VoidCallback? listener) => _onLink = listener;
  @override
  Future<void> share(String text) async => shared.add(text);
  @override
  Future<bool> open(Uri page) async {
    opened.add(page);
    return browser;
  }

  @override
  Future<void> keepAwake(bool on) async => awake.add(on);
}

class MemorySecrets implements SecretStore {
  final values = <String, String>{};
  bool locked = false, full = false;
  @override
  Future<String?> read(String name) async => locked ? throw StateError('locked') : values[name];
  @override
  Future<void> write(String name, String value) async => full ? throw StateError('full') : values[name] = value;
  @override
  Future<void> delete(String name) async => values.remove(name);
}

GameSnapshot snap(
  String moves, {
  Side you = Side.white,
  OnlineStatus status = OnlineStatus.playing,
  OnlineResult? result,
  Side? drawOffer,
  Side? rematchOffer,
  String? rematchGameId,
  DateTime? awaySince,
  Duration left = const Duration(minutes: 5),
  DateTime? at,
  String gameId = 'K7M2QX4P',
}) {
  final list = [for (final m in moves.split(' ').where((m) => m.isNotEmpty)) NormalMove.fromUci(m)];
  final positions = <Position>[Chess.initial];
  for (final m in list) {
    positions.add(positions.last.play(m));
  }
  final playing = status == OnlineStatus.playing;
  return GameSnapshot(
    gameId: gameId,
    version: list.length + 1,
    you: you,
    status: result == null ? status : OnlineStatus.finished,
    time: const OnlineTime(initial: Duration(minutes: 5), increment: Duration(seconds: 3)),
    white: const OnlinePlayer(name: 'Quiet Rook', avatar: 'otter'),
    black: status == OnlineStatus.open ? null : const OnlinePlayer(name: 'Swift Knight', avatar: 'fox'),
    moves: list,
    positions: positions,
    serverTime: at ?? DateTime.now(),
    whiteLeft: left,
    blackLeft: left,
    running: playing && result == null ? positions.last.turn : null,
    whiteAwaySince: you == Side.black ? awaySince : null,
    blackAwaySince: you == Side.white ? awaySince : null,
    drawOffer: drawOffer,
    canClaimDraw: false,
    rematchOffer: rematchOffer,
    rematchGameId: rematchGameId,
    result: result,
    expiresAt: null,
  );
}

class FakeOnlineGame implements OnlineGame {
  FakeOnlineGame([GameSnapshot? first])
    : state = OnlineGameState(
        connection: first == null ? OnlineConnection.connecting : OnlineConnection.online,
        game: first,
      );
  @override
  OnlineGameState state;
  final _changes = StreamController<OnlineGameState>.broadcast(sync: true);
  final sent = <String>[];
  Completer<void>? answer;
  bool closed = false;

  void show(GameSnapshot g, {OnlineConnection connection = OnlineConnection.online}) =>
      _emit(OnlineGameState(connection: connection, game: g));
  void fail(OnlineError e) => _emit(OnlineGameState(connection: OnlineConnection.closed, problem: e, game: state.game));
  void _emit(OnlineGameState s) => _changes.add(state = s);

  @override
  Stream<OnlineGameState> get states => _changes.stream;

  /// Like the real one: on the board at once, and gone again when the server says no.
  @override
  Future<void> play(Move move) async {
    sent.add(move.uci);
    final g = state.game;
    _emit(OnlineGameState(connection: state.connection, game: g, pendingMove: move));
    try {
      await (answer = Completer<void>()).future;
    } on OnlineException {
      _emit(OnlineGameState(connection: state.connection, game: g));
      rethrow;
    }
  }

  Future<void> _say(String c) async => sent.add(c);
  @override
  Future<void> resign() => _say('resign');
  @override
  Future<void> offerDraw() => _say('offerDraw');
  @override
  Future<void> acceptDraw() => _say('acceptDraw');
  @override
  Future<void> declineDraw() => _say('declineDraw');
  @override
  Future<void> claimDraw() => _say('claimDraw');
  @override
  Future<void> claimAbandoned() => _say('claimAbandoned');
  @override
  Future<void> offerRematch() => _say('offerRematch');
  @override
  Future<void> declineRematch() => _say('declineRematch');
  @override
  void wake() => sent.add('wake');
  @override
  Future<void> close() async => closed = true;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeApi implements OnlineApi {
  final games = <String, FakeOnlineGame>{};
  final calls = <String>[];
  OnlineError? wrong;

  /// What the server says to single calls.
  final answers = <String, OnlineError>{};

  /// The server has forgotten the player until a new one is made.
  bool forgotten = false;
  Completer<void>? cancelling;

  Future<T> _do<T>(String call, T value) async {
    calls.add(call);
    if (answers[call] ?? wrong case final e?) throw OnlineException(e);
    if (call == 'guest') forgotten = false;
    if (forgotten) throw const OnlineException(OnlineError.unauthorized);
    return value;
  }

  @override
  Future<OnlineIdentity> createGuest({required String name, required String avatar}) => _do('guest', me);
  @override
  Future<void> updateProfile(OnlineIdentity me, {required String name, required String avatar}) => _do('profile', null);
  @override
  Future<CreatedInvite> createInvite(OnlineIdentity me, {required OnlineTime time, Side? side}) => _do(
    'invite',
    CreatedInvite(gameId: 'K7M2QX4P', link: Uri.parse('https://example.test/i/K7M2QX4P'), expiresAt: DateTime(2027)),
  );
  @override
  Future<InvitePreview> lookUpInvite(OnlineIdentity me, String code) => _do(
    'look $code',
    InvitePreview(
      from: const OnlinePlayer(name: 'Swift Knight', avatar: 'fox'),
      time: const OnlineTime(initial: Duration(minutes: 10), increment: Duration(seconds: 5)),
      side: Side.white,
      expiresAt: DateTime(2027),
    ),
  );
  @override
  Future<String> joinInvite(OnlineIdentity me, String code) => _do('join $code', code);
  @override
  Future<void> cancelInvite(OnlineIdentity me, String gameId, {bool onlyOpen = false}) async {
    await cancelling?.future;
    return _do('cancel $gameId${onlyOpen ? ' open' : ''}', null);
  }

  @override
  Future<void> deleteMyData(OnlineIdentity me) => _do('delete', null);
  @override
  OnlineGame openGame(OnlineIdentity me, String gameId) {
    calls.add('open $gameId');
    return games[gameId] ??= FakeOnlineGame();
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
