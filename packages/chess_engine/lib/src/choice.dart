import 'dart:math';

import 'package:dartchess/dartchess.dart';

import 'notation.dart';
import 'uci.dart';

/// How a weak player chooses among moves the engine has judged.
class HumanStyle {
  const HumanStyle({required this.carelessness, required this.worstLoss});

  /// The drop in winning chance (0 to 1) that makes a move about a third as likely.
  final double carelessness;

  /// Moves that lose more winning chance than this are never played while a better one is known.
  final double worstLoss;
}

/// A legal move with the chance to win (0 to 1) it leaves the player.
class Candidate {
  const Candidate(this.move, this.winChance);

  final NormalMove move;
  final double winChance;
}

/// The chance to win for the side to move. The curve is the one Lichess has published for its accuracy figures.
/// Every mate ranks beyond every ordinary evaluation.
double winChance(InfoLine line) {
  final mate = line.mateIn;
  if (mate != null) return mate > 0 ? 1 - min(mate, 50) / 10000 : min(-mate, 50) / 10000;
  return 1 / (1 + exp(-0.00368208 * line.centipawns!.clamp(-1400, 1400)));
}

/// The first moves of [lines] that are legal here, best first.
List<Candidate> candidates(Position position, List<InfoLine> lines) => [
  for (final line in lines)
    if (readMove(position, line.pv.first) case final move?) Candidate(move, winChance(line)),
]..sort((a, b) => b.winChance.compareTo(a.winChance));

/// Picks like a person: small mistakes often, big ones seldom, and natural-looking moves before odd ones.
NormalMove pickHuman(EngineGame game, List<Candidate> choices, HumanStyle style, Random random) {
  final best = choices.first;
  final weights = <NormalMove, double>{};
  for (final choice in choices) {
    final loss = best.winChance - choice.winChance;
    if (loss > style.worstLoss) continue;
    weights[choice.move] = exp(-loss / style.carelessness) * appeal(game, choice.move);
  }
  return _draw(weights, random);
}

/// How much a move catches the eye of a casual player. 1 is an ordinary move.
double appeal(EngineGame game, NormalMove move) {
  final position = game.position;
  final board = position.board;
  final role = board.roleAt(move.from)!;
  final forward = (move.to.rank - move.from.rank) * (position.turn == Side.white ? 1 : -1);
  final opening = position.fullmoves <= 12;
  var appeal = 1.0;
  if (move.promotion != null && move.promotion != Role.queen) appeal *= 0.05;
  if (move.to == game.lastCapture) {
    appeal *= 2.5;
  } else if (isCapture(position, move)) {
    appeal *= 1.6;
  }
  if (position.playUnchecked(move).isCheck) appeal *= 1.4;
  if (role == Role.king && opening && !position.isCheck) {
    final castles = (move.to.file - move.from.file).abs() == 2;
    appeal *= castles ? 2 : 0.2;
  }
  if (role != Role.pawn && role != Role.king && forward < 0) appeal *= 0.5;
  final atHome = SquareSet.backranks.has(move.from);
  if (opening && atHome && (role == Role.knight || role == Role.bishop)) appeal *= 1.5;
  if (opening && role == Role.pawn && (move.from.file == File.a || move.from.file == File.h)) appeal *= 0.5;
  return appeal;
}

/// Picks among the moves the network finds likely, in proportion. Rare moves are left out.
NormalMove pickFromPolicy(Map<NormalMove, double> policy, Random random) {
  final top = policy.values.reduce(max);
  return _draw({
    for (final MapEntry(key: move, value: percent) in policy.entries)
      if (percent >= 5 && percent >= top / 8 || percent == top) move: percent,
  }, random);
}

NormalMove _draw(Map<NormalMove, double> weights, Random random) {
  var left = random.nextDouble() * weights.values.fold(0.0, (sum, weight) => sum + weight);
  for (final MapEntry(key: move, value: weight) in weights.entries) {
    left -= weight;
    if (left < 0) return move;
  }
  return weights.keys.first;
}

NormalMove? mateInOne(Position position, List<NormalMove> moves) {
  for (final move in moves) {
    if (position.playUnchecked(move).isCheckmate) return move;
  }
  return null;
}
