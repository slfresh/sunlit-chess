import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:board_api/board_api.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:game_app/src/feedback.dart';
import 'package:game_app/src/puzzles.dart';
import 'package:game_app/src/services.dart';
import 'package:game_app/src/store.dart';
import 'package:game_app/src/theme.dart';

/// Plays the moves it is given, in order. With [hold] it waits until [release] or [stop].
class FakeOpponent implements ChessOpponent {
  FakeOpponent(this.replies);
  final List<String> replies;
  final asked = <List<String>>[];
  bool hold = false, broken = false;
  int stops = 0;
  Completer<Move>? _waiting;

  @override
  Future<Move> chooseMove(ChessPositionRequest r) {
    asked.add(r.uciMoves);
    if (broken) return Future.error(const EngineException('broken'));
    if (!hold) return Future.value(NormalMove.fromUci(replies.removeAt(0)));
    return (_waiting = Completer<Move>()).future;
  }

  void release() => _waiting!.complete(NormalMove.fromUci(replies.removeAt(0)));

  @override
  Future<void> stop() async {
    stops++;
    final w = _waiting;
    _waiting = null;
    if (w != null && !w.isCompleted) w.completeError(const EngineStopped());
  }

  @override
  Future<void> dispose() => stop();
}

class FakeAnalyst implements ChessAnalyst {
  Evaluation eval = const Evaluation(centipawns: 0);
  String best = 'e2e4';
  bool broken = false;

  /// Answers by the moves played so far, such as 'e2e4 e7e5'. Others get [eval] and [best].
  final known = <String, (Evaluation, String)>{};
  final asked = <String>[];

  /// The first so many questions end without an answer.
  int silent = 0;

  @override
  Stream<List<AnalysisLine>> analyse(
    String startFen,
    List<String> uciMoves, {
    int lines = 1,
    int? depth,
    Duration? time,
  }) {
    final key = uciMoves.join(' ');
    asked.add(key);
    if (broken) return Stream.error(const EngineException('broken'));
    if (silent > 0) {
      silent--;
      return const Stream.empty();
    }
    final (e, b) = known[key] ?? (eval, best);
    return Stream.value([
      AnalysisLine(eval: e, pv: [NormalMove.fromUci(b)], depth: 12),
    ]);
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

class RecordedCues implements FeedbackPlayer {
  final cues = <Cue>[];
  @override
  void play(Cue cue) => cues.add(cue);
}

JsonStore temporaryStore() => JsonStore(Directory.systemTemp.createTempSync('game_app_test'));

/// Keeps everything in memory: real files never finish under the simulated clock of a widget test.
class MemoryStore extends JsonStore {
  MemoryStore() : super(Directory('unused'));
  final files = <String, String>{};

  @override
  Future<Map<String, Object?>?> read(String name) async =>
      files[name] == null ? null : jsonDecode(files[name]!) as Map<String, Object?>;
  @override
  Future<void> write(String name, Map<String, Object?> value) async => files[name] = jsonEncode(value);
  @override
  Future<void> delete(String name) async => files.remove(name);
  @override
  Future<List<String>> list(String group) async =>
      files.keys.where((n) => n.startsWith('$group/')).toList()..sort((a, b) => b.compareTo(a));
  @override
  Future<void> settled() async {}
}

class FakeBoard3D implements Board3DProvider {
  static const key = Key('3D');
  @override
  final available = ValueNotifier(true);
  @override
  Set<Look> get looks => const {Look.window};
  @override
  void warmUp() {}
  final flat = <bool>[];
  Completer<bool>? camera;
  @override
  Future<bool> setFlat(bool f) {
    flat.add(f);
    return camera?.future ?? Future.value(true);
  }

  @override
  Widget build(
    BoardView view, {
    SquareTapped? onSquareTapped,
    MoveDragged? onMoveDragged,
    MoveDragged? onMoveRefused,
    PieceLanded? onLanded,
  }) => Image.asset('assets/scenes/window.jpg', package: 'game_app', key: key, fit: BoxFit.cover);
}

/// 1. e4 e5 2. Qh5 Nc6 3. Qxe5+ loses the queen for a pawn; 3. Bc4 was best and 3. Nf3 is also good.
const blunderGame = 'e2e4 e7e5 d1h5 b8c6 h5e5 c6e5';

void scriptedReview(FakeAnalyst a) {
  a.eval = const Evaluation(centipawns: 20);
  a.known.addAll({
    '': (const Evaluation(centipawns: 20), 'e2e4'),
    'e2e4': (const Evaluation(centipawns: 20), 'e7e5'),
    'e2e4 e7e5': (const Evaluation(centipawns: 25), 'g1f3'),
    'e2e4 e7e5 d1h5': (const Evaluation(centipawns: 0), 'b8c6'),
    'e2e4 e7e5 d1h5 b8c6': (const Evaluation(centipawns: 5), 'f1c4'),
    'e2e4 e7e5 d1h5 b8c6 h5e5': (const Evaluation(centipawns: -850), 'c6e5'),
    'e2e4 e7e5 d1h5 b8c6 h5e5 c6e5': (const Evaluation(centipawns: -850), 'd2d4'),
    'e2e4 e7e5 d1h5 b8c6 g1f3': (const Evaluation(centipawns: -5), 'g7g6'),
    'e2e4 e7e5 d1h5 b8c6 h5f7': (const Evaluation(centipawns: -900), 'e8f7'),
  });
}

// Made for these tests. id, fen, moves, rating, themes.
const backRank = 'back1,6k1/5ppp/8/8/8/8/5PPP/4R1K1 b - - 0 1,h7h5 e1e8,900,mate mateIn1';
const twoMates = 'two1,7k/1R6/6K1/8/8/8/8/R7 b - - 0 1,h8g8 a1a8,900,mate mateIn1';
const twoMoves = 'long1,r5k1/5ppp/8/8/8/8/3R1PPP/3Q2K1 b - - 0 1,a8b8 d2d8 b8d8 d1d8,1100,mate mateIn2';

PuzzleLibrary puzzleFiles(List<List<String>> files) => PuzzleLibrary((name) async {
  final Uint8List bytes;
  if (name == 'index.json') {
    bytes = utf8.encode(
      jsonEncode({
        'files': [for (final f in files) Puzzle.parse(f.first)?.rating ?? 0],
      }),
    );
  } else {
    bytes = Uint8List.fromList(gzip.encode(utf8.encode(files[int.parse(name.split('.').first)].join('\n'))));
  }
  return ByteData.sublistView(bytes);
});
