import 'package:review_core/review_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('win chance follows the published curve', () {
    expect(whiteWinPercent(cp(0)), 50);
    expect(whiteWinPercent(cp(100)), closeTo(59.10, 0.01));
    expect(whiteWinPercent(cp(-100)), closeTo(40.90, 0.01));
    expect(whiteWinPercent(cp(1000)), closeTo(97.54, 0.01));
  });

  test('win chance stops changing at 10 pawns', () {
    expect(whiteWinPercent(cp(4000)), whiteWinPercent(cp(1000)));
    expect(whiteWinPercent(cp(-4000)), whiteWinPercent(cp(-1000)));
  });

  test('a mate is certain however long it takes', () {
    expect([1, 25, -1, -25].map((n) => whiteWinPercent(mate(n))), [100, 100, 0, 0]);
    expect(whiteWinPercent(const ReviewEval(centipawns: -300, mateIn: 2)), 100);
  });

  test('evaluations that say nothing are refused', () {
    expect(() => whiteWinPercent(mate(0)), throwsArgumentError);
    expect(() => whiteWinPercent(const ReviewEval()), throwsArgumentError);
  });

  test('move accuracy follows the published curve and stays within 0 and 100', () {
    expect(moveAccuracy(60, 60), 100);
    expect(moveAccuracy(40, 70), 100);
    expect(moveAccuracy(60, 50), closeTo(63.58, 0.01));
    expect(moveAccuracy(100, 0), 0);
  });

  test('game accuracy averages the weighted and the harmonic mean', () {
    // Weighted (100 + 3 * 50) / 4 = 62.5, harmonic 2 / (1/100 + 1/50) = 66.67.
    expect(gameAccuracy([100, 50], [1, 3]), closeTo(64.583, 0.001));
    expect(gameAccuracy([], []), 100);
    expect(gameAccuracy([0, 100], [1, 1]), closeTo((50 + 2 / 1.01) / 2, 0.001));
    expect(() => gameAccuracy([100], []), throwsArgumentError);
  });

  test('sharp moments weigh more, within limits', () {
    expect(volatility([50, 50, 50, 50], 1), 1);
    expect(volatility([50, 54, 50, 54, 50], 2), closeTo(1.96, 0.01));
    expect(volatility([0, 100, 0, 100], 2), 10);
  });
}
