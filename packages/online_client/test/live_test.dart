@Timeout(Duration(seconds: 30))
library;

import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:online_client/online_client.dart';
import 'package:test/test.dart';

import 'local_server.dart';

late LocalServer server;

const quick = OnlineTimings(
  ping: Duration(milliseconds: 400),
  connect: Duration(seconds: 2),
  firstWait: Duration(milliseconds: 50),
  longestWait: Duration(milliseconds: 400),
);

class Phone {
  Phone(this.cable, this.api, this.me);
  final Cable cable;
  final OnlineApi api;
  final OnlineIdentity me;

  static Future<Phone> create(String name, String avatar) async {
    final cable = await Cable.to(server.address);
    final api = OnlineApi(cable.address, timings: quick);
    addTearDown(() async {
      api.close();
      await cable.remove();
    });
    return Phone(cable, api, await api.createGuest(name: name, avatar: avatar));
  }

  OnlineGame open(String gameId) {
    final game = api.openGame(me, gameId);
    addTearDown(game.close);
    return game;
  }
}

extension on OnlineGame {
  Future<GameSnapshot> until(bool Function(GameSnapshot game) check) async =>
      (await states
              .firstWhere((s) => s.game != null && check(s.game!))
              .timeout(
                const Duration(seconds: 12),
                onTimeout: () => fail('Still at ${state.game?.moves} ${state.connection}'),
              ))
          .game!;
  Future<OnlineGameState> untilState(bool Function(OnlineGameState state) check) =>
      states.firstWhere(check).timeout(const Duration(seconds: 12));
  Future<void> uci(String move) => play(Move.parse(move)!);
}

Matcher fails(OnlineError error) => throwsA(isA<OnlineException>().having((e) => e.error, 'error', error));

typedef Table = ({Phone whitePhone, Phone blackPhone, OnlineGame white, OnlineGame black, String gameId});

Future<Table> startGame({OnlineTime time = const OnlineTime(initial: Duration(minutes: 5))}) async {
  final whitePhone = await Phone.create('Quiet Rook', 'fox');
  final blackPhone = await Phone.create('Swift Knight', 'owl');
  final invite = await whitePhone.api.createInvite(whitePhone.me, time: time, side: Side.white);
  final gameId = await blackPhone.api.joinInvite(blackPhone.me, invite.link.toString());
  final white = whitePhone.open(gameId), black = blackPhone.open(gameId);
  await white.until((g) => g.status == OnlineStatus.playing);
  await black.until((g) => g.status == OnlineStatus.playing);
  return (whitePhone: whitePhone, blackPhone: blackPhone, white: white, black: black, gameId: gameId);
}

/// Plays moves in turn, each as soon as the phone has seen the one before.
Future<void> playAll(Table table, String moves) async {
  for (final uci in moves.split(' ')) {
    final ply = table.white.state.game!.moves.length;
    final mover = ply.isEven ? table.white : table.black;
    await mover.until((g) => g.isYourTurn);
    await mover.uci(uci);
    await table.white.until((g) => g.moves.length == ply + 1);
  }
}

