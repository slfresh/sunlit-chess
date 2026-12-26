import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/animation.dart';

import 'geometry.dart';

/// One piece on its way from the old position to the new. Places are cells, see [BoardGeometry].
class Sprite {
  Sprite({
    required this.piece,
    required this.square,
    required this.from,
    required this.to,
    this.was,
    this.appears = false,
    this.scaleFrom = 1,
  });

  Sprite.still(this.piece, Square this.square)
    : from = BoardGeometry.cellOf(square),
      to = BoardGeometry.cellOf(square),
      was = null,
      appears = false,
      scaleFrom = 1;

  final Piece piece;

  /// What it was before a promotion, or before taking one back.
  final Piece? was;

  /// Where it ends up. Null when it is captured.
  final Square? square;
  final Offset from, to;
  final bool appears;
  final double scaleFrom;

  bool get moves => from != to || scaleFrom != 1;
  bool get changes => moves || was != null || appears || square == null;

  Offset cell(double t) => t >= 1 ? to : Offset.lerp(from, to, Curves.easeInOutCubic.transform(t))!;

  /// A travelling piece rises a little, and is back down when it lands.
  double scale(double t) =>
      moves && t < 1 ? scaleFrom + (1 - scaleFrom) * Curves.easeOut.transform(t) + .08 * math.sin(math.pi * t) : 1;

  /// A captured piece stays until the other one reaches it.
  double opacity(double t) => square == null
      ? 1 - _late(t)
      : appears
      ? t
      : 1;

  /// How far a promotion has got: 0 is still the old piece.
  double promoted(double t) => was == null ? 1 : _late(t);

  static double _late(double t) => ((t - .7) / .3).clamp(0, 1);
}

Map<Square, Piece> piecesOf(Position position) => {
  for (final (square, piece) in position.board.pieces) square: Piece(color: piece.color, role: piece.role),
};

/// Decides which piece became which. [now] is what is on screen, [t] how far its last change had got.
///
/// Pieces that did not move stay. The rest pair up with the nearest of their own kind, which also covers castling,
/// taking back and jumps of many moves. A pawn left over becomes the new piece of its side, or the other way when going back.
List<Sprite> planMotion(List<Sprite> now, double t, Map<Square, Piece> next) {
  final free = [
    for (final s in now)
      if (s.square != null) s,
  ];
  final open = Map.of(next);
  final result = <Sprite>[];

  void match(Sprite old, Square square) {
    free.remove(old);
    final piece = open.remove(square)!;
    result.add(
      Sprite(
        piece: piece,
        was: piece == old.piece ? null : old.piece,
        square: square,
        from: old.cell(t),
        to: BoardGeometry.cellOf(square),
        scaleFrom: t < 1 ? old.scale(t) : 1,
      ),
    );
  }

  void matchNearest(bool Function(Sprite old, Square square, Piece piece) fits) {
    final pairs = [
      for (final old in free)
        for (final MapEntry(:key, :value) in open.entries)
          if (fits(old, key, value))
            (old, key, (BoardGeometry.cellOf(old.square!) - BoardGeometry.cellOf(key)).distance),
    ]..sort((a, b) => a.$3.compareTo(b.$3));
    for (final (old, square, _) in pairs) {
      if (free.contains(old) && open.containsKey(square)) match(old, square);
    }
  }

  for (final old in free.toList()) {
    if (open[old.square] == old.piece) match(old, old.square!);
  }
  matchNearest(
    (old, square, piece) => piece == old.piece && (piece.role != Role.bishop || _shade(old.square!) == _shade(square)),
  );
  matchNearest(
    (old, square, piece) =>
        piece.color == old.piece.color && (piece.role == Role.pawn) != (old.piece.role == Role.pawn),
  );
  return [
    for (final old in free)
      Sprite(piece: old.piece, square: null, from: old.cell(t), to: BoardGeometry.cellOf(old.square!)),
    for (final MapEntry(:key, :value) in open.entries)
      Sprite(piece: value, square: key, from: BoardGeometry.cellOf(key), to: BoardGeometry.cellOf(key), appears: true),
    ...result,
  ];
}

int _shade(Square square) => (square.file + square.rank) % 2;

/// Where the king really ends when castling is written as king takes rook, and otherwise simply [NormalMove.to].
Square landingSquare(Position after, NormalMove move) {
  final king = after.board.kingOf(after.turn.opposite);
  final castled =
      king != null &&
      move.from.file == 4 &&
      king.rank == move.from.rank &&
      move.to.rank == king.rank &&
      (move.to.file == 0 && king.file == 2 || move.to.file == 7 && king.file == 6) &&
      after.board.pieceAt(move.to) == null;
  return castled ? king : move.to;
}
