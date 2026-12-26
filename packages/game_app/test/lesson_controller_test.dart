import 'dart:convert';
import 'dart:io' show Directory;

import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_app/src/feedback.dart';
import 'package:game_app/src/school/lesson_controller.dart';
import 'package:game_app/src/school/school.dart';
import 'package:game_app/src/school/school_library.dart';
import 'package:game_app/src/store.dart';
import 'package:game_app/src/why_not.dart';

/// Only what this test needs, so that it does not depend on the pages.
class _Memory extends JsonStore {
  _Memory() : super(Directory('unused'));
  final files = <String, String>{};
  @override
  Future<Map<String, Object?>?> read(String name) async =>
      files[name] == null ? null : jsonDecode(files[name]!) as Map<String, Object?>;
  @override
  Future<void> write(String name, Map<String, Object?> value) async => files[name] = jsonEncode(value);
}

class _Cues implements FeedbackPlayer {
  final all = <Cue>[];
  @override
  void play(Cue cue) => all.add(cue);
}

Map<String, String> en(String s) => {'en': s};

/// A fork with an answer, a choice with a punishment, a question, a piece that collects, and moves to watch.
final chapter = Chapter.read({
  'id': 'try',
  'title': en('Try'),
  'about': en('About'),
  'lessons': [
    {
      'id': 'one',
      'title': en('One'),
      'about': en('About'),
      'puzzles': 'fork',
      'steps': [
        {
          'type': 'show',
          'fen': 'r3k3/pp6/8/3N4/8/8/PP6/4K3 w q - 0 1',
          'text': en('Look'),
          'piece': 'd5',
          'arrows': ['d5c7'],
        },
        {
          'type': 'find',
          'text': en('Find'),
          'answer': ['Nc7+', 'Kd7', 'Nxa8'],
          'wrong': {'Nf6+': en('Only a check')},
          'hint': en('Two at once'),
          'right': en('A rook'),
        },
        {
          'type': 'choose',
          'fen': 'r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3',
          'text': en('Which'),
          'options': [
            {'move': 'Bb5', 'good': true, 'text': en('Good')},
            {
              'move': 'Nxe5',
              'text': en('Bad'),
              'reply': ['Nxe5', 'd4'],
            },
          ],
        },
        {
          'type': 'ask',
          'text': en('Whose move'),
          'answers': [
            {'words': en('White'), 'text': en('No')},
            {'words': en('Black'), 'text': en('Yes'), 'good': true},
          ],
        },
        {
          'type': 'collect',
          'fen': '8/8/8/2p2p2/8/8/1p6/2R5 w - - 0 1',
          'piece': 'c1',
          'moves': 3,
          'text': en('Take all'),
          'right': en('All'),
        },
        {
          'type': 'play',
          'fen': 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
          'moves': ['e4', 'e5', 'Nf3'],
          'text': en('Watch'),
        },
      ],
    },
  ],
});

