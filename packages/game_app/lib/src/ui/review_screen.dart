import 'dart:math';

import 'package:board_2d/board_2d.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:material_ui/material_ui.dart';
import 'package:review_core/review_core.dart';

import '../game_controller.dart';
import '../review_controller.dart';
import '../services.dart';
import '../text/move_text.dart';
import '../text/texts.dart';
import '../theme.dart';
import 'widgets.dart';

/// Sign and colour of each label. The sign and the word carry the meaning; the colour only helps.
extension LabelLooks on MoveLabel {
  String get sign => const ['', '', '?!', '?', '??', '', ''][index];
  Color get colour => const [
    Color(0xFF2F7D4F),
    Color(0xFF2F7D4F),
    Color(0xFF8A6A00),
    Color(0xFFB4530A),
    Color(0xFFB3261E),
    Color(0xFF5B6166),
    Color(0xFF5B6166),
  ][index];
  bool get isError => index >= 2 && index <= 4;
}

class LabelBadge extends StatelessWidget {
  const LabelBadge(this.label, {super.key, this.size = 28});
  final MoveLabel label;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: label.colour,
        border: Border.all(color: const Color(0xFFFFFFFF), width: 1.5),
      ),
      child: label.sign.isEmpty
          ? Icon(label == MoveLabel.best ? Icons.star : Icons.check, size: size * .6, color: const Color(0xFFFFFFFF))
          : Text(
              label.sign,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: size * .5,
                height: 1,
                fontWeight: FontWeight.w700,
                color: const Color(0xFFFFFFFF),
              ),
            ),
    ),
  );
}

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.services, required this.saved});
  final AppServices services;
  final SavedGame saved;
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final c = ReviewController(
    saved: widget.saved,
    analyst: widget.services.analyst,
    store: widget.services.store,
    feedback: widget.services.feedback,
    settings: widget.services.settings,
  );
  String? get _name => widget.saved.setup.opponentName;

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) => Scaffold(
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
                        child: Text(
                          texts.reviewAgainst(_name),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: c.review == null ? _working(context) : _result(context, c.review!)),
              if (c.review != null) _steps(),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _working(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Narrow(
        child: c.problem == null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 16,
                children: [
                  Text(texts.goingThroughGame, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  LinearProgressIndicator(
                    value: c.progress,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                    semanticsLabel: texts.reviewProgress,
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 16,
                children: [
                  Text(c.problem!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
                  PanelButton(label: texts.tryAgain, icon: Icons.refresh, strong: true, onPressed: c.retry),
                ],
              ),
      ),
    ),
  );

  Widget _result(BuildContext context, GameReview r) {
    final s = widget.services.settings.value;
    return ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Board2D(
                view: c.view,
                theme: board2DTheme(s.look),
                coordinates: s.coordinates,
                onSquareTapped: c.trying ? c.tap : null,
                onMoveDragged: c.trying ? c.tryMove : null,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Narrow(child: _words(context)),
        ),
        if (c.canImprove)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Narrow(child: _improve()),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Narrow(
            child: WinGraph(review: r, ply: c.ply, onPly: c.goTo),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Narrow(child: _summary(context, r)),
        ),
      ],
    );
  }

  Widget _words(BuildContext context) {
    final m = c.move, look = LookTheme.of(context);
    const title = TextStyle(fontSize: 19, fontWeight: FontWeight.w700);
    if (m == null) return Text(texts.startOfGame, style: title);
    if (c.trying) {
      return Semantics(
        liveRegion: true,
        child: Text(c.checking ? texts.checkingMove : c.verdict ?? texts.findBetterMove(m.side), style: title),
      );
    }
    final start = widget.saved.game.positionAt(0), i = m.ply - 1 + (start.turn == Side.white ? 0 : 1);
    final number = '${start.fullmoves + i ~/ 2}${i.isOdd ? '…' : '.'}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        LabelBadge(m.label),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$number ${moveText(widget.saved.game.moves[m.ply - 1].san)}  ${texts.moveLabel(m.label)}',
                style: title,
              ),
              Text(
                explainMove(m, words: texts, showMove: moveText),
                style: TextStyle(fontSize: 16, color: look.dim),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _improve() => Row(
    spacing: 10,
    children: [
      Expanded(
        child: PanelButton(
          label: c.showingBetter ? texts.hideBetterMove : texts.showBetterMove,
          onPressed: c.toggleBetter,
        ),
      ),
      Expanded(
        child: c.trying
            ? PanelButton(label: texts.stopTrying, onPressed: c.stopTry)
            : PanelButton(label: texts.tryMoveAgain, onPressed: c.startTry),
      ),
    ],
  );

  Widget _summary(BuildContext context, GameReview r) {
    final you = c.you, look = LookTheme.of(context);
    String accuracy(Side s) =>
        r.movesOf(s).isEmpty ? '-' : texts.percent((s == Side.white ? r.whiteAccuracy : r.blackAccuracy).round());
    int count(Side s, MoveLabel l) => r.movesOf(s).where((m) => m.label == l).length;
    Widget cell(String t, {bool strong = false, bool end = true}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Text(
        t,
        textAlign: end ? TextAlign.end : TextAlign.start,
        style: TextStyle(fontSize: 16, fontWeight: strong ? FontWeight.w700 : null),
      ),
    );
    TableRow row(String title, String a, String b, {bool strong = false}) => TableRow(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: look.line)),
      ),
      children: [
        cell(title, end: false, strong: strong),
        cell(a, strong: strong),
        cell(b, strong: strong),
      ],
    );
    return Table(
      columnWidths: const {0: FlexColumnWidth(2)},
      children: [
        TableRow(
          children: [
            cell('', end: false),
            cell(texts.you, strong: true),
            cell(texts.opponentColumn(_name), strong: true),
          ],
        ),
        row(texts.accuracy, accuracy(you), accuracy(you.opposite), strong: true),
        for (final (l, title) in [
          (MoveLabel.inaccuracy, texts.inaccuracies),
          (MoveLabel.mistake, texts.mistakes),
          (MoveLabel.blunder, texts.blunders),
        ])
          row(title, '${count(you, l)}', '${count(you.opposite, l)}'),
      ],
    );
  }

  Widget _steps() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
    child: Narrow(
      child: Row(
        spacing: 10,
        children: [
          for (final (tip, icon, to) in [
            (texts.firstPosition, Icons.first_page, 0),
            (texts.previousMove, Icons.chevron_left, c.ply - 1),
            (texts.nextMove, Icons.chevron_right, c.ply + 1),
            (texts.lastPosition, Icons.last_page, c.length),
          ])
            Expanded(
              child: IconButton.filled(
                tooltip: tip,
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 52),
                  backgroundColor: LookTheme.of(context).panel,
                  foregroundColor: LookTheme.of(context).ink,
                  disabledBackgroundColor: LookTheme.of(context).panel.withValues(alpha: .4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LookTheme.of(context).radius)),
                ),
                icon: Icon(icon),
                onPressed: to < 0 || to > c.length || (to == c.ply) ? null : () => c.goTo(to),
              ),
            ),
        ],
      ),
    ),
  );
}

