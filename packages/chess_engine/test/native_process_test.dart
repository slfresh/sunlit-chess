// Runs the real Dart side of both engine packages on top of a fake native library.
// ignore_for_file: implementation_imports, depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:chess_engine/chess_engine.dart';
import 'package:chess_engine/src/host.dart';
import 'package:chess_engine/src/native_process.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:lc0/lc0.dart' show lc0BindingsKey, lc0SpawnIsolatesKey;
import 'package:lc0/src/bindings.dart';
import 'package:multistockfish/multistockfish.dart';
import 'package:multistockfish/src/bindings.dart';

/// Both native libraries in one: they take lines and post lines and an exit code to ports.
class FakeLibrary implements StockfishBindings, Lc0Bindings {
  final sent = <String>[];
  late SendPort exitPort, outputPort;
  bool asBytes = true;
  int writeResult = 1;

  void say(String line) => outputPort.send(asBytes ? utf8.encode('$line\n') : line);

  void exit(int code) {
    exitPort.send(code);
    outputPort.send(null);
  }

  @override
  int stdinWrite(String input) {
    final command = input.trim();
    sent.add(command);
    if (command == 'uci') say('uciok');
    if (command == 'isready') say('readyok');
    if (command.startsWith('go ')) say('bestmove e2e4');
    if (command == 'quit') exit(0);
    return writeResult;
  }

  @override
  int init() => 0;
  @override
  int start({required int exitPort, required int outputPort}) => 0;
  @override
  int main() => 0;
  @override
  String? stdoutRead() => null;
  @override
  int phase() => 0;
  @override
  String phaseStep() => '';
  @override
  int phaseElapsedMs() => 0;
  @override
  String? lastError() => null;
}

class BestMove implements SearchReader<String> {
  @override
  void add(String line) {}
  @override
  String finish(String bestMove) => bestMove;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeLibrary library;

  Future<void> withFakes(Future<void> Function() body) => runZoned(
    body,
    zoneValues: {
      stockfishBindingsFactoryKey: (StockfishFlavor _) => library as StockfishBindings,
      stockfishSpawnEngineKey: (SendPort exit, SendPort output, StockfishFlavor _) async {
        library
          ..exitPort = exit
          ..outputPort = output
          ..say('Stockfish');
        return true;
      },
      lc0BindingsKey: library,
      lc0SpawnIsolatesKey: (SendPort exit, SendPort output) async {
        library
          ..asBytes = false
          ..exitPort = exit
          ..outputPort = output;
        return true;
      },
    },
  );

  setUp(() => library = FakeLibrary());

  const request = SearchRequest(position: 'position startpos', go: 'go depth 1', limit: Duration(seconds: 1));
  Future<String> search(EngineHost host) => host.run(request, BestMove.new, SearchCancel());

  test('plays, closes and starts again through multistockfish', () async {
    await withFakes(() async {
      final host = EngineHost(EngineKind.fairy, startNativeEngine)..acquire();
      expect(await search(host), 'e2e4');
      expect(library.sent, contains('setoption name UCI_Variant value chess'));
      await host.release();
      expect(library.sent.last, 'quit');
      host.acquire();
      expect(await search(host), 'e2e4');
      await host.release();
    });
  });

  test('notices a dead engine and a broken pipe', () async {
    await withFakes(() async {
      final dead = await startNativeEngine(EngineKind.stockfish);
      library.exit(1);
      await dead.lines.drain<void>().timeout(const Duration(seconds: 1));
      expect(() => dead.send('isready'), throwsA(isA<EngineException>()));
      await dead.close();
      await dead.close();

      final broken = await startNativeEngine(EngineKind.stockfish);
      library.writeResult = StockfishWriteResult.partial;
      expect(() => broken.send('isready'), throwsA(isA<EngineException>()));
      await broken.lines.drain<void>().timeout(const Duration(seconds: 1));
      library.writeResult = 1;
      await broken.close();
    });
  });

  test('gives lc0 its network as a file, and repairs a damaged one', () async {
    final folder = Directory.systemTemp.createTempSync('chess_engine_test');
    addTearDown(() => folder.deleteSync(recursive: true));
    final network = File('assets/maia1500.pb.gz').readAsBytesSync();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => call.method == 'getApplicationSupportDirectory' ? folder.path : null,
    );
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      expect(utf8.decode(message!.buffer.asUint8List()), 'packages/chess_engine/assets/maia1500.pb.gz');
      return ByteData.sublistView(network);
    });
    final file = File('${folder.path}/maia1500.pb.gz');

    // Cut off, and the right length with wrong contents.
    for (final damaged in [network.sublist(0, 1000), Uint8List(network.length)]) {
      file.writeAsBytesSync(damaged);
      await withFakes(() async {
        final host = EngineHost(EngineKind.maia, startNativeEngine)..acquire();
        expect(await search(host), 'e2e4');
        await host.release();
      });
      expect(library.sent, contains('setoption name WeightsFile value ${file.path}'));
      expect(listEquals(file.readAsBytesSync(), network), isTrue);
    }
  });

  test('the bundled network is the one named in the notice', () {
    final bytes = File('assets/maia1500.pb.gz').readAsBytesSync();
    expect(bytes, hasLength(1738564));
    // lc0 accepts only files that start with this mark.
    expect(bytes.sublist(0, 5), [0x0d, 0xc0, 0x01, 0, 0]);
  });
}
