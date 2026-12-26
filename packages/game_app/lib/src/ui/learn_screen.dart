import 'package:board_2d/board_2d.dart';
import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:material_ui/material_ui.dart';

import '../moves.dart';
import '../services.dart';
import '../text/texts.dart';
import 'widgets.dart';

/// The rules on a few small boards, for somebody who has never played.
class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key, required this.services});
  final AppServices services;

  /// What it is about, the position, the piece whose moves are shown, and a move to point at.
  static const _boards = [
    (HowTo.aim, '4R1k1/5ppp/8/8/8/8/5PPP/6K1 b - - 0 1', null, null),
    (HowTo.pawn, '4k3/8/8/8/8/3p1p2/4P3/4K3 w - - 0 1', Square.e2, null),
    (HowTo.knight, '4k3/8/8/8/3N4/8/8/4K3 w - - 0 1', Square.d4, null),
    (HowTo.bishop, '4k3/8/8/8/3B4/8/8/4K3 w - - 0 1', Square.d4, null),
    (HowTo.rook, '4k3/8/8/8/3R4/8/8/4K3 w - - 0 1', Square.d4, null),
    (HowTo.queen, '4k3/8/8/8/3Q4/8/8/4K3 w - - 0 1', Square.d4, null),
    (HowTo.king, '4k3/8/8/8/3K4/8/8/8 w - - 0 1', Square.d4, null),
    (HowTo.castling, '4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1', null, BoardArrow(Square.e1, Square.g1)),
    (HowTo.enPassant, '4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 2', null, BoardArrow(Square.e5, Square.d6)),
    (HowTo.draws, '7k/5Q2/6K1/8/8/8/8/8 b - - 0 1', null, null),
  ];

  /// The same with title and words.
  static List<(String, String, String, Square?, BoardArrow?)> get lessons => [
    for (final (part, fen, piece, arrow) in _boards) (texts.howToTitle(part), texts.howToText(part), fen, piece, arrow),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = board2DTheme(services.settings.value.look);
    return TextPage(
      title: texts.howToPlay,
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
