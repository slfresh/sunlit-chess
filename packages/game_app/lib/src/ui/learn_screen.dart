import 'package:board_2d/board_2d.dart';
import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:material_ui/material_ui.dart';

import '../moves.dart';
import '../services.dart';
import 'widgets.dart';

/// The rules on a few small boards, for somebody who has never played.
class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key, required this.services});
  final AppServices services;

  /// Title, words, position, the piece whose moves are shown, and a move to point at.
  static const lessons = [
    (
      'The aim',
      'Attack the king so that it cannot escape. That is checkmate, and it ends the game. '
          'Here the rook attacks along the top row and every way out is blocked.',
      '4R1k1/5ppp/8/8/8/8/5PPP/6K1 b - - 0 1',
      null,
      null,
    ),
    (
      'Pawn',
      'Moves one square forward, or two from its first square. It takes diagonally. '
          'On the last row it becomes any piece you choose, usually a queen.',
      '4k3/8/8/8/8/3p1p2/4P3/4K3 w - - 0 1',
      Square.e2,
      null,
    ),
    (
      'Knight',
      'Jumps in an L: two squares one way and one to the side. It is the only piece that jumps over others.',
      '4k3/8/8/8/3N4/8/8/4K3 w - - 0 1',
      Square.d4,
      null,
    ),
    ('Bishop', 'Moves diagonally, as far as it likes.', '4k3/8/8/8/3B4/8/8/4K3 w - - 0 1', Square.d4, null),
    ('Rook', 'Moves in straight lines, as far as it likes.', '4k3/8/8/8/3R4/8/8/4K3 w - - 0 1', Square.d4, null),
    (
      'Queen',
      'Moves like a rook and a bishop together. It is your strongest piece.',
      '4k3/8/8/8/3Q4/8/8/4K3 w - - 0 1',
      Square.d4,
      null,
    ),
    (
      'King',
      'Moves one square in any direction, but never to an attacked square. Keep it safe.',
      '4k3/8/8/8/3K4/8/8/8 w - - 0 1',
      Square.d4,
      null,
    ),
    (
      'Castling',
      'Once in a game the king moves two squares towards a rook, and the rook jumps to its other side. '
          'Neither may have moved before, nothing may stand between them, and the king may not be in check, '
          'pass through check, or end in check.',
      '4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1',
      null,
      BoardArrow(Square.e1, Square.g1),
    ),
    (
      'En passant',
      'When a pawn moves two squares and lands beside yours, you may take it as if it had moved only one. '
          'You can do this only on the very next move.',
      '4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 2',
      null,
      BoardArrow(Square.e5, Square.d6),
    ),
    (
      'Draws',
      'Nobody wins when a player who is not in check has no legal move (stalemate, shown here), when too few pieces '
          'are left, when the same position comes three times, or after fifty moves without a capture or pawn move.',
      '7k/5Q2/6K1/8/8/8/8/8 b - - 0 1',
      null,
      null,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = board2DTheme(services.settings.value.look);
    return TextPage(
      title: 'How to play',
      children: [
        for (final (title, words, fen, piece, arrow) in lessons) ...[
          SectionTitle(title),
          Text(words, style: const TextStyle(fontSize: 17)),
          const SizedBox(height: 10),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              // The words say it all; sixty-four squares for each lesson would bury a screen reader.
              child: ExcludeSemantics(
                child: IgnorePointer(
                  child: Board2D(view: _view(fen, piece, arrow), theme: theme, coordinates: false),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  static BoardView _view(String fen, Square? piece, BoardArrow? arrow) {
    final p = Chess.fromSetup(Setup.parseFen(fen));
    return BoardView(
      position: p,
      selected: piece,
      legalMoves: piece == null ? const {} : playerMoves(p),
      arrows: [?arrow],
      animate: false,
    );
  }
}
