import 'package:chess_engine/chess_engine.dart';

/// The six computer players. Their names are the same in every language; the rest is in the texts.
extension OpponentWords on OpponentLevel {
  String get playerName => const ['Pip', 'Nora', 'Theo', 'Ines', 'Viktor', 'Atlas'][index];
}
