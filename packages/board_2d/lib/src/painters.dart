import 'dart:math' as math;

import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'geometry.dart';
import 'motion.dart';
import 'pieces.dart';
import 'theme.dart';

/// Everything the board points out, in plain values so that an equal set is never painted twice.
///
/// Each kind has its own shape as well as its own colour: a filled square for the last move, a frame for the selection,
/// a dot or ring for legal moves, corner wedges for check, and corner brackets for a hint.
@immutable
class Marks {
  const Marks({
    this.lastMove = SquareSet.empty,
    this.selected,
    this.moves = SquareSet.empty,
    this.captures = SquareSet.empty,
    this.check,
    this.hint,
  });

  factory Marks.of(BoardView view, {Square? dragged}) {
    final board = view.position.board, from = dragged ?? view.selected, last = view.lastMove;
    var moves = SquareSet.empty, captures = SquareSet.empty;
    final mover = from == null ? null : board.pieceAt(from);
    for (final square in (from == null || !view.showTargets ? SquareSet.empty : view.legalMoves[from] ?? SquareSet.empty).squares) {
      final enPassant = mover?.role == Role.pawn && square.file != from!.file;
      if (enPassant || board.sideAt(square) == mover?.color.opposite) {
        captures = captures.withSquare(square);
      } else {
        moves = moves.withSquare(square);
      }
    }
    return Marks(
      lastMove: last == null ? SquareSet.empty : SquareSet.fromSquares([last.from, landingSquare(view.position, last)]),
      selected: from,
      moves: moves,
      captures: captures,
      check: view.checkedKing,
      hint: view.hint,
    );
  }

  final SquareSet lastMove, moves, captures;
  final Square? selected, check, hint;

  @override
  bool operator ==(Object other) =>
      other is Marks &&
      other.lastMove == lastMove &&
      other.selected == selected &&
      other.moves == moves &&
      other.captures == captures &&
      other.check == check &&
      other.hint == hint;
  @override
  int get hashCode => Object.hash(lastMove, selected, moves, captures, check, hint);
}

/// Marks that lie on the squares, under the pieces.
class MarksPainter extends CustomPainter {
  MarksPainter({required this.marks, required this.theme, required this.geometry, required this.hovered})
    : super(repaint: hovered);
  final Marks marks;
  final BoardTheme2D theme;
  final BoardGeometry geometry;

  /// The legal square under a dragged piece.
  final ValueListenable<Square?> hovered;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = geometry.square;
    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * width
      ..color = color;
    void frame(Square square, Color color, double width) =>
        canvas.drawRect(geometry.rectOf(square).deflate(cell * width / 2), stroke(color, width));

    for (final square in marks.lastMove.squares) {
      canvas.drawRect(geometry.rectOf(square), Paint()..color = theme.lastMove.withValues(alpha: .72));
      frame(square, theme.mark.withValues(alpha: .5), .035);
    }
    if (marks.selected case final square?) {
      canvas.drawRect(geometry.rectOf(square), Paint()..color = theme.selection.withValues(alpha: .55));
      frame(square, theme.mark.withValues(alpha: .85), .075);
      canvas.drawRect(geometry.rectOf(square).deflate(cell * .085), stroke(theme.markEdge.withValues(alpha: .9), .02));
    }
    if (marks.check case final square?) _check(canvas, geometry.rectOf(square), cell);
    if (marks.hint case final square?) _hint(canvas, geometry.rectOf(square), cell, stroke);
    for (final square in marks.moves.squares) {
      final center = geometry.rectOf(square).center;
      canvas
        ..drawCircle(center, cell * .155, Paint()..color = theme.markEdge.withValues(alpha: .75))
        ..drawCircle(center, cell * .13, Paint()..color = theme.mark.withValues(alpha: .82));
    }
    for (final square in marks.captures.squares) {
      final center = geometry.rectOf(square).center;
      canvas
        ..drawCircle(center, cell * .435, stroke(theme.markEdge.withValues(alpha: .75), .115))
        ..drawCircle(center, cell * .435, stroke(theme.mark.withValues(alpha: .82), .07));
    }
    if (hovered.value case final square?) {
      canvas.drawRect(geometry.rectOf(square), Paint()..color = theme.selection.withValues(alpha: .7));
      frame(square, theme.markEdge, .1);
      frame(square, theme.mark, .06);
    }
  }

  void _check(Canvas canvas, Rect rect, double cell) {
    final glow = Rect.fromCircle(center: rect.center, radius: cell * .78);
    canvas
      ..drawOval(
        glow,
        Paint()
          ..shader = RadialGradient(
            colors: [theme.check, theme.check.withValues(alpha: .85), theme.check.withValues(alpha: 0)],
            stops: const [0, .45, 1],
          ).createShader(glow),
      )
      ..drawPath(
        _corners(rect, cell * .27, (path, corner, x, y) => path..addPolygon([corner, corner + x, corner + y], true)),
        Paint()..color = theme.check,
      )
      ..drawPath(
        _corners(rect, cell * .27, (path, corner, x, y) => path..addPolygon([corner + x, corner + y], false)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * .05
          ..color = theme.markEdge,
      );
  }

  void _hint(Canvas canvas, Rect rect, double cell, Paint Function(Color, double) stroke) {
    final brackets = _corners(
      rect.deflate(cell * .07),
      cell * .27,
      (path, corner, x, y) => path..addPolygon([corner + x, corner, corner + y], false),
    );
    canvas
      ..drawRect(rect, Paint()..color = theme.hint.withValues(alpha: .38))
      ..drawPath(brackets, stroke(theme.markEdge, .13)..strokeCap = StrokeCap.square)
      ..drawPath(brackets, stroke(theme.hint, .08)..strokeCap = StrokeCap.square);
  }

  static Path _corners(Rect rect, double length, void Function(Path, Offset corner, Offset x, Offset y) add) {
    final path = Path();
    for (final (corner, dx, dy) in [
      (rect.topLeft, 1.0, 1.0),
      (rect.topRight, -1.0, 1.0),
      (rect.bottomLeft, 1.0, -1.0),
      (rect.bottomRight, -1.0, -1.0),
    ]) {
      add(path, corner, Offset(dx * length, 0), Offset(0, dy * length));
    }
    return path;
  }

  @override
  bool shouldRepaint(MarksPainter old) =>
      old.marks != marks || old.theme != theme || old.geometry != geometry || old.hovered != hovered;
}

