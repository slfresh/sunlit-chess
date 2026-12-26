import 'package:dartchess/dartchess.dart';
import 'package:review_core/review_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  group('labelFor', () {
    test('limits', () {
      final labels = {
        0.0: MoveLabel.best,
        1.99: MoveLabel.best,
        2.0: MoveLabel.good,
        9.99: MoveLabel.good,
        10.0: MoveLabel.inaccuracy,
        19.99: MoveLabel.inaccuracy,
        20.0: MoveLabel.mistake,
        29.99: MoveLabel.mistake,
        30.0: MoveLabel.blunder,
        100.0: MoveLabel.blunder,
      };
      labels.forEach((lost, label) => expect(labelFor(lost), label, reason: '$lost'));
    });

    test('a label already shown survives noise on both sides of a limit', () {
      for (final lost in [17.5, 19.0, 20.0, 22.5]) {
        expect(labelFor(lost, previous: MoveLabel.inaccuracy), MoveLabel.inaccuracy, reason: '$lost');
        expect(labelFor(lost, previous: MoveLabel.mistake), MoveLabel.mistake, reason: '$lost');
      }
    });

    test('a clear change still changes the label', () {
      expect(labelFor(23, previous: MoveLabel.inaccuracy), MoveLabel.mistake);
      expect(labelFor(16.9, previous: MoveLabel.mistake), MoveLabel.inaccuracy);
      expect(labelFor(0, previous: MoveLabel.good), MoveLabel.best);
      expect(labelFor(0, previous: MoveLabel.blunder), MoveLabel.best);
      expect(labelFor(80, previous: MoveLabel.best), MoveLabel.blunder);
    });
  });

  group('one move', () {
    final open = Chess.initial;

    test("the engine's own move is best even when the second evaluation drops", () {
      final m = review(open, 'e4', cp(60), cp(-60), best: 'e4 e5');
      expect((m.label, m.winLost, m.accuracy), (MoveLabel.best, 0, 100));
      expect(m.winAfter, lessThan(m.winBefore));
    });

    test("Black's losses are measured from Black's side", () {
      final position = open.play(open.parseSan('e4')!);
      final worse = review(position, 'f6', cp(0), cp(300), best: 'e5 Nf3');
      expect(worse.side, Side.black);
      expect(worse.winBefore, 50);
      expect(worse.winAfter, closeTo(24.89, 0.01));
      expect(worse.label, MoveLabel.mistake);
      final better = review(position, 'f6', cp(0), cp(-300), best: 'e5 Nf3');
      expect((better.label, better.winLost), (MoveLabel.best, 0));
    });

    test('a slower mate is not a blunder, for either side', () {
      const kingAndQueens = '7k/8/8/8/8/8/2Q5/K2Q4';
      expect(review(fen('$kingAndQueens w - - 0 1'), 'Kb1', mate(1), mate(7), best: 'Qd8+').label, isNot(isBad));
      final black = fen('k2q4/2q5/8/8/8/8/8/7K b - - 0 1');
      expect(review(black, 'Kb8', mate(-1), mate(-7)).label, MoveLabel.best);
    });

    test('being mated sooner costs nothing when mate was coming anyway', () {
      expect(review(open, 'f3', mate(-9), mate(-2), best: 'e4').label, MoveLabel.best);
    });

    test('losing a mate depends on what is left', () {
      expect(review(open, 'e4', mate(3), cp(900), best: 'd4').label, MoveLabel.good);
      expect(review(open, 'e4', mate(3), cp(0), best: 'd4').label, MoveLabel.blunder);
      expect(review(open, 'e4', mate(3), mate(-3), best: 'd4').winLost, 100);
    });

    test('forced when there is one legal move, whatever the evaluations say', () {
      final cornered = fen('7k/8/8/8/8/8/r7/2r4K w - - 0 1');
      expect(() => review(cornered, 'Kg1', cp(0), cp(0)), throwsArgumentError);
      final oneWay = fen('6k1/8/8/8/8/8/r7/7K w - - 0 1');
      final m = review(oneWay, 'Kg1', cp(0), cp(-900));
      expect((m.label, m.winLost, m.accuracy), (MoveLabel.forced, 0, 100));
    });

    test('a promotion counts as four moves, so it is a choice', () {
      final position = fen('8/P7/8/8/8/1k6/2q5/K7 w - - 0 1');
      expect(position.legalMoves.values.fold(0, (n, s) => n + s.size), 1);
      expect(review(position, 'a8=N', cp(0), cp(-900), best: 'a8=Q').label, MoveLabel.blunder);
    });

    test('stalemate counts as half, without an evaluation', () {
      final m = review(fen('7k/8/5K2/8/8/8/8/6Q1 w - - 0 1'), 'Qg6', mate(2), null, best: 'Qg7#');
      expect((m.winAfter, m.label), (50, MoveLabel.blunder));
    });

    test('castling is recognised however the engine writes it', () {
      final position = fen('4k3/8/8/8/8/8/8/4K2R w K - 0 1');
      final m = reviewGame([
        ReviewPly(
          position: position,
          move: NormalMove.fromUci('e1h1'),
          best: NormalMove.fromUci('e1g1'),
          evalBefore: cp(500),
          evalAfter: cp(0),
        ),
      ]).moves.single;
      expect((m.label, m.playedBest), (MoveLabel.best, true));
    });

    test('wrong input is refused', () {
      ReviewPly bad({String move = 'e2e4', String? best, ReviewEval? after}) => ReviewPly(
        position: open,
        move: Move.parse(move)!,
        best: best == null ? null : Move.parse(best),
        evalBefore: cp(0),
        evalAfter: after,
      );
      expect(() => reviewGame([bad(move: 'e2e5', after: cp(0))]), throwsArgumentError);
      expect(() => reviewGame([bad(best: 'e2e5', after: cp(0))]), throwsArgumentError);
      expect(() => reviewGame([bad()]), throwsArgumentError);
      final pawn = ReviewPly(
        position: fen('8/P7/8/8/8/8/8/K6k w - - 0 1'),
        move: Move.parse('a7a8')!,
        evalBefore: cp(0),
        evalAfter: cp(0),
      );
      expect(() => reviewGame([pawn]), throwsArgumentError);
    });
  });

  group('whole game', () {
    // 1. f3 e5 2. g4 Qh4#
    final foolsMate = game(
      'f3 e5 g4 Qh4#',
      [cp(30), cp(-60), cp(-70), mate(-1), null],
      best: ['e4 e5', 'e5 e4', 'e4 Nf6', 'Qh4#'],
    );

    test('empty', () {
      final r = reviewGame([]);
      expect([...r.moves, ...r.graph, ...r.keyMoments()], isEmpty);
      expect((r.whiteAccuracy, r.blackAccuracy), (100, 100));
    });

    test('one move', () {
      final r = reviewGame(game('e4', [cp(30), cp(-70)], best: ['d4 d5']));
      expect(r.graph.map((p) => p.ply), [0, 1]);
      expect(r.whiteAccuracy, closeTo(r.moves.single.accuracy, 1e-9));
      expect(r.whiteAccuracy, lessThan(80));
      expect((r.blackAccuracy, r.movesOf(Side.black).length), (100, 0));
    });

    test('Black mates: labels, graph and accuracy', () {
      final r = reviewGame(foolsMate);
      expect(r.moves.map((m) => m.ply), [1, 2, 3, 4]);
      expect(r.moves.map((m) => m.label), [MoveLabel.good, MoveLabel.best, MoveLabel.blunder, MoveLabel.best]);
      expect(r.moves.last.winAfter, 100);
      expect(r.graph.map((p) => p.whiteWin.round()), [53, 44, 44, 0, 0]);
      expect(r.graph.last.eval, isNull);
      expect(r.blackAccuracy, 100);
      expect(r.whiteAccuracy, lessThan(50));
    });

    test('White mates', () {
      final r = reviewGame(
        game('e4 e5 Qh5 Ke7 Qxe5#', [cp(30), cp(30), cp(30), cp(-20), mate(1), null], best: ['', '', '', 'Nc6', '']),
      );
      expect(r.moves[3].label, MoveLabel.blunder);
      expect((r.moves.last.winAfter, r.graph.last.whiteWin, r.whiteAccuracy > 90), (100, 100, true));
    });

    test('a game that starts with Black to move', () {
      final r = reviewGame([ply(fen('4k3/8/8/8/8/8/4P3/4K3 b - - 0 1'), 'Kd7', cp(100), cp(500), best: 'Ke7 Kd2')]);
      expect(r.movesOf(Side.black).single.label, MoveLabel.mistake);
      expect(r.whiteAccuracy, 100);
      expect(r.blackAccuracy, lessThan(40));
    });

    test("the reply line comes from the next move's best line", () {
      final r = reviewGame(foolsMate);
      expect(r.moves[2].replyLine, line(foolsMate[3].position, 'Qh4#'));
      expect(r.moves.last.replyLine, isEmpty);
    });

    test('a second review keeps borderline labels, but not for a different game', () {
      // Losing 109 cp from equality costs just under 10 points, 112 cp just over.
      final first = reviewGame(game('e4', [cp(0), cp(-109)], best: ['d4 d5']));
      final second = game('e4', [cp(0), cp(-112)], best: ['d4 d5']);
      expect(first.moves.single.label, MoveLabel.good);
      expect(reviewGame(second).moves.single.label, MoveLabel.inaccuracy);
      expect(reviewGame(second, previous: first).moves.single.label, MoveLabel.good);
      final other = game('c4', [cp(0), cp(-112)], best: ['d4 d5']);
      expect(reviewGame(other, previous: first).moves.single.label, MoveLabel.inaccuracy);
    });

    test('key moments are the costliest, in game order, with a known better move', () {
      final r = reviewGame(
        game(
          'a3 a6 b3 b6 c3 c6 d3',
          [cp(0), cp(-300), cp(200), cp(-900), cp(-900), cp(-300), cp(-300), cp(-900)],
          best: ['e4', 'e5', 'e4', 'b6', 'e4', 'e5', ''],
        ),
      );
      expect(r.moves.map((m) => m.label.name), [
        'mistake', 'blunder', 'blunder', 'best', 'best', 'best', 'mistake', //
      ]);
      expect(r.keyMoments().map((m) => m.ply), [1, 2, 3]);
      expect(r.keyMoments(max: 2).map((m) => m.ply), [2, 3]);
      expect(r.keyMoments(side: Side.white).map((m) => m.ply), [1, 3]);
    });
  });
}

final isBad = anyOf(MoveLabel.inaccuracy, MoveLabel.mistake, MoveLabel.blunder);
