import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lc0/lc0.dart';
import 'package:multistockfish/multistockfish.dart';
import 'package:path_provider/path_provider.dart';

import 'process.dart';
import 'types.dart';

const _networkName = 'maia1500.pb.gz';

/// Starts the real engine. Works on Android and iOS only.
Future<EngineProcess> startNativeEngine(EngineKind kind) async {
  switch (kind) {
    case EngineKind.stockfish:
      return _wrapStockfish(await Stockfish.create(flavor: StockfishFlavor.light));
    case EngineKind.fairy:
      return _wrapStockfish(await Stockfish.create(flavor: StockfishFlavor.variant, variant: 'chess'));
    case EngineKind.maia:
      final network = await _unpackNetwork();
      final engine = await Lc0.create();
      return _NativeProcess(
        state: engine.state,
        isReady: () => engine.state.value == Lc0State.ready,
        stdout: engine.stdout,
        write: (line) => engine.stdin = line,
        quit: engine.dispose,
        options: {'WeightsFile': network},
      );
  }
}

EngineProcess _wrapStockfish(Stockfish engine) => _NativeProcess(
  state: engine.state,
  isReady: () => engine.state.value == StockfishState.ready,
  stdout: engine.stdout,
  write: (line) => engine.stdin = line,
  quit: engine.dispose,
);

/// lc0 reads its network from a real file, so the asset is copied out once, and again when the copy is damaged.
Future<String> _unpackNetwork() async {
  final data = await rootBundle.load('packages/chess_engine/assets/$_networkName');
  final folder = await getApplicationSupportDirectory();
  final file = File('${folder.path}/$_networkName');
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  if (!await file.exists() || !listEquals(await file.readAsBytes(), bytes)) {
    // Written under another name first, so that a killed app never leaves half a network behind.
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
  }
  return file.path;
}

class _NativeProcess implements EngineProcess {
  _NativeProcess({
    required this.state,
    required this.isReady,
    required Stream<String> stdout,
    required this.write,
    required this.quit,
    this.options = const {},
  }) {
    stdout.listen(_add, onDone: _end);
    state.addListener(_onState);
    _onState();
  }

  final Listenable state;
  final bool Function() isReady;
  final void Function(String line) write;
  final Future<void> Function() quit;

  @override
  final Map<String, String> options;

  final _lines = StreamController<String>();

  @override
  Stream<String> get lines => _lines.stream;

  void _add(String line) {
    if (!_lines.isClosed) _lines.add(line);
  }

  void _end() {
    if (!_lines.isClosed) unawaited(_lines.close());
  }

  /// A broken pipe marks the engine failed without closing its output.
  void _onState() {
    if (!isReady()) _end();
  }

  @override
  void send(String command) {
    if (!isReady()) throw const EngineException('The engine is no longer running');
    write(command);
    if (!isReady()) throw EngineException('The engine did not take "$command"');
  }

  @override
  Future<void> close() async {
    state.removeListener(_onState);
    _end();
    await quit();
  }
}
