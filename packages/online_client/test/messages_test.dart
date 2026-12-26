import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:online_client/online_client.dart';
import 'package:test/test.dart';

import 'pieces_test.dart' show stateJson;

const me = OnlineIdentity(playerId: 'a', secret: 'b', deletionCode: 'c');
const quick = OnlineTimings(firstWait: Duration(milliseconds: 20), longestWait: Duration(milliseconds: 20));

/// A server that says what the test tells it to, right or wrong.
class FakeServer {
  FakeServer._(this._http, this.greeting);

  final HttpServer _http;
  final sockets = <WebSocket>[];
  final received = <Map<String, Object?>>[];

  /// The first thing every new connection is told.
  Object greeting;

  Uri get address => Uri.parse('http://127.0.0.1:${_http.port}');

  static Future<FakeServer> start(Object greeting) async {
    final server = FakeServer._(await HttpServer.bind('127.0.0.1', 0), greeting);
    server._http.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      server.sockets.add(socket);
      socket.listen((data) {
        if (data != 'ping') server.received.add(jsonDecode(data as String) as Map<String, Object?>);
      });
      server.say(server.greeting);
    });
    addTearDown(() => server._http.close(force: true));
    return server;
  }

  void say(Object message) => sockets.last.add(message is Map ? jsonEncode(message) : message);
}

extension on OnlineGame {
  Future<OnlineGameState> online() =>
      states.firstWhere((s) => s.connection == OnlineConnection.online).timeout(const Duration(seconds: 5));
}

Future<void> soon() => Future<void>.delayed(const Duration(milliseconds: 150));

void main() {
  for (final (what, damaged) in <(String, Object)>[
    ('no JSON', 'nonsense'),
    ('a list', '[]'),
    ('null', 'null'),
    ('bytes', <int>[1, 2, 3]),
    ('a ply below zero', stateJson()..['fromPly'] = -1),
    ('a ply below zero with moves', stateJson(moves: ['e2e4'])..['fromPly'] = -1),
    ('a move that is not legal', stateJson(moves: ['e2e5'])),
    ('a move that is none', stateJson(moves: ['zz'])),
    ('no time', stateJson()..['now'] = null),
    ('an impossible time', stateJson()..['now'] = 1 << 60),
    ('an unknown side', stateJson()..['you'] = 'green'),
    ('no version', stateJson()..['version'] = null),
  ]) {
    test('a message with $what is not shown, and a fresh connection is made', () async {
      final server = await FakeServer.start(damaged);
      final problems = <Object>[];
      late final OnlineGame game;
      runZonedGuarded(
        () => game = OnlineApi(server.address, timings: quick).openGame(me, 'K7M2QX4P'),
        (error, _) => problems.add(error),
      );
      addTearDown(() => game.close());
      await soon();
      expect(game.state.game, isNull);
      server.greeting = stateJson(moves: ['e2e4']);
      expect((await game.online()).game!.moves, hasLength(1));
      expect(server.sockets.length, greaterThan(1));
      expect(problems, isEmpty);
    });
  }

  test('waking twice at once, on resume and on network change, keeps a healthy connection', () async {
    final server = await FakeServer.start(stateJson());
    final game = OnlineApi(server.address, timings: quick).openGame(me, 'K7M2QX4P');
    addTearDown(game.close);
    await game.online();
    game
      ..wake()
      ..wake();
    await soon();
    expect(game.state.connection, OnlineConnection.online);
    expect(server.sockets, hasLength(1));
  });

  test('a phone clock that is changed during the game is noticed', () async {
    var changed = Duration.zero;
    DateTime now() => DateTime.now().add(changed);
    Map<String, Object?> stateNow(int version) =>
        stateJson(version: version)..['now'] = DateTime.now().millisecondsSinceEpoch;
    void answerLast(FakeServer server) =>
        server.say({'t': 'ack', 'id': server.received.last['id'], 'now': DateTime.now().millisecondsSinceEpoch});

    final server = await FakeServer.start(stateNow(1));
    final game = OnlineGame(server: server.address, identity: me, gameId: 'K7M2QX4P', now: now);
    addTearDown(game.close);
    await game.online();
    await soon();
    answerLast(server);
    await soon();
    for (final (index, hours) in [1, -1].indexed) {
      changed = Duration(hours: hours);
      server.say(stateNow(index + 2));
      await soon();
      answerLast(server);
      await soon();
      expect((game.state.serverAhead + changed).inMilliseconds.abs(), lessThan(1000));
      expect(game.state.remaining(Side.white, now: now()).inMilliseconds, inInclusiveRange(48000, 49900));
    }
  });

  test('a server that went back to an older copy of its data is followed', () async {
    final server = await FakeServer.start(stateJson(moves: ['e2e4', 'e7e5'], version: 7));
    final game = OnlineGame(server: server.address, identity: me, gameId: 'K7M2QX4P');
    addTearDown(game.close);
    await game.online();
    // The versions may have caught up by now, so they say nothing.
    server.greeting = stateJson(moves: ['d2d4'], version: 8);
    await server.sockets.last.close();
    await game.states.firstWhere((s) => s.connection == OnlineConnection.connecting);
    game.wake();
    await soon();
    final asked = server.received.last;
    expect((asked['c'], asked['ply']), ('sync', 0));
    expect(game.state.connection, OnlineConnection.online);
    expect(game.state.game!.moves.map((m) => m.uci), ['d2d4']);
    server.say(stateJson(moves: ['d7d5'], version: 9, fromPly: 1));
    await soon();
    expect(game.state.game!.moves.map((m) => m.uci), ['d2d4', 'd7d5']);
  });

  test('a request after close fails as closed', () async {
    final api = OnlineApi(Uri.parse('http://127.0.0.1:9'))..close();
    await expectLater(
      api.cancelInvite(me, 'K7M2QX4P'),
      throwsA(isA<OnlineException>().having((e) => e.error, 'error', OnlineError.closed)),
    );
  });
}