void main() {
  setUpAll(() async => server = await LocalServer.start());
  tearDownAll(() => server.stop());

  group('whole games', () {
    test('to checkmate; both phones see the same', () async {
      final table = await startGame();
      expect(table.white.state.game!.opponent!.name, 'Swift Knight');
      expect(table.black.state.game!.opponent!.avatar, 'fox');
      await playAll(table, 'e2e4 e7e5 f1c4 b8c6 d1h5 g8f6 h5f7');
      for (final game in [table.white, table.black]) {
        final end = await game.until((g) => g.status == OnlineStatus.finished);
        expect(end.result, const OnlineResult(winner: Side.white, end: OnlineEnd.checkmate));
        expect(end.position.isCheckmate, isTrue);
        expect(end.positions, hasLength(8));
        expect(end.running, isNull);
      }
      await expectLater(table.black.resign(), fails(OnlineError.gameOver));
    });

    // Two rule libraries, one in the phone and one on the server, have to agree about every move and every ending.
    for (final seed in [1, 2, 3]) {
      test('of random moves, number $seed', () async {
        final random = Random(seed);
        final table = await startGame(time: const OnlineTime(initial: Duration(hours: 1)));
        for (var ply = 0; ply < 160; ply++) {
          final mover = ply.isEven ? table.white : table.black;
          final now = await mover.until((g) => g.moves.length == ply);
          if (now.status == OnlineStatus.finished) break;
          await mover.play(_randomMove(now.position, random));
          await server.pass(const Duration(milliseconds: 500));
        }
        if (table.white.state.game!.status != OnlineStatus.finished) await table.white.resign();
        final a = await table.white.until((g) => g.status == OnlineStatus.finished);
        final b = await table.black.until((g) => g.status == OnlineStatus.finished);
        expect(a.position.fen, b.position.fen);
        expect(a.moves.length, greaterThan(20));
        final again = table.blackPhone.open(table.gameId);
        expect((await again.until((_) => true)).moves, a.moves);
      });
    }

    test('castling as king takes rook arrives as the king\'s own move', () async {
      final table = await startGame();
      await playAll(table, 'g1f3 g8f6 g2g3 g7g6 f1g2 f8g7 e1h1');
      expect((await table.black.until((g) => g.moves.length == 7)).moves.last.uci, 'e1g1');
      expect(table.black.state.game!.position.board.kingOf(Side.white), Square.g1);
    });

    test('rematch with colours swapped', () async {
      final table = await startGame(
        time: const OnlineTime(initial: Duration(minutes: 3), increment: Duration(seconds: 2)),
      );
      await table.black.resign();
      await table.white.offerRematch();
      await table.black.until((g) => g.rematchOffer == Side.white);
      await table.black.offerRematch();
      final next = (await table.white.until((g) => g.rematchGameId != null)).rematchGameId!;
      final black = table.whitePhone.open(next), white = table.blackPhone.open(next);
      final start = await white.until((g) => g.status == OnlineStatus.playing);
      expect(start.you, Side.white);
      expect(start.time, const OnlineTime(initial: Duration(minutes: 3), increment: Duration(seconds: 2)));
      await white.uci('d2d4');
      expect((await black.until((g) => g.moves.length == 1)).isYourTurn, isTrue);
    });
  });

  group('what the phone refuses by itself', () {
    test('moves that are not allowed, not yours, or without a piece for the pawn', () async {
      final table = await startGame();
      await expectLater(table.white.uci('e2e5'), fails(OnlineError.illegalMove));
      await expectLater(table.white.uci('e1e1'), fails(OnlineError.illegalMove));
      await expectLater(table.black.uci('e7e5'), fails(OnlineError.notYourTurn));
      await playAll(table, 'a2a4 b7b5 a4b5 a7a6 b5a6 c8b7 a6b7 h7h6');
      await expectLater(table.white.uci('b7a8'), fails(OnlineError.illegalMove));
      await table.white.uci('b7a8q');
    });

    test('a second move while the first is on its way', () async {
      final table = await startGame();
      final first = table.white.uci('e2e4');
      expect(table.white.state.pendingMove, Move.parse('e2e4'));
      expect(table.white.state.shownPosition!.turn, Side.black);
      expect(table.white.state.game!.moves, isEmpty);
      await expectLater(table.white.uci('d2d4'), fails(OnlineError.notYourTurn));
      await first;
      expect(table.white.state.pendingMove, isNull);
      expect(table.white.state.game!.moves, hasLength(1));
    });
  });

  group('bad connections', () {
    test('a move made without a connection is sent when it is back', () async {
      final table = await startGame();
      table.whitePhone.cable
        ..unplugged = true
        ..cut();
      await table.white.untilState((s) => s.connection == OnlineConnection.connecting);
      final sent = table.white.uci('e2e4');
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(table.white.state.pendingMove, isNotNull);
      expect(table.black.state.game!.moves, isEmpty);
      table.whitePhone.cable.plugIn();
      await sent;
      expect((await table.black.until((g) => g.moves.length == 1)).moves.single.uci, 'e2e4');
    });

    test('a move whose answer was lost is played once', () async {
      final table = await startGame();
      table.whitePhone.cable.losesDownloads = true;
      final sent = table.white.uci('g1f3');
      await table.black.until((g) => g.moves.length == 1);
      expect(table.white.state.pendingMove, isNotNull);
      await table.black.uci('g8f6');
      table.whitePhone.cable
        ..cut()
        ..plugIn();
      await sent;
      final game = await table.white.until((g) => g.moves.length == 2);
      expect(game.moves.map((m) => m.uci), ['g1f3', 'g8f6']);
      expect(table.white.state.pendingMove, isNull);
      await table.white.uci('f3g1');
    });

    test('a connection that is silently dead is noticed and replaced', () async {
      final table = await startGame();
      final before = table.whitePhone.cable.connections;
      table.whitePhone.cable.losesUploads = table.whitePhone.cable.losesDownloads = true;
      await table.white.untilState((s) => s.connection == OnlineConnection.connecting);
      table.whitePhone.cable
        ..cut()
        ..plugIn();
      await table.white.untilState((s) => s.connection == OnlineConnection.online);
      expect(table.whitePhone.cable.connections, greaterThan(before));
      await table.white.uci('e2e4');
    });

    test('many cuts during a game lose and repeat nothing', () async {
      final table = await startGame();
      final random = Random(7);
      final timer = Timer.periodic(const Duration(milliseconds: 120), (_) {
        (random.nextBool() ? table.whitePhone : table.blackPhone).cable.cut();
      });
      addTearDown(timer.cancel);
      const moves = 'e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1 b7b5 a4b3 d7d6 c2c3 e8g8';
      await playAll(table, moves);
      timer.cancel();
      final seen = await table.black.until((g) => g.moves.length == 16);
      expect(seen.moves.map((m) => m.uci).join(' '), moves);
    });

    test('a server restart is survived by both', () async {
      final table = await startGame();
      await playAll(table, 'e2e4 e7e5');
      await server.restart(table.gameId);
      await playAll(table, 'g1f3 b8c6');
      expect((await table.black.until((g) => g.moves.length == 4)).status, OnlineStatus.playing);
    });

    test('wake reconnects at once', () async {
      final table = await startGame();
      final cable = table.whitePhone.cable
        ..unplugged = true
        ..cut();
      await table.white.untilState((s) => s.connection == OnlineConnection.connecting);
      cable.plugIn();
      table.white.wake();
      await table.white.untilState((s) => s.connection == OnlineConnection.online);
    });

    test('attempts that hang while connecting are given up, and the game goes on', () async {
      final table = await startGame();
      table.whitePhone.cable
        ..losesDownloads = true
        ..cut();
      final sent = table.white.uci('e2e4');
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      expect(table.white.state.connection, OnlineConnection.connecting);
      table.whitePhone.cable.plugIn();
      await sent;
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(table.white.state.connection, OnlineConnection.online);
      await table.black.until((g) => g.moves.length == 1);
    });

    test('the same player on a second screen takes over, and the first one stops', () async {
      final table = await startGame();
      final second = table.whitePhone.open(table.gameId);
      final end = await table.white.untilState((s) => s.connection == OnlineConnection.closed);
      expect(end.problem, OnlineError.replaced);
      expect(end.game, isNotNull);
      await second.untilState((s) => s.connection == OnlineConnection.online);
      await second.uci('e2e4');
      await expectLater(table.white.resign(), fails(OnlineError.replaced));
    });

    test('leaving is for good', () async {
      for (var i = 0; i < 5; i++) {
        final table = await startGame();
        await table.black.close();
        final connections = table.blackPhone.cable.connections;
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(table.black.state.connection, OnlineConnection.closed);
        expect(table.blackPhone.cable.connections, connections);
        expect((await table.white.until((g) => g.opponentAwaySince != null)).status, OnlineStatus.playing);
      }
    });

    test('resigning and leaving at once still resigns', () async {
      final table = await startGame();
      unawaited(table.white.resign());
      await table.white.close();
      final end = await table.black.until((g) => g.status == OnlineStatus.finished);
      expect(end.result, const OnlineResult(winner: Side.black, end: OnlineEnd.resignation));
    });

    test('leaving fails what was still waiting', () async {
      final table = await startGame();
      table.whitePhone.cable.losesUploads = true;
      final waiting = table.white.uci('e2e4');
      final outcome = expectLater(waiting, fails(OnlineError.closed));
      await table.white.close();
      await outcome;
      expect(await table.white.states.toList(), hasLength(1));
    });
  });

  group('time', () {
    test('a move after the time ran out does not count', () async {
      final table = await startGame(
        time: const OnlineTime(initial: Duration(minutes: 1), increment: Duration(seconds: 10)),
      );
      await table.white.uci('e2e4');
      await table.black.until((g) => g.isYourTurn);
      await server.pass(const Duration(seconds: 61));
      await expectLater(table.black.uci('e7e5'), fails(OnlineError.gameOver));
      final end = await table.white.until((g) => g.status == OnlineStatus.finished);
      expect(end.result, const OnlineResult(winner: Side.white, end: OnlineEnd.timeout));
      expect(end.moves, hasLength(1));
      expect(table.black.state.pendingMove, isNull);
    });

    test('the phone shows the server\'s clock although its own is hours off', () async {
      await server.pass(const Duration(hours: 5));
      final table = await startGame(time: const OnlineTime(initial: Duration(minutes: 1)));
      await table.white.untilState((s) => s.serverAhead > const Duration(hours: 4));
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final shown = table.white.state.remaining(Side.white);
      expect(shown, lessThan(const Duration(milliseconds: 58600)));
      expect(shown, greaterThan(const Duration(milliseconds: 56500)));
      expect(table.white.state.remaining(Side.black), const Duration(minutes: 1));
      await table.white.uci('e2e4');
      final real = table.white.state.game!.whiteLeft;
      expect((real - shown).inMilliseconds.abs(), lessThan(400));
    });

    test('an opponent who is gone can be claimed against after a minute', () async {
      final table = await startGame();
      expect(table.white.state.untilClaim(), isNull);
      await table.black.close();
      await table.white.until((g) => g.opponentAwaySince != null);
      final wait = table.white.state.untilClaim()!;
      expect(wait.inSeconds, inInclusiveRange(55, 60));
      await expectLater(table.white.claimAbandoned(), fails(OnlineError.noClaim));
      await server.pass(const Duration(seconds: 61));
      await table.white.claimAbandoned();
      final end = await table.white.until((g) => g.status == OnlineStatus.finished);
      expect(end.result, const OnlineResult(winner: Side.white, end: OnlineEnd.abandoned));
    });
  });

  group('draws', () {
    test('offered, declined, offered again and accepted', () async {
      final table = await startGame();
      await table.white.offerDraw();
      await table.black.until((g) => g.drawOffer == Side.white);
      await table.black.declineDraw();
      await table.white.until((g) => g.drawOffer == null);
      await expectLater(table.white.offerDraw(), fails(OnlineError.offerTooSoon));
      await expectLater(table.black.acceptDraw(), fails(OnlineError.noOffer));
      await table.white.uci('e2e4');
      await table.white.offerDraw();
      await table.black.until((g) => g.drawOffer == Side.white);
      await table.black.acceptDraw();
      final end = await table.white.until((g) => g.status == OnlineStatus.finished);
      expect(end.result, const OnlineResult(winner: null, end: OnlineEnd.agreement));
    });

    test('claimed after the third repetition', () async {
      final table = await startGame();
      await expectLater(table.white.claimDraw(), fails(OnlineError.noClaim));
      await playAll(table, 'g1f3 g8f6 f3g1 f6g8 g1f3 g8f6 f3g1 f6g8');
      expect(table.white.state.game!.canClaimDraw, isTrue);
      await table.white.claimDraw();
      final end = await table.black.until((g) => g.status == OnlineStatus.finished);
      expect(end.result, const OnlineResult(winner: null, end: OnlineEnd.threefold));
    });
  });

  group('invites', () {
    test('look up, join once, and see the errors', () async {
      final creator = await Phone.create('Bold Rook', 'koi');
      final friend = await Phone.create('Calm Bishop', 'owl');
      final late = await Phone.create('Early Pawn', 'bear');
      final invite = await creator.api.createInvite(creator.me, time: const OnlineTime(initial: Duration(minutes: 10)));
      final seen = await friend.api.lookUpInvite(friend.me, invite.gameId.toLowerCase());
      expect(seen.from.name, 'Bold Rook');
      expect(seen.time.initial, const Duration(minutes: 10));
      expect(seen.expiresAt, invite.expiresAt);
      await expectLater(creator.api.joinInvite(creator.me, invite.gameId), fails(OnlineError.ownInvite));
      await friend.api.joinInvite(friend.me, invite.gameId);
      await friend.api.joinInvite(friend.me, invite.gameId);
      await expectLater(late.api.joinInvite(late.me, invite.gameId), fails(OnlineError.inviteUsed));
      final waiting = friend.open(invite.gameId);
      expect((await waiting.until((_) => true)).you, seen.side);
      expect(waiting.state.game!.status, OnlineStatus.starting);
    });

    test('expired and cancelled ones are gone, also for a game screen that is open', () async {
      final creator = await Phone.create('Bold Rook', 'koi');
      final friend = await Phone.create('Calm Bishop', 'owl');
      const time = OnlineTime(initial: Duration(minutes: 10));
      final old = await creator.api.createInvite(creator.me, time: time);
      await server.pass(const Duration(hours: 24));
      await expectLater(friend.api.joinInvite(friend.me, old.gameId), fails(OnlineError.notFound));

      final cancelled = await creator.api.createInvite(creator.me, time: time);
      final waiting = creator.open(cancelled.gameId);
      expect((await waiting.until((_) => true)).status, OnlineStatus.open);
      await creator.api.cancelInvite(creator.me, cancelled.gameId);
      await creator.api.cancelInvite(creator.me, cancelled.gameId);
      expect((await waiting.untilState((s) => s.connection == OnlineConnection.closed)).problem, OnlineError.notFound);
      await expectLater(friend.api.lookUpInvite(friend.me, cancelled.gameId), fails(OnlineError.notFound));
      final tooLate = creator.open(cancelled.gameId);
      expect((await tooLate.untilState((s) => s.connection == OnlineConnection.closed)).problem, OnlineError.notFound);
    });
  });

  group('deleting my online data', () {
    test('takes the player out of the game, and the opponent keeps it', () async {
      final table = await startGame();
      await table.white.uci('e2e4');
      await table.whitePhone.api.deleteMyData(table.whitePhone.me);
      await table.whitePhone.api.deleteMyData(table.whitePhone.me);
      expect(
        (await table.white.untilState((s) => s.connection == OnlineConnection.closed)).problem,
        OnlineError.notFound,
      );
      final left = await table.black.until((g) => g.opponent!.name == null);
      expect(left.result, const OnlineResult(winner: Side.black, end: OnlineEnd.abandoned));
      expect(left.moves, hasLength(1));
      await expectLater(table.black.offerRematch(), fails(OnlineError.opponentGone));
      final again = table.whitePhone.open(table.gameId);
      expect(
        (await again.untilState((s) => s.connection == OnlineConnection.closed)).problem,
        OnlineError.unauthorized,
      );
    });

    test('works with the deletion code from any phone', () async {
      final phone = await Phone.create('Humble King', 'moth');
      final other = await Phone.create('Humble King', 'moth');
      await other.api.deleteWithCode(phone.me.deletionCode.toLowerCase());
      await expectLater(other.api.deleteWithCode(phone.me.deletionCode), fails(OnlineError.notFound));
      const time = OnlineTime(initial: Duration(minutes: 1));
      await expectLater(phone.api.createInvite(phone.me, time: time), fails(OnlineError.unauthorized));
    });
  });

  test('changing name and avatar shows in the next game', () async {
    final creator = await Phone.create('Bold Rook', 'koi');
    final friend = await Phone.create('Calm Bishop', 'owl');
    await creator.api.updateProfile(creator.me, name: 'Ivory Queen', avatar: 'seal');
    final invite = await creator.api.createInvite(creator.me, time: const OnlineTime(initial: Duration(minutes: 1)));
    expect((await friend.api.lookUpInvite(friend.me, invite.gameId)).from.name, 'Ivory Queen');
    await expectLater(
      creator.api.updateProfile(creator.me, name: 'Free Text', avatar: 'seal'),
      fails(OnlineError.badRequest),
    );
  });

  test('requests without a connection fail as offline, and a short gap is bridged', () async {
    final phone = await Phone.create('Bold Rook', 'koi');
    const time = OnlineTime(initial: Duration(minutes: 1));
    phone.cable
      ..unplugged = true
      ..cut();
    await expectLater(phone.api.createInvite(phone.me, time: time), fails(OnlineError.offline));
    final bridged = phone.api.createInvite(phone.me, time: time);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    phone.cable.plugIn();
    expect((await bridged).gameId, hasLength(8));
  });
}

Move _randomMove(Position position, Random random) {
  final moves = <Move>[
    for (final MapEntry(key: from, value: targets) in position.legalMoves.entries)
      for (final to in targets.squares)
        if (position.board.pawns.has(from) && SquareSet.backranks.has(to))
          for (final role in [Role.queen, Role.rook, Role.bishop, Role.knight])
            NormalMove(from: from, to: to, promotion: role)
        else
          NormalMove(from: from, to: to),
  ];
  return moves[random.nextInt(moves.length)];
}
