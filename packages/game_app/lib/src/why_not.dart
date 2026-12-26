import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

/// Why a move is not allowed. The words are in the texts; [Refusal] says which pieces they are about.
enum RefusalKind {
  /// Kings may never stand next to each other.
  kingsTouch,

  /// The king would stand where [Refusal.by] can take it.
  kingGuarded,

  /// The king is in check from [Refusal.by], and this move does not help.
  inCheck,

  /// Two pieces give check at once: only the king can move.
  doubleCheck,

  /// The piece stands between its king and [Refusal.by].
  pinned,

  /// One of the player's own pieces is on the square.
  ownPiece,

  /// Something stands in the way, on [Refusal.at].
  blocked,

  /// A pawn cannot take what is straight in front of it.
  pawnBlocked,

  /// A pawn goes diagonally only to take something.
  pawnDiagonal,

  /// Two squares are only for a pawn that has not moved yet.
  pawnTwice,

  /// Taking in passing is only possible right after the other pawn's double step.
  enPassantLate,

  /// The king or the rook has moved before.
  castlingGone,

  /// The corner is empty, or something else stands there.
  castlingNoRook,

  /// Something stands between king and rook, on [Refusal.at].
  castlingBlocked,

  /// No castling out of check from [Refusal.by].
  castlingInCheck,

  /// The king would pass [Refusal.at], which [Refusal.by] attacks.
  castlingThrough,

  /// The piece does not move like that at all.
  pattern,

  /// Every square the piece could go to is taken or guarded.
  stuck,
}

@immutable
class Refusal {
  const Refusal(this.kind, this.role, {this.by, this.byRole, this.at, this.target});
  final RefusalKind kind;

  /// The piece that cannot move.
  final Role role;

  /// The enemy piece that is the reason.
  final Square? by;
  final Role? byRole;

  /// The square in the way.
  final Square? at;

  /// What [by] points at: the king, or the square it would stand on.
  final Square? target;

  /// From the enemy piece to what it attacks. On the board this says more than words.
  BoardArrow? get arrow => by == null || target == null ? null : BoardArrow(by!, target!, ArrowKind.threat);

  @override
  bool operator ==(Object other) =>
      other is Refusal &&
      other.kind == kind &&
      other.role == role &&
      other.by == by &&
      other.byRole == byRole &&
      other.at == at &&
      other.target == target;
  @override
  int get hashCode => Object.hash(kind, role, by, byRole, at, target);
  @override
  String toString() => 'Refusal(${kind.name}, ${role.name}, by: ${by?.name}, at: ${at?.name}, target: ${target?.name})';
}

/// Why the piece on [from] cannot go to [to]. Null when it can, or when it is not a piece of the side to move.
Refusal? whyNot(Position p, Square from, Square to) {
  final piece = p.board.pieceAt(from);
  if (piece == null || piece.color != p.turn || from == to) return null;
  if (_allowed(p, from).has(to)) return null;
  final role = piece.role, own = p.board.bySide(p.turn);
  if (role == Role.king) {
    if (_castling(p, from, to) case final side?) return _whyNoCastling(p, from, side);
    // The rook is where some players put the king to castle.
    if (own.has(to)) return const Refusal(RefusalKind.ownPiece, Role.king);
    if (!kingAttacks(from).has(to)) return const Refusal(RefusalKind.pattern, Role.king);
    return _guarded(p, from, to);
  }
  if (own.has(to)) return Refusal(RefusalKind.ownPiece, role);
  return _wrongWay(p, piece, from, to) ?? _leavesCheck(p, piece, from, to);
}

/// Why the piece on [from] cannot move at all. Null when it can.
Refusal? whyStuck(Position p, Square from) {
  final piece = p.board.pieceAt(from);
  if (piece == null || piece.color != p.turn || _allowed(p, from).isNotEmpty) return null;
  for (final to in _ways(p, piece, from).squares) {
    if (piece.role == Role.king) return Refusal(RefusalKind.stuck, piece.role);
    if (_leavesCheck(p, piece, from, to) case final r?) return r;
  }
  return Refusal(RefusalKind.stuck, piece.role);
}

/// Where the piece on [from] may go, as a player sees it. [playerMoves] would work out every piece for this.
SquareSet _allowed(Position p, Square from) {
  final to = p.legalMovesOf(from), rooks = to.intersect(p.board.bySide(p.turn));
  return rooks.squares.fold(
    to.diff(rooks),
    (set, rook) => set.withSquare(kingCastlesTo(p.turn, rook > from ? CastlingSide.king : CastlingSide.queen)),
  );
}

/// Where a piece could go if its own king did not matter.
SquareSet _ways(Position p, Piece piece, Square from) {
  final free = SquareSet.full.diff(p.board.occupied), enemy = p.board.bySide(piece.color.opposite);
  if (piece.role != Role.pawn) return attacks(piece, from, p.board.occupied).diff(p.board.bySide(piece.color));
  final step = piece.color == Side.white ? 8 : -8, one = from + step;
  var set = pawnAttacks(piece.color, from).intersect(enemy);
  if (one >= 0 && one < 64 && free.has(Square(one))) {
    set = set.withSquare(Square(one));
    if (_first(piece, from) && free.has(Square(one + step))) set = set.withSquare(Square(one + step));
  }
  if (p.epSquare case final ep? when pawnAttacks(piece.color, from).has(ep)) set = set.withSquare(ep);
  return set;
}

bool _first(Piece pawn, Square from) => from.rank == (pawn.color == Side.white ? Rank.second : Rank.seventh);

