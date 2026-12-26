import 'dart:async';

import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;

import 'fake_engine.dart';

void main() {
  EngineAnalyst analyst(Script script) => EngineAnalyst(hosts: FakeEngines((_, _) => FakeEngine(script)).host);

  String info(int depth, int multiPv, String score, String pv) =>
      'info depth $depth seldepth 9 multipv $multiPv score $score nodes 1 pv $pv';

  test('gives growing sets of lines, best first', () async {
    final results = await analyst(
      answering('e2e4', [
        info(1, 1, 'cp 20', 'e2e4'),
        info(1, 2, 'cp 10', 'd2d4'),
        info(2, 1, 'cp 25', 'd2d4 d7d5'),
        info(2, 2, 'cp 15', 'e2e4 e7e5 g1f3'),
      ]),
    ).analyse(kInitialFEN, const [], lines: 2).toList();
    expect(results.map((lines) => lines.map((line) => line.depth)), [
      [1, 1],
      [2, 2],
    ]);
    expect(results.last.map((line) => line.pv.map((move) => move.uci).join(' ')), ['d2d4 d7d5', 'e2e4 e7e5 g1f3']);
    expect(results.last.first.eval, const Evaluation(centipawns: 25));
  });

  test('evaluations are always from White\'s side', () async {
    Future<Evaluation> evalOf(List<String> moves, String score, String best) async =>
        (await analyst(answering(best, [info(5, 1, score, best)])).analyse(kInitialFEN, moves).last).single.eval;

    expect(await evalOf(const [], 'cp 30', 'e2e4'), const Evaluation(centipawns: 30));
    expect(await evalOf(const ['e2e4'], 'cp 30', 'e7e5'), const Evaluation(centipawns: -30));
    expect(await evalOf(const [], 'mate 3', 'e2e4'), const Evaluation(mateIn: 3));
    expect(await evalOf(const ['e2e4'], 'mate 3', 'e7e5'), const Evaluation(mateIn: -3));
    expect(await evalOf(const ['e2e4'], 'mate -2', 'e7e5'), const Evaluation(mateIn: 2));
  });

  test('a garbled tail of a line is cut off', () async {
    final results = await analyst(answering('e2e4', [info(5, 1, 'cp 30', 'e2e4 e7e5 e7e5 g1f3')]))
        .analyse(kInitialFEN, const [])
        .toList();
    expect(results.single.single.pv.map((move) => move.uci), ['e2e4', 'e7e5']);
  });

  test('asks for no more lines than there are moves', () async {
    const twoMoves = 'k7/8/8/8/8/8/7r/K7 w - - 0 1';
    final results = await analyst(answering('a1b1', [info(3, 1, 'cp -500', 'a1b1')]))
        .analyse(twoMoves, const [], lines: 5)
        .toList();
    expect(results.single, hasLength(1));
  });

  test('turns depth and time into limits, never infinite', () async {
    final engines = FakeEngines((_, _) => FakeEngine(answering('e2e4', [info(5, 1, 'cp 30', 'e2e4')])));
    final judge = EngineAnalyst(hosts: engines.host);
    await judge.analyse(kInitialFEN, const []).drain<void>();
    await judge.analyse(kInitialFEN, const [], depth: 14).drain<void>();
    await judge.analyse(kInitialFEN, const [], time: const Duration(milliseconds: 400)).drain<void>();
    final engine = engines.of(EngineKind.stockfish).single;
    expect(engine.searches, ['go depth 60 movetime 10000', 'go depth 14 movetime 60000', 'go depth 60 movetime 400']);
    expect(engine.sent, contains('setoption name Threads value 2'));
  });

  test('stop and cancelling end the stream and leave the engine ready', () async {
    final engines = FakeEngines(
      (_, _) => FakeEngine((engine, command) {
        if (command.startsWith('go ')) engine.say(info(1, 1, 'cp 5', 'e2e4'));
        if (command == 'stop') engine.sayLater('${info(9, 1, 'cp 9', 'e2e4')}\nbestmove e2e4', 20);
      }),
    );
    final judge = EngineAnalyst(hosts: engines.host);
    final seen = <int>[];
    final done = Completer<void>();
    judge.analyse(kInitialFEN, const []).listen((lines) => seen.add(lines.single.depth), onDone: done.complete);
    await pumpEventQueue();
    await judge.stop();
    await judge.stop();
    await done.future;

    // `first` cancels after one result.
    expect((await judge.analyse(kInitialFEN, const []).first).single.depth, 1);
    expect((await judge.analyse(kInitialFEN, const []).first).single.depth, 1);
    expect(seen, [1]);
    expect(engines.started, hasLength(1));

    final searching = Completer<void>();
    final ended = Completer<void>();
    judge.analyse(kInitialFEN, const []).listen((_) => searching.complete(), onDone: ended.complete);
    await searching.future;
    await Future.wait([judge.dispose(), judge.dispose()]);
    await ended.future;
    expect(engines.started.single.$2.isClosed, isTrue);
    await expectLater(judge.analyse(kInitialFEN, const []), emitsInOrder([emitsError(isStateError), emitsDone]));
  });

  test('a restart in the middle does not go back to shallower results', () async {
    final engines = FakeEngines(
      (_, number) => FakeEngine((engine, command) {
        if (!command.startsWith('go ')) return;
        if (number == 1) {
          engine.say('${info(8, 1, 'cp 8', 'e2e4')}\n${info(9, 1, 'cp 9', 'e2e4')}');
          Timer(const Duration(milliseconds: 5), engine.crash);
        } else {
          final depths = [1, 8, 9, 10].map((depth) => info(depth, 1, 'cp $depth', 'e2e4'));
          engine.sayLater([...depths, 'bestmove e2e4'].join('\n'));
        }
      }),
    );
    final results = await EngineAnalyst(hosts: engines.host).analyse(kInitialFEN, const []).toList();
    expect(engines.started, hasLength(2));
    expect(results.map((lines) => lines.single.depth), [8, 9, 9, 10]);
  });

  test('finished games are judged without an engine', () async {
    final judge = EngineAnalyst(hosts: FakeEngines((_, _) => throw StateError('no engine needed')).host);
    Future<AnalysisLine> only(String fen, [List<String> moves = const []]) async =>
        (await judge.analyse(fen, moves).single).single;

    final mated = await only(kInitialFEN, const ['f2f3', 'e7e5', 'g2g4', 'd8h4']);
    expect(mated.eval, const Evaluation.checkmated(winner: Side.black));
    expect((mated.eval.mateIn, mated.eval.centipawns), (0, -10000));
    expect(mated.pv, isEmpty);
    expect((await only('k7/2Q5/1K6/8/8/8/8/8 b - - 0 1')).eval, const Evaluation(centipawns: 0));
    expect((await only('k7/8/1K6/8/8/8/8/8 b - - 0 1')).eval, const Evaluation(centipawns: 0));
  });

  test('problems arrive on the stream', () async {
    final silent = analyst(answering('e2e4'));
    await expectLater(
      silent.analyse(kInitialFEN, const []),
      emitsInOrder([emitsError(isA<EngineException>()), emitsDone]),
    );
    await expectLater(silent.analyse('x', const []), emitsInOrder([emitsError(isArgumentError), emitsDone]));
  });

  test('an analyst and an opponent share one engine', () async {
    final engines = FakeEngines(
      (_, _) => FakeEngine((engine, command) {
        if (command.startsWith('go depth')) engine.sayLater('${info(5, 1, 'cp 30', 'g1f3')}\nbestmove g1f3');
        if (command.startsWith('go movetime')) engine.sayLater('bestmove a2a3');
      }),
    );
    final judge = EngineAnalyst(hosts: engines.host);
    final player = EngineOpponent(hosts: engines.host);
    const offBook = ['h2h4', 'h7h5'];
    final analysis = judge.analyse(kInitialFEN, offBook).toList();
    final move = player.chooseMove(
      const ChessPositionRequest(startFen: kInitialFEN, uciMoves: offBook, level: OpponentLevel.maximum),
    );
    expect((await analysis).single.single.pv.single.uci, 'g1f3');
    expect((await move).uci, 'a2a3');
    await player.dispose();
    expect(engines.started.single.$2.isClosed, isFalse);
    await judge.dispose();
    expect(engines.started.single.$2.isClosed, isTrue);
  });
}
