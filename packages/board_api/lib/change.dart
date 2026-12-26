/// Works out which pieces slide, vanish and appear between two positions.
library;

import 'package:dartchess/dartchess.dart';

class Slide {
  const Slide(this.from, this.to, {this.becomes});
  final Square from, to;

  /// The piece it turns into on landing, for promotions.
  final Piece? becomes;
}

class BoardChange {
  const BoardChange({required this.slides, required this.removed, required this.added});

  /// The first slide is the move itself when there is one.
  final List<Slide> slides;
  final List<Square> removed;
  final List<Square> added;
  bool get isEmpty => slides.isEmpty && removed.isEmpty && added.isEmpty;
}

/// Where the king or piece really ends up: dartchess writes castling as "king takes own rook".
Square landingSquare(Board before, NormalMove move) {
  final piece = before.pieceAt(move.from), other = before.pieceAt(move.to);
  if (piece?.role != Role.king || other?.role != Role.rook || other?.color != piece?.color) return move.to;
  return Square.fromCoords(move.to.file > move.from.file ? File.g : File.c, move.from.rank);
}

BoardChange planChange(Board before, Board after, [NormalMove? lastMove]) {
  final gone = <Square, Piece>{}, came = <Square, Piece>{};
  for (final s in Square.values) {
    final a = before.pieceAt(s), b = after.pieceAt(s);
    if (a == b) continue;
    if (a != null) gone[s] = a;
    if (b != null) came[s] = b;
  }
  final slides = <Slide>[];
  void slide(Square from, Square to, {Piece? becomes}) {
    slides.add(Slide(from, to, becomes: becomes));
    gone.remove(from);
    came.remove(to);
  }

  if (lastMove != null && gone.containsKey(lastMove.from)) {
    final to = landingSquare(before, lastMove), piece = gone[lastMove.from], result = came[to];
    if (result != null && result == piece) {
      slide(lastMove.from, to);
    } else if (result != null && piece!.role == Role.pawn && lastMove.promotion == result.role) {
      slide(lastMove.from, to, becomes: result);
    }
  }
  while (true) {
    (Square, Square)? best;
    var shortest = 1000;
    for (final MapEntry(key: to, value: piece) in came.entries) {
      for (final MapEntry(key: from, value: other) in gone.entries) {
        if (piece != other) continue;
        final x = to.file - from.file, y = to.rank - from.rank, d = x * x + y * y;
        if (d < shortest) {
          shortest = d;
          best = (from, to);
        }
      }
    }
    if (best == null) break;
    slide(best.$1, best.$2);
  }
  return BoardChange(slides: slides, removed: gone.keys.toList(), added: came.keys.toList());
}
