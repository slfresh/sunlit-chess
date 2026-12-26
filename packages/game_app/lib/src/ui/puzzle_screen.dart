import 'package:board_2d/board_2d.dart';
import 'package:material_ui/material_ui.dart';

import '../puzzle_controller.dart';
import '../puzzles.dart';
import '../services.dart';
import '../text/texts.dart';
import '../theme.dart';
import 'widgets.dart';

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({super.key, required this.services, this.theme = PuzzleTheme.any});
  final AppServices services;

  /// The kind to begin with.
  final PuzzleTheme theme;
  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> {
  late final c = PuzzleController(
    library: widget.services.puzzles!,
    progress: widget.services.puzzleProgress,
    feedback: widget.services.feedback,
    settings: widget.services.settings,
    theme: widget.theme,
  );

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([c, widget.services.settings]),
    builder: (context, _) {
      final s = widget.services.settings.value;
      return Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            SceneBackground(
              quiet: true,
              child: SafeArea(
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _top(context),
                      Expanded(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: c.puzzle == null
                                ? null
                                : Board2D(
                                    view: c.view,
                                    theme: board2DTheme(s.look),
                                    coordinates: s.coordinates,
                                    onSquareTapped: c.tap,
                                    onMoveDragged: c.drag,
                                    onMoveRefused: c.refuse,
                                    onLanded: c.landed,
                                  ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                        child: Narrow(child: _words(context)),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                        child: Narrow(child: _buttons()),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (c.promoting != null) PromotionPicker(side: c.you, onPicked: c.promote),
          ],
        ),
      );
    },
  );

  Widget _top(BuildContext context) => Row(
    children: [
      const BackButton(),
      Expanded(
        child: Semantics(
          header: true,
          child: Text(texts.puzzles, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        ),
      ),
      PopupMenuButton<PuzzleTheme>(
        tooltip: texts.kindOfPuzzle,
        initialValue: c.theme,
        onSelected: (t) => c.theme = t,
        itemBuilder: (_) => [
          for (final t in PuzzleTheme.values) PopupMenuItem(value: t, child: Text(texts.puzzleTheme(t))),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(texts.puzzleTheme(c.theme), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _words(BuildContext context) {
    final look = LookTheme.of(context), change = c.change;
    final text = switch (c.state) {
      PuzzleState.yourMove when c.hintWords != null => c.hintWords!,
      PuzzleState.loading => '',
      PuzzleState.opponentMoves when c.showing => texts.thisIsSolution,
      PuzzleState.opponentMoves => c.started ? texts.goodKeepGoing : texts.watchMove,
      PuzzleState.yourMove => texts.findBestMove(c.you),
      PuzzleState.wrong => texts.notThatOne,
      PuzzleState.solved => texts.solved,
      PuzzleState.shown => texts.thatWasSolution,
      PuzzleState.empty => texts.allPuzzlesDone,
      PuzzleState.failed => texts.puzzleNotOpened,
    };
    // In the second line, so that the board does not move while somebody is about to tap it.
    final hint = c.refusalWords ?? (c.state == PuzzleState.wrong ? c.hintWords : null);
    final said = hint == null ? text : '$text. $hint', moved = c.opponentMoved;
    final rating = widget.services.puzzleProgress.rating.round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          label: moved == null ? said : '${texts.sideMoved(c.you.opposite, moved)} $said',
          excludeSemantics: true,
          child: Text(text, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
        ),
        TwoLines(
          style: const TextStyle(fontSize: 16),
          child: Text(
            hint ?? texts.puzzleRating(rating, change: change),
            style: TextStyle(fontSize: 16, color: look.dim),
          ),
        ),
      ],
    );
  }

  Widget _buttons() {
    if (c.over) return PanelButton(label: texts.nextPuzzle, strong: true, onPressed: c.next);
    if (c.state == PuzzleState.failed) return PanelButton(label: texts.tryAgain, strong: true, onPressed: c.next);
    if (c.state == PuzzleState.empty) {
      return PanelButton(
        label: texts.startOver,
        strong: true,
        onPressed: () {
          widget.services.puzzleProgress.forgetSeen();
          c.next();
        },
      );
    }
    final open = c.state == PuzzleState.yourMove || c.state == PuzzleState.wrong;
    return Row(
      spacing: 10,
      children: [
        Expanded(
          child: PanelButton(
            label: texts.hint,
            icon: Icons.lightbulb_outline,
            onPressed: open && c.hintsLeft > 0 ? c.hint : null,
          ),
        ),
        Expanded(
          child: PanelButton(label: texts.solution, onPressed: open ? c.showSolution : null),
        ),
      ],
    );
  }
}
