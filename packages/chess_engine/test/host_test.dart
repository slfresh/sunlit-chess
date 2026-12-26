import 'dart:async';

import 'package:chess_engine/chess_engine.dart';
import 'package:chess_engine/src/host.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_engine.dart';

/// Hands back the raw best move and what was read on the way.
class Echo implements SearchReader<String> {
  final lines = <String>[];

  @override
  void add(String line) => lines.add(line);

  @override
  String finish(String bestMove) {
    if (bestMove.isEmpty || bestMove == '(none)') throw const EngineException('unusable');
    return [...lines, bestMove].join('|');
  }
}

SearchRequest ask(String go, {int limit = 500, Map<String, String> options = const {}, bool newGame = false}) =>
    SearchRequest(
      position: 'position startpos',
      go: 'go $go',
      limit: Duration(milliseconds: limit),
      options: options,
      newGame: newGame,
    );

void main() {
  const kind = EngineKind.stockfish;

  FakeEngines engines(Script script) => FakeEngines((_, _) => FakeEngine(script));

  Future<String> run(FakeEngines engines, SearchRequest request, [SearchCancel? cancel]) =>
      engines.host(kind).run(request, Echo.new, cancel ?? SearchCancel());

  test('sends options once, then position, isready and go', () async {
    final fake = engines(answering('e2e4', ['info one']));
    expect(await run(fake, ask('one', options: {'MultiPV': '3'})), 'info one|e2e4');
    await run(fake, ask('two', options: {'MultiPV': '3'}, newGame: true));
    await run(fake, ask('three', options: {'MultiPV': '1'}));
    expect(fake.of(kind).single.sent, [
      'setoption name Threads value 2',
      'setoption name Hash value 32',
      'setoption name MultiPV value 3',
      'position startpos',
      'isready',
      'go one',
      'ucinewgame',
      'position startpos',
      'isready',
      'go two',
      'setoption name MultiPV value 1',
      'position startpos',
      'isready',
      'go three',
    ]);
  });

  test('passes on the options that come with the engine', () async {
    final fake = FakeEngines((_, _) => FakeEngine(answering('e2e4'), options: const {'WeightsFile': '/a b/net'}));
    await fake.host(EngineKind.maia).run(ask('x'), Echo.new, SearchCancel());
    expect(fake.of(EngineKind.maia).single.sent, contains('setoption name WeightsFile value /a b/net'));
  });

  test('asks one question at a time, in order', () async {
    var searching = 0;
    final fake = engines((engine, command) {
      if (!command.startsWith('go ')) return;
      expect(++searching, 1);
      Timer(const Duration(milliseconds: 10), () {
        searching--;
        engine.say('bestmove ${command.substring(3)}');
      });
    });
    expect(
      await Future.wait([
        for (final go in ['a', 'b', 'c']) run(fake, ask(go)),
      ]),
      ['a', 'b', 'c'],
    );
    expect(fake.started, hasLength(1));
  });

  test('stopping fails at once, and the late best move never answers the next search', () async {
    final fake = engines((engine, command) {
      if (command == 'go new') engine.sayLater('bestmove fresh', 10);
    });
    final cancel = SearchCancel();
    final old = run(fake, ask('old'), cancel);
    await pumpEventQueue();
    final engine = fake.of(kind).single;
    expect(engine.searches, ['go old']);
    cancel
      ..cancel()
      ..cancel();
    final next = run(fake, ask('new'));
    // Fails although the engine has not answered the stop yet.
    await expectLater(old, throwsA(isA<EngineStopped>()));
    await pumpEventQueue();
    expect(engine.sent.last, 'stop');
    engine.say('info old\nbestmove stale');
    expect(await next, 'fresh');
    expect(fake.started, hasLength(1));
    expect(engine.sent.where((command) => command == 'stop'), hasLength(1));
  });

  test('a best move nobody asked for is ignored', () async {
    final fake = engines((engine, command) {
      if (command == 'go one') engine.say('bestmove first\nbestmove first');
      if (command.startsWith('position')) engine.say('bestmove ghost');
      if (command == 'go two') engine.sayLater('bestmove second');
    });
    expect(await run(fake, ask('one')), 'first');
    expect(await run(fake, ask('two')), 'second');
  });

  test('a request stopped before its turn never reaches the engine', () async {
    final fake = engines(answering('e2e4'));
    final cancel = SearchCancel();
    final first = run(fake, ask('one'));
    final second = run(fake, ask('two'), cancel);
    final third = run(fake, ask('three'));
    cancel.cancel();
    await expectLater(second, throwsA(isA<EngineStopped>()));
    await Future.wait([first, third]);
    expect(fake.of(kind).single.searches, ['go one', 'go three']);
  });

  test('an engine that ignores stop is replaced before the next search', () async {
    final fake = FakeEngines((_, number) => FakeEngine(number == 1 ? (_, _) {} : answering('fresh')));
    final cancel = SearchCancel();
    final old = run(fake, ask('old'), cancel);
    await pumpEventQueue();
    cancel.cancel();
    await expectLater(old, throwsA(isA<EngineStopped>()));
    expect(await run(fake, ask('new')), 'fresh');
    expect(fake.of(kind).map((engine) => engine.isClosed), [true, false]);
  });

  test('a slow engine is told to stop and its answer still counts', () async {
    final fake = engines(thinkingUntilStopped('late'));
    expect(await run(fake, ask('x', limit: 30)), 'late');
    expect(fake.started, hasLength(1));
  });

  group('is restarted once', () {
    final faults = <String, FakeEngine Function()>{
      'crash in a search': () => FakeEngine((engine, command) {
        if (command.startsWith('go ')) engine.crash();
      }),
      'silence': () => FakeEngine((_, _) {}),
      'no readyok': () => FakeEngine(answering('e2e4'), answersReady: false),
      'garbled readyok': () => FakeEngine((engine, command) {
        if (command == 'isready') engine.say('readyokinfo depth 1');
      }, answersReady: false),
      'best move (none)': () => FakeEngine(answering('(none)')),
      'cut-off best move': () => FakeEngine(answering('')),
      'garbled best move': () => FakeEngine((engine, command) {
        if (command.startsWith('go ')) engine.say('info depth 3 scbestmove e2e4');
      }),
      'lc0 error': () => FakeEngine((engine, command) {
        if (command == 'position startpos') engine.say('error Cannot read weights from /x');
      }, answersReady: false),
    };

    for (final MapEntry(key: name, value: broken) in faults.entries) {
      test('after: $name', () async {
        final fake = FakeEngines((_, number) => number == 1 ? broken() : FakeEngine(answering('good')));
        expect(await run(fake, ask('x', limit: 40)), 'good');
        expect(fake.of(kind).map((engine) => engine.isClosed), [true, false]);
      });

      test('and then fails clearly and in time: $name', () async {
        final fake = FakeEngines((_, _) => broken());
        final watch = Stopwatch()..start();
        await expectLater(
          run(fake, ask('x', limit: 40)),
          throwsA(isA<EngineException>().having((e) => e.message, 'message', contains('failed twice'))),
        );
        expect(watch.elapsedMilliseconds, lessThan(1000));
        expect(fake.started, hasLength(2));
        // The failure does not stick.
        expect(fake.of(kind).every((engine) => engine.isClosed), isTrue);
      });
    }

    test('when it does not start', () async {
      var starts = 0;
      final fake = FakeEngines((_, _) => ++starts == 1 ? throw StateError('no') : FakeEngine(answering('good')));
      expect(await run(fake, ask('x')), 'good');
      expect(starts, 2);
    });
  });

  test('an engine that died while idle is replaced', () async {
    final fake = engines(answering('e2e4'));
    await run(fake, ask('one'));
    fake.of(kind).single.crash();
    await pumpEventQueue();
    expect(await run(fake, ask('two')), 'e2e4');
    expect(fake.started, hasLength(2));
  });

  test('a start that hangs fails in time, and the late engine is closed', () async {
    final late = FakeEngine(answering('e2e4'));
    final gate = Completer<FakeEngine>();
    final fake = FakeEngines((_, _) => gate.future);
    await expectLater(run(fake, ask('x')), throwsA(isA<EngineException>()));
    gate.complete(late);
    await pumpEventQueue();
    expect(late.isClosed, isTrue);
  });

  test('an engine that will not close cannot block for ever', () async {
    final fake = FakeEngines((_, _) => FakeEngine((_, _) {}, hangsOnClose: true));
    await expectLater(run(fake, ask('x', limit: 20)), throwsA(isA<EngineException>()));
  });

  test('closes the engine when the last user lets go, and starts it again when needed', () async {
    final fake = engines(answering('e2e4'));
    final host = fake.host(kind)
      ..acquire()
      ..acquire();
    await run(fake, ask('one'));
    await host.release();
    expect(fake.of(kind).single.isClosed, isFalse);
    await host.release();
    expect(fake.of(kind).single.isClosed, isTrue);
    host.acquire();
    expect(await run(fake, ask('two')), 'e2e4');
  });
}
