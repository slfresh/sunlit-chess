import 'package:board_2d/board_2d.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:material_ui/material_ui.dart';

import '../school/school.dart';
import '../services.dart';
import '../text/move_text.dart';
import '../text/texts.dart';
import '../theme.dart';
import 'lesson_screen.dart';
import 'widgets.dart';

/// A text of the lessons in the language of now.
String lessonText(LocalText t) => withMoves(t.of(texts.languageCode));

/// The chapters of the chess school.
class SchoolScreen extends StatefulWidget {
  const SchoolScreen({super.key, required this.services});
  final AppServices services;
  @override
  State<SchoolScreen> createState() => _SchoolScreenState();
}

class _SchoolScreenState extends State<SchoolScreen> {
  List<Chapter>? _chapters;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      await widget.services.schoolProgress.load();
      final chapters = await widget.services.school.chapters();
      if (mounted) setState(() => _chapters = chapters);
    } on Object catch (e) {
      debugPrint('SCHOOL $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.services.schoolProgress,
    builder: (context, _) {
      final chapters = _chapters, progress = widget.services.schoolProgress;
      return TextPage(
        title: texts.schoolTitle,
        children: [
          if (_failed) ...[
            Text(texts.schoolNotOpened, style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 12),
            PanelButton(label: texts.tryAgain, onPressed: _load),
          ],
          if (chapters != null) ...[
            if (progress.next(chapters) case final next?)
              _NextLesson(
                lesson: next,
                first: !chapters.any((c) => c.lessons.any((l) => progress.done(l.id))),
                onTap: () => _open(LessonScreen(services: widget.services, chapters: chapters, lesson: next)),
              )
            else
              Text(texts.allLessonsDone, style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 18),
            for (final c in chapters)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ChapterCard(
                  chapter: c,
                  done: c.lessons.where((l) => progress.done(l.id)).length,
                  onTap: () => _open(ChapterScreen(services: widget.services, chapters: chapters, chapter: c)),
                ),
              ),
          ],
        ],
      );
    },
  );
}

/// One big button to go on learning, without choosing anything.
class _NextLesson extends StatelessWidget {
  const _NextLesson({required this.lesson, required this.first, required this.onTap});
  final Lesson lesson;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    return _Card(
      color: look.accent,
      onTap: onTap,
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  first ? texts.startHere : texts.goOnHere,
                  style: TextStyle(fontSize: 15, color: look.onAccent.withValues(alpha: .86)),
                ),
                Text(
                  lessonText(lesson.title),
                  style: TextStyle(fontSize: 22, height: 1.15, fontWeight: FontWeight.w700, color: look.onAccent),
                ),
                Text(lessonText(lesson.about), style: TextStyle(fontSize: 16, color: look.onAccent)),
              ],
            ),
          ),
          Icon(Icons.play_arrow_rounded, size: 40, color: look.onAccent),
        ],
      ),
    );
  }
}

class _ChapterCard extends StatelessWidget {
  const _ChapterCard({required this.chapter, required this.done, required this.onTap});
  final Chapter chapter;
  final int done;
  final VoidCallback onTap;

  /// The piece on the card of each chapter.
  static const _pieces = {
    'pieces': Piece.whiteKnight,
    'rules': Piece.whiteKing,
    'good-moves': Piece.whitePawn,
    'tactics': Piece.blackKnight,
    'mates': Piece.blackKing,
    'openings': Piece.whiteBishop,
    'endgames': Piece.whiteRook,
    'famous': Piece.whiteQueen,
  };

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context), all = chapter.lessons.length;
    return _Card(
      color: look.panel,
      onTap: onTap,
      child: Row(
        spacing: 12,
        children: [
          ExcludeSemantics(
            child: PieceImage(piece: _pieces[chapter.id] ?? Piece.whitePawn, theme: board2DTheme(look), size: 52),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: 10,
                  children: [
                    Expanded(
                      child: Text(
                        lessonText(chapter.title),
                        style: const TextStyle(fontSize: 19, height: 1.2, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(texts.lessonsDone(done, all), style: TextStyle(fontSize: 15, color: look.dim)),
                  ],
                ),
                Text(lessonText(chapter.about), style: TextStyle(fontSize: 15, color: look.dim)),
                const SizedBox(height: 8),
                ExcludeSemantics(child: ProgressBar(done / all)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The lessons of one chapter. All of them are open: nobody has to earn the famous games.
class ChapterScreen extends StatelessWidget {
  const ChapterScreen({super.key, required this.services, required this.chapters, required this.chapter});
  final AppServices services;
  final List<Chapter> chapters;
  final Chapter chapter;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: services.schoolProgress,
    builder: (context, _) {
      final look = LookTheme.of(context), progress = services.schoolProgress, next = progress.next([chapter]);
      return TextPage(
        title: lessonText(chapter.title),
        children: [
          Text(lessonText(chapter.about), style: TextStyle(fontSize: 17, color: look.dim)),
          const SizedBox(height: 14),
          for (final l in chapter.lessons)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _Card(
                color: look.panel,
                // The one to go on with.
                border: l == next ? look.accent : null,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LessonScreen(services: services, chapters: chapters, lesson: l),
                  ),
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lessonText(l.title),
                            style: const TextStyle(fontSize: 19, height: 1.2, fontWeight: FontWeight.w700),
                          ),
                          Text(lessonText(l.about), style: TextStyle(fontSize: 15, color: look.dim)),
                        ],
                      ),
                    ),
                    if (progress.done(l.id))
                      Stars(progress.stars(l.id), size: 20)
                    else
                      Icon(Icons.play_arrow_rounded, size: 30, color: l == next ? look.accent : look.dim),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.color, required this.onTap, required this.child, this.border});
  final Color color;
  final Color? border;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: Material(
        color: color,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LookTheme.of(context).radius),
          side: border == null ? BorderSide.none : BorderSide(color: border!, width: 2),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 12), child: child),
        ),
      ),
    ),
  );
}

/// How much is done, from 0 to 1.
class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {super.key});
  final double value;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(look.radius == 0 ? 0 : 3),
      child: SizedBox(
        width: double.infinity,
        height: 6,
        child: ColoredBox(
          color: look.line,
          child: TweenAnimationBuilder(
            tween: Tween(end: value),
            duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 260),
            curve: Curves.easeOut,
            builder: (_, v, _) => FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: v,
              child: ColoredBox(color: look.accent),
            ),
          ),
        ),
      ),
    );
  }
}

/// Three stars, [n] of them full.
class Stars extends StatelessWidget {
  const Stars(this.n, {super.key, required this.size});
  final int n;
  final double size;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    return Semantics(
      label: texts.stars(n),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Icon(
              i < n ? Icons.star_rounded : Icons.star_outline_rounded,
              size: size,
              color: i < n ? look.accent : look.dim,
            ),
        ],
      ),
    );
  }
}
