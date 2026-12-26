import 'dart:math';

import 'package:dartchess/dartchess.dart';

const _value = {Role.pawn: 1, Role.knight: 3, Role.bishop: 3, Role.rook: 5, Role.queen: 9, Role.king: 0};

/// The pieces [side] has lost since [start], strongest first. A promoted pawn is not a lost pawn.
List<Role> lostPieces(Board start, Board now, Side side) {
  int count(Board b, Role r) => b.piecesOf(side, r).size;
  final lost = <Role, int>{};
  var promoted = 0;
  for (final r in Role.values.where((r) => r != Role.pawn && r != Role.king)) {
    final gone = count(start, r) - count(now, r);
    lost[r] = max(0, gone);
    promoted += max(0, -gone);
  }
  lost[Role.pawn] = max(0, count(start, Role.pawn) - count(now, Role.pawn) - promoted);
  return [
    for (final r in const [Role.queen, Role.rook, Role.bishop, Role.knight, Role.pawn])
      for (var i = 0; i < lost[r]!; i++) r,
  ];
}

/// How many pawns' worth of pieces [side] is ahead; negative when behind.
int lead(Board b, Side side) => _value.entries.fold(
  0,
  (sum, e) => sum + e.value * (b.piecesOf(side, e.key).size - b.piecesOf(side.opposite, e.key).size),
);
