import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

import 'formulas.dart';

/// [book] is part of the shared contract but is never given here, because there is no opening data yet.
enum MoveLabel { best, good, inaccuracy, mistake, blunder, forced, book }

/// One move of the game with what the engine said about it.
class ReviewPly {
  const ReviewPly({
    required this.position,
    required this.move,
    required this.evalBefore,
    this.evalAfter,
    this.best,
    this.bestLine = const [],
    this.replyLine = const [],
    this.legalMoves,
  });

  /// The position before [move].
  final Position position;
  final Move move;
  final ReviewEval evalBefore;

  /// May be left out only when [move] ends the game on the board (checkmate, stalemate, too little material).
  /// It is ignored then, because the board already says who won.
  final ReviewEval? evalAfter;

  /// The engine's move in [position]. The first move of [bestLine] is used when this is left out.
  final Move? best;

  /// The engine's line from [position], starting with [best].
  final List<Move> bestLine;

  /// The engine's line after [move]. [reviewGame] takes it from the next ply when this is empty, so it is only worth
  /// giving for the last move.
  final List<Move> replyLine;

  /// Number of legal moves in [position]. Counted from the position when left out.
  final int? legalMoves;
}

class ReviewedMove {
  const ReviewedMove({
    required this.ply,
    required this.label,
    required this.winBefore,
    required this.winAfter,
    required this.winLost,
    required this.accuracy,
    required this.best,
    required this.bestLine,
    required this.replyLine,
    required this.position,
    required this.played,
    required this.evalBefore,
    required this.evalAfter,
  });

  /// 1 for the first move, so this move leads to `ChessGame.positionAt(ply)`.
  final int ply;
  final MoveLabel label;

  /// Win chances from the mover's side, 0 to 100, straight from the evaluations.
  final double winBefore, winAfter;

  /// Win chance this move gave away, 0 to 100. Always 0 for the engine's own move and for a forced move.
  final double winLost;

  /// 0 to 100.
  final double accuracy;
  final Move? best;
  final List<Move> bestLine;

  /// The engine's line after the played move, or empty when unknown.
  final List<Move> replyLine;

  /// The position before the move.
  final Position position;
  final Move played;
  final ReviewEval evalBefore;

  /// Null when the move ended the game on the board.
  final ReviewEval? evalAfter;

  Side get side => position.turn;
  bool get playedBest => played == best;
}

/// One point of the evaluation graph.
class GraphPoint {
  const GraphPoint({required this.ply, required this.whiteWin, this.eval});

  /// 0 is the starting position.
  final int ply;

  /// White's chance of winning, 0 to 100.
  final double whiteWin;

  /// Null when the game ended on the board here.
  final ReviewEval? eval;
}

class GameReview {
  const GameReview({
    required this.moves,
    required this.whiteAccuracy,
    required this.blackAccuracy,
    required this.graph,
  });

  final List<ReviewedMove> moves;

  /// 0 to 100. A side that never moved has 100, so check [movesOf] before showing it.
  final double whiteAccuracy, blackAccuracy;

  /// The starting position and then one point for each move. Empty for an empty game.
  final List<GraphPoint> graph;

  Iterable<ReviewedMove> movesOf(Side side) => moves.where((m) => m.side == side);

  /// The moves most worth a second try, in game order: the [max] costliest mistakes and blunders whose better move is
  /// known. Only [side]'s moves when it is given.
  List<ReviewedMove> keyMoments({Side? side, int max = 5}) {
    final found = [
      for (final m in moves)
        if ((m.label == MoveLabel.mistake || m.label == MoveLabel.blunder) &&
            m.best != null &&
            (side == null || m.side == side))
          m,
    ]..sort((a, b) => b.winLost.compareTo(a.winLost));
    return found.take(max).toList()..sort((a, b) => a.ply.compareTo(b.ply));
  }
}

/// Win chance lost (percentage points) at which each label starts, and how far past that line a new result must be
/// before it changes a label the player has already seen.
const _steps = [
  (from: 2.0, margin: 1.0, label: MoveLabel.good),
  (from: 10.0, margin: 3.0, label: MoveLabel.inaccuracy),
  (from: 20.0, margin: 3.0, label: MoveLabel.mistake),
  (from: 30.0, margin: 3.0, label: MoveLabel.blunder),
];

/// The label for a move that gave away [winLost] percentage points.
///
/// How labels stay steady when the engine's numbers wobble a little:
/// * The engine's own move loses nothing, whatever the two evaluations say, and nor does a forced move.
/// * Under 2 points counts as best. Win chances barely move in decided games, and all mates count the same.
/// * Any fixed limit can still be crossed by a tiny change. So when a game is reviewed again, for example with a deeper
///   search, pass the label already shown as [previous]. It stays until the loss is clearly past the limit: by 3
///   points, or by 1 point for the limit between best and good.
///
/// Two separate reviews that do not know about each other can still differ for a move right at a limit.
MoveLabel labelFor(double winLost, {MoveLabel? previous}) {
  final previousStep = previous == MoveLabel.best ? -1 : _steps.indexWhere((s) => s.label == previous);
  final known = previous == MoveLabel.best || previousStep >= 0;
  var label = MoveLabel.best;
  for (final (i, step) in _steps.indexed) {
    final shift = !known ? 0 : (previousStep >= i ? -step.margin : step.margin);
    if (winLost >= step.from + shift) label = step.label;
  }
  return label;
}

