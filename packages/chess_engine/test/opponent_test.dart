import 'dart:async';
import 'dart:math';

import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_engine.dart';

const middlegame = 'r1bq1rk1/pp2bppp/2n1pn2/2pp4/3P1B2/2PBPN2/PP1N1PPP/R2QK2R w KQ - 0 8';

String info(int multiPv, String score, String move, {int depth = 3}) =>
    'info depth $depth seldepth 5 multipv $multiPv score $score nodes 100 nps 1000 time 3 pv $move';

String policy(String move, double percent) =>
    'info string $move  (100 ) N:       0 (+ 0) (P: ${percent.toStringAsFixed(2)}%) (WL:  -.-----) (D: -.---) ';

void main() {
  EngineOpponent opponent(FakeEngines engines, [int seed = 1]) =>
      EngineOpponent(hosts: engines.host, random: Random(seed));

  ChessPositionRequest request(OpponentLevel level, {String fen = middlegame, List<String> moves = const []}) =>
      ChessPositionRequest(startFen: fen, uciMoves: moves, level: level);

  test('each level asks its own engine in its own way', () async {
    final engines = FakeEngines((_, _) => FakeEngine(answering('e1g1')));
    for (final (level, kind, go, option) in [
      (OpponentLevel.beginner, EngineKind.fairy, 'go depth 3 movetime 1500', 'setoption name Skill Level value -5'),
      (OpponentLevel.casual, EngineKind.fairy, 'go depth 4 movetime 1500', 'setoption name Skill Level value 3'),
      (OpponentLevel.club, EngineKind.maia, 'go nodes 1', 'setoption name VerboseMoveStats value true'),
      (OpponentLevel.strongClub, EngineKind.maia, 'go nodes 8', 'ucinewgame'),
      (OpponentLevel.expert, EngineKind.stockfish, 'go movetime 700', 'setoption name UCI_Elo value 2200'),
      (OpponentLevel.maximum, EngineKind.stockfish, 'go movetime 2000', 'setoption name UCI_LimitStrength value false'),
    ]) {
      final player = opponent(engines);
      expect((await player.chooseMove(request(level))).uci, 'e1g1', reason: level.name);
      final engine = engines.of(kind).last;
      expect(engine.sent, containsAll([go, option]), reason: level.name);
      expect(engine.sent, contains('position fen $middlegame'));
      await player.dispose();
      expect(engine.isClosed, isTrue);
    }
  });

  test('a weak level mostly picks good lines, sometimes a worse one, never the blunder', () async {
    final lines = [
      info(1, 'cp 60', 'e1g1'),
      info(2, 'cp 40', 'f3e5'),
      info(3, 'cp 10', 'd1e2'),
      info(4, 'cp -40', 'h2h3'),
      info(5, 'cp -90', 'a2a3'),
      info(6, 'cp -500', 'd3h7'),
      info(7, 'cp -800', 'f4b8'),
      info(8, 'mate -2', 'g2g4'),
    ];
    // The engine's own choice is the blunder: it must not be used while there are lines to choose from.
    final engines = FakeEngines((_, _) => FakeEngine(answering('g2g4', lines)));
    final player = opponent(engines);
    final counts = <String, int>{};
    for (var i = 0; i < 60; i++) {
      final move = await player.chooseMove(request(OpponentLevel.casual));
      counts.update(move.uci, (n) => n + 1, ifAbsent: () => 1);
    }
    expect(counts.keys.toSet().intersection({'d3h7', 'f4b8', 'g2g4'}), isEmpty);
    expect(counts.length, greaterThan(1));
    expect(counts['e1g1']!, greaterThan(counts['a2a3'] ?? 0));
  });

  group('mate in one', () {
    const fen = '6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1';

    test('is never missed from casual up, even when the engine is wrong', () async {
      final engines = FakeEngines((_, _) => FakeEngine(answering('g1f1', [info(1, 'cp 500', 'g1f1')])));
      for (final level in OpponentLevel.values.skip(1)) {
        for (var seed = 0; seed < 10; seed++) {
          final player = opponent(engines, seed);
          expect((await player.chooseMove(request(level, fen: fen))).uci, 'a1a8');
          await player.dispose();
        }
      }
    });

    test('is sometimes overlooked by the beginner', () async {
      final engines = FakeEngines((_, _) => FakeEngine(answering('g1f1')));
      final player = opponent(engines);
      final moves = [
        for (var i = 0; i < 40; i++) (await player.chooseMove(request(OpponentLevel.beginner, fen: fen))).uci,
      ];
      expect(moves.toSet(), {'a1a8', 'g1f1'});
    });
  });

  group('Maia', () {
    // lc0 writes castling as e1h1 in its statistics and as e1g1 in its best move.
    final lines = [
      policy('h2h4', 1.2),
      policy('f3e5', 30),
      policy('e1h1', 60),
      'info string node  (  30) N:       1 (+ 0) (P:  0.00%) (WL:  0.01)',
    ];

    test('strong club always takes the top move', () async {
      final player = opponent(FakeEngines((_, _) => FakeEngine(answering('e1g1', lines))));
      for (var i = 0; i < 20; i++) {
        expect((await player.chooseMove(request(OpponentLevel.strongClub))).uci, 'e1g1');
      }
    });

    test('club draws from the likely moves', () async {
      final player = opponent(FakeEngines((_, _) => FakeEngine(answering('e1g1', lines))));
      final moves = {for (var i = 0; i < 40; i++) (await player.chooseMove(request(OpponentLevel.club))).uci};
      expect(moves, {'e1g1', 'f3e5'});
    });

    test('club falls back to the best move when the statistics are garbled', () async {
      final player = opponent(FakeEngines((_, _) => FakeEngine(answering('e1g1', ['info string e1h1 (P: ??)']))));
      expect((await player.chooseMove(request(OpponentLevel.club))).uci, 'e1g1');
    });
  });

  test('promotes', () async {
    const fen = '8/P6k/8/8/8/8/8/K7 w - - 0 1';
    final player = opponent(FakeEngines((_, _) => FakeEngine(answering('a7a8q'))));
    expect(
      await player.chooseMove(request(OpponentLevel.maximum, fen: fen)),
      const NormalMove(from: Square.a7, to: Square.a8, promotion: Role.queen),
    );
  });

  test('a legal-looking move from another position is refused, then the restarted engine answers', () async {
    final engines = FakeEngines((_, number) => FakeEngine(answering(number == 1 ? 'e7e5' : 'e1g1')));
    final player = opponent(engines);
    expect((await player.chooseMove(request(OpponentLevel.maximum))).uci, 'e1g1');
    expect(engines.started, hasLength(2));
  });

  test('strong levels open in different ways, without an engine', () async {
    final engines = FakeEngines((_, _) => throw StateError('no engine needed'));
    for (final level in OpponentLevel.values.skip(3)) {
      final moves = <String>{};
      for (var seed = 0; seed < 30; seed++) {
        moves.add((await opponent(engines, seed).chooseMove(request(level, fen: kInitialFEN))).uci);
      }
      expect(moves.length, greaterThan(2), reason: level.name);
    }
  });

  test('an only move needs no engine', () async {
    final player = opponent(FakeEngines((_, _) => throw StateError('no engine needed')));
    final move = await player.chooseMove(request(OpponentLevel.maximum, fen: 'k7/8/8/8/8/8/1r6/K6r w - - 0 1'));
    expect(move.uci, 'a1b2');
  });

  test('refuses a finished game and illegal input without touching the engine', () async {
    final player = opponent(FakeEngines((_, _) => throw StateError('no engine needed')));
    const mated = ['f2f3', 'e7e5', 'g2g4', 'd8h4'];
    await expectLater(
      player.chooseMove(request(OpponentLevel.casual, fen: kInitialFEN, moves: mated)),
      throwsArgumentError,
    );
    await expectLater(player.chooseMove(request(OpponentLevel.casual, moves: const ['e2e4e'])), throwsArgumentError);
  });

  test('stop and dispose are safe in the middle of a search and twice', () async {
    final engines = FakeEngines((_, _) => FakeEngine(thinkingUntilStopped('f3e5')));
    final player = opponent(engines);
    final stopped = expectLater(player.chooseMove(request(OpponentLevel.maximum)), throwsA(isA<EngineStopped>()));
    await pumpEventQueue();
    await player.stop();
    await player.stop();
    await stopped;

    final disposed = expectLater(player.chooseMove(request(OpponentLevel.maximum)), throwsA(isA<EngineStopped>()));
    await pumpEventQueue();
    await Future.wait([player.dispose(), player.dispose()]);
    await player.dispose();
    await player.stop();
    await disposed;
    expect(engines.of(EngineKind.stockfish).single.isClosed, isTrue);
    await expectLater(player.chooseMove(request(OpponentLevel.maximum)), throwsStateError);
  });

  test('disposing while the engine is still starting leaves no engine behind', () async {
    final gate = Completer<FakeEngine>();
    final engine = FakeEngine(answering('e1g1'));
    final player = opponent(FakeEngines((_, _) => gate.future));
    final move = expectLater(player.chooseMove(request(OpponentLevel.maximum)), throwsA(isA<EngineStopped>()));
    await pumpEventQueue();
    final disposal = player.dispose();
    await move;
    gate.complete(engine);
    await disposal;
    expect(engine.isClosed, isTrue);
    expect(engine.searches, isEmpty);
  });

  test('changing level lets go of the engine that is no longer needed', () async {
    final engines = FakeEngines((_, _) => FakeEngine(answering('e1g1')));
    final player = opponent(engines);
    await player.chooseMove(request(OpponentLevel.strongClub));
    await player.chooseMove(request(OpponentLevel.maximum));
    await pumpEventQueue();
    expect(engines.of(EngineKind.maia).single.isClosed, isTrue);
    expect(engines.of(EngineKind.stockfish).single.isClosed, isFalse);
  });
}
