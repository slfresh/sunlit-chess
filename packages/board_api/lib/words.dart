/// What boards and pieces are called for screen readers.
library;

import 'package:dartchess/dartchess.dart';

abstract interface class BoardWords {
  /// "White knight", for a picture of a piece on its own.
  String pieceName(Piece piece);

  /// "f3, white knight", or that the square is empty.
  String squareName(Square square, Piece? piece);

  /// What a square means to the player right now. Null when nothing is said about it.
  ///
  /// [target]: the selected piece can go there. [check]: the king on it is in check. [suggested]: the hint is about
  /// the piece on it, or about where that piece should go.
  String? squareHint({required bool target, required bool check, Suggested? suggested});
}

enum Suggested { piece, square }

/// The words that every board uses. The app sets them together with its own texts.
BoardWords boardWords = const EnglishBoardWords();

mixin class EnglishBoardWords implements BoardWords {
  const EnglishBoardWords();

  @override
  String pieceName(Piece piece) => '${piece.color == Side.white ? 'White' : 'Black'} ${piece.role.name}';

  @override
  String squareName(Square square, Piece? piece) => piece == null
      ? '${square.name}, empty'
      : '${square.name}, ${piece.color == Side.white ? 'white' : 'black'} ${piece.role.name}';

  @override
  String? squareHint({required bool target, required bool check, Suggested? suggested}) {
    final all = [
      if (target) 'Move here' else if (check) 'In check',
      if (suggested == Suggested.piece) 'Suggested piece' else if (suggested == Suggested.square) 'Suggested square',
    ];
    return all.isEmpty ? null : all.join(', ');
  }
}