/// The way this kind of piece moves, or something in its way.
Refusal? _wrongWay(Position p, Piece piece, Square from, Square to) {
  if (_ways(p, piece, from).has(to)) return null;
  final role = piece.role;
  if (role == Role.pawn) return _wrongPawnWay(p, piece, from, to);
  if (!attacks(piece, from, SquareSet.empty).has(to)) return Refusal(RefusalKind.pattern, role);
  return Refusal(RefusalKind.blocked, role, at: _nearest(between(from, to).intersect(p.board.occupied), from));
}

Refusal _wrongPawnWay(Position p, Piece pawn, Square from, Square to) {
  final forward = pawn.color == Side.white ? 1 : -1, rows = (to.rank - from.rank) * forward;
  if (to.file == from.file && (rows == 1 || rows == 2)) {
    if (rows == 2 && !_first(pawn, from)) return const Refusal(RefusalKind.pawnTwice, Role.pawn);
    final next = Square(from + 8 * forward);
    return Refusal(RefusalKind.pawnBlocked, Role.pawn, at: p.board.occupied.has(next) ? next : to);
  }
  if (pawnAttacks(pawn.color, from).has(to)) {
    final beside = p.board.pieceAt(Square.fromCoords(to.file, from.rank));
    final passing = from.rank == (pawn.color == Side.white ? Rank.fifth : Rank.fourth);
    final late = passing && beside == Piece(color: pawn.color.opposite, role: Role.pawn);
    return Refusal(late ? RefusalKind.enPassantLate : RefusalKind.pawnDiagonal, Role.pawn);
  }
  return const Refusal(RefusalKind.pattern, Role.pawn);
}

/// The move is right for the piece, but its king would be in check after it.
Refusal? _leavesCheck(Position p, Piece piece, Square from, Square to) {
  final king = p.board.kingOf(p.turn);
  if (king == null) return null;
  final now = _attackers(p.board, king, p.turn.opposite);
  if (now.moreThanOne) {
    final by = now.squares.first;
    return Refusal(RefusalKind.doubleCheck, piece.role, by: by, byRole: p.board.roleAt(by), target: king);
  }
  var after = p.board.removePieceAt(from).setPieceAt(to, piece);
  // The pawn taken in passing leaves the board as well, and that can open a row.
  if (piece.role == Role.pawn && to == p.epSquare) {
    after = after.removePieceAt(Square.fromCoords(to.file, from.rank));
  }
  final then = _attackers(after, king, p.turn.opposite);
  if (then.isEmpty) return null;
  final checker = now.squares.where(then.has).firstOrNull, by = checker ?? then.squares.first;
  return Refusal(
    checker == null ? RefusalKind.pinned : RefusalKind.inCheck,
    piece.role,
    by: by,
    byRole: p.board.roleAt(by),
    target: king,
  );
}

Refusal? _guarded(Position p, Square from, Square to) {
  final king = p.board.pieceAt(from)!, after = p.board.removePieceAt(from).setPieceAt(to, king);
  final all = _attackers(after, to, p.turn.opposite);
  if (all.isEmpty) return null;
  final other = p.board.kingOf(p.turn.opposite), touch = other != null && all.has(other);
  final by = touch ? other : all.squares.first;
  return Refusal(
    touch ? RefusalKind.kingsTouch : RefusalKind.kingGuarded,
    Role.king,
    by: by,
    byRole: p.board.roleAt(by),
    target: to,
  );
}

SquareSet _attackers(Board board, Square square, Side side) => board.attacksTo(square, side);

/// The side to which the player tries to castle: two squares with a king on its first square, or onto the rook.
CastlingSide? _castling(Position p, Square from, Square to) {
  final row = p.turn == Side.white ? Rank.first : Rank.eighth;
  if (from != Square.fromCoords(File.e, row) || to.rank != row) return null;
  final far = (to.file - from.file).abs(), rook = p.board.pieceAt(to) == Piece(color: p.turn, role: Role.rook);
  if (far != 2 && !(rook && far > 2)) return null;
  return to > from ? CastlingSide.king : CastlingSide.queen;
}

Refusal? _whyNoCastling(Position p, Square king, CastlingSide side) {
  const role = Role.king;
  final corner = Square.fromCoords(side == CastlingSide.king ? File.h : File.a, king.rank);
  final rook = p.board.pieceAt(corner) == Piece(color: p.turn, role: Role.rook);
  if (!rook) return const Refusal(RefusalKind.castlingNoRook, role);
  if (!p.castles.castlingRights.has(corner)) return const Refusal(RefusalKind.castlingGone, role);
  final between_ = between(king, corner).intersect(p.board.occupied);
  if (between_.isNotEmpty) return Refusal(RefusalKind.castlingBlocked, role, at: _nearest(between_, king));
  final enemy = p.turn.opposite, now = _attackers(p.board, king, enemy);
  if (now.isNotEmpty) {
    final by = now.squares.first;
    return Refusal(RefusalKind.castlingInCheck, role, by: by, byRole: p.board.roleAt(by), target: king);
  }
  final end = kingCastlesTo(p.turn, side), over = Square((king + end) ~/ 2), by = _attackers(p.board, over, enemy);
  if (by.isNotEmpty) {
    final one = by.squares.first;
    return Refusal(RefusalKind.castlingThrough, role, by: one, byRole: p.board.roleAt(one), at: over, target: over);
  }
  return _guarded(p, king, end);
}

Square _nearest(SquareSet set, Square to) {
  int far(Square s) =>
      (s.file - to.file).abs() > (s.rank - to.rank).abs() ? (s.file - to.file).abs() : (s.rank - to.rank).abs();
  return set.squares.reduce((a, b) => far(b) < far(a) ? b : a);
}
