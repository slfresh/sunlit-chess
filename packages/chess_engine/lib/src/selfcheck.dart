import 'package:flutter/foundation.dart';

import 'engine_analyst.dart';
import 'engine_opponent.dart';
import 'types.dart';

// A middlegame that is not in the opening list, so that every level has to ask its engine.
const _startFen = 'r1bq1rk1/pp2bppp/2n1pn2/2pp4/3P1B2/2PBPN2/PP1N1PPP/R2QK2R w KQ - 0 8';

/// Tries every engine on a real phone: one move at each level and one analysis.
///
/// Prints "ENGINE ..." lines and, last, "ENGINE_DONE" or "ENGINE_FAILED". Returns whether all went well.
Future<bool> runEngineSelfCheck({
  ChessOpponent? opponent,
  ChessAnalyst? analyst,
  void Function(String line) log = _print,
}) async {
  final player = opponent ?? EngineOpponent();
  final judge = analyst ?? EngineAnalyst();
  var passed = true;

  Future<void> check(String name, Future<String> Function() run) async {
    final watch = Stopwatch()..start();
    try {
      final result = await run();
      log('ENGINE $name ok $result ms=${watch.elapsedMilliseconds}');
    } catch (error) {
      passed = false;
      log('ENGINE $name FAILED $error ms=${watch.elapsedMilliseconds}');
    }
  }

  for (final level in OpponentLevel.values) {
    await check('level=${level.name}', () async {
      final move = await player.chooseMove(ChessPositionRequest(startFen: _startFen, uciMoves: const [], level: level));
      return 'move=${move.uci}';
    });
  }
  await check('analysis', () async {
    final results = await judge.analyse(_startFen, const [], lines: 3, time: const Duration(seconds: 3)).toList();
    final last = results.last;
    if (last.length != 3) throw EngineException('Expected 3 lines, got ${last.length}');
    final best = last.first;
    return 'depth=${best.depth} eval="${best.eval}" best=${best.pv.first.uci} updates=${results.length}';
  });
  await check('dispose', () async {
    await player.dispose();
    await judge.dispose();
    return '';
  });

  log(passed ? 'ENGINE_DONE' : 'ENGINE_FAILED');
  return passed;
}

void _print(String line) => debugPrint(line);
