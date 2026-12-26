/// What every board shows and reports. A board never decides what is legal: it gets the legal moves and reports
/// which one the player chose.
library;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';

/// One picture of the game. Give a board a new one and it animates from the old to the new.
@immutable
class BoardView {
  const BoardView({
    required this.position,
    this.orientation = Side.white,
    this.legalMoves = const {},
    this.lastMove,
    this.selected,
    this.hint,
    this.arrows = const [],
    this.animate = true,
    this.showTargets = true,
    this.start,
  });

  final Position position;

  /// The side at the bottom of the screen.
  final Side orientation;

  /// Where each piece may go. Empty when it is not the player's turn, so nothing can be moved.
  final Map<Square, SquareSet> legalMoves;
  final NormalMove? lastMove;
  final Square? selected;

  /// A square to draw attention to, for hints and puzzles.
  final Square? hint;
  final List<BoardArrow> arrows;

  /// Turn off to jump straight to the position, such as when opening a saved game.
  final bool animate;

  /// Whether the board draws [targets]. Taps work the same without the marks.
  final bool showTargets;

  /// The board the game began with, when that was not the usual first position. The 3D board puts every piece that is
  /// missing since then on the table as captured. Give the shown board itself to have no captured pieces at all.
  final Board? start;

  SquareSet get targets => selected == null ? SquareSet.empty : legalMoves[selected] ?? SquareSet.empty;
  Square? get checkedKing => position.isCheck ? position.board.kingOf(position.turn) : null;
}

enum ArrowKind { best, played, threat }

@immutable
class BoardArrow {
  const BoardArrow(this.from, this.to, [this.kind = ArrowKind.best]);
  final Square from, to;
  final ArrowKind kind;
  @override
  bool operator ==(Object other) => other is BoardArrow && other.from == from && other.to == to && other.kind == kind;
  @override
  int get hashCode => Object.hash(from, to, kind);
}

/// Reported when a moving piece touches the board, for sound and vibration exactly on contact.
@immutable
class BoardLanding {
  const BoardLanding({required this.move, required this.capture, required this.check});
  final NormalMove move;
  final bool capture, check;
}

typedef SquareTapped = void Function(Square? square);

/// The player dragged a piece. Only reported for moves in [BoardView.legalMoves].
typedef MoveDragged = void Function(Square from, Square to);
typedef PieceLanded = void Function(BoardLanding landing);

/// Which square a tap means. A piece in front may hide what stands behind it, so whatever the player can do wins:
/// first a legal move of the selected piece, then a piece that can move, and only then what the finger touched.
Square? resolveTap({required BoardView view, required Square? piece, required Square? ground}) {
  final targets = view.targets;
  if (piece != null && targets.has(piece)) return piece;
  if (ground != null && targets.has(ground)) return ground;
  bool canMove(Square? s) => view.legalMoves[s]?.isNotEmpty ?? false;
  if (!canMove(piece) && canMove(ground)) return ground;
  return piece ?? ground;
}

/// "White knight on f3", for screen readers.
String describeSquare(Position position, Square square) {
  final piece = position.board.pieceAt(square);
  if (piece == null) return '${square.name}, empty';
  return '${square.name}, ${piece.color == Side.white ? 'white' : 'black'} ${piece.role.name}';
}

/// The 64 labelled squares that make both boards usable with TalkBack. [rectOf] gives each square's place on screen.
class BoardSemantics extends StatelessWidget {
  const BoardSemantics({super.key, required this.view, required this.rectOf, required this.onTap});
  final BoardView view;
  final Rect Function(Square square) rectOf;
  final SquareTapped onTap;

  String? _hint(Square square) {
    final words = [
      if (view.targets.has(square)) 'Move here' else if (view.checkedKing == square) 'In check',
      if (view.hint == square || view.arrows.any((a) => a.kind == ArrowKind.best && a.from == square))
        'Suggested piece'
      else if (view.arrows.any((a) => a.kind == ArrowKind.best && a.to == square))
        'Suggested square',
    ];
    return words.isEmpty ? null : words.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final order = [
      for (var row = 7; row >= 0; row--)
        for (var column = 0; column < 8; column++)
          view.orientation == Side.white
              ? Square.fromCoords(File(column), Rank(row))
              : Square.fromCoords(File(7 - column), Rank(7 - row)),
    ];
    // No IgnorePointer: it would also block a screen reader's taps. These boxes let touches through by themselves.
    return Stack(
      children: [
        for (final square in order)
          Positioned.fromRect(
            rect: rectOf(square),
            child: Semantics(
              container: true,
              button: true,
              selected: view.selected == square,
              label: describeSquare(view.position, square),
              hint: _hint(square),
              onTap: () => onTap(square),
              child: const SizedBox.expand(),
            ),
          ),
      ],
    );
  }
}
