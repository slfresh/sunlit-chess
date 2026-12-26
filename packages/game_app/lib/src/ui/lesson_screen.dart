import 'dart:async';
import 'dart:math';

import 'package:board_2d/board_2d.dart';
import 'package:material_ui/material_ui.dart' hide Step;

import '../puzzles.dart';
import '../school/lesson_controller.dart';
import '../school/school.dart';
import '../services.dart';
import '../text/move_text.dart';
import '../text/texts.dart';
import '../theme.dart';
import 'puzzle_screen.dart';
import 'school_screen.dart';
import 'widgets.dart';

/// One lesson: the board on top, what it says below, and the buttons always in the same place.
class LessonScreen extends StatefulWidget {
  const LessonScreen({super.key, required this.services, required this.chapters, required this.lesson});
  final AppServices services;
  final List<Chapter> chapters;
  final Lesson lesson;
  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  late final c = LessonController(
    lesson: widget.lesson,
    progress: widget.services.schoolProgress,
    feedback: widget.services.feedback,
    settings: widget.services.settings,
  );
  final _scroll = ScrollController();
  Object? _shown;
  Timer? _resting;

  /// Buttons change their meaning from one step to the next, in the same place. So the second tap of a double tap must
  /// not reach the new one: it would take a hint or skip a page.
  VoidCallback? _once(VoidCallback? press) => press == null
      ? null
      : () {
          if (_resting?.isActive ?? false) return;
          _resting = Timer(const Duration(milliseconds: 350), () {});
          press();
        };

  @override
  void initState() {
    super.initState();
    c.addListener(_onChange);
    // This page may be under the second tap of "Next lesson".
    _resting = Timer(const Duration(milliseconds: 500), () {});
  }

