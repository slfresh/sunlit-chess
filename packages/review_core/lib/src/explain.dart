import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import 'material.dart';
import 'review.dart';

/// One short sentence about a move, for the player.
///
/// For a bad move it gives the reason only when that can be shown:
/// * a mate, from the engine's mate score or from the board;
/// * a piece, a promotion or material, when the engine's line really gains it, still has it once the captures at the
///   end of the line are settled, and the other line (best move against played move) does not gain it as well.
/// Otherwise the sentence only says how good the move was.
String explainMove(ReviewedMove m) {
  final after = m.position.playUnchecked(m.played);
  if (after.isCheckmate) return 'That is checkmate.';
  final best = m.best == null ? null : _san(m.position, m.best!);
  return switch (m.label) {
    MoveLabel.forced => 'This was the only legal move.',
    MoveLabel.book => 'This is a well-known opening move.',
    MoveLabel.best => m.playedBest ? 'This is the best move here.' : 'This is just about as good as the best move.',
    MoveLabel.good => best == null ? 'This is a good move.' : 'This is a good move, though $best was slightly better.',
    MoveLabel.inaccuracy => _reason(m, after, best) ?? _neutral('This is a small slip', best, 'better'),
    MoveLabel.mistake => _reason(m, after, best) ?? _neutral('This is a mistake', best, 'better'),
    MoveLabel.blunder => _reason(m, after, best) ?? _neutral('This is a serious mistake', best, 'much better'),
  };
}

String _neutral(String verdict, String? best, String better) =>
    best == null ? '$verdict.' : '$verdict; $best was $better.';

String? _reason(ReviewedMove m, Position after, String? best) {
  if (after.isStalemate) return 'This is stalemate, so the game ends in a draw.';
  if (after.isInsufficientMaterial) return 'Now neither side has enough pieces left to win.';

  final mover = m.side, opponent = m.side.opposite;
  final mateAllowed = _mateFor(opponent, m.evalAfter?.mateIn);
  if (mateAllowed != null) {
    return mateAllowed == 1
        ? 'This lets ${_name(opponent)} give checkmate on the next move.'
        : 'This lets ${_name(opponent)} force checkmate in $mateAllowed moves.';
  }
  final mateMissed = _mateFor(mover, m.evalBefore.mateIn);
  if (mateMissed != null && _mateFor(mover, m.evalAfter?.mateIn) == null) {
    if (best != null && m.position.playUnchecked(m.best!).isCheckmate) return '$best was checkmate.';
    final start = best == null ? '' : ', starting with $best';
    return '${_name(mover)} could have forced checkmate in $mateMissed ${mateMissed == 1 ? 'move' : 'moves'}$start.';
  }

  // Both lines need an answer in them, or they say nothing about what is won or lost.
  if (m.replyLine.isEmpty || m.bestLine.length < 2) return null;
  final playedLine = _Line(m.position, [m.played, ...m.replyLine]);
  final bestLine = _Line(m.position, m.bestLine);

  final lost = playedLine.prize(opponent, other: bestLine, seenAt: 1);
  if (lost != null) return 'This lets ${_name(opponent)} ${lost.now}.';
  final missed = bestLine.prize(mover, other: playedLine, seenAt: 0);
  if (missed != null) {
    final how = captureOf(m.position, m.best!) != null ? ' with $best' : ', starting with $best';
    return '${_name(mover)} could have ${missed.past}$how.';
  }
  return null;
}

/// The number of moves in which [side] mates, or null when it does not.
int? _mateFor(Side side, int? mateIn) {
  if (mateIn == null) return null;
  final own = side == Side.white ? mateIn : -mateIn;
  return own > 0 ? own : null;
}

String _name(Side side) => side == Side.white ? 'White' : 'Black';

String _san(Position position, Move move) => position.makeSanUnchecked(move).$2.replaceAll(RegExp(r'[+#]'), '');

typedef _Prize = ({String now, String past});

/// The first moves of an engine line, played out. The far end of a line is guesswork, so it is left out.
class _Line {
  _Line(Position start, List<Move> line) : moves = line.take(8).toList(), positions = [start] {
    for (final move in moves) {
      positions.add(positions.last.playUnchecked(move));
    }
  }

  final List<Move> moves;
  final List<Position> positions;

  /// The least and the most [side] can be said to gain here: with and without the captures still open at the end.
  (int, int) _gainFor(Side side) {
    final start = balance(positions.first, side);
    final now = balance(positions.last, side) - start, settled = settledBalance(positions.last, side) - start;
    return (math.min(now, settled), math.max(now, settled));
  }

  /// What [winner] gains in this line but not in [other]. The player is looking at position number [seenAt], so a
  /// square is named only when the piece already stands there.
  _Prize? prize(Side winner, {required _Line other, required int seenAt}) {
    final (gain, _) = _gainFor(winner);
    final (_, otherGain) = other._gainFor(winner);
    final proven = math.min(gain, gain - otherGain);
    if (proven < 1) return null;

    String? what;
    var bestWorth = 0;
    for (var i = 0; i + 1 < moves.length; i++) {
      if (positions[i].turn != winner) continue;
      final taken = captureOf(positions[i], moves[i]);
      if (taken == null) continue;
      final paid = _paidFor(i, taken.square);
      final worth = valueOf(taken.role) - paid.fold<int>(0, (sum, role) => sum + valueOf(role));
      // A pawn more or less does not change that a piece was won.
      final enough = proven >= (worth >= 3 ? worth - 1 : worth);
      if (paid.length > 1 || worth <= bestWorth || !enough) continue;
      bestWorth = worth;
      what = _piece(taken.role, taken.square, i, seenAt) + (paid.isEmpty ? '' : ' for a ${paid.first.name}');
    }
    if (what != null) return (now: 'win $what', past: 'won $what');
    if (proven < 2) return null;
    if (_promotes(winner)) return (now: 'promote a pawn', past: 'promoted a pawn');
    return (now: 'win material', past: 'won material');
  }

  /// What the winner gave on the same square: just before (this capture takes back) and just after (it is taken back).
  List<Role> _paidFor(int i, Square square) {
    final before = i > 0 ? captureOf(positions[i - 1], moves[i - 1]) : null;
    final after = captureOf(positions[i + 1], moves[i + 1]);
    return [
      if (before != null && moves[i - 1].to == square) before.role,
      if (after != null && after.square == moves[i].to) positions[i].board.roleAt((moves[i] as NormalMove).from)!,
    ];
  }

  String _piece(Role role, Square square, int i, int seenAt) {
    final piece = positions[i].board.pieceAt(square);
    final stoodThere = [for (var k = seenAt; k < i; k++) positions[k]].every((p) => p.board.pieceAt(square) == piece);
    if (stoodThere) return 'the ${role.name} on ${square.name}';
    return role == Role.queen ? 'the queen' : 'a ${role.name}';
  }

  bool _promotes(Side side) {
    for (var i = 0; i + 1 < moves.length; i++) {
      final move = moves[i];
      if (positions[i].turn != side || move is! NormalMove || move.promotion == null) continue;
      if (captureOf(positions[i + 1], moves[i + 1])?.square != move.to) return true;
    }
    return false;
  }
}
