import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';

/// Where squares are on screen. A "cell" is a place on the board counted in squares from White's top left corner
/// (a8 is 0,0), so it stays the same when the board is turned around.
@immutable
class BoardGeometry {
  const BoardGeometry({required this.side, required this.orientation, this.pixelRatio = 1});

  final double side, pixelRatio;
  final Side orientation;

  double get square => side / 8;
  bool get _flipped => orientation == Side.black;

  static Offset cellOf(Square square) => Offset(square.file.toDouble(), 7.0 - square.rank);

  Offset centerOf(Offset cell) =>
      Offset(_flipped ? 7.5 - cell.dx : cell.dx + .5, _flipped ? 7.5 - cell.dy : cell.dy + .5) * square;

  Offset cellAt(Offset center) {
    final p = center / square;
    return _flipped ? Offset(7.5 - p.dx, 7.5 - p.dy) : Offset(p.dx - .5, p.dy - .5);
  }

  /// The square's rectangle, snapped to whole pixels so that edges stay sharp at any size.
  Rect rectOf(Square square) {
    final column = _flipped ? 7 - square.file : square.file;
    final row = _flipped ? square.rank : 7 - square.rank;
    return Rect.fromLTRB(edge(column), edge(row), edge(column + 1), edge(row + 1));
  }

  /// The line before column or row [i], counted on screen.
  double edge(int i) => (i * square * pixelRatio).roundToDouble() / pixelRatio;

  Square? squareAt(Offset point) {
    if (point.dx < 0 || point.dy < 0 || point.dx >= side || point.dy >= side) return null;
    final column = point.dx ~/ square, row = point.dy ~/ square;
    return Square.fromCoords(File(_flipped ? 7 - column : column), Rank(_flipped ? row : 7 - row));
  }

  @override
  bool operator ==(Object other) =>
      other is BoardGeometry &&
      other.side == side &&
      other.orientation == orientation &&
      other.pixelRatio == pixelRatio;
  @override
  int get hashCode => Object.hash(side, orientation, pixelRatio);
}
