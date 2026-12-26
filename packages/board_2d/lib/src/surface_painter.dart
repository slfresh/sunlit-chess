import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';

import 'geometry.dart';
import 'theme.dart';

/// The bare board: squares, their material, and the coordinates.
class SurfacePainter extends CustomPainter {
  const SurfacePainter({required this.theme, required this.geometry, required this.coordinates, required this.font});
  final BoardTheme2D theme;
  final BoardGeometry geometry;
  final bool coordinates;
  final TextStyle font;

  static bool _isLight(Square square) => (square.file + square.rank).isOdd;
  Color _base(Square square) => _isLight(square) ? theme.lightSquare : theme.darkSquare;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    switch (theme.surface) {
      case BoardSurface.wood:
        _wood(canvas);
      case BoardSurface.glaze:
        _glaze(canvas, size);
      case BoardSurface.stone:
        _stone(canvas, size);
    }
    // One soft light from the top left over everything.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x1FFFFFFF), Color(0x00FFFFFF), Color(0x17000000)],
        ).createShader(Offset.zero & size),
    );
    if (coordinates) _coordinates(canvas);
    canvas.restore();
  }

  void _wood(Canvas canvas) {
    final cell = geometry.square, dark = Path(), fine = Path(), pale = Path();
    for (final square in Square.values) {
      final rect = geometry.rectOf(square), random = math.Random(square * 7919 + 3);
      final tone = random.nextDouble() * .10 - .05;
      canvas.drawRect(
        rect,
        Paint()
          ..color = Color.lerp(
            _base(square),
            tone < 0 ? const Color(0xFF3A1C0C) : const Color(0xFFFFF1D6),
            tone.abs(),
          )!,
      );
      // Grain: lines that run along the plank and swell together, as in sawn veneer.
      final swell = (random.nextDouble() - .5) * cell * .16, at = .25 + random.nextDouble() * .5;
      var y = rect.top + cell * .03;
      while (y < rect.bottom - cell * .03) {
        final near = 1 - ((y - rect.center.dy).abs() / (cell / 2)), bend = swell * near;
        final path = switch (random.nextInt(5)) {
          0 => dark,
          1 => pale,
          _ => fine,
        };
        path
          ..moveTo(rect.left, y)
          ..cubicTo(
            rect.left + cell * at * .6,
            y + bend * .2,
            rect.left + cell * at,
            (y + bend).clamp(rect.top, rect.bottom),
            rect.right,
            (y + bend * .4).clamp(rect.top, rect.bottom),
          );
        y += cell * (.05 + random.nextDouble() * .075);
      }
    }
    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * width
      ..color = color;
    canvas
      ..drawPath(fine, stroke(const Color(0x1A4A2409), .012))
      ..drawPath(dark, stroke(const Color(0x214A2409), .026))
      ..drawPath(pale, stroke(const Color(0x1CFFF0D0), .022));
    _seams(canvas, .012, .55);
  }

  void _glaze(Canvas canvas, Size size) {
    final cell = geometry.square;
    canvas.drawRect(Offset.zero & size, Paint()..color = theme.seam);
    for (final square in Square.values) {
      final tile = RRect.fromRectAndRadius(geometry.rectOf(square).deflate(cell * .012), Radius.circular(cell * .035));
      final random = math.Random(square * 104729 + 11), base = _base(square);
      // Glaze pools in the middle and runs thin at the edges.
      canvas
        ..drawRRect(
          tile,
          Paint()
            ..shader = RadialGradient(
              center: Alignment(random.nextDouble() - .5, random.nextDouble() - .5),
              radius: .95,
              colors: [
                Color.lerp(base, _isLight(square) ? const Color(0xFFD8CFBC) : const Color(0xFF6283B5), .55)!,
                Color.lerp(base, const Color(0xFFFFFFFF), .10)!,
              ],
            ).createShader(tile.outerRect),
        )
        ..drawRRect(
          tile.deflate(cell * .008),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * .012
            ..color = const Color(0x40FFFFFF),
        );
    }
  }

  void _stone(Canvas canvas, Size size) {
    final cell = geometry.square, veins = Path(), pale = Path(), specks = <Offset>[];
    for (final square in Square.values) {
      final rect = geometry.rectOf(square), random = math.Random(square * 15485863 + 5);
      final tone = random.nextDouble() * .12 - .06;
      canvas.drawRect(
        rect,
        Paint()
          ..color = Color.lerp(
            _base(square),
            tone < 0 ? const Color(0xFF000000) : const Color(0xFFFFFFFF),
            tone.abs(),
          )!,
      );
      Offset inside() => rect.topLeft + Offset(random.nextDouble(), random.nextDouble()) * cell;
      for (var i = 0; i < 10; i++) {
        specks.add(inside());
      }
      for (final path in [if (random.nextInt(3) > 0) veins, if (random.nextBool()) pale]) {
        // A crack crosses the slab from one side to the opposite one, in a few crooked steps.
        final down = random.nextBool(), start = random.nextDouble(), end = random.nextDouble();
        for (var i = 0; i <= 4; i++) {
          final along = i / 4;
          final across = (start + (end - start) * along + (i % 4 == 0 ? 0 : random.nextDouble() - .5) * .14).clamp(
            0.0,
            1.0,
          );
          final p = rect.topLeft + (down ? Offset(across, along) : Offset(along, across)) * cell;
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
      }
    }
    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * width
      ..color = color;
    canvas
      ..drawPath(veins, stroke(const Color(0x26000000), .010))
      ..drawPath(pale, stroke(const Color(0x26FFFFFF), .014));
    for (final (i, point) in specks.indexed) {
      canvas.drawCircle(
        point,
        cell * (.006 + i % 3 * .003),
        Paint()..color = Color(i.isEven ? 0x1F000000 : 0x24FFFFFF),
      );
    }
    _seams(canvas, .018, .8);
  }

  void _seams(Canvas canvas, double width, double strength) {
    final paint = Paint()
      ..color = theme.seam.withValues(alpha: strength)
      ..strokeWidth = math.max(geometry.square * width, 1 / geometry.pixelRatio);
    for (var i = 1; i < 8; i++) {
      final edge = geometry.edge(i);
      canvas
        ..drawLine(Offset(edge, 0), Offset(edge, geometry.side), paint)
        ..drawLine(Offset(0, edge), Offset(geometry.side, edge), paint);
    }
  }

  void _coordinates(Canvas canvas) {
    final cell = geometry.square, white = geometry.orientation == Side.white;
    void write(String text, Square square, {required bool file}) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: font.copyWith(
            fontSize: cell * .175,
            height: 1,
            fontWeight: FontWeight.w700,
            color: _isLight(square)
                ? Color.lerp(theme.darkSquare, const Color(0xFF000000), .35)
                : Color.lerp(theme.lightSquare, const Color(0xFFFFFFFF), .55),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final rect = geometry.rectOf(square).deflate(cell * .035);
      painter
        ..paint(canvas, file ? rect.bottomRight - Offset(painter.width, painter.height) : rect.topLeft)
        ..dispose();
    }

    for (var i = 0; i < 8; i++) {
      write(File(i).name, Square.fromCoords(File(i), Rank(white ? 0 : 7)), file: true);
      write(Rank(i).name, Square.fromCoords(File(white ? 0 : 7), Rank(i)), file: false);
    }
  }

  @override
  bool shouldRepaint(SurfacePainter old) =>
      old.theme != theme || old.geometry != geometry || old.coordinates != coordinates || old.font != font;
}
