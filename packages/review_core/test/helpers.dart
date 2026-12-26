import 'package:dartchess/dartchess.dart';
import 'package:review_core/review_core.dart';

ReviewEval cp(int value) => ReviewEval.cp(value);
ReviewEval mate(int value) => ReviewEval.mate(value);

Position fen(String text) => Chess.fromSetup(Setup.parseFen(text));

/// Reads a line of SAN moves such as 'Nxd5 e4 Nf6'. Fails on an illegal move.
List<Move> line(Position position, String sans) {
  final moves = <Move>[];
  for (final san in sans.split(' ').where((s) => s.isNotEmpty)) {
    final move = position.parseSan(san) ?? (throw ArgumentError('$san is not legal in ${position.fen}'));
    moves.add(move);
    position = position.play(move);
  }
  return moves;
}

/// One reviewed move: [played] and [best] are SAN lines, the first move of [played] being the one on the board.
ReviewPly ply(Position position, String played, ReviewEval before, ReviewEval? after, {String best = ''}) {
  final moves = line(position, played);
  return ReviewPly(
    position: position,
    move: moves.first,
    evalBefore: before,
    evalAfter: after,
    bestLine: line(position, best),
    replyLine: moves.sublist(1),
  );
}

ReviewedMove review(Position position, String played, ReviewEval before, ReviewEval? after, {String best = ''}) =>
    reviewGame([ply(position, played, before, after, best: best)]).moves.single;

/// A game from the start. [evals] has one value for the start and one after each move; [best] one SAN line per move.
List<ReviewPly> game(String sans, List<ReviewEval?> evals, {List<String>? best}) {
  Position position = Chess.initial;
  final plies = <ReviewPly>[];
  for (final (i, move) in line(position, sans).indexed) {
    plies.add(
      ReviewPly(
        position: position,
        move: move,
        evalBefore: evals[i]!,
        evalAfter: evals[i + 1],
        bestLine: line(position, best?[i] ?? ''),
      ),
    );
    position = position.play(move);
  }
  return plies;
}