void main() {
  late SchoolProgress progress;
  late _Memory store;
  late _Cues cues;
  late LessonController c;

  setUp(() {
    progress = SchoolProgress(store = _Memory());
    cues = _Cues();
    c = LessonController(
      lesson: chapter.lessons.first,
      progress: progress,
      feedback: cues,
      pause: const Duration(milliseconds: 5),
    );
  });
  tearDown(() => c.dispose());

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 60));
  void drag(String m) => c.drag(Square.fromName(m.substring(0, 2)), Square.fromName(m.substring(2)));

  Future<void> goTo(int step) async {
    while (c.index < step) {
      switch (c.step) {
        case FindStep(:final line):
          for (var i = 0; i < line.length; i += 2) {
            drag('${line[i].from.name}${line[i].to.name}');
            await settle();
          }
        case ChooseStep(:final options):
          c.pick(options.indexWhere((o) => o.good));
          await settle();
        case AskStep(:final answers):
          c.pick(answers.indexWhere((a) => a.good));
        case CollectStep():
          for (final m in ['c1c5', 'c5f5', 'f5b5', 'b5b2']) {
            drag(m);
          }
        case ShowStep():
        case PlayStep():
          await settle();
      }
      expect(c.state, LessonState.done, reason: 'step $step');
      c.next();
    }
  }

  test('showing: dots for the piece, an arrow, nothing to move', () {
    expect(c.state, LessonState.done);
    expect(c.view.selected, Square.d5);
    expect(c.view.targets.squares, hasLength(8));
    expect(c.view.arrows, const [BoardArrow(Square.d5, Square.c7)]);
    drag('d5c7');
    expect(c.view.position.board.roleAt(Square.d5), Role.knight);
  });

  test('finding: wrong tries, words for one of them, the answer, and the end', () async {
    await goTo(1);
    expect(c.state, LessonState.yourTurn);
    drag('d5f6');
    expect((c.state, c.said?.of('en')), (LessonState.wrong, 'Only a check'));
    drag('d5e7');
    expect((c.said, c.note), (null, LessonNote.notThat));
    // Not possible at all: that is explained and is no mistake.
    c.tap(Square.d5);
    c.tap(Square.d6);
    expect(c.refusal?.kind, RefusalKind.pattern);
    expect(cues.all.last, Cue.illegal);
    c.tap(Square.d5);
    c.tap(Square.c7);
    expect(c.state, LessonState.playing);
    await settle();
    expect(c.state, LessonState.yourTurn);
    expect(c.view.lastMove, NormalMove.fromUci('e8d7'));
    c.hint(); // The words of the hint are about the first move, so here the move itself is shown.
    expect(c.view.arrows, const [BoardArrow(Square.c7, Square.a8)]);
    drag('c7a8');
    expect((c.state, c.said?.of('en')), (LessonState.done, 'A rook'));
    expect(c.stars, 1);
  });

  test('a hint: first words, then the move', () async {
    await goTo(1);
    c.hint();
    expect(c.said?.of('en'), 'Two at once');
    expect(c.view.arrows, isEmpty);
    c.hint();
    expect((c.said, c.note), (null, LessonNote.shown));
    expect(c.view.arrows, const [BoardArrow(Square.d5, Square.c7)]);
    expect(c.canHint, isFalse);
    expect(c.stars, 2);
  });

  test('choosing: the bad move is played with what follows, and then put back', () async {
    await goTo(2);
    expect(c.view.arrows, hasLength(2));
    c.pick(1);
    expect((c.state, c.said?.of('en')), (LessonState.playing, 'Bad'));
    await settle();
    expect(c.state, LessonState.wrong);
    expect(c.view.lastMove, NormalMove.fromUci('d2d4'));
    expect(c.view.legalMoves, isEmpty);
    c.tap(Square.a1);
    expect((c.state, c.said), (LessonState.yourTurn, null));
    expect(c.view.arrows, const [BoardArrow(Square.f1, Square.b5)]);
    drag('a2a3');
    expect(c.note, LessonNote.chooseShown);
    drag('f1b5'); // On the board as well as with the button.
    expect((c.state, c.said?.of('en')), (LessonState.done, 'Good'));
    expect(c.stars, 2);
  });

  test('choosing the good move straight after the bad one puts the board back by itself', () async {
    await goTo(2);
    c.pick(1);
    c.next(); // Not patient: the rest at once.
    expect(c.state, LessonState.wrong);
    c.pick(1);
    expect(c.state, LessonState.wrong, reason: 'known to be wrong');
    c.pick(0);
    expect(c.state, LessonState.done);
    expect(c.view.position.board.roleAt(Square.b5), Role.bishop);
    expect(c.view.position.board.roleAt(Square.f3), Role.knight);
  });

  test('a question', () async {
    await goTo(3);
    c.tap(Square.e2);
    expect(c.view.selected, isNull);
    c.pick(0);
    expect((c.state, c.said?.of('en')), (LessonState.wrong, 'No'));
    expect(c.wrongPicks, {0});
    c.pick(1);
    expect((c.state, c.said?.of('en')), (LessonState.done, 'Yes'));
  });

  test('collecting: taps move the one piece, guarded squares are refused, and it can start again', () async {
    await goTo(4);
    expect(c.view.selected, Square.c1);
    expect(c.view.targets.has(Square.b1), isTrue);
    c.tap(Square.b1);
    expect(c.view.position.board.roleAt(Square.b1), Role.rook);
    expect(c.view.position.turn, Side.white);
    c.restart();
    expect((c.moves, c.view.selected), (0, Square.c1));
    // The pawn on b2 takes on c1 and a1.
    c.tap(Square.a1);
    expect((c.state, c.note), (LessonState.wrong, LessonNote.guarded));
    expect(c.view.arrows, const [BoardArrow(Square.b2, Square.a1, ArrowKind.threat)]);
    for (final s in ['c5', 'f5', 'b5', 'b2']) {
      c.tap(Square.fromName(s));
    }
    expect((c.state, c.moves, c.said?.of('en')), (LessonState.done, 4, 'All'));
  });

  test('watching, with and without patience; then the end, stars, and the store', () async {
    await goTo(5);
    expect(c.state, LessonState.playing);
    c.next();
    expect(c.state, LessonState.done);
    expect(c.view.position.board.roleAt(Square.f3), Role.knight);
    await settle();
    expect(c.view.position.ply, 3, reason: 'nothing is played twice');
    c.next();
    await settle();
    expect((c.state, c.stars), (LessonState.finished, 3));
    expect(progress.stars('try/one'), 3);
    expect(progress.next([chapter]), isNull);
    final later = SchoolProgress(store);
    await later.load();
    expect(later.stars('try/one'), 3);
    await later.record('try/one', 1);
    expect(later.stars('try/one'), 3, reason: 'a second visit never takes stars away');
  });

  test('help stays until the move is found, whatever is touched', () async {
    await goTo(1);
    c.hint();
    expect(c.said?.of('en'), 'Two at once');
    c.tap(Square.d5);
    expect(c.said?.of('en'), 'Two at once');
    c.hint();
    const shown = [BoardArrow(Square.d5, Square.c7)];
    expect((c.note, c.canHint), (LessonNote.shown, false));
    expect(c.view.arrows, shown);
    c.tap(Square.d5);
    expect(c.view.arrows, shown);
    drag('d5f6');
    expect((c.state, c.said?.of('en')), (LessonState.wrong, 'Only a check'));
    expect(c.view.arrows, shown);
    c.tap(Square.d5);
    expect((c.state, c.note), (LessonState.yourTurn, LessonNote.shown));
    drag('d5c7');
    expect(c.view.arrows, isEmpty);
    await settle();
    expect(c.view.arrows, isEmpty);
    expect(c.canHint, isTrue);
  });

  test('the arrows of a task stay beside the words of the hint', () {
    final step = chapter.lessons.first.steps[1] as FindStep;
    final marked = Lesson(
      id: 'try/marked',
      title: step.text,
      about: step.text,
      side: Side.white,
      steps: [
        FindStep(
          start: step.start,
          text: step.text,
          arrows: const [(from: Square.d5, to: Square.e7, threat: false)],
          mark: Square.a8,
          line: step.line,
          also: const [],
          wrong: const {},
          hint: step.hint,
          right: step.right,
        ),
      ],
    );
    final c = LessonController(lesson: marked, progress: progress)..hint();
    expect((c.view.hint, c.view.arrows.length), (Square.a8, 1));
    c.tap(Square.d5);
    expect((c.view.hint, c.view.arrows.length), (Square.a8, 1));
    c.dispose();
  });

  test('a choice: the wrong move cannot be tried twice, and nothing stays selected', () async {
    await goTo(2);
    c.tap(Square.b1);
    c.pick(1);
    expect(c.view.selected, isNull);
    await settle();
    c.reset();
    c.tap(Square.f3);
    drag('f3e5');
    expect((c.note, c.view.selected), (LessonNote.chooseShown, null));
    expect(c.wrongPicks, {1});
    expect(c.state, LessonState.yourTurn);
  });

  test('collecting: a move the piece cannot make is explained and is no mistake', () async {
    await goTo(4);
    c.refuse(Square.c1, Square.d3);
    expect((c.state, c.refusal?.kind), (LessonState.yourTurn, RefusalKind.pattern));
    c.refuse(Square.c1, Square.c7);
    expect((c.refusal?.kind, c.refusal?.at), (RefusalKind.blocked, Square.c5));
    expect(c.stars, 3);
  });

  test('back and forward', () async {
    await goTo(1);
    c.back();
    expect(c.index, 0);
    expect(c.canGoBack, isFalse);
    c.back();
    expect(c.index, 0);
    c.next();
    drag('d5c7');
    c.back(); // While the answer is on its way.
    await settle();
    expect((c.index, c.view.lastMove), (0, null));
  });

  test('damaged progress does not harm', () async {
    store.files['school'] = '{"stars":{"a/b":"x","c/d":9}}';
    await progress.load();
    expect((progress.stars('a/b'), progress.stars('c/d')), (0, 3));
  });
}
