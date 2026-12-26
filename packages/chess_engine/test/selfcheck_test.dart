import 'package:chess_engine/chess_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_engine.dart';

void main() {
  Future<(bool, List<String>)> check(FakeEngines engines) async {
    final log = <String>[];
    final passed = await runEngineSelfCheck(
      opponent: EngineOpponent(hosts: engines.host),
      analyst: EngineAnalyst(hosts: engines.host),
      log: log.add,
    );
    return (passed, log);
  }

  final healthy = answering('e1g1', [
    for (final (index, move) in ['e1g1', 'f3e5', 'd1e2'].indexed)
      'info depth 7 multipv ${index + 1} score cp ${30 - index} pv $move',
  ]);

  test('reports every level and the analysis, and really uses all three engines', () async {
    final engines = FakeEngines((_, _) => FakeEngine(healthy));
    final (passed, log) = await check(engines);
    expect(log.last, 'ENGINE_DONE', reason: log.join('\n'));
    expect(passed, isTrue);
    for (final level in OpponentLevel.values) {
      expect(log, contains(startsWith('ENGINE level=${level.name} ok move=')));
    }
    expect(log, contains(startsWith('ENGINE analysis ok depth=7 eval="cp 30" best=e1g1')));
    expect(engines.started.map((engine) => engine.$1).toSet(), EngineKind.values.toSet());
    expect(engines.started.every((engine) => engine.$2.isClosed), isTrue);
  });

  test('one broken engine fails the check but not the other levels', () async {
    final engines = FakeEngines(
      (kind, _) => kind == EngineKind.maia ? throw StateError('no network') : FakeEngine(healthy),
    );
    final (passed, log) = await check(engines);
    expect(passed, isFalse);
    expect(log.last, 'ENGINE_FAILED');
    expect(log.where((line) => line.contains('FAILED ')), hasLength(2));
    expect(log, contains(startsWith('ENGINE level=maximum ok')));
  });
}
