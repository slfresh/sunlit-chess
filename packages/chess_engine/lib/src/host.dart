import 'dart:async';

import 'native_process.dart';
import 'process.dart';
import 'types.dart';

/// Options that never change while an engine runs. Few threads and little memory keep the 3D board smooth.
const _fixedOptions = {
  EngineKind.stockfish: {'Threads': '2', 'Hash': '32'},
  EngineKind.fairy: {'Threads': '1', 'Hash': '8', 'Use NNUE': 'false'},
  EngineKind.maia: {'Threads': '1', 'NNCacheSize': '200', 'PolicyTemperature': '1.0', 'VerboseMoveStats': 'true'},
};

/// How long each step may take before the engine counts as hung.
class EngineTiming {
  const EngineTiming({
    this.start = const Duration(seconds: 12),
    this.ready = const Duration(seconds: 6),
    this.stop = const Duration(seconds: 2),
    this.close = const Duration(seconds: 8),
  });

  /// lc0 reads its network before it is ready.
  static const maia = EngineTiming(ready: Duration(seconds: 15));

  final Duration start;
  final Duration ready;

  /// From `stop` to `bestmove`.
  final Duration stop;
  final Duration close;
}

/// Lets a caller give up a search.
class SearchCancel {
  final _cancelled = Completer<void>();

  bool get isCancelled => _cancelled.isCompleted;
  Future<void> get whenCancelled => _cancelled.future;

  void cancel() {
    if (!isCancelled) _cancelled.complete();
  }
}

/// Everything needed to ask an engine one question.
class SearchRequest {
  const SearchRequest({
    required this.position,
    required this.go,
    required this.limit,
    this.options = const {},
    this.newGame = false,
  });

  final String position;
  final String go;

  /// The search is stopped after this long.
  final Duration limit;
  final Map<String, String> options;
  final bool newGame;
}

/// Turns the output of one search into an answer. A restarted search gets a new reader.
abstract interface class SearchReader<T> {
  void add(String line);

  /// [bestMove] is the raw word after `bestmove`, empty when it was missing. Throws when the answer is not usable.
  T finish(String bestMove);
}

/// Owns the only running engine of one [kind] and asks it one question at a time.
class EngineHost {
  EngineHost(this.kind, this._start, {EngineTiming? timing})
    : _timing = timing ?? (kind == EngineKind.maia ? EngineTiming.maia : const EngineTiming());

  static final _shared = <EngineKind, EngineHost>{};

  /// The host for the whole app: the native engines allow only one of each kind.
  static EngineHost shared(EngineKind kind) => _shared[kind] ??= EngineHost(kind, startNativeEngine);

  final EngineKind kind;
  final EngineStarter _start;
  final EngineTiming _timing;

  _Session? _session;
  Future<void> _tail = Future.value();
  int _users = 0;

  /// Keeps the engine loaded between searches, until the matching [release].
  void acquire() => _users++;

  /// Closes the engine once nobody uses it. Completes when that is done.
  Future<void> release() {
    _users--;
    return _enqueue(() async {
      if (_users == 0) await _closeSession();
    });
  }

  /// Waits its turn, then searches. A failed engine is restarted once.
  ///
  /// Fails with [EngineStopped] as soon as [cancel] is used. The next request still waits for the engine to settle.
  Future<T> run<T>(SearchRequest request, SearchReader<T> Function() newReader, SearchCancel cancel) {
    final work = _enqueue(() => _tryTwice(request, newReader, cancel));
    return Future.any([work, cancel.whenCancelled.then<T>((_) => throw const EngineStopped())]);
  }

