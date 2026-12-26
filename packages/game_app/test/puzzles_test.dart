import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:game_app/src/feedback.dart';
import 'package:game_app/src/puzzle_controller.dart';
import 'package:game_app/src/puzzles.dart';

import 'fakes.dart';

void main() {
  late MemoryStore store;
  late PuzzleProgress progress;
  late RecordedCues cues;
  setUp(() {
    store = MemoryStore();
    progress = PuzzleProgress(store);
    cues = RecordedCues();
  });

  Future<PuzzleController> open(List<String> lines, {PuzzleLibrary? library}) async {
    final c = PuzzleController(
      library: library ?? puzzleFiles([lines]),
      progress: progress,
      feedback: cues,
      pause: Duration.zero,
    );
    addTearDown(c.dispose);
    // Until it is ready, however busy the computer is.
    for (var i = 0; i < 500 && (c.state == PuzzleState.loading || c.state == PuzzleState.opponentMoves); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return c;
  }

  Future<void> wait() => Future<void>.delayed(const Duration(milliseconds: 20));

  test('the opponent moves first, then the player solves it', () async {
    final c = await open([backRank]);
    expect(c.state, PuzzleState.yourMove);
    expect(c.you, Side.white);
    c
      ..tap(Square.e1)
      ..tap(Square.e8);
    expect(c.state, PuzzleState.solved);
    expect(cues.cues, [Cue.puzzleRight]);
    expect(c.change, greaterThan(0));
    expect(progress.seen, {'back1'});
    await c.next();
    expect(c.state, PuzzleState.empty);
  });

  test('a wrong move lowers the rating once, and solving it later does not raise it', () async {
    final c = await open([backRank]);
    c.drag(Square.e1, Square.e2);
    expect(c.state, PuzzleState.wrong);
    final low = progress.rating;
    expect(low, lessThan(1000));
    c
      ..drag(Square.e1, Square.e3)
      ..drag(Square.e1, Square.e8);
    expect(c.state, PuzzleState.solved);
    expect(progress.rating, low);
    expect((progress.tried, progress.solved), (1, 0));
  });

  test('another checkmate than the named one is right too', () async {
    final c = await open([twoMates]);
    c.drag(Square.b7, Square.b8);
    expect(c.state, PuzzleState.solved);
  });

  test('a longer puzzle: the opponent answers, and a hint costs the points', () async {
    final c = await open([twoMoves]);
    c.hint();
    expect(c.view.hint, Square.d2);
    expect(c.view.arrows, isEmpty);
    c.hint();
    expect(c.view.arrows.single.to, Square.d8);
    expect(c.change, lessThanOrEqualTo(0));
    c.drag(Square.d2, Square.d8);
    expect(c.state, PuzzleState.opponentMoves);
    await wait();
    expect(c.state, PuzzleState.yourMove);
    expect(c.view.arrows, isEmpty);
    c.drag(Square.d1, Square.d8);
    expect(c.state, PuzzleState.solved);
  });

  test('the solution plays to the end, and leaving in the middle is safe', () async {
    final c = await open([twoMoves]);
    await c.showSolution();
    expect(c.state, PuzzleState.shown);
    expect(c.view.position.isCheckmate, isTrue);
    progress.forgetSeen();
    await c.next();
    final showing = c.showSolution();
    c.theme = PuzzleTheme.fork;
    await showing;
    await wait();
    expect(c.state, PuzzleState.empty);
  });

  test('picks near the rating, by kind, never a seen one, and widens the search', () async {
    String p(String id, int rating, String themes) => '$id,${backRank.split(',')[1]},h7h5 e1e8,$rating,$themes';
    final files = [
      [for (var i = 0; i < 30; i++) p('a$i', 500 + i, 'mate')],
      [for (var i = 0; i < 30; i++) p('b$i', 1000 + i, 'mate')],
      [p('c0', 2000, 'fork')],
    ];
    final lib = puzzleFiles(files);
    for (var i = 0; i < 20; i++) {
      final got = await lib.next(rating: 1010, theme: PuzzleTheme.any, seen: {'b10'}, random: Random(i));
      expect(got!.id, allOf(startsWith('b'), isNot('b10')));
    }
    expect((await lib.next(rating: 450, theme: PuzzleTheme.fork, seen: {}))!.id, 'c0');
    expect(await lib.next(rating: 450, theme: PuzzleTheme.pin, seen: {}), isNull);
    expect((await lib.next(rating: 100, theme: PuzzleTheme.any, seen: {}))!.id, startsWith('a'));
  });

  test('broken lines are skipped and missing files are reported', () async {
    final lib = puzzleFiles([
      ['nonsense', 'x,y,e2e4,1,a', 'x,y,e2e4 zz,1,a', backRank],
    ]);
    expect((await lib.next(rating: 1000, theme: PuzzleTheme.any, seen: {}))!.id, 'back1');
    final c = await open([], library: PuzzleLibrary((_) => Future.error(const FileSystemException('gone'))));
    expect(c.state, PuzzleState.failed);
  });

  test('progress survives a restart, and damage is ignored', () async {
    progress.record(Puzzle.parse(backRank)!, right: true);
    await pumpEventQueue();
    final again = PuzzleProgress(store);
    await again.load();
    expect((again.rating, again.solved), (progress.rating, 1));
    expect(again.seen, {'back1'});
    store.files['puzzles'] = jsonEncode({'rating': 'high', 'seen': 4});
    final broken = PuzzleProgress(store);
    await broken.load();
    expect(broken.rating, 1000);
  });
}
