import 'package:dartchess/dartchess.dart';

/// Where each piece can go, as a player sees it: castling is the king moving two squares, not onto its own rook.
Map<Square, SquareSet> playerMoves(Position position) {
  final own = position.board.bySide(position.turn);
  return {
    for (final MapEntry(key: from, value: targets) in position.legalMoves.entries)
      if (targets.isNotEmpty)
        from: targets.squares.fold(
          SquareSet.empty,
          (set, to) => set.withSquare(
            own.has(to) ? kingCastlesTo(position.turn, to > from ? CastlingSide.king : CastlingSide.queen) : to,
          ),
        ),
  };
}

/// Where the king goes when it is put on its own rook to castle, if that is allowed. Some players castle like that.
Square? castlesOnto(Position position, Square from, Square to) =>
    position.board.roleAt(from) == Role.king &&
        position.board.bySide(position.turn).has(to) &&
        position.legalMovesOf(from).has(to)
    ? kingCastlesTo(position.turn, to > from ? CastlingSide.king : CastlingSide.queen)
    : null;

bool isPromotion(Position position, Square from, Square to) =>
    position.board.pawns.has(from) && SquareSet.backranks.has(to);

/// Where the player sees [move] end: a king that castles goes two squares, however the move is written.
Square playerTarget(Position position, NormalMove move) => position.board.bySide(position.turn).has(move.to)
    ? kingCastlesTo(position.turn, move.to > move.from ? CastlingSide.king : CastlingSide.queen)
    : move.to;

/// The same move, whichever way castling is written.
bool sameMove(Position position, NormalMove a, NormalMove b) =>
    a.from == b.from && a.promotion == b.promotion && playerTarget(position, a) == playerTarget(position, b);
