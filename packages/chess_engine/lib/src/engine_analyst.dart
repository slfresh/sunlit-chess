import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';

import 'host.dart';
import 'notation.dart';
import 'process.dart';
import 'types.dart';
import 'uci.dart';

/// Analysis by Stockfish at full strength.
///
/// It shares its engine with the expert and maximum opponents, so an analysis and such a move wait for each other.
class EngineAnalyst implements ChessAnalyst {
  /// [hosts] is for tests.
  EngineAnalyst({EngineHost Function(EngineKind kind)? hosts}) : _hosts = hosts ?? EngineHost.shared;

  static const _defaultTime = Duration(seconds: 10);
  static const _longestTime = Duration(minutes: 1);

  final EngineHost Function(EngineKind kind) _hosts;
  final _running = <SearchCancel>{};
  EngineHost? _host;
  Future<void>? _disposal;

  /// Starts when it is listened to. Without [depth] and [time] it ends after ten seconds. [lines] is 1 to 5.
  ///
  /// Errors arrive on the stream: [ArgumentError] for an illegal position, [EngineException] when the engine fails.
  /// A finished game gives one line with no moves and does not start the engine.
  @override
  Stream<List<AnalysisLine>> analyse(
    String startFen,
    List<String> uciMoves, {
    int lines = 1,
    int? depth,
    Duration? time,
  }) {
    final cancel = SearchCancel();
    late final StreamController<List<AnalysisLine>> output;
    Future<void> run() async {
      _running.add(cancel);
      try {
        if (_disposal != null) throw StateError('This analyst has been disposed');
        await _analyse(EngineGame(startFen, uciMoves), lines, depth, time, cancel, (result) {
          if (!cancel.isCancelled) output.add(result);
        });
      } on EngineStopped {
        // A normal end.
      } catch (error, stack) {
        output.addError(error, stack);
      } finally {
        _running.remove(cancel);
        unawaited(output.close());
      }
    }

    output = StreamController(onListen: run, onCancel: cancel.cancel);
    return output.stream;
  }

  @override
  Future<void> stop() async {
    for (final cancel in _running) {
      cancel.cancel();
    }
  }

  @override
  Future<void> dispose() => _disposal ??= () async {
    await stop();
    await _host?.release();
  }();

  Future<void> _analyse(
    EngineGame game,
    int lines,
    int? depth,
    Duration? time,
    SearchCancel cancel,
    void Function(List<AnalysisLine>) emit,
  ) async {
    final position = game.position;
    if (position.isGameOver) {
      final eval = position.isCheckmate
          ? Evaluation.checkmated(winner: position.turn.opposite)
          : const Evaluation(centipawns: 0);
      return emit([AnalysisLine(eval: eval, pv: const [], depth: 0)]);
    }

    final wanted = lines.clamp(1, 5);
    // Never "go infinite": at the last depth Stockfish would keep a whole core busy with waiting.
    final limit = time ?? (depth == null ? _defaultTime : _longestTime);
    // A restarted engine begins again at depth 1, which the listener has long seen.
    var deepest = 0;
    void emitDeeper(List<AnalysisLine> result) {
      if (result.first.depth < deepest) return;
      deepest = result.first.depth;
      emit(result);
    }

    final host = _host ??= _hosts(EngineKind.stockfish)..acquire();
    await host.run(
      SearchRequest(
        position: game.command,
        go: 'go depth ${(depth ?? 60).clamp(1, 60)} movetime ${max(1, limit.inMilliseconds)}',
        limit: limit + const Duration(seconds: 3),
        options: {'MultiPV': '$wanted', 'UCI_LimitStrength': 'false'},
      ),
      () => _AnalysisReader(position, LineCollector(min(wanted, allMoves(position).length)), emitDeeper),
      cancel,
    );
  }
}

class _AnalysisReader implements SearchReader<void> {
  _AnalysisReader(this.position, this.collector, this.emit);

  final Position position;
  final LineCollector collector;
  final void Function(List<AnalysisLine>) emit;
  bool _emitted = false;

  @override
  void add(String line) {
    final info = parseInfo(line);
    if (info != null && collector.add(info)) _send();
  }

  @override
  void finish(String bestMove) {
    if (readMove(position, bestMove) == null) {
      throw EngineException('The engine answered "$bestMove", which is not a legal move in ${position.fen}');
    }
    if (!_emitted) _send();
    if (!_emitted) throw const EngineException('The engine gave no evaluation');
  }

  void _send() {
    final result = [for (final info in collector.lines) toAnalysisLine(position, info)];
    if (result.isEmpty || result.any((line) => line.pv.isEmpty)) return;
    _emitted = true;
    emit(result);
  }
}

/// Turns an evaluation for the side to move into one for White, and keeps the moves up to the first illegal one.
AnalysisLine toAnalysisLine(Position position, InfoLine info) {
  final sign = position.turn == Side.white ? 1 : -1;
  int? forWhite(int? value) => value == null ? null : value * sign;

  final pv = <Move>[];
  var current = position;
  for (final uci in info.pv) {
    final move = readMove(current, uci);
    if (move == null) break;
    pv.add(move);
    current = current.playUnchecked(move);
  }
  return AnalysisLine(
    eval: Evaluation(centipawns: forWhite(info.centipawns), mateIn: forWhite(info.mateIn)),
    pv: pv,
    depth: info.depth,
  );
}
