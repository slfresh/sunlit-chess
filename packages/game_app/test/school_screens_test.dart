import 'dart:convert';
import 'dart:io';

import 'package:board_2d/board_2d.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:game_app/game_app.dart';
import 'package:game_app/src/puzzle_controller.dart';
import 'package:game_app/src/school/lesson_controller.dart';
import 'package:game_app/src/school/school.dart';
import 'package:game_app/src/school/school_library.dart';
import 'package:game_app/src/ui/lesson_screen.dart';
import 'package:game_app/src/ui/puzzle_screen.dart';
import 'package:game_app/src/ui/school_screen.dart';
import 'package:game_app/src/why_not.dart';
import 'package:material_ui/material_ui.dart' hide Step;

import 'fakes.dart';
import 'screens_test.dart' show loadFonts, shots;

void main() {
  final chapters = [
    for (final name in schoolChapters)
      Chapter.read(jsonDecode(File('assets/school/$name.json').readAsStringSync()) as Map<String, Object?>),
  ];
  Lesson lesson(String id) => chapters.expand((c) => c.lessons).firstWhere((l) => l.id == id);
  late AppServices services;
  setUpAll(loadFonts);
  setUp(() {
    final store = MemoryStore();
    services = AppServices(
      store: store,
      settings: SettingsController(store, const Settings()),
      opponent: FakeOpponent(const []),
      analyst: FakeAnalyst(),
      school: SchoolLibrary((name) async => File('assets/school/$name.json').readAsStringSync()),
      puzzles: puzzleFiles([
        [twoMoves],
      ]),
    );
  });

  Future<void> show(WidgetTester t, Widget page, {Size size = const Size(360, 820), double text = 1}) async {
    t.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(
      ListenableBuilder(
        listenable: services.settings,
        builder: (_, _) => MaterialApp(
          key: UniqueKey(),
          debugShowCheckedModeBanner: false,
          theme: services.settings.value.look.material,
          home: page,
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 600));
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (find.byType(Board2D).evaluate().length == 1 && t.view.physicalSize.height > 1000) {
      expect(t.getSize(find.byType(Board2D)).shortestSide, greaterThan(230), reason: 'the board must stay playable');
    }
    if (shots == null) return;
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$shots/$name.png')));
  }

  Widget page(String id) => LessonScreen(services: services, chapters: chapters, lesson: lesson(id));
  Future<void> press(WidgetTester t, String label) async {
    await t.ensureVisible(find.text(label));
    await t.tap(find.text(label));
    await t.pump(const Duration(milliseconds: 500));
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  }

  testWidgets('from the school to a lesson and its end, and the progress is there', (t) async {
    await show(t, SchoolScreen(services: services));
    await t.runAsync(() => services.school.chapters());
    await t.pump();
    expect(find.text('Start here'), findsOneWidget);
    expect(find.text('0 of 8'), findsWidgets);
    await shot(t, 'school');
    await t.tap(find.text('Start here'));
    await t.pumpAndSettle();
    expect(find.text('The board'), findsOneWidget);
    // Whatever each step asks, the right thing is done.
    for (final (i, s) in lesson('pieces/board').steps.indexed) {
      if (s case AskStep(:final answers)) await press(t, answers.firstWhere((a) => a.good).words.of('en'));
      if (i == 3) await shot(t, 'lesson_board');
      await t.pump(const Duration(seconds: 3));
      await press(t, 'Continue');
    }
    expect(find.text('Lesson done!'), findsOneWidget);
    expect(find.bySemanticsLabel('3 stars of 3'), findsOneWidget);
    await shot(t, 'lesson_done');
    await press(t, 'Next lesson');
    await t.pumpAndSettle();
    expect(find.text('The rook'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Your next lesson'), findsOneWidget);
    expect(find.text('1 of 8'), findsOneWidget);
    await press(t, 'The pieces');
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('3 stars of 3')), findsOneWidget);
    await shot(t, 'chapter');
    await close(t);
  });

  testWidgets('a wrong choice is shown, explained and put back', (t) async {
    await show(t, page('good-moves/centre'));
    await press(t, 'Continue');
    await press(t, 'Four');
    expect(find.textContaining('Fewer than that'), findsOneWidget);
    await shot(t, 'ask_wrong');
    await press(t, 'Two');
    await press(t, 'Continue');
    await shot(t, 'choose');
    await press(t, 'f3');
    await t.pump(const Duration(seconds: 3));
    expect(find.textContaining('takes the best square'), findsOneWidget);
    await shot(t, 'choose_wrong');
    await press(t, 'Try again');
    await press(t, 'e4');
    await t.pump(const Duration(seconds: 3));
    await shot(t, 'choose_right');
    await press(t, 'Continue');
    await close(t);
  });

  testWidgets('the king may not stand beside the other king: the lesson says why', (t) async {
    final l = lesson('mates/queen-and-king');
    await show(t, page(l.id));
    // To the first step in which the player moves.
    while (find.text('Hint').evaluate().isEmpty) {
      await t.pump(const Duration(seconds: 5));
      if (find.text('Continue').evaluate().isEmpty) break;
      await press(t, 'Continue');
    }
    final board = t.widget<Board2D>(find.byType(Board2D)), p = board.view.position;
    final king = p.board.kingOf(p.turn)!;
    final to = Square.values.firstWhere(
      (s) => whyNot(p, king, s)?.kind == RefusalKind.pattern || whyNot(p, king, s)?.kind == RefusalKind.kingsTouch,
    );
    board.onMoveRefused!(king, to);
    await t.pump(const Duration(milliseconds: 200));
    expect(find.textContaining(RegExp('Two kings may never touch|A king moves one square')), findsOneWidget);
    await shot(t, 'refused');
    await press(t, 'Hint');
    await press(t, 'Hint');
    expect(find.text('The arrow shows the move. Play it.'), findsOneWidget);
    await shot(t, 'shown');
    await close(t);
  });

  testWidgets('a double tap counts once', (t) async {
    Future<void> twice(String label) async {
      final at = t.getCenter(find.text(label));
      await t.tapAt(at);
      await t.pump(const Duration(milliseconds: 120));
      await t.tapAt(at);
      await t.pump(const Duration(milliseconds: 500));
    }

    dynamic c() => (t.state(find.byType(LessonScreen)) as dynamic).c;
    await show(t, page('rules/check'));
    final steps = lesson('rules/check').steps, find_ = steps.indexWhere((s) => s is FindStep);
    for (var i = 0; i < find_; i++) {
      expect(c().index, i);
      if (steps[i] case AskStep(:final answers)) c().pick(answers.indexWhere((a) => a.good));
      await t.pump(const Duration(seconds: 6));
      await twice('Continue');
    }
    expect(c().index, find_);
    expect(c().stars, 3, reason: 'no hint was asked for');
    expect(c().said, isNull);

    await show(t, page('pieces/board'));
    while (c().step is! AskStep) {
      await press(t, 'Continue');
    }
    final marks = c().view.hint, wrong = (c().step as AskStep).answers.lastWhere((a) => !a.good).words.of('en');
    expect(marks, isNotNull);
    await twice(wrong);
    expect(c().wrongPicks, hasLength(1));
    expect(c().state, LessonState.wrong);
    expect(c().view.hint, marks, reason: 'the question is still about it');
    await close(t);
  });

  testWidgets('a double tap on Next lesson leaves its first page there', (t) async {
    dynamic c() => (t.state(find.byType(LessonScreen).last) as dynamic).c;
    await show(t, page('rules/check'));
    for (final s in lesson('rules/check').steps) {
      await t.pump(const Duration(seconds: 6));
      if (s case FindStep(:final start, :final line)) {
        var p = start;
        for (final (i, m) in line.indexed) {
          if (i.isEven) c().drag(m.from, m.to);
          await t.pump(const Duration(seconds: 2));
          p = p.play(m);
        }
      }
      if (s case ChooseStep(:final options)) c().pick(options.indexWhere((o) => o.good));
      if (s case AskStep(:final answers)) c().pick(answers.indexWhere((a) => a.good));
      await t.pump(const Duration(seconds: 6));
      c().next();
      await t.pump();
    }
    final at = t.getCenter(find.text('Next lesson'));
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 150));
    await t.tapAt(at);
    await t.pumpAndSettle();
    expect(c().lesson.id, 'rules/checkmate');
    expect(c().index, 0);
    await close(t);
  });

  testWidgets('practice opens the puzzles of the same kind', (t) async {
    final l = lesson('mates/two-rooks');
    await show(t, page(l.id));
    final right = t.state(find.byType(LessonScreen)) as dynamic;
    final c = right.c;
    for (final s in l.steps) {
      await t.pump(const Duration(seconds: 6));
      if (s case FindStep(:final start, :final line)) {
        var p = start;
        for (final (i, m) in line.indexed) {
          if (i.isEven) c.drag(m.from, m.to);
          await t.pump(const Duration(seconds: 2));
          p = p.play(m);
        }
      }
      if (s case ChooseStep(:final options)) c.pick(options.indexWhere((o) => o.good));
      if (s case AskStep(:final answers)) c.pick(answers.indexWhere((a) => a.good));
      await t.pump(const Duration(seconds: 6));
      c.next();
      await t.pump();
    }
    await press(t, 'Practise with puzzles');
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(PuzzleScreen), findsOneWidget);
    expect(find.text('Checkmate'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    await close(t);
  });

  for (final (size, text) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(360, 640), 1.0),
    (const Size(820, 1180), 1.0),
    (const Size(1280, 800), 1.0),
    (const Size(568, 320), 1.0),
    (const Size(740, 360), 1.0),
    (const Size(360, 380), 1.0),
  ]) {
    testWidgets('the school fits ${size.width.toInt()} x ${size.height.toInt()} with text x$text', (t) async {
      final name = '${size.width.toInt()}_${size.height.toInt()}_$text';
      await t.runAsync(() => services.school.chapters());
      await show(
        t,
        SchoolScreen(services: services),
        size: size,
        text: text,
      );
      await t.pump();
      await shot(t, 'school_$name');
      await show(
        t,
        ChapterScreen(services: services, chapters: chapters, chapter: chapters[2]),
        size: size,
        text: text,
      );
      await shot(t, 'chapter_$name');
      for (final id in ['pieces/rook', 'good-moves/centre', 'rules/stalemate']) {
        await show(t, page(id), size: size, text: text);
        await t.pump(const Duration(seconds: 1));
        await shot(t, 'lesson_${id.split('/').last}_$name');
        await press(t, 'Continue');
        await shot(t, 'lesson_${id.split('/').last}_${name}_2');
      }
      await close(t);
    });
  }

  for (final look in Look.values) {
    testWidgets('the school in ${look.name}', (t) async {
      services.settings.value = Settings(look: look);
      await t.runAsync(() => services.school.chapters());
      await show(t, SchoolScreen(services: services));
      await t.pump();
      await shot(t, 'school_${look.name}');
      await show(t, page('famous/opera'));
      await t.pump(const Duration(seconds: 12));
      await shot(t, 'opera_${look.name}');
      await close(t);
    });
  }

  testWidgets('files that cannot be read do not leave an empty page', (t) async {
    var broken = true;
    services = AppServices(
      store: services.store,
      settings: services.settings,
      opponent: services.opponent,
      analyst: services.analyst,
      school: SchoolLibrary(
        (name) async => broken ? throw StateError('no file') : File('assets/school/$name.json').readAsStringSync(),
      ),
    );
    await show(t, SchoolScreen(services: services));
    await t.pump();
    expect(find.text('The lessons could not be opened.'), findsOneWidget);
    broken = false;
    await press(t, 'Try again');
    expect(find.text('Start here'), findsOneWidget);
    await close(t);
  });

  test('a puzzle says why a move is not possible, and that is no mistake', () async {
    final c = PuzzleController(library: services.puzzles!, progress: services.puzzleProgress, pause: Duration.zero);
    while (c.state != PuzzleState.yourMove) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    c.refuse(Square.d2, Square.e3);
    expect(c.refusalWords, 'A rook moves only straight.');
    expect(c.state, PuzzleState.yourMove);
    expect(c.change, isNull);
    c.tap(Square.d2);
    expect(c.refusalWords, isNull);
    c.dispose();
  });
}
