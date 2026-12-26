import 'package:chess_engine/chess_engine.dart';

/// The six computer players.
extension OpponentWords on OpponentLevel {
  String get playerName => const ['Pip', 'Nora', 'Theo', 'Ines', 'Viktor', 'Atlas'][index];

  String get title => const ['Beginner', 'Casual', 'Club', 'Strong club', 'Expert', 'Maximum'][index];

  String get about => const [
    'Still learning. Often leaves pieces unprotected.',
    'Plays for fun. Sees simple threats, misses the rest.',
    'Plays like a person at a chess club.',
    'A sharper club player who rarely gives anything away.',
    'Punishes most mistakes.',
    'Full strength. Expect to lose.',
  ][index];
}
