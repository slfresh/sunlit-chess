import 'package:dartchess/dartchess.dart';

/// Why a game ended.
enum GameEnd {
  checkmate,
  stalemate,
  resignation,
  timeout,

  /// Time ran out, but the other side could never have given mate.
  timeoutDraw,
  agreement,
  threefold,
  fivefold,
  fiftyMoves,
  seventyFiveMoves,
  insufficientMaterial,
  abandoned;

  /// The rules end the game by themselves; nobody has to claim or agree.
  bool get isAutomatic => switch (this) {
    checkmate || stalemate || fivefold || seventyFiveMoves || insufficientMaterial => true,
    _ => false,
  };
}

class GameResult {
  const GameResult({required this.winner, required this.end});
  const GameResult.draw(this.end) : winner = null;

  /// Null for a draw.
  final Side? winner;
  final GameEnd end;

  @override
  bool operator ==(Object other) => other is GameResult && other.winner == winner && other.end == end;
  @override
  int get hashCode => Object.hash(winner, end);
  @override
  String toString() => winner == null ? 'draw by ${end.name}' : '${winner!.name} wins by ${end.name}';
}

/// A move the rules do not allow, or any move after the game is over.
class IllegalMove implements Exception {
  const IllegalMove(this.move, this.message);
  final Move move;
  final String message;
  @override
  String toString() => 'IllegalMove: ${move.uci}. $message';
}

/// A saved game, a PGN or a FEN that cannot be read.
class InvalidGameData extends FormatException {
  const InvalidGameData(super.message);
  @override
  String toString() => 'InvalidGameData: $message';
}