  /// What is new stands on top, also when somebody had scrolled down.
  void _onChange() {
    final now = (c.index, c.said, c.note, c.refusal, c.state == LessonState.finished);
    if (now == _shown) return;
    _shown = now;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _resting?.cancel();
    c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The one after this in the order of the school, whether it is done or not.
  Lesson? get _next {
    final all = [for (final ch in widget.chapters) ...ch.lessons];
    return all.skipWhile((l) => l.id != widget.lesson.id).skip(1).firstOrNull;
  }

  PuzzleTheme? get _puzzles =>
      widget.services.puzzles == null ? null : PuzzleTheme.values.asNameMap()[widget.lesson.puzzles];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, widget.services.settings]),
    builder: (context, _) => Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          SceneBackground(
            quiet: true,
            child: SafeArea(
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.6,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final words = SingleChildScrollView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
                      child: Narrow(child: c.state == LessonState.finished ? _finished() : _words()),
                    );
                    final buttons = Padding(
                      padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                      child: Narrow(child: _buttons()),
                    );
                    if (box.maxHeight < 560 && box.maxWidth > box.maxHeight * 1.3) {
                      // A phone on its side: the board beside the words.
                      return Row(
                        children: [
                          SizedBox.square(
                            dimension: box.maxHeight,
                            child: Padding(padding: const EdgeInsets.all(8), child: _board()),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _top(),
                                Expanded(child: words),
                                buttons,
                              ],
                            ),
                          ),
                        ],
                      );
                    }
                    // The words need their room as well, so on a short screen the board is smaller.
                    final board = min(box.maxWidth - 16, max(min(240.0, box.maxHeight * .55), box.maxHeight * .52));
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _top(),
                        const SizedBox(height: 6),
                        Center(
                          child: SizedBox.square(dimension: board, child: _board()),
                        ),
                        Expanded(child: words),
                        buttons,
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          if (c.promoting != null) PromotionPicker(side: c.you, onPicked: c.promote),
        ],
      ),
    ),
  );

  Widget _top() {
    final all = widget.lesson.steps.length, over = c.state == LessonState.finished;
    final done = c.index + (c.state == LessonState.done || over ? 1 : 0);
    return Padding(
      padding: const EdgeInsets.only(right: 20),
      child: Row(
        children: [
          const BackButton(),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 5,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    lessonText(widget.lesson.title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 19, height: 1.15, fontWeight: FontWeight.w700),
                  ),
                ),
                Semantics(label: texts.lessonStep(c.index + 1, all), child: ProgressBar(done / all)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _board() {
    final play = c.step is! ShowStep && c.step is! AskStep && c.step is! PlayStep;
    return Board2D(
      view: c.view,
      theme: board2DTheme(widget.services.settings.value.look),
      // The words speak of e4 and f7, so the letters and numbers are always there.
      onSquareTapped: play ? c.tap : null,
      onMoveDragged: play ? c.drag : null,
      onMoveRefused: play ? c.refuse : null,
      onLanded: c.landed,
    );
  }

  /// What the board or the lesson has to say to the player's last try. It stands above the task, next to the board.
  Widget? _answer() {
    final (bool? good, String? words) = switch (c.note) {
      LessonNote.notThat => (false, texts.lessonWrong),
      LessonNote.chooseShown => (null, texts.chooseShown),
      LessonNote.guarded => (false, texts.wouldBeTaken(c.refusal!.target!, c.refusal!.byRole!)),
      LessonNote.shown when c.refusal == null => (null, texts.shownByArrow),
      _ when c.refusal != null => (null, texts.refusal(c.refusal!)),
      _ => (null, null),
    };
    if (words != null) {
      return _Said(
        good: good,
        child: Text(words, style: _said),
      );
    }
    final said = c.said;
    if (said == null) return null;
    final step = c.step;
    final verdict = switch (step) {
      ChooseStep(:final options) => c.picked == null ? null : options[c.picked!].good,
      AskStep(:final answers) => c.picked == null ? null : answers[c.picked!].good,
      _ when c.state == LessonState.done => true,
      _ when c.state == LessonState.wrong => false,
      _ => null, // A hint.
    };
    return _Said(
      good: verdict,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          MoveWords(said, style: _said),
          if (step is CollectStep && c.state == LessonState.done)
            Text(
              texts.collected(moves: c.moves, fewest: step.moves),
              style: TextStyle(fontSize: 16, color: LookTheme.of(context).dim),
            ),
        ],
      ),
    );
  }

  static const _said = TextStyle(fontSize: 17, height: 1.25);

  Widget _words() {
    final step = c.step, answer = _answer(), done = c.state == LessonState.done;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (answer != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: answer),
        // Once it is solved the task is only in the way of the answer.
        if (answer == null || !done || step is ShowStep || step is PlayStep)
          Semantics(
            liveRegion: true,
            child: MoveWords(step.text, key: ValueKey(c.index), style: const TextStyle(fontSize: 18, height: 1.28)),
          ),
        if (!done && step is ChooseStep) ...[
          const SizedBox(height: 14),
          Row(
            spacing: 10,
            children: [
              for (final (i, o) in step.options.indexed)
                Expanded(
                  child: _Pick(
                    label: moveText(step.start.makeSan(o.move).$2),
                    wrong: c.wrongPicks.contains(i),
                    onTap: c.state == LessonState.playing ? null : _once(() => c.pick(i)),
                  ),
                ),
            ],
          ),
        ],
        if (!done && step is AskStep) ...[
          const SizedBox(height: 14),
          for (final (i, a) in step.answers.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Pick(label: lessonText(a.words), wrong: c.wrongPicks.contains(i), onTap: _once(() => c.pick(i))),
            ),
        ],
      ],
    );
  }

  Widget _finished() {
    final look = LookTheme.of(context), next = _next, puzzles = _puzzles;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: TweenAnimationBuilder(
            tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1.0 : .4, end: 1.0),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutBack,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Stars(c.stars, size: 56),
          ),
        ),
        Semantics(
          liveRegion: true,
          child: Text(
            texts.lessonDone,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          ),
        ),
        if (next != null)
          Text(
            '${texts.nextLesson}: ${lessonText(next.title)}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, color: look.dim),
          ),
        const SizedBox(height: 14),
        if (puzzles != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: PanelButton(
              label: texts.practise,
              icon: Icons.extension_outlined,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PuzzleScreen(services: widget.services, theme: puzzles),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buttons() {
    final next = _next;
    if (c.state == LessonState.finished) {
      return Row(
        spacing: 10,
        children: [
          Expanded(
            child: PanelButton(label: texts.lessonAgain, onPressed: _once(c.again)),
          ),
          Expanded(
            child: next == null
                ? PanelButton(
                    label: texts.backToSchool,
                    strong: true,
                    onPressed: _once(() => Navigator.of(context).pop()),
                  )
                : PanelButton(
                    label: texts.nextLesson,
                    strong: true,
                    onPressed: _once(
                      () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              LessonScreen(services: widget.services, chapters: widget.chapters, lesson: next),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      );
    }
    final step = c.step, wrongMove = step is ChooseStep && c.state == LessonState.wrong;
    return Row(
      spacing: 10,
      children: [
        SizedBox(
          width: 64,
          child: PanelButton(
            label: texts.previousStep,
            icon: Icons.chevron_left_rounded,
            iconOnly: true,
            onPressed: c.canGoBack ? _once(c.back) : null,
          ),
        ),
        if (step is FindStep && c.state != LessonState.done)
          Expanded(
            child: PanelButton(
              label: texts.hint,
              icon: Icons.lightbulb_outline,
              onPressed: c.canHint ? _once(c.hint) : null,
            ),
          )
        else if (step is CollectStep && c.state != LessonState.done)
          Expanded(
            child: PanelButton(
              label: texts.startAgain,
              icon: Icons.refresh,
              onPressed: c.canRestart ? _once(c.restart) : null,
            ),
          )
        else if (wrongMove)
          Expanded(
            child: PanelButton(label: texts.tryAgain, icon: Icons.refresh, strong: true, onPressed: _once(c.reset)),
          )
        else
          Expanded(
            child: PanelButton(
              label: texts.next,
              strong: true,
              onPressed: c.state == LessonState.done || c.state == LessonState.playing ? _once(c.next) : null,
            ),
          ),
      ],
    );
  }
}

/// A text of a lesson in which the moves stand out.
class MoveWords extends StatelessWidget {
  const MoveWords(this.text, {super.key, required this.style});
  final LocalText text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final words = text.of(texts.languageCode), spans = <TextSpan>[];
    var at = 0;
    for (final m in LocalText.move.allMatches(words)) {
      spans
        ..add(TextSpan(text: words.substring(at, m.start)))
        ..add(
          TextSpan(
            text: moveText(m[1]!),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      at = m.end;
    }
    spans.add(TextSpan(text: words.substring(at)));
    return Text.rich(TextSpan(children: spans), style: style);
  }
}

/// A note with a mark: right, wrong, or neither.
class _Said extends StatelessWidget {
  const _Said({required this.good, required this.child});
  final bool? good;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    final colour = switch (good) {
      true => look.dark ? const Color(0xFF9BD78C) : const Color(0xFF2C6B2A),
      false => look.dark ? const Color(0xFFFF9A7A) : const Color(0xFFB3261E),
      null => look.accent,
    };
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        decoration: BoxDecoration(color: look.panel, borderRadius: BorderRadius.circular(min(look.radius, 14))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Icon(
              switch (good) {
                true => Icons.check_circle_rounded,
                false => Icons.cancel_rounded,
                null => Icons.info_outline_rounded,
              },
              semanticLabel: switch (good) {
                true => texts.lessonRight,
                false => null, // The words that follow say it.
                null => null,
              },
              color: colour,
              size: 24,
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// A move or an answer to choose. Long answers wrap; a wrong one stays there, crossed out.
class _Pick extends StatelessWidget {
  const _Pick({required this.label, required this.wrong, required this.onTap});
  final String label;
  final bool wrong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    return Semantics(
      button: true,
      enabled: !wrong && onTap != null,
      child: Material(
        color: look.panel,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(min(look.radius, 14)),
          side: BorderSide(color: wrong ? look.line : look.accent, width: 1.5),
        ),
        child: InkWell(
          onTap: wrong ? null : onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: wrong ? look.ink.withValues(alpha: .5) : look.ink,
                    decoration: wrong ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
