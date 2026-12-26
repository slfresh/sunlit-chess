import 'dart:io' as io;

import 'package:board_2d/board_2d.dart';
import 'package:board_2d/src/motion.dart';
import 'package:board_2d/src/painters.dart';
import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A game played move by move, as the app would do it.
class TestGame {
  TestGame([String? fen]) : positions = [fen == null ? Chess.initial : Chess.fromSetup(Setup.parseFen(fen))];
  final List<Position> positions;
  final List<NormalMove> moves = [];

  Position get position => positions.last;

  void play(String uci) {
    final move = NormalMove.fromUci(uci);
    positions.add(position.play(move));
    moves.add(move);
  }

  void playAll(String ucis) => ucis.split(' ').forEach(play);

  BoardView view({int? ply, Side orientation = Side.white, Square? selected, bool animate = true}) {
    final at = ply ?? moves.length;
    return BoardView(
      position: positions[at],
      orientation: orientation,
      legalMoves: legal(positions[at]),
      lastMove: at == 0 ? null : moves[at - 1],
      selected: selected,
      animate: animate,
    );
  }
}

Map<Square, SquareSet> legal(Position position) => {
  for (final MapEntry(:key, :value) in makeLegalMoves(position).entries) key: SquareSet.fromSquares(value),
};

const boardSize = 400.0;

Widget frame(Widget board, {bool still = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: still),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: SizedBox.square(dimension: boardSize, child: board),
    ),
  ),
);

/// The middle of a square on screen.
Offset at(WidgetTester tester, String square, {Side orientation = Side.white}) {
  final s = Square.fromName(square), cell = boardSize / 8;
  final column = orientation == Side.white ? s.file : 7 - s.file, row = orientation == Side.white ? 7 - s.rank : s.rank;
  return tester.getTopLeft(find.byType(Board2D)) + Offset(column + .5, row + .5) * cell;
}

P painter<P extends CustomPainter>(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.descendant(of: find.byType(Board2D), matching: find.byType(CustomPaint)))
    .map((paint) => paint.painter)
    .whereType<P>()
    .single;

/// Where each piece is drawn right now, such as `{'white king': Offset(4, 7)}` in cells from a8.
List<({String name, Offset cell, double opacity})> drawn(WidgetTester tester) {
  final pieces = painter<PiecesPainter>(tester), t = pieces.progress.value;
  return [for (final s in pieces.sprites) (name: _name(s, t), cell: s.cell(t), opacity: s.opacity(t))];
}

String _name(Sprite sprite, double t) {
  final piece = sprite.promoted(t) < .5 ? sprite.was! : sprite.piece;
  return '${piece.color.name} ${piece.role.name}';
}

/// The cells where a piece of this name is drawn.
List<Offset> cellsOf(WidgetTester tester, String name) => [
  for (final piece in drawn(tester))
    if (piece.name == name) piece.cell,
];

Offset cell(String square) {
  final s = Square.fromName(square);
  return Offset(s.file.toDouble(), 7.0 - s.rank);
}

Future<void> loadFont() async {
  final file = io.File('${io.Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/roboto-bold.ttf');
  await (FontLoader('Roboto')..addFont(file.readAsBytes().then((b) => b.buffer.asByteData()))).load();
}
