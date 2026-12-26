import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

int valueOf(Role role) => switch (role) {
  Role.pawn => 1,
  Role.knight || Role.bishop => 3,
  Role.rook => 5,
  Role.queen => 9,
  Role.king => 0,
};

/// [side]'s material minus the other side's.
int balance(Position position, Side side) {
  var total = 0;
  for (final (_, piece) in position.board.pieces) {
    total += piece.color == side ? valueOf(piece.role) : -valueOf(piece.role);
  }
  return total;
}

/// [balance] after the side to move has made its best series of captures on one square, if that gains anything.
/// Stops a line that ends in the middle of a trade from looking like a win.
int settledBalance(Position position, Side side) {
  final mover = position.turn;
  var gain = 0;
  for (final target in position.board.bySide(mover.opposite).squares) {
    gain = math.max(gain, _exchangeGain(position, target));
  }
  return balance(position, side) + (side == mover ? gain : -gain);
}

int _exchangeGain(Position position, Square target) {
  final mover = position.turn;
  final attackers =
      position.board.attacksTo(target, mover).squares.where((s) => position.legalMovesOf(s).has(target)).toList()
        ..sort((a, b) => _cost(position, a).compareTo(_cost(position, b)));
  if (attackers.isEmpty) return 0;
  final from = attackers.first;
  final promotes = position.board.pawns.has(from) && SquareSet.backranks.has(target);
  final next = position.playUnchecked(NormalMove(from: from, to: target, promotion: promotes ? Role.queen : null));
  return math.max(0, balance(next, mover) - balance(position, mover) - _exchangeGain(next, target));
}

int _cost(Position position, Square square) {
  final role = position.board.roleAt(square)!;
  return role == Role.king ? 100 : valueOf(role);
}

/// The piece a move takes and where it stood, or null.
({Square square, Role role})? captureOf(Position position, Move move) {
  if (move is! NormalMove) return null;
  final board = position.board;
  final target = board.pieceAt(move.to);
  if (target != null) return target.color == position.turn ? null : (square: move.to, role: target.role);
  if (board.pawns.has(move.from) && move.from.file != move.to.file) {
    return (square: Square.fromCoords(move.to.file, move.from.rank), role: Role.pawn);
  }
  return null;
}
