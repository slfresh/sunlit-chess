import 'package:board_2d/board_2d.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:material_ui/material_ui.dart';

import '../text/texts.dart';
import '../theme.dart';

BoardTheme2D board2DTheme(Look look) => switch (look) {
  Look.window => BoardTheme2D.windowLight,
  Look.porcelain => BoardTheme2D.porcelain,
  Look.quarry => BoardTheme2D.quarry,
};

/// The rounded button from the approved picture. At least 48 high, and it grows with large text.
class PanelButton extends StatelessWidget {
  const PanelButton({
    super.key,
    required this.label,
    this.spoken,
    this.icon,
    this.iconOnly = false,
    this.onPressed,
    this.strong = false,
    this.busy = false,
  });
  final String label;

  /// For screen readers, where [label] had to be short to stay large enough to read.
  final String? spoken;
  final IconData? icon;

  /// [label] is then only for screen readers.
  final bool iconOnly;
  final VoidCallback? onPressed;
  final bool strong, busy;

  @override
  Widget build(BuildContext context) {
    // A bright button that does nothing would still ask to be pressed.
    final look = LookTheme.of(context), bright = strong && (onPressed != null || busy);
    final on = bright ? look.onAccent : look.ink;
    final colour = onPressed == null && !busy ? on.withValues(alpha: .45) : on;
    return Material(
      color: bright ? look.accent : look.panel,
      borderRadius: BorderRadius.circular(look.radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: busy ? null : onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (busy)
                      Padding(
                        padding: const EdgeInsets.only(right: 9),
                        child: SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: on),
                        ),
                      )
                    else if (icon != null)
                      Padding(
                        padding: EdgeInsets.only(right: iconOnly ? 0 : 8),
                        child: Icon(
                          icon,
                          size: iconOnly ? 28 : 22,
                          color: colour,
                          semanticLabel: iconOnly ? label : null,
                        ),
                      ),
                    if (!iconOnly)
                      Text(
                        label,
                        semanticsLabel: spoken,
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: colour),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A few choices side by side, wrapping when they do not fit.
class Choices<T> extends StatelessWidget {
  const Choices({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
  });
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final v in values)
          Semantics(
            button: true,
            selected: v == selected,
            inMutuallyExclusiveGroup: true,
            child: Material(
              color: v == selected ? look.accent : look.panel,
              borderRadius: BorderRadius.circular(look.radius),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onChanged(v),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48, minWidth: 56),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Text(
                        label(v),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: v == selected ? look.onAccent : look.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The scene of the current look behind a whole page, darkened or lightened so that text on it stays readable.
class SceneBackground extends StatelessWidget {
  const SceneBackground({super.key, required this.child, this.quiet = false});
  final Widget child;

  /// Mostly covered, for pages full of text.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context), g = look.ground;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: g),
        ExcludeSemantics(
          child: Image.asset(
            'assets/scenes/${look.name}.jpg',
            package: 'game_app',
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, .3, .62, 1],
              colors: quiet
                  ? [
                      for (final a in [.86, .86, .86, .92]) g.withValues(alpha: a),
                    ]
                  : [
                      for (final a in [.55, .0, .35, .94]) g.withValues(alpha: a),
                    ],
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// As wide as its place, but on a tablet no wider than is good to read and to reach, and in the middle.
class Narrow extends StatelessWidget {
  const Narrow({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(heightFactor: 1, child: SizedBox(width: 600, child: child));
}

/// A page of settings or choices with a title and a back button.
class TextPage extends StatelessWidget {
  const TextPage({super.key, required this.title, required this.children, this.bottom});
  final String title;
  final List<Widget> children;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SceneBackground(
      quiet: true,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Narrow(
              child: Row(
                children: [
                  const BackButton(),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [for (final c in children) Narrow(child: c)],
              ),
            ),
            if (bottom != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Narrow(child: bottom!),
              ),
          ],
        ),
      ),
    ),
  );
}

/// As high as two lines even when [child] needs only one, so that nothing beside it moves when the words change.
class TwoLines extends StatelessWidget {
  const TwoLines({super.key, required this.style, required this.child});
  final TextStyle style;
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ExcludeSemantics(
        child: Visibility.maintain(visible: false, child: Text('\n', style: style)),
      ),
      child,
    ],
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
    ),
  );
}

/// Covers the page until a piece is chosen; a tap beside it cancels.
class PromotionPicker extends StatelessWidget {
  const PromotionPicker({super.key, required this.side, required this.onPicked});
  final Side side;
  final ValueChanged<Role?> onPicked;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context);
    final picker = GestureDetector(
      onTap: () => onPicked(null),
      excludeFromSemantics: true,
      child: ColoredBox(
        color: const Color(0x66000000),
        child: Center(
          child: Material(
            color: look.panel.withValues(alpha: 1),
            borderRadius: BorderRadius.circular(look.radius),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final r in const [Role.queen, Role.rook, Role.bishop, Role.knight])
                    IconButton(
                      tooltip: texts.promoteTo(r),
                      onPressed: () => onPicked(r),
                      icon: ExcludeSemantics(
                        child: PieceImage(
                          piece: Piece(color: side, role: r),
                          theme: board2DTheme(look),
                          size: 56,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    // Back closes only this choice, and a screen reader stays inside it.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onPicked(null);
      },
      child: BlockSemantics(
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: texts.choosePromotion,
          child: picker,
        ),
      ),
    );
  }
}
