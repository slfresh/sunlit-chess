import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:game_app/src/feedback.dart';
import 'package:game_app/src/game_controller.dart';
import 'package:game_app/src/review_controller.dart';
import 'package:review_core/review_core.dart';

import 'fakes.dart';

void main() {
  late FakeAnalyst analyst;
  late MemoryStore store;
  late RecordedCues cues;
  setUp(() {
    analyst = FakeAnalyst();
    scriptedReview(analyst);
    store = MemoryStore();
    cues = RecordedCues();
  });

  SavedGame saved(String moves, {bool resign = true}) {
    var g = ChessGame.start();
    for (final m in moves.split(' ')) {
      g = g.play(NormalMove.fromUci(m));
    }
    return SavedGame(
      GameSetup(id: '000000000000001', level: OpponentLevel.club, human: Side.white),
      resign ? g.resign(Side.white) : g,
    );
  }

  Future<ReviewController> open(SavedGame g) async {
    final c = ReviewController(saved: g, analyst: analyst, store: store, feedback: cues, timePerMove: Duration.zero);
    addTearDown(c.dispose);
    await pumpEventQueue(times: 200);
    return c;
  }

  test('finds the blunder and opens on it', () async {
    final c = await open(saved(blunderGame));
    expect(c.progress, 1);
    expect(c.ply, 5);
    expect(c.move!.label, MoveLabel.blunder);
    expect(c.review!.graph, hasLength(7));
    expect(c.canImprove, isTrue);
    c.toggleBetter();
    expect(c.view.arrows, hasLength(2));
    expect(c.view.position.fen, c.saved.game.positionAt(4).fen);
  });

  test('a second look asks the engine nothing', () async {
    final g = saved(blunderGame);
    await open(g);
    analyst.asked.clear();
    final again = await open(g);
    expect(again.move!.label, MoveLabel.blunder);
    expect(analyst.asked, isEmpty);
  });

  test('damaged results are thrown away', () async {
    await store.write('reviews/000000000000001', {
      'moves': 6,
      'found': [
        {'cp': 'x', 'line': 3},
      ],
    });
    expect((await open(saved(blunderGame))).review, isNotNull);
  });

  test('saved answers from another game do not leave the page stuck', () async {
    final other = saved('d2d4 d7d5 c2c4 e7e6 b1c3 g8f6');
    await open(saved(blunderGame));
    final c = await open(other);
    expect(c.review, isNull);
    expect(c.problem, isNotNull);
    expect(store.files, isNot(contains('reviews/000000000000001')));
  });

  test('try again: best, also good, and still bad', () async {
    final c = await open(saved(blunderGame));
    c
      ..startTry()
      ..tap(Square.h5)
      ..tap(Square.f7);
    expect(c.checking, isTrue);
    await pumpEventQueue();
    expect(c.right, isFalse);
    expect(cues.cues, [Cue.puzzleWrong]);
    // The next tap starts from the same position again.
    c.tap(Square.g1);
    expect(c.verdict, isNull);
    expect(c.view.selected, Square.g1);
    c.tap(Square.f3);
    await pumpEventQueue();
    expect(c.right, isTrue);
    await c.tryMove(Square.f1, Square.c4);
    expect(c.verdict, contains('best'));
    c.goTo(1);
    expect(c.trying, isFalse);
    expect(c.view.legalMoves, isEmpty);
  });

  test('a wrong try goes back, so the next piece can be dragged at once', () async {
    final c = await open(saved(blunderGame));
    c.startTry();
    await c.tryMove(Square.h5, Square.f7);
    expect(c.view.position.board.pieceAt(Square.h5), isNotNull);
    expect(c.view.legalMoves, isNotEmpty);
    expect(c.verdict, contains('something better'));
    await c.tryMove(Square.f1, Square.c4);
    expect(c.verdict, contains('best move'));
  });

  test('leaving while a try is being checked ignores the answer', () async {
    final c = await open(saved(blunderGame));
    c.startTry();
    final checking = c.tryMove(Square.h5, Square.f7);
    c.goTo(2);
    await checking;
    expect(c.verdict, isNull);
    expect(c.ply, 2);
  });

  test('a silent engine is asked again; a broken one says so and can be retried', () async {
    analyst.silent = 2;
    expect((await open(saved(blunderGame))).review, isNotNull);
    await store.delete('reviews/000000000000001');
    analyst.broken = true;
    final c = await open(saved(blunderGame));
    expect(c.problem, isNotNull);
    analyst.broken = false;
    c.retry();
    await pumpEventQueue(times: 200);
    expect(c.review, isNotNull);
    expect(c.problem, isNull);
  });

  test('a game that ends in checkmate needs no opinion about the last position', () async {
    analyst.known.addAll({
      'f2f3': (const Evaluation(centipawns: -40), 'e7e5'),
      'f2f3 e7e5': (const Evaluation(centipawns: -50), 'd2d4'),
      'f2f3 e7e5 g2g4': (const Evaluation(mateIn: -1), 'd8h4'),
    });
    final c = await open(saved('f2f3 e7e5 g2g4 d8h4', resign: false));
    expect(c.review!.graph.last.whiteWin, 0);
    expect(analyst.asked, isNot(contains('f2f3 e7e5 g2g4 d8h4')));
  });
}
