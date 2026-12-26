/// The sums behind the 3D board, without any drawing: which captured pieces stand beside the board and where, how a
/// checkmated king falls, and movements that can turn round half-way.
///
/// Lengths are in squares. The middle of the board is 0, x runs to the right and z towards the viewer.
library;

import 'dart:math';

import 'package:dartchess/dartchess.dart';

/// Height and base radius of each piece model.
const pieceSize = {
  Role.pawn: (.851, .316),
  Role.rook: (.94, .356),
  Role.bishop: (1.244, .346),
  Role.queen: (1.412, .376),
  Role.king: (1.616, .386),
  Role.knight: (1.063, .351),
};

// ---- captured pieces ----

/// The pieces of [side] that were captured since [start] (normally the usual first position), strongest first.
///
/// This is worked out from the board alone. A promoted pawn is not a captured pawn, and a promoted piece that is
/// captured counts as the pawn it once was. So board and table together never hold more of a kind than the larger of
/// what [start] and the board have: at most 9 queens, 10 rooks, bishops or knights, and 8 pawns in a real game.
List<Role> capturedRoles(Board now, Side side, {Board? start}) {
  final first = start ?? Board.standard;
  var pawns = first.piecesOf(side, Role.pawn).size - now.piecesOf(side, Role.pawn).size;
  final captured = <Role>[];
  for (final role in const [Role.queen, Role.rook, Role.bishop, Role.knight]) {
    final gone = first.piecesOf(side, role).size - now.piecesOf(side, role).size;
    gone < 0 ? pawns += gone : captured.addAll(List.filled(gone, role));
  }
  return captured..addAll(List.filled(max(0, pawns), Role.pawn));
}

/// How the row of captured pieces goes from [shown] to [wanted] with as little movement as possible. Each new place
/// tells where in [shown] its piece comes from, or null for a new piece. New pieces fill gaps first, then join the end.
List<({Role role, int? from})> keepPlaces(List<Role> shown, List<Role> wanted) {
  final left = [...wanted];
  final row = <({Role role, int? from})?>[
    for (final (i, role) in shown.indexed) left.remove(role) ? (role: role, from: i) : null,
  ];
  for (var i = 0; i < row.length && left.isNotEmpty; i++) {
    row[i] ??= (role: left.removeAt(0), from: null);
  }
  return [...row.nonNulls, for (final role in left) (role: role, from: null)];
}

/// Where the captured piece number [index] stands on the table: behind the board when [far], else in front of it.
/// Rows start at the left and grow away from the board. [turn] is a small extra turn, so the row is not too neat.
({double x, double z, double turn}) capturedSpot(int index, {required bool far}) {
  const inRow = 7;
  double uneven(int step) => ((index + (far ? 0 : 3)) * step % 11) / 5 - 1; // -1 to 1, always the same for a place
  final z = (far ? 5.9 : 5.2) + index ~/ inRow * .82 + uneven(7) * .06;
  return (x: -3.6 + index % inRow * .78 + uneven(4) * .02, z: far ? -z : z, turn: uneven(3) * .2);
}

// ---- the fall of the king ----

/// The outline of the king that touches the board while it tips: height and radius.
const _kingEdge = [(.0, .372), (.016, .386), (.079, .383), (1.361, .204), (1.587, .08)];

/// How far the king turns until it lies on its base and its head.
final lyingAngle = pi / 2 + atan((.383 - .204) / (1.361 - .079));

/// Where the foot of the king is when it has tipped by [angle]: [along] the direction of the fall, and [lift] above the
/// board, so that it touches the board but never sinks into it. The foot slips back, so the king stays near its square.
({double along, double lift}) tipped(double angle) {
  final s = sin(angle), c = cos(angle);
  return (along: -.52 * s, lift: _kingEdge.map((p) => p.$2 * s - p.$1 * c).reduce(max));
}

/// How far the king has fallen, 0 to 1, at the time [t] from 0 to 1: slowly at first, then two small bounces.
double fallCurve(double t) {
  double bounce(double from, double to, double height) {
    final s = (t - from) / (to - from);
    return 1 - height * 4 * s * (1 - s);
  }

  if (t >= 1) return 1;
  if (t < .64) return pow(t / .64, 2.5).toDouble();
  return t < .86 ? bounce(.64, .86, .045) : bounce(.86, 1, .012);
}

/// The lying king as circles: along the fall from the middle of its square, sideways, radius.
const _lyingKing = [
  (-.5, .29, .1),
  (-.5, -.29, .1),
  (-.27, .0, .3),
  (.05, .0, .16),
  (.53, .0, .22),
  (.85, .0, .2),
  (1.06, .0, .08),
];

/// The free space around a king from [square] that has fallen towards [x], [z]. Below 0 it touches something.
double roomToFall(Board board, Square square, double x, double z) {
  var room = double.infinity;
  final kx = square.file - 3.5, kz = 3.5 - square.rank;
  final others = [
    for (final (s, piece) in board.pieces)
      if (s != square && (s.file - square.file).abs() < 3 && (s.rank - square.rank).abs() < 3)
        (s.file - 3.5, 3.5 - s.rank, pieceSize[piece.role]!.$2),
  ];
  for (final (along, side, r) in _lyingKing) {
    final px = kx + x * along - z * side, pz = kz + z * along + x * side;
    room = min(room, 4.3 - max(px.abs(), pz.abs()) - r);
    for (final (ox, oz, or) in others) {
      room = min(room, sqrt((px - ox) * (px - ox) + (pz - oz) * (pz - oz)) - r - or);
    }
  }
  return room;
}

/// The direction in which the king on [square] has the most room to fall, seen with White at the bottom. When several
/// are free it falls sideways, towards the middle of the board.
({double x, double z}) fallDirection(Board board, Square square) {
  final inward = square.file < 4 ? 1 : -1;
  var best = (x: 1.0, z: 0.0), score = double.negativeInfinity;
  for (var i = 0; i < 16; i++) {
    final x = cos(i * pi / 8), z = sin(i * pi / 8);
    final now = min(roomToFall(board, square, x, z), .06) * 100 + x * inward;
    if (now > score) {
      score = now;
      best = (x: x, z: z);
    }
  }
  return best;
}

// ---- movement ----

/// A number from 0 to 1 on its way to a [goal]. It starts and ends gently, and can be sent back half-way without a jump
/// in place or speed.
class Glide {
  Glide(this.seconds, [this.goal = 0]) : value = goal, _from = goal;
  final double seconds;
  double value, goal;
  double _from, _speed = 0, _t = 1;

  bool get moving => _t < 1;

  void to(double next) {
    if (next == goal) return;
    final t = _t;
    _speed = (_from - goal) * (6 * t * t - 6 * t) + _speed * (3 * t * t - 4 * t + 1);
    _from = value;
    goal = next;
    _t = 0;
  }

  void advance(double dt) {
    if (!moving) return;
    final t = _t = min(1, _t + dt / seconds);
    if (t == 1) {
      value = goal;
      _speed = 0;
    } else {
      final a = 2 * t * t * t - 3 * t * t + 1;
      value = (_from * a + goal * (1 - a) + _speed * (t * t * t - 2 * t * t + t)).clamp(0, 1);
    }
  }

  void finish() => advance(double.infinity);
}

double easeInOut(double t) => t < .5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2;
