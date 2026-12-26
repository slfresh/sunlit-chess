import 'dart:math' as math;

/// An engine evaluation, always from White's side. Same meaning as `Evaluation` in chess_engine.
class ReviewEval {
  /// Give exactly one of the two. If both are given, the mate counts.
  const ReviewEval({this.centipawns, this.mateIn});
  const ReviewEval.cp(int this.centipawns) : mateIn = null;
  const ReviewEval.mate(int this.mateIn) : centipawns = null;

  final int? centipawns;

  /// Moves until mate. Positive when White mates, negative when Black does.
  final int? mateIn;

  @override
  bool operator ==(Object other) => other is ReviewEval && other.centipawns == centipawns && other.mateIn == mateIn;

  @override
  int get hashCode => Object.hash(centipawns, mateIn);

  @override
  String toString() => mateIn != null ? 'mate $mateIn' : '$centipawns cp';
}

/// White's chance of winning, 0 to 100. A forced mate counts as certain, however long it takes.
double whiteWinPercent(ReviewEval eval) {
  final mate = eval.mateIn;
  if (mate != null) {
    if (mate == 0) throw ArgumentError('mate 0 does not say who won; it only makes sense when the game is over');
    return mate > 0 ? 100 : 0;
  }
  final cp = eval.centipawns ?? (throw ArgumentError('An evaluation needs centipawns or a mate'));
  return 50 + 50 * (2 / (1 + math.exp(-0.00368208 * cp.clamp(-1000, 1000))) - 1);
}

/// How close one move came to the best one, 0 to 100. Both win chances are from the mover's side.
double moveAccuracy(double winBefore, double winAfter) {
  if (winAfter >= winBefore) return 100;
  return (103.1668 * math.exp(-0.04354 * (winBefore - winAfter)) - 3.1669).clamp(0, 100).toDouble();
}

/// Accuracy over many moves: the average of a volatility-weighted mean and a harmonic mean.
///
/// The weighted mean lets sharp moments count more than quiet ones. The harmonic mean pulls the result towards the
/// worst moves. A single accuracy counts as at least 1 there, which avoids dividing by zero.
/// Returns 100 when there are no moves.
double gameAccuracy(List<double> accuracies, List<double> weights) {
  if (accuracies.length != weights.length) throw ArgumentError('Every accuracy needs one weight');
  if (accuracies.isEmpty) return 100;
  var weighted = 0.0, weightSum = 0.0, inverseSum = 0.0;
  for (var i = 0; i < accuracies.length; i++) {
    weighted += accuracies[i] * weights[i];
    weightSum += weights[i];
    inverseSum += 1 / math.max(accuracies[i], 1);
  }
  return (weighted / weightSum + accuracies.length / inverseSum) / 2;
}

/// How much the win chance swings around the move that led to [index]: the standard deviation of the win chances from
/// two plies before to two plies after, kept between 1 and 10 so that no move is ignored and none dominates.
///
/// The published description names the idea but not these numbers, so the window and limits are our own choice.
double volatility(List<double> winPercents, int index) {
  final window = winPercents.sublist(math.max(0, index - 2), math.min(winPercents.length, index + 3));
  final mean = window.reduce((a, b) => a + b) / window.length;
  final variance = window.map((w) => (w - mean) * (w - mean)).reduce((a, b) => a + b) / window.length;
  return math.sqrt(variance).clamp(1, 10).toDouble();
}