/// Reviews a whole game. [plies] must be in game order.
///
/// Give the [previous] review of the same game to keep its labels steady, see [labelFor].
/// Throws an [ArgumentError] for an illegal played or best move, or for a missing evaluation.
GameReview reviewGame(List<ReviewPly> plies, {GameReview? previous}) {
  if (plies.isEmpty) return const GameReview(moves: [], whiteAccuracy: 100, blackAccuracy: 100, graph: []);

  final moves = <ReviewedMove>[];
  final graph = [GraphPoint(ply: 0, whiteWin: whiteWinPercent(plies.first.evalBefore), eval: plies.first.evalBefore)];
  for (final (i, ply) in plies.indexed) {
    final old = previous != null && i < previous.moves.length ? previous.moves[i] : null;
    final (move, point) = _reviewPly(i + 1, ply, i + 1 < plies.length ? plies[i + 1] : null, old);
    moves.add(move);
    graph.add(point);
  }

  final wins = [for (final p in graph) p.whiteWin];
  double accuracyOf(Side side) {
    final own = moves.where((m) => m.side == side);
    return gameAccuracy([for (final m in own) m.accuracy], [for (final m in own) volatility(wins, m.ply)]);
  }

  return GameReview(
    moves: List.unmodifiable(moves),
    whiteAccuracy: accuracyOf(Side.white),
    blackAccuracy: accuracyOf(Side.black),
    graph: List.unmodifiable(graph),
  );
}

(ReviewedMove, GraphPoint) _reviewPly(int number, ReviewPly ply, ReviewPly? next, ReviewedMove? old) {
  final position = ply.position;
  final played = _checked(position, ply.move, 'played', number);
  final after = position.playUnchecked(played);

  final given = ply.best ?? ply.bestLine.firstOrNull;
  final best = given == null ? null : _checked(position, given, 'best', number);
  var bestLine = _legalPart(position, ply.bestLine);
  if (best != null && bestLine.firstOrNull != best) bestLine = [best];

  var replyLine = ply.replyLine;
  if (replyLine.isEmpty && next != null && next.position.fen == after.fen) {
    replyLine = next.bestLine.isEmpty && next.best != null ? [next.best!] : next.bestLine;
  }

  final ended = after.outcome;
  final evalAfter = ended != null ? null : ply.evalAfter;
  if (ended == null && evalAfter == null) throw ArgumentError('Ply $number has no evaluation after the move');

  final whiteBefore = whiteWinPercent(ply.evalBefore);
  final whiteAfter = ended != null ? _finalWhiteWin(ended) : whiteWinPercent(evalAfter!);
  final white = position.turn == Side.white;
  final winBefore = white ? whiteBefore : 100 - whiteBefore;
  final winAfter = white ? whiteAfter : 100 - whiteAfter;

  final forced = (ply.legalMoves ?? _countLegalMoves(position)) == 1;
  final winLost = forced || played == best ? 0.0 : math.max(0.0, winBefore - winAfter);
  final sameMove = old != null && old.played == played && old.position.fen == position.fen;

  final reviewed = ReviewedMove(
    ply: number,
    label: forced
        ? MoveLabel.forced
        : played == best
        ? MoveLabel.best
        : labelFor(winLost, previous: sameMove ? old.label : null),
    winBefore: winBefore,
    winAfter: winAfter,
    winLost: winLost,
    accuracy: moveAccuracy(winLost, 0),
    best: best,
    bestLine: List.unmodifiable(bestLine),
    replyLine: List.unmodifiable(_legalPart(after, replyLine)),
    position: position,
    played: played,
    evalBefore: ply.evalBefore,
    evalAfter: evalAfter,
  );
  return (reviewed, GraphPoint(ply: number, whiteWin: whiteAfter, eval: evalAfter));
}

double _finalWhiteWin(Outcome outcome) => switch (outcome.winner) {
  Side.white => 100,
  Side.black => 0,
  null => 50,
};

/// [move] with castling written as king takes rook, so that equal moves compare as equal.
Move _checked(Position position, Move move, String what, int number) {
  if (!_isPlayable(position, move)) {
    throw ArgumentError('The $what move ${move.uci} of ply $number is not legal in ${position.fen}');
  }
  return position.normalizeMove(move);
}

/// dartchess accepts a pawn reaching the last rank without a promotion; chess does not.
bool _isPlayable(Position position, Move move) =>
    position.isLegal(move) &&
    !(move is NormalMove &&
        move.promotion == null &&
        position.board.pawns.has(move.from) &&
        SquareSet.backranks.has(move.to));

/// Engine lines can end in stale moves, so everything from the first illegal move on is dropped.
List<Move> _legalPart(Position position, List<Move> line) {
  final legal = <Move>[];
  for (final move in line) {
    if (!_isPlayable(position, move)) break;
    legal.add(position.normalizeMove(move));
    position = position.playUnchecked(move);
  }
  return legal;
}

int _countLegalMoves(Position position) {
  var count = 0;
  position.legalMoves.forEach((from, targets) {
    final promotions = position.board.pawns.has(from) ? (targets & SquareSet.backranks).size : 0;
    count += targets.size + 3 * promotions;
  });
  return count;
}
