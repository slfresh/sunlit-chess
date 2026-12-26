import 'dart:math';

import 'package:board_api/scene.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

Board board(String fen) => Board.parseFen(fen);

/// What the board files hold of each kind, for each side.
const pool = {Role.king: 1, Role.queen: 9, Role.rook: 10, Role.bishop: 10, Role.knight: 10, Role.pawn: 8};

void main() {
  group('captured pieces', () {
    test('nothing at the start; then what is missing, strongest first', () {
      expect(capturedRoles(Board.standard, Side.white), isEmpty);
      final b = board('r1b1kb1r/p3qppp/2p2n2/1p2p1B1/2B1P3/1Q6/PPP2PPP/R3K2R');
      expect(capturedRoles(b, Side.white), [Role.knight, Role.knight, Role.pawn]);
      expect(capturedRoles(b, Side.black), [Role.knight, Role.pawn]);
    });

    test('a promoted pawn is not captured, and a captured promoted queen lies there as a pawn', () {
      expect(capturedRoles(board('rnbqkbnr/8/8/8/8/8/PPPPPPP1/RNBQKBNQ'), Side.white), [Role.rook]);
      expect(capturedRoles(board('rnbqkbnr/8/8/8/8/8/PPPPPPP1/RNBQKBN1'), Side.white), [Role.rook, Role.pawn]);
      // The queen was captured first, then a pawn became one: the pawn takes her place on the table.
      expect(capturedRoles(board('rnbqkbnr/8/8/8/8/8/PPPPPPP1/RNBQKBNR'), Side.white), [Role.pawn]);
    });

    test('counts from another first position', () {
      final start = board('4k3/8/8/8/8/8/4P3/4K2R');
      expect(capturedRoles(start, Side.white, start: start), isEmpty);
      expect(capturedRoles(board('4k3/8/8/8/8/8/4P3/4K3'), Side.white, start: start), [Role.rook]);
    });

    test('board and table never need more pieces than there are, through 400 random games', () {
      final random = Random(5);
      var promotions = 0, most = 0;
      for (var game = 0; game < 400; game++) {
        Position p = Chess.initial;
        for (var ply = 0; ply < 300 && !p.isGameOver; ply++) {
          final all = [
            for (final MapEntry(key: from, value: targets) in p.legalMoves.entries)
              for (final to in targets.squares) NormalMove(from: from, to: to),
          ];
          var m = all[random.nextInt(all.length)];
          if (p.board.pieceAt(m.from)!.role == Role.pawn && (m.to.rank == 0 || m.to.rank == 7)) {
            m = m.withPromotion(const [Role.queen, Role.rook, Role.bishop, Role.knight][random.nextInt(4)]);
            promotions++;
          }
          p = p.play(m);
          for (final side in Side.values) {
            final table = capturedRoles(p.board, side);
            most = max(most, table.length);
            expect(p.board.bySide(side).size + table.length, 16, reason: p.fen);
            for (final MapEntry(key: role, value: count) in pool.entries) {
              final used = p.board.piecesOf(side, role).size + table.where((r) => r == role).length;
              expect(used, lessThanOrEqualTo(count), reason: '$role ${p.fen}');
            }
          }
        }
      }
      expect(promotions, greaterThan(50));
      expect(most, greaterThan(12));
    });

    test('impossible positions do not fail', () {
      expect(capturedRoles(board('QQQQQQQQ/QQQQQQQQ/8/8/8/8/PPPPPPPP/K7'), Side.white), hasLength(6));
      expect(capturedRoles(Board.empty, Side.black), hasLength(15));
    });

    test('the row changes as little as possible', () {
      List<String> plan(List<Role> a, List<Role> b) => [
        for (final p in keepPlaces(a, b)) '${p.role.letter}${p.from ?? '+'}',
      ];
      // In the order they were captured, not sorted again.
      expect(plan([Role.pawn], [Role.queen, Role.pawn]), ['p0', 'q+']);
      expect(plan([Role.pawn, Role.queen], [Role.pawn]), ['p0']);
      expect(plan([Role.pawn, Role.queen, Role.pawn], [Role.queen, Role.pawn]), ['p0', 'q1']);
      // Closing a gap.
      expect(plan([Role.queen, Role.pawn], [Role.pawn]), ['p1']);
      // The promoted pawn takes the place of the queen.
      expect(plan([Role.rook, Role.queen, Role.pawn], [Role.rook, Role.pawn, Role.pawn]), ['r0', 'p+', 'p2']);
      expect(plan([], [Role.rook, Role.pawn]), ['r+', 'p+']);
    });

    test('places are clear of the board, of each other and of the clock', () {
      const widest = .376; // the queen
      for (final far in [true, false]) {
        final all = [for (var i = 0; i < 16; i++) capturedSpot(i, far: far)];
        for (final (i, a) in all.indexed) {
          expect(far ? -a.z : a.z, greaterThan(4.62 + widest));
          expect(far ? -a.z : a.z, lessThan(7.7));
          expect(a.x, inInclusiveRange(-3.7, 1.2));
          expect(a.turn.abs(), lessThanOrEqualTo(.2));
          for (final b in all.skip(i + 1)) {
            // Only one queen can be there; her neighbour is a rook at most.
            expect(sqrt(pow(a.x - b.x, 2) + pow(a.z - b.z, 2)), greaterThan(widest + .356));
          }
        }
        expect(all.map((s) => s.turn).toSet().length, greaterThan(5));
      }
    });
  });

  group('the falling king', () {
    test('touches the board all the way, and ends on its base and head', () {
      // The outline of the model, as height and radius.
      const outline = [(.0, .372), (.016, .386), (.079, .383), (.24, .298), (1.04, .22), (1.361, .204), (1.587, .08)];
      double height((double, double) p, double angle) => tipped(angle).lift + p.$1 * cos(angle) - p.$2 * sin(angle);
      for (var i = 0; i <= 50; i++) {
        final a = lyingAngle * i / 50;
        expect(outline.map((p) => height(p, a)).reduce(min), closeTo(0, .001));
      }
      expect(tipped(0), (along: 0.0, lift: 0.0));
      expect(height((.079, .383), lyingAngle), closeTo(0, .001));
      expect(height((1.361, .204), lyingAngle), closeTo(0, .001));
    });

    test('starts slowly, never goes too far, and settles', () {
      expect(fallCurve(0), 0);
      expect(fallCurve(.2), lessThan(.1));
      expect(fallCurve(1), 1);
      var before = 0.0;
      for (var i = 0; i <= 90; i++) {
        final f = fallCurve(i / 90);
        expect(f, inInclusiveRange(0, 1));
        expect((f - before).abs(), lessThan(.06), reason: 'no jump at $i');
        before = f;
      }
      expect(fallCurve(.75), inExclusiveRange(.94, .97));
    });

    void falls(String fen, Square king, {double room = -.02}) {
      final b = board(fen), d = fallDirection(b, king);
      expect(d.x * d.x + d.z * d.z, closeTo(1, 1e-9));
      expect(roomToFall(b, king, d.x, d.z), greaterThanOrEqualTo(room), reason: '$fen falls $d');
    }

    test('finds room in well-known mates', () {
      falls('rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR', Square.e1);
      falls('4R1k1/5ppp/8/8/8/8/8/6K1', Square.g8);
      falls('r1bqkb1r/pppp1Qpp/2n2n2/4p3/2B1P3/8/PPPP1PPP/RNB1K1NR', Square.e8);
      falls('6rk/5Npp/8/8/8/8/8/6K1', Square.h8, room: -.05);
      falls('8/8/8/8/8/5k2/6q1/7K', Square.h1);
    });

    test('hardly touches anything even between eight queens', () {
      for (final s in Square.values) {
        var b = Board.empty;
        for (final n in kingAttacks(s).squares) {
          b = b.setPieceAt(n, Piece.blackQueen);
        }
        final d = fallDirection(b, s);
        expect(roomToFall(b, s, d.x, d.z), greaterThan(-.12), reason: s.name);
      }
    });

    test('with room on all sides it falls towards the middle', () {
      expect(fallDirection(board('8/8/8/8/k7/8/8/8'), Square.a4).x, closeTo(1, 1e-9));
      expect(fallDirection(board('8/8/8/8/7k/8/8/8'), Square.h4).x, closeTo(-1, 1e-9));
    });
  });

  group('Glide', () {
    test('arrives on time, gently', () {
      final g = Glide(.45)..to(1);
      expect(g.moving, isTrue);
      g.advance(.045);
      expect(g.value, inExclusiveRange(0, .05));
      g.advance(.18);
      expect(g.value, closeTo(.5, .001));
      g.advance(.224);
      expect(g.moving, isTrue);
      g.advance(.002);
      expect(g.moving, isFalse);
      expect(g.value, 1);
    });

    test('asking again for the same goal changes nothing', () {
      final a = Glide(.45)..to(1), b = Glide(.45)..to(1);
      for (final g in [a, b]) {
        g.advance(.2);
      }
      b.to(1);
      for (final g in [a, b]) {
        g.advance(.1);
      }
      expect(b.value, a.value);
    });

    test('turning round at any moment never jumps, in place or speed, and stays between 0 and 1', () {
      const dt = 1 / 240;
      for (var turn = 1; turn < 107; turn += 7) {
        final g = Glide(.45)..to(1);
        var last = g.value, speed = 0.0;
        for (var i = 0; i < 300; i++) {
          if (i == turn) g.to(0);
          if (i == turn + 20) g.to(1);
          if (i == turn + 40) g.to(0);
          g.advance(dt);
          expect(g.value, inInclusiveRange(0, 1));
          final now = g.value - last;
          expect((now - speed).abs(), lessThan(.0025), reason: 'turned at $turn, step $i');
          speed = now;
          last = g.value;
        }
        expect(g.moving, isFalse);
        expect(g.value, 0);
      }
    });

    test('jumps when time does not matter', () {
      final g = Glide(.45)..to(1);
      g.finish();
      expect((g.value, g.moving), (1, false));
      g
        ..to(0)
        ..advance(double.infinity);
      expect((g.value, g.moving), (0, false));
    });
  });
}
