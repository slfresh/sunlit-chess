import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:game_app/src/moves.dart';
import 'package:game_app/src/puzzles.dart';
import 'package:game_app/src/school/lesson_controller.dart';
import 'package:game_app/src/school/school.dart';
import 'package:game_app/src/school/school_library.dart';
import 'package:game_app/src/text/languages.dart';

import '../tool/check_school.dart' show fewestMoves;
import 'fakes.dart';

/// Every lesson the app has. The engine's opinion of them comes from tool/check_school.dart.
void main() {
  final chapters = [
    for (final name in schoolChapters)
      Chapter.read(jsonDecode(File('assets/school/$name.json').readAsStringSync()) as Map<String, Object?>),
  ];
  final lessons = [for (final c in chapters) ...c.lessons];

  /// Every text with its place in the files, in all its languages.
  final all = <(String, Map<String, String>)>[];
  void collect(String where, Object? j) {
    if (j is List) {
      for (final (i, v) in j.indexed) {
        collect('$where/${v is Map ? v['id'] ?? i + 1 : i + 1}', v);
      }
    } else if (j is Map<String, Object?>) {
      if (j['en'] is String) return all.add((where, j.cast<String, String>()));
      j.forEach((k, v) => collect('$where/$k', v));
    }
  }

  for (final name in schoolChapters) {
    collect(name, jsonDecode(File('assets/school/$name.json').readAsStringSync()));
  }

  test('all chapters are in the list and every lesson has its own name', () {
    final files = [for (final f in Directory('assets/school').listSync()) f.uri.pathSegments.last];
    expect(files.toSet(), {for (final c in schoolChapters) '$c.json'});
    expect([for (final c in chapters) c.id], schoolChapters);
    expect({for (final l in lessons) l.id}.length, lessons.length);
    expect(lessons.length, greaterThanOrEqualTo(60));
  });

  test('every kind of puzzle exists', () {
    for (final l in lessons) {
      if (l.puzzles case final p?) expect(PuzzleTheme.values.asNameMap(), contains(p), reason: l.id);
    }
  });

  test('one piece can take everything, in as many moves as the lesson says', () {
    for (final l in lessons) {
      for (final s in l.steps.whereType<CollectStep>()) {
        expect(fewestMoves(s.start.board, s.piece!), s.moves, reason: l.id);
      }
    }
  });

  test('every text exists in every language, with the same moves', () {
    final codes = {for (final t in languages.values) t.languageCode};
    List<String> moves(String s) => [for (final m in LocalText.move.allMatches(s)) m[1]!]..sort();
    final wrong = <String>[];
    for (final (where, text) in all) {
      final missing = codes.difference(text.keys.toSet());
      if (missing.isNotEmpty) wrong.add('$where: no ${missing.join(', ')}');
      final own = moves(text['en']!);
      text.forEach((language, words) {
        if (moves(words).join(' ') != own.join(' ')) wrong.add('$where, $language: other moves');
        final bare = words.replaceAll(LocalText.move, '');
        if (bare.contains(RegExp('[{}]'))) wrong.add('$where, $language: a brace too many');
        // Written without braces a move would keep its English letter.
        if (RegExp(r'(^|[^A-Za-z])[KQRBN]x?[a-h][1-8]').hasMatch(bare)) wrong.add('$where, $language: a bare move');
        if (words.length > 340) wrong.add('$where, $language: ${words.length} letters');
        if (words.contains('—') || words.contains('  ')) wrong.add('$where, $language: dash or double space');
      });
    }
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });

  test('every lesson can be done from start to end without a mistake', () async {
    final progress = SchoolProgress(MemoryStore());
    for (final l in lessons) {
      final c = LessonController(lesson: l, progress: progress, pause: Duration.zero);
      Future<void> settle() async {
        for (var i = 0; i < 200 && c.state == LessonState.playing; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      for (var i = 0; i < l.steps.length; i++) {
        expect(c.index, i, reason: l.id);
        final where = '${l.id}, step ${i + 1}';
        switch (l.steps[i]) {
          case ShowStep() || PlayStep():
            await settle();
          case FindStep(:final start, :final line):
            var p = start;
            for (final (n, m) in line.indexed) {
              if (n.isEven) {
                c.drag(m.from, playerTarget(p, m));
                if (m.promotion != null) c.promote(m.promotion);
                await settle();
              }
              p = p.play(m);
            }
            expect(c.said, isNotNull, reason: where);
          case ChooseStep(:final options):
            c.pick(options.indexWhere((o) => o.good));
            await settle();
          case AskStep(:final answers):
            c.pick(answers.indexWhere((a) => a.good));
          case CollectStep(:final start, :final piece):
            for (final (from, to) in _shortest(start, piece!)) {
              c.drag(from, to);
            }
        }
        expect(c.state, LessonState.done, reason: where);
        expect(c.view.position.board, l.steps[i].end?.board ?? c.view.position.board, reason: where);
        c.next();
      }
      expect(c.state, LessonState.finished, reason: l.id);
      expect(c.stars, 3, reason: l.id);
      c.dispose();
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(progress.next(chapters), isNull);
  });
}

/// The moves with which the piece takes everything.
List<(Square, Square)> _shortest(Position start, Square from) {
  final enemy = start.board.pieceAt(from)!.color.opposite;
  var now = [(start.board, from, <(Square, Square)>[])];
  for (var n = 0; n < 16; n++) {
    for (final (board, _, way) in now) {
      if (board.bySide(enemy).isEmpty) return way;
    }
    final seen = <(String, Square)>{};
    now = [
      for (final (board, at, way) in now)
        for (final to in CollectStep.reach(board, at).squares)
          if (!CollectStep.guarded(board, at, to))
            if (board.removePieceAt(at).setPieceAt(to, board.pieceAt(at)!) case final b when seen.add((b.fen, to)))
              (b, to, [...way, (at, to)]),
    ];
  }
  throw StateError('no way');
}