class PiecesPainter extends CustomPainter {
  PiecesPainter({
    required this.sprites,
    required this.progress,
    required this.art,
    required this.geometry,
    required this.dragged,
  }) : super(repaint: progress);
  final List<Sprite> sprites;
  final Animation<double> progress;
  final PieceArt? art;
  final BoardGeometry geometry;

  /// Its piece is in the player's hand, so only a faint one stays behind.
  final Square? dragged;

  @override
  void paint(Canvas canvas, Size size) {
    final art = this.art, t = progress.value;
    if (art == null) return;
    for (final sprite in sprites) {
      final center = geometry.centerOf(sprite.cell(t)), scale = sprite.scale(t);
      final opacity = dragged != null && sprite.square == dragged ? .3 : sprite.opacity(t);
      void draw(Piece piece, double alpha) => _fade(
        canvas,
        Rect.fromCircle(center: center, radius: geometry.square * scale),
        alpha,
        () => art.paint(canvas, piece, center, geometry.square * scale),
      );
      if (sprite.was case final was?) draw(was, opacity * (1 - sprite.promoted(t)));
      draw(sprite.piece, opacity * sprite.promoted(t));
    }
  }

  static void _fade(Canvas canvas, Rect bounds, double alpha, VoidCallback draw) {
    if (alpha <= 0) return;
    if (alpha >= 1) return draw();
    canvas.saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
    draw();
    canvas.restore();
  }

  @override
  bool shouldRepaint(PiecesPainter old) =>
      old.sprites != sprites || old.art != art || old.geometry != geometry || old.dragged != dragged;
}

class ArrowsPainter extends CustomPainter {
  const ArrowsPainter({required this.arrows, required this.theme, required this.geometry});
  final List<BoardArrow> arrows;
  final BoardTheme2D theme;
  final BoardGeometry geometry;

  @override
  void paint(Canvas canvas, Size size) {
    for (final arrow in arrows) {
      if (arrow.from != arrow.to) _arrow(canvas, arrow);
    }
  }

  /// The best move is solid, the move played is hollow, and a threat is broken into pieces.
  void _arrow(Canvas canvas, BoardArrow arrow) {
    final cell = geometry.square;
    final a = geometry.rectOf(arrow.from).center, b = geometry.rectOf(arrow.to).center;
    final length = (b - a).distance, start = cell * .3, tip = length - cell * .08, neck = tip - cell * .36;
    final half = cell * .085, wing = cell * .23, path = Path();
    if (arrow.kind == ArrowKind.threat) {
      final head = neck - cell * .07, count = math.max(1, ((head - start) / (cell * .27)).round());
      final step = (head - start) / count;
      for (var i = 0; i < count; i++) {
        path.addRect(Rect.fromLTRB(start + step * i, -half, start + step * (i + .68), half));
      }
      path.addPolygon([Offset(neck, -wing), Offset(tip, 0), Offset(neck, wing)], true);
    } else {
      path.addPolygon([
        Offset(start, -half),
        Offset(neck, -half),
        Offset(neck, -wing),
        Offset(tip, 0),
        Offset(neck, wing),
        Offset(neck, half),
        Offset(start, half),
      ], true);
    }
    final color = switch (arrow.kind) {
      ArrowKind.best => theme.bestArrow,
      ArrowKind.played => theme.playedArrow,
      ArrowKind.threat => theme.threatArrow,
    };
    Paint outline(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = cell * width
      ..color = color;
    canvas
      ..save()
      ..translate(a.dx, a.dy)
      ..rotate((b - a).direction)
      ..drawPath(path, outline(theme.markEdge.withValues(alpha: .9), arrow.kind == ArrowKind.played ? .11 : .07));
    if (arrow.kind == ArrowKind.played) {
      canvas
        ..drawPath(path, Paint()..color = theme.markEdge.withValues(alpha: .55))
        ..drawPath(path, outline(color, .055));
    } else {
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: .92));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ArrowsPainter old) =>
      !listEquals(old.arrows, arrows) || old.theme != theme || old.geometry != geometry;
}

/// The piece in the player's hand, above everything and free to leave the board.
class LiftedPainter extends CustomPainter {
  LiftedPainter({
    required this.piece,
    required this.center,
    required this.scale,
    required this.art,
    required this.square,
  }) : super(repaint: center);
  final Piece piece;
  final ValueListenable<Offset> center;
  final double scale, square;
  final PieceArt art;

  @override
  void paint(Canvas canvas, Size size) {
    final size = square * scale, shadow = center.value + Offset(size * .06, size * .47);
    final oval = Rect.fromCenter(center: shadow, width: size * .85, height: size * .26);
    canvas.drawOval(
      oval,
      Paint()
        ..shader = const RadialGradient(colors: [Color(0x66000000), Color(0x00000000)])
            .createShader(Rect.fromCircle(center: shadow, radius: size * .42)),
    );
    art.paint(canvas, piece, center.value, size);
  }

  @override
  bool shouldRepaint(LiftedPainter old) =>
      old.piece != piece || old.center != center || old.scale != scale || old.art != art || old.square != square;
}
