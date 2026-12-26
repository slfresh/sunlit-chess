import 'dart:async';

import 'package:chess_engine/chess_engine.dart';

typedef Script = void Function(FakeEngine engine, String command);

/// Stands in for a native engine. It answers `isready` by itself; [script] decides everything else.
class FakeEngine implements EngineProcess {
  FakeEngine(this.script, {this.answersReady = true, this.hangsOnClose = false, this.options = const {}});

  final Script script;
  final bool answersReady;
  final bool hangsOnClose;
  @override
  final Map<String, String> options;

  final sent = <String>[];
  final _lines = StreamController<String>();
  bool isClosed = false;

  @override
  Stream<String> get lines => _lines.stream;

  void say(String text) {
    if (!_lines.isClosed) text.split('\n').forEach(_lines.add);
  }

  /// Says [text] a little later, as a real engine does.
  void sayLater(String text, [int milliseconds = 5]) => Timer(Duration(milliseconds: milliseconds), () => say(text));

  void crash() => unawaited(_lines.close());

  @override
  void send(String command) {
    if (_lines.isClosed) throw const EngineException('dead');
    sent.add(command);
    if (command == 'isready' && answersReady) say('readyok');
    script(this, command);
  }

  @override
  Future<void> close() async {
    if (hangsOnClose) return Completer<void>().future;
    isClosed = true;
    if (!_lines.isClosed) unawaited(_lines.close());
  }

  Iterable<String> get searches => sent.where((command) => command.startsWith('go '));
}

/// Hands out fake engines and, like the native packages, refuses a second one of a kind while the first still lives.
class FakeEngines {
  FakeEngines(this.create);

  /// [number] counts the engines of that kind from 1.
  final FutureOr<FakeEngine> Function(EngineKind kind, int number) create;
  final started = <(EngineKind, FakeEngine)>[];
  final _hosts = <EngineKind, EngineHost>{};

  EngineHost host(EngineKind kind) => _hosts[kind] ??= EngineHost(kind, _start, timing: quick);

  static const quick = EngineTiming(
    start: Duration(milliseconds: 80),
    ready: Duration(milliseconds: 80),
    stop: Duration(milliseconds: 80),
    close: Duration(milliseconds: 80),
  );

  List<FakeEngine> of(EngineKind kind) => [
    for (final (k, engine) in started)
      if (k == kind) engine,
  ];

  Future<EngineProcess> _start(EngineKind kind) async {
    final earlier = of(kind);
    if (earlier.any((engine) => !engine.isClosed)) throw StateError('A ${kind.name} engine is already live');
    final engine = await create(kind, earlier.length + 1);
    started.add((kind, engine));
    return engine;
  }
}

/// Answers every search with [lines] and [bestMove].
Script answering(String bestMove, [List<String> lines = const []]) => (engine, command) {
  if (command.startsWith('go ')) engine.sayLater([...lines, 'bestmove $bestMove'].join('\n'));
};

/// Thinks until it is told to stop.
Script thinkingUntilStopped(String bestMove) => (engine, command) {
  if (command == 'stop') engine.sayLater('bestmove $bestMove');
};
