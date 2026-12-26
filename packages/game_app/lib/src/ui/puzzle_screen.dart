import 'package:board_2d/board_2d.dart';
import 'package:material_ui/material_ui.dart';

import '../puzzle_controller.dart';
import '../puzzles.dart';
import '../services.dart';
import '../theme.dart';
import '../words.dart';
import 'widgets.dart';

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({super.key, required this.services});
  final AppServices services;
  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> {
  late final c = PuzzleController(
    library: widget.services.puzzles!,
    progress: widget.services.puzzleProgress,
    feedback: widget.services.feedback,
    settings: widget.services.settings,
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
          child: const Text('Puzzles', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        ),
      ),
      PopupMenuButton<PuzzleTheme>(
        tooltip: 'Kind of puzzle',
        initialValue: c.theme,
        onSelected: (t) => c.theme = t,
        itemBuilder: (_) => [for (final t in PuzzleTheme.values) PopupMenuItem(value: t, child: Text(t.title))],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(c.theme.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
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
      PuzzleState.opponentMoves when c.showing => 'This is the solution',
      PuzzleState.opponentMoves => c.started ? 'Good. Keep going' : 'Watch the move',
      PuzzleState.yourMove => 'Find the best move for ${colourName(c.you)}',
      PuzzleState.wrong => 'Not that one. Try again',
      PuzzleState.solved => 'Solved',
      PuzzleState.shown => 'That was the solution',
      PuzzleState.empty => 'You have done every puzzle of this kind',
      PuzzleState.failed => 'The puzzle could not be opened',
    };
    // In the second line, so that the board does not move while somebody is about to tap it.
    final hint = c.state == PuzzleState.wrong ? c.hintWords : null;
    final said = hint == null ? text : '$text. $hint';
    final rating = widget.services.puzzleProgress.rating.round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          liveRegion: true,
          label: c.opponentMoved == null ? said : '${colourName(c.you.opposite)}: ${c.opponentMoved}. $said',
          excludeSemantics: true,
          child: Text(text, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
        ),
        Text(
          hint ??
              'Your puzzle rating: $rating${change == null || change == 0 ? '' : ' (${change > 0 ? '+' : ''}$change)'}',
          style: TextStyle(fontSize: 16, color: look.dim),
        ),
      ],
    );
  }

  Widget _buttons() {
    if (c.over) return PanelButton(label: 'Next puzzle', strong: true, onPressed: c.next);
    if (c.state == PuzzleState.failed) return PanelButton(label: 'Try again', strong: true, onPressed: c.next);
    if (c.state == PuzzleState.empty) {
      return PanelButton(
        label: 'Start over',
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
            label: 'Hint',
            icon: Icons.lightbulb_outline,
            onPressed: open && c.hintsLeft > 0 ? c.hint : null,
          ),
        ),
        Expanded(
          child: PanelButton(label: 'Solution', onPressed: open ? c.showSolution : null),
        ),
      ],
    );
  }
}
