import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import 'material.dart';
import 'review.dart';
import 'words.dart';

/// One short sentence about a move, for the player.
///
/// For a bad move it gives the reason only when that can be shown:
/// * a mate, from the engine's mate score or from the board;
/// * a piece, a promotion or material, when the engine's line really gains it, still has it once the captures at the
///   end of the line are settled, and the other line (best move against played move) does not gain it as well.
/// Otherwise the sentence only says how good the move was.
///
/// The language is that of [words]; [showMove] turns a move into the piece letters of that language.
String explainMove(
  ReviewedMove m, {
  ReviewWords words = const EnglishReviewWords(),
  String Function(String san) showMove = _asWritten,
}) {
  final after = m.position.playUnchecked(m.played);
  if (after.isCheckmate) return words.thatIsCheckmate;
  final best = m.best == null ? null : showMove(_san(m.position, m.best!));
  return switch (m.label) {
    MoveLabel.forced => words.onlyLegalMove,
    MoveLabel.book => words.knownOpeningMove,
    MoveLabel.best => m.playedBest ? words.bestMoveHere : words.asGoodAsBest,
    MoveLabel.good => words.goodMove(better: best),
    MoveLabel.inaccuracy ||
    MoveLabel.mistake ||
    MoveLabel.blunder => _reason(m, after, best, words) ?? words.badMove(m.label, better: best),
  };
}

String _asWritten(String san) => san;

String? _reason(ReviewedMove m, Position after, String? best, ReviewWords words) {
  if (after.isStalemate) return words.endsInStalemate;
  if (after.isInsufficientMaterial) return words.nobodyCanWin;

  final mover = m.side, opponent = m.side.opposite;
  final mateAllowed = _mateFor(opponent, m.evalAfter?.mateIn);
  if (mateAllowed != null) return words.letsMate(opponent, mateAllowed);
  final mateMissed = _mateFor(mover, m.evalBefore.mateIn);
  if (mateMissed != null && _mateFor(mover, m.evalAfter?.mateIn) == null) {
    if (best != null && m.position.playUnchecked(m.best!).isCheckmate) return words.wasCheckmate(best);
    return words.couldHaveMated(mover, mateMissed, first: best);
  }

  // Both lines need an answer in them, or they say nothing about what is won or lost.
  if (m.replyLine.isEmpty || m.bestLine.length < 2) return null;
  final playedLine = _Line(m.position, [m.played, ...m.replyLine]);
  final bestLine = _Line(m.position, m.bestLine);

  final lost = playedLine.prize(opponent, other: bestLine, seenAt: 1);
  if (lost != null) return words.letsWin(opponent, lost);
  final missed = bestLine.prize(mover, other: playedLine, seenAt: 0);
  if (missed == null) return null;
  return words.couldHaveWon(mover, missed, best: best!, takes: captureOf(m.position, m.best!) != null);
}

/// The number of moves in which [side] mates, or null when it does not.
int? _mateFor(Side side, int? mateIn) {
  if (mateIn == null) return null;
  final own = side == Side.white ? mateIn : -mateIn;
  return own > 0 ? own : null;
}

String _san(Position position, Move move) => position.makeSanUnchecked(move).$2.replaceAll(RegExp(r'[+#]'), '');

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
  Prize? prize(Side winner, {required _Line other, required int seenAt}) {
    final (gain, _) = _gainFor(winner);
    final (_, otherGain) = other._gainFor(winner);
    final proven = math.min(gain, gain - otherGain);
    if (proven < 1) return null;

    Prize? what;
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
      what = PieceWon(taken.role, square: _standsOn(taken.square, i, seenAt), paid: paid.firstOrNull);
    }
    if (what != null) return what;
    if (proven < 2) return null;
    return _promotes(winner) ? const PawnPromoted() : const MaterialWon();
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

  /// [square], if what stands on it in position number [i] was there all the time since [seenAt].
  Square? _standsOn(Square square, int i, int seenAt) {
    final piece = positions[i].board.pieceAt(square);
    final stoodThere = [for (var k = seenAt; k < i; k++) positions[k]].every((p) => p.board.pieceAt(square) == piece);
    return stoodThere ? square : null;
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
