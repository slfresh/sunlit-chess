import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:review_core/review_core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  String explain(String position, String played, ReviewEval before, ReviewEval? after, {String best = ''}) =>
      explainMove(review(fen(position), played, before, after, best: best));

  group('mates and draws', () {
    test('a mate allowed, on the next move or later', () {
      final g = game('f3 e5 g4', [cp(0), cp(-60), cp(-60), mate(-1)], best: ['e4', 'e5', 'e4 d5']);
      expect(explainMove(reviewGame(g).moves[2]), 'This lets Black give checkmate on the next move.');
      expect(
        explain('4k3/8/8/8/8/8/4P3/4K3 b - - 0 1', 'Kd8', cp(0), mate(5), best: 'Kd7'),
        'This lets White force checkmate in 5 moves.',
      );
    });

    test('a mate missed', () {
      const backRank = '6k1/5ppp/8/8/8/8/8/K3R3 w - - 0 1';
      expect(explain(backRank, 'Kb1', mate(1), cp(0), best: 'Re8#'), 'Re8 would have been checkmate.');
      expect(
        explain(backRank, 'Kb1', mate(4), cp(0), best: 'Kb2 h6'),
        'White could have forced checkmate in 4 moves, starting with Kb2.',
      );
    });

    test('the move that ends the game', () {
      expect(explain('6k1/5ppp/8/8/8/8/8/K3R3 w - - 0 1', 'Re8#', mate(1), null), 'That is checkmate.');
      expect(
        explain('7k/8/5K2/8/8/8/8/6Q1 w - - 0 1', 'Qg6', mate(2), null, best: 'Qg7#'),
        'This is stalemate, so the game ends in a draw.',
      );
      expect(
        explain('k7/4P3/8/8/8/8/8/K7 w - - 0 1', 'e8=B', cp(900), null, best: 'e8=Q+'),
        'Now neither side has enough pieces left to win.',
      );
    });
  });

  group('material lost', () {
    const queenAndKnight = '4k3/8/5n2/8/8/8/4P3/3QK3 w - - 0 1';

    test('names the piece and square', () {
      expect(
        explain(queenAndKnight, 'Qd5 Nxd5 e4 Nf6', cp(600), cp(-300), best: 'Qd4 Kf7 e4'),
        'This lets Black win the queen on d5.',
      );
    });

    test("works for Black's mistakes", () {
      expect(
        explain('3qk3/4p3/8/8/8/5N2/8/4K3 b - - 0 1', 'Qd4 Nxd4 e5 Nf3', cp(-600), cp(300), best: 'Qd5 Kf2 e5'),
        'This lets White win the queen on d4.',
      );
    });

    test('says what was given for it', () {
      expect(
        explain('4k3/8/4p3/3r4/8/8/4P3/3QK3 w - - 0 1', 'Qxd5 exd5 Kd2 Kd7', cp(300), cp(-100), best: 'Qa4+ Kf7 e4'),
        'This lets Black win the queen on d5 for a rook.',
      );
    });

    test('does not name a square the piece has yet to reach', () {
      expect(
        explain(queenAndKnight, 'Qd6 Ne4 Qd5 Nf6 e4 Nxd5 exd5 Kd7', cp(600), cp(-300), best: 'Qd4 Kf7 e4'),
        'This lets Black win the queen for a knight.',
      );
    });

    test('en passant names the square of the pawn', () {
      expect(
        explain('4k3/8/8/8/3p4/8/4P3/4K3 w - - 0 1', 'e4 dxe3 Kf1 Ke7', cp(0), cp(-500), best: 'Kd2 Ke7 Kd3'),
        'This lets Black win the pawn on e4.',
      );
    });

    test('a promotion', () {
      expect(
        explain('4k3/8/8/8/8/2K5/p7/8 w - - 0 1', 'Kd3 a1=Q Ke3 Qb2', cp(0), cp(-900), best: 'Kb2 Kd7 Kxa2'),
        'This lets Black promote a pawn.',
      );
    });

    test('stays neutral when the best line loses it too', () {
      expect(
        explain(queenAndKnight, 'Qd5 Nxd5 e4 Nf6', cp(0), cp(-300), best: 'Qd7+ Nxd7 e4 Nf6'),
        'This is a mistake; Qd7 was better.',
      );
    });

    test('stays neutral when the line stops in the middle of a trade', () {
      const trade = '4k3/8/4p3/3n4/8/2N5/1P6/4K3 w - - 0 1';
      expect(explain(trade, 'Kf2 Nxc3', cp(0), cp(-300), best: 'Ke2 Kd7'), 'This is a mistake; Ke2 was better.');
    });

    test('stays neutral when a capture is only possible after the line, not part of it', () {
      const hanging = '4k3/8/8/3n4/8/2N5/1P6/4K3 w - - 0 1';
      expect(explain(hanging, 'Kf2 Nxc3', cp(0), cp(-300), best: 'Ke2 Kd7'), 'This is a mistake; Ke2 was better.');
    });

    test('stays neutral for an even trade or without lines', () {
      const trade = '4k3/8/8/3n4/8/2N5/1P6/4K3 w - - 0 1';
      expect(
        explain(trade, 'Kf2 Nxc3 bxc3 Kd7', cp(0), cp(-300), best: 'Ke2 Kd7 Kd3'),
        'This is a mistake; Ke2 was better.',
      );
      expect(explain(trade, 'Kf2', cp(0), cp(-300)), 'This is a mistake.');
      expect(explain(trade, 'Kf2', cp(0), cp(-150), best: 'Ke2 Kd7'), 'This is a small slip; Ke2 was better.');
    });
  });

  group('material missed', () {
    test('by a direct capture', () {
      expect(
        explain('4k3/8/8/3q4/8/2N5/4P3/4K3 w - - 0 1', 'Kf2 Qd6 e4', cp(400), cp(-400), best: 'Nxd5 Kd7 e4'),
        'White could have won the queen on d5 with Nxd5.',
      );
    });

    test('by a fork first', () {
      expect(
        explain('r3k3/8/8/3N4/8/8/4P3/4K3 w - - 0 1', 'Kf2 Rb8 e4', cp(400), cp(-200), best: 'Nc7+ Kd7 Nxa8 Kc8'),
        'White could have won the rook on a8, starting with Nc7.',
      );
    });
  });

  test('moves that were fine', () {
    final open = Chess.initial;
    expect(explainMove(review(open, 'e4', cp(30), cp(30), best: 'e4 e5')), 'This is the best move here.');
    expect(
      explainMove(review(open, 'd4', cp(30), cp(25), best: 'e4 e5')),
      'This is just about as good as the best move.',
    );
    expect(
      explainMove(review(open, 'd4', cp(30), cp(-20), best: 'e4 e5')),
      'This is a good move, though e4 was slightly better.',
    );
    expect(explain('6k1/8/8/8/8/8/r7/7K w - - 0 1', 'Kg1', cp(0), cp(0)), 'This was the only legal move.');
  });

  test('random games: every sentence is well formed and names a piece that is really there', () {
    final random = Random(7);
    var named = 0;
    for (var g = 0; g < 60; g++) {
      final plies = <ReviewPly>[];
      Position position = Chess.initial;
      while (!position.isGameOver && plies.length < 80) {
        final best = _randomLine(position, 6, random);
        final move = _randomLine(position, 1, random).single;
        plies.add(
          ReviewPly(
            position: position,
            move: move,
            bestLine: best,
            evalBefore: cp(position.turn == Side.white ? 300 : -300),
            evalAfter: cp(position.turn == Side.white ? -300 : 300),
          ),
        );
        position = position.play(move);
      }
      for (final m in reviewGame(plies).moves) {
        final sentence = explainMove(m);
        expect(sentence, matches(RegExp(r'^[A-Z][^.]*\.$')));
        final claim = RegExp(r'^(This lets|White could|Black could).* the (\w+) on ([a-h][1-8])').firstMatch(sentence);
        if (claim == null) continue;
        named++;
        final lost = claim[1] == 'This lets';
        final seen = lost ? m.position.play(m.played) : m.position;
        final piece = seen.board.pieceAt(Square.fromName(claim[3]!));
        expect((piece?.role.name, piece?.color), (claim[2], lost ? m.side : m.side.opposite), reason: sentence);
      }
    }
    expect(named, greaterThan(50));
  });
}

List<Move> _randomLine(Position position, int length, Random random) {
  final moves = <Move>[];
  while (moves.length < length && !position.isGameOver) {
    final all = [
      for (final MapEntry(key: from, value: targets) in position.legalMoves.entries)
        for (final to in targets.squares)
          NormalMove(
            from: from,
            to: to,
            promotion: position.board.pawns.has(from) && SquareSet.backranks.has(to) ? Role.queen : null,
          ),
    ];
    // Captures are likelier, so that material really changes hands.
    final captures = all.where((m) => position.board.occupied.has(m.to)).toList();
    final from = captures.isNotEmpty && random.nextInt(3) > 0 ? captures : all;
    moves.add(from[random.nextInt(from.length)]);
    position = position.play(moves.last);
  }
  return moves;
}