/// White's chance of winning after every move. Touch anywhere on it to go there.
class WinGraph extends StatelessWidget {
  const WinGraph({super.key, required this.review, required this.ply, required this.onPly});
  final GameReview review;
  final int ply;
  final ValueChanged<int> onPly;

  @override
  Widget build(BuildContext context) {
    final look = LookTheme.of(context), last = review.graph.length - 1;
    if (last < 1) return const SizedBox.shrink();
    final now = review.graph[ply].whiteWin.round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        ExcludeSemantics(
          child: Text(texts.whitesChance(now), style: TextStyle(fontSize: 15, color: look.dim)),
        ),
        LayoutBuilder(
          builder: (context, box) {
            void at(Offset p) => onPly((p.dx / box.maxWidth * last).round().clamp(0, last));
            return Semantics(
              slider: true,
              label: texts.whitesChanceByMove,
              value: texts.spokenPercent(now),
              increasedValue: texts.spokenPercent(review.graph[min(ply + 1, last)].whiteWin.round()),
              decreasedValue: texts.spokenPercent(review.graph[max(ply - 1, 0)].whiteWin.round()),
              onIncrease: ply < last ? () => onPly(ply + 1) : null,
              onDecrease: ply > 0 ? () => onPly(ply - 1) : null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => at(d.localPosition),
                onHorizontalDragUpdate: (d) => at(d.localPosition),
                child: CustomPaint(size: Size(box.maxWidth, 104), painter: _GraphPainter(review, ply, look)),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _GraphPainter extends CustomPainter {
  const _GraphPainter(this.review, this.ply, this.look);
  final GameReview review;
  final int ply;
  final Look look;

  @override
  void paint(Canvas canvas, Size size) {
    final g = review.graph, n = g.length - 1;
    Offset at(int i) => Offset(size.width * i / n, 6 + (size.height - 12) * (1 - g[i].whiteWin / 100));
    final line = Path()..moveTo(0, at(0).dy);
    for (var i = 1; i <= n; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final box = Offset.zero & size;
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(box, const Radius.circular(4)))
      ..drawRect(box, Paint()..color = look.ink.withValues(alpha: .10))
      ..drawPath(
        Path.from(line)
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close(),
        Paint()..color = look.ink.withValues(alpha: .20),
      )
      ..drawLine(
        box.centerLeft,
        box.centerRight,
        Paint()
          ..color = look.ink.withValues(alpha: .35)
          ..strokeWidth = 1,
      )
      ..restore()
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = look.ink,
      );
    // Diamonds for mistakes and blunders: the shape is enough without the colour.
    for (final m in review.moves.where((m) => m.label == MoveLabel.mistake || m.label == MoveLabel.blunder)) {
      final p = at(m.ply), r = m.label == MoveLabel.blunder ? 6.0 : 4.5;
      final mark = Path()
        ..addPolygon([p.translate(0, -r), p.translate(r, 0), p.translate(0, r), p.translate(-r, 0)], true);
      canvas
        ..drawPath(mark, Paint()..color = m.label.colour)
        ..drawPath(
          mark,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = const Color(0xFFFFFFFF),
        );
    }
    final here = at(ply);
    canvas
      ..drawLine(
        Offset(here.dx, 0),
        Offset(here.dx, size.height),
        Paint()
          ..color = look.accent
          ..strokeWidth = 2,
      )
      ..drawCircle(here, 5, Paint()..color = look.accent)
      ..drawCircle(
        here,
        5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = look.ground,
      );
  }

  @override
  bool shouldRepaint(_GraphPainter old) => old.ply != ply || old.review != review || old.look != look;
}