  Future<R> _enqueue<R>(Future<R> Function() job) {
    final result = _tail.then((_) => job());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<T> _tryTwice<T>(SearchRequest request, SearchReader<T> Function() newReader, SearchCancel cancel) async {
    for (var attempt = 1; ; attempt++) {
      if (cancel.isCancelled) throw const EngineStopped();
      try {
        final session = await _openSession();
        return await session.search(request, newReader(), cancel);
      } on EngineStopped {
        rethrow;
      } catch (error) {
        await _closeSession();
        if (cancel.isCancelled) throw const EngineStopped();
        if (attempt == 2) throw EngineException('The ${kind.name} engine failed twice', error);
      }
    }
  }

  Future<_Session> _openSession() async {
    final current = _session;
    if (current != null && !current.isDead) return current;
    await _closeSession();
    final starting = Future.sync(() => _start(kind));
    final EngineProcess process;
    try {
      process = await starting.timeout(_timing.start);
    } on TimeoutException {
      // One that comes up after all must not keep the place of the next one.
      unawaited(starting.then((late) => late.close()).catchError((_) {}));
      rethrow;
    }
    return _session = _Session(process, _timing, {..._fixedOptions[kind]!, ...process.options});
  }

  Future<void> _closeSession() async {
    final session = _session;
    _session = null;
    if (session == null) return;
    try {
      await session.close().timeout(_timing.close);
    } catch (_) {
      // Nothing more can be done for it. If it still holds its place, the next start fails and says so.
    }
  }
}

/// One life of an engine.
///
/// A new `go` is sent only after the `bestmove` of the one before and a `readyok` after that. An old `bestmove` can
/// therefore never answer a new search. An engine that breaks this order is thrown away.
class _Session {
  _Session(this._process, this._timing, this._fixedOptions) {
    _lines = _process.lines.listen(_onLine, onError: (_) => _die(), onDone: _die);
  }

  final EngineProcess _process;
  final EngineTiming _timing;
  final Map<String, String> _fixedOptions;
  final _options = <String, String>{};
  late final StreamSubscription<String> _lines;

  bool isDead = false;
  Completer<void>? _ready;
  Completer<String>? _best;
  SearchReader<Object?>? _reader;

  Future<T> search<T>(SearchRequest request, SearchReader<T> reader, SearchCancel cancel) async {
    _setOptions(_fixedOptions);
    _setOptions(request.options);
    if (request.newGame) _send('ucinewgame');
    _send(request.position);
    await _awaitReady();
    if (cancel.isCancelled) throw const EngineStopped();

    final best = _best = Completer<String>()..future.ignore();
    _reader = reader;
    _send(request.go);
    var word = await Future.any<String?>([best.future, cancel.whenCancelled.then((_) => null)])
        .timeout(request.limit, onTimeout: () => null);
    if (word == null) {
      _send('stop');
      word = await best.future.timeout(_timing.stop);
    }
    if (cancel.isCancelled) throw const EngineStopped();
    return reader.finish(word);
  }

  Future<void> close() async {
    isDead = true;
    unawaited(_lines.cancel());
    await _process.close();
  }

  void _setOptions(Map<String, String> options) {
    for (final MapEntry(key: name, :value) in options.entries) {
      if (_options[name] == value) continue;
      _send('setoption name $name value $value');
      _options[name] = value;
    }
  }

  Future<void> _awaitReady() {
    final ready = _ready = Completer<void>()..future.ignore();
    _send('isready');
    return ready.future.timeout(_timing.ready);
  }

  void _send(String command) {
    if (isDead) throw const EngineException('The engine ended unexpectedly');
    _process.send(command);
  }

  void _onLine(String raw) {
    final line = raw.trim();
    final waiting = _ready ?? _best;
    if (waiting == null) return;
    // Only lc0 writes this: it could not read its network or the position.
    if (line.startsWith('error ')) {
      _fail(EngineException('The engine reported "$line"'));
    } else if (_ready case final ready?) {
      if (line != 'readyok') return;
      _ready = null;
      ready.complete();
    } else if (_best case final best?) {
      final words = line.split(RegExp(r'\s+'));
      if (words.first != 'bestmove') return _reader?.add(line);
      _best = null;
      _reader = null;
      best.complete(words.length > 1 ? words[1] : '');
    }
  }

  void _die() {
    isDead = true;
    _fail(const EngineException('The engine ended unexpectedly'));
  }

  void _fail(EngineException error) {
    final ready = _ready, best = _best;
    _ready = null;
    _best = null;
    _reader = null;
    ready?.completeError(error);
    best?.completeError(error);
  }
}
