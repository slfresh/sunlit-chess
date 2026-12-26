import 'dart:math';

/// Well-known first moves, so that the strong levels do not play the same game every time.
const openings = [
  // King's pawn
  'e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6',
  'e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1g1 f6e4',
  'e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 c2c3 g8f6',
  'e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 d2d3 f8e7',
  'e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 g8f6',
  'e2e4 e7e5 g1f3 b8c6 b1c3 g8f6 f1b5 f8b4',
  'e2e4 e7e5 g1f3 g8f6 f3e5 d7d6 e5f3 f6e4',
  'e2e4 e7e5 b1c3 g8f6 g2g3 d7d5 e4d5 f6d5',
  'e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6',
  'e2e4 c7c5 g1f3 b8c6 d2d4 c5d4 f3d4 g8f6',
  'e2e4 c7c5 g1f3 e7e6 d2d4 c5d4 f3d4 a7a6',
  'e2e4 c7c5 c2c3 g8f6 e4e5 f6d5 d2d4 c5d4',
  'e2e4 e7e6 d2d4 d7d5 b1c3 g8f6 c1g5 f8e7',
  'e2e4 e7e6 d2d4 d7d5 e4e5 c7c5 c2c3 b8c6',
  'e2e4 c7c6 d2d4 d7d5 e4e5 c8f5 g1f3 e7e6',
  'e2e4 c7c6 d2d4 d7d5 b1c3 d5e4 c3e4 c8f5',
  'e2e4 d7d5 e4d5 d8d5 b1c3 d5a5 d2d4 g8f6',
  'e2e4 d7d6 d2d4 g8f6 b1c3 g7g6 g1f3 f8g7',
  // Queen's pawn
  'd2d4 d7d5 c2c4 e7e6 b1c3 g8f6 c1g5 f8e7',
  'd2d4 d7d5 c2c4 e7e6 g1f3 g8f6 g2g3 f8e7',
  'd2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 e7e6',
  'd2d4 d7d5 c2c4 c7c6 g1f3 g8f6 b1c3 d5c4',
  'd2d4 d7d5 c2c4 d5c4 g1f3 g8f6 e2e3 e7e6',
  'd2d4 d7d5 g1f3 g8f6 c1f4 c7c5 e2e3 b8c6',
  'd2d4 g8f6 c2c4 e7e6 b1c3 f8b4 e2e3 e8g8',
  'd2d4 g8f6 c2c4 e7e6 g1f3 b7b6 g2g3 c8b7',
  'd2d4 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6',
  'd2d4 g8f6 c2c4 g7g6 b1c3 d7d5 c4d5 f6d5',
  'd2d4 g8f6 g1f3 g7g6 c1f4 f8g7 e2e3 d7d6',
  // Flank openings
  'c2c4 e7e5 b1c3 g8f6 g1f3 b8c6 g2g3 d7d5',
  'c2c4 g8f6 b1c3 e7e6 g1f3 d7d5 d2d4 f8e7',
  'c2c4 c7c5 g1f3 g8f6 b1c3 b8c6 g2g3 g7g6',
  'g1f3 d7d5 g2g3 g8f6 f1g2 e7e6 e1g1 f8e7',
  'g1f3 g8f6 c2c4 g7g6 b1c3 f8g7 e2e4 d7d6',
];

/// A known next move after [moves] from the standard start, or null. Moves with more known lines come up more often.
String? openingMove(List<String> moves, Random random) {
  final played = moves.isEmpty ? '' : '${moves.join(' ')} ';
  final next = [
    for (final line in openings)
      if (line.length > played.length && line.startsWith(played)) line.substring(played.length).split(' ').first,
  ];
  return next.isEmpty ? null : next[random.nextInt(next.length)];
}
