import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_app/src/moves.dart';
import 'package:game_app/src/why_not.dart';

Position pos(String fen) => Chess.fromSetup(Setup.parseFen(fen));

void main() {
  /// The reason in short: kind, the piece behind it, the square in the way, and what it points at.
  String? why(String fen, String move) {
    final r = whyNot(pos(fen), Square.fromName(move.substring(0, 2)), Square.fromName(move.substring(2)));
    return r == null
        ? null
        : [
            r.kind.name,
            if (r.by != null) '${r.byRole!.name} ${r.by!.name}',
            if (r.at != null) 'at ${r.at!.name}',
            if (r.target != null) 'to ${r.target!.name}',
          ].join(', ');
  }

  String? stuck(String fen, String square) {
    final r = whyStuck(pos(fen), Square.fromName(square));
    return r == null ? null : '${r.kind.name}${r.by == null ? '' : ', ${r.byRole!.name} ${r.by!.name}'}';
  }

  test('the king', () {
    // The position in which a player of this app asked.
    expect(why('4K3/8/5k1p/8/8/8/8/8 w - - 0 67', 'e8f7'), 'kingsTouch, king f6, to f7');
    expect(why('4K3/8/5k1p/8/8/8/8/8 w - - 0 67', 'e8d8'), isNull);
    expect(why('4k3/8/8/8/8/8/3r4/6K1 w - - 0 1', 'g1f2'), 'kingGuarded, rook d2, to f2');
    // Along the line of the check: the king itself hides the square now.
    expect(why('4k3/8/8/8/r3K3/8/8/8 w - - 0 1', 'e4f4'), 'kingGuarded, rook a4, to f4');
    // A protected piece cannot be taken.
    expect(why('4k3/8/8/6b1/8/8/3q4/4K3 w - - 0 1', 'e1d2'), 'kingGuarded, bishop g5, to d2');
    expect(why('4k3/8/8/8/8/8/3P4/4K3 w - - 0 1', 'e1d2'), 'ownPiece');
    expect(why('4k3/8/8/8/8/8/8/4K3 w - - 0 1', 'e1e3'), 'pattern');
  });

  test('castling', () {
    const free = '4k3/8/8/8/8/8/8/R3K2R w';
    expect(why('$free KQ - 0 1', 'e1g1'), isNull);
    expect(why('$free KQ - 0 1', 'e1c1'), isNull);
    expect(why('$free Q - 0 1', 'e1g1'), 'castlingGone');
    expect(why('$free Q - 0 1', 'e1h1'), 'castlingGone');
    expect(why('4k3/8/8/8/8/8/8/R3K3 w Q - 0 1', 'e1g1'), 'castlingNoRook');
    expect(why('4k3/8/8/8/8/8/8/RN2KB1R w KQ - 0 1', 'e1g1'), 'castlingBlocked, at f1');
    expect(why('4k3/8/8/8/8/8/8/RN2KB1R w KQ - 0 1', 'e1c1'), 'castlingBlocked, at b1');
    expect(why('4k3/8/8/8/4r3/8/8/R3K2R w KQ - 0 1', 'e1g1'), 'castlingInCheck, rook e4, to e1');
    expect(why('4k3/8/8/8/5r2/8/8/R3K2R w KQ - 0 1', 'e1g1'), 'castlingThrough, rook f4, at f1, to f1');
    expect(why('4k3/8/8/8/6r1/8/8/R3K2R w KQ - 0 1', 'e1g1'), 'kingGuarded, rook g4, to g1');
    // The rook may pass an attacked square.
    expect(why('4k3/8/8/8/1r6/8/8/R3K2R w KQ - 0 1', 'e1c1'), isNull);
    expect(why('r3k2r/8/8/8/8/8/8/4K2R b Kk - 0 1', 'e8c8'), 'castlingGone');
  });

  test('check and pins', () {
    const check = '4k3/8/8/8/4r3/8/3P4/N3K3 w - - 0 1';
    expect(why(check, 'a1b3'), 'inCheck, rook e4, to e1');
    expect(why(check, 'd2d4'), 'inCheck, rook e4, to e1');
    expect(why('4k3/4r3/8/8/8/8/4N3/4K3 w - - 0 1', 'e2c3'), 'pinned, rook e7, to e1');
    expect(why('4k3/4r3/8/8/8/8/4R3/4K3 w - - 0 1', 'e2d2'), 'pinned, rook e7, to e1');
    expect(why('4k3/4r3/8/8/8/8/4R3/4K3 w - - 0 1', 'e2e5'), isNull);
    expect(why('4k3/8/8/8/4r3/5n2/8/N3K3 w - - 0 1', 'a1c2'), startsWith('doubleCheck'));
    // Taking in passing removes two pawns from the row at once.
    expect(why('4k3/8/8/K2pP2r/8/8/8/8 w - d6 0 2', 'e5d6'), 'pinned, rook h5, to a5');
  });

  test('pieces that do not go that way', () {
    const start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
    expect(why(start, 'b1b3'), 'pattern');
    expect(why(start, 'a1a4'), 'blocked, at a2');
    expect(why(start, 'c1g5'), 'blocked, at d2');
    expect(why(start, 'd1d2'), 'ownPiece');
    expect(why(start, 'b1d2'), 'ownPiece');
    // The nearest of two.
    expect(why('4k3/8/p7/8/p7/8/8/R3K3 w - - 0 1', 'a1a8'), 'blocked, at a4');
  });

  test('pawns', () {
    const start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
    expect(why(start, 'e2d3'), 'pawnDiagonal');
    expect(why(start, 'e2e5'), 'pattern');
    expect(why(start, 'e2e4'), isNull);
    expect(why('4k3/8/8/8/8/4p3/4P3/4K3 w - - 0 1', 'e2e3'), 'pawnBlocked, at e3');
    expect(why('4k3/8/8/8/8/4p3/4P3/4K3 w - - 0 1', 'e2e4'), 'pawnBlocked, at e3');
    expect(why('4k3/8/8/8/4p3/8/4P3/4K3 w - - 0 1', 'e2e4'), 'pawnBlocked, at e4');
    expect(why('4k3/8/8/8/8/4P3/8/4K3 w - - 0 1', 'e3e5'), 'pawnTwice');
    expect(why('4k3/8/8/8/4P3/8/8/4K3 w - - 0 1', 'e4e3'), 'pattern');
    expect(why('4k3/8/8/3pP3/8/8/8/4K3 w - - 0 1', 'e5d6'), 'enPassantLate');
    expect(why('4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1', 'e5d6'), isNull);
    expect(why('4k3/8/8/8/3pP3/8/8/4K3 b - - 0 1', 'd4e3'), 'enPassantLate');
  });

  test('a piece without any move', () {
    expect(stuck('4k3/4r3/8/8/8/8/4N3/4K3 w - - 0 1', 'e2'), 'pinned, rook e7');
    expect(stuck('4k3/8/8/8/4r3/8/8/N3K3 w - - 0 1', 'a1'), 'inCheck, rook e4');
    expect(stuck('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1', 'c1'), 'stuck');
    expect(stuck('rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1', 'b1'), isNull);
  });

  test('there is a reason for every move that is not allowed, and none for the others, in 20 random games', () {
    final random = Random(7), seen = <RefusalKind>{};
    for (var game = 0; game < 20; game++) {
      Position p = Chess.initial;
      for (var ply = 0; ply < 120 && !p.isGameOver; ply++) {
        final legal = playerMoves(p);
        for (final from in p.board.bySide(p.turn).squares) {
          for (var i = 0; i < 64; i++) {
            final to = Square(i), r = whyNot(p, from, to), free = legal[from]?.has(to) ?? false;
            // The king put on its own rook, where castling is allowed: nothing to explain.
            final castles = p.legalMoves[from]?.has(to) ?? false;
            expect(r == null, free || castles || to == from, reason: '${from.name}${to.name} $r in ${p.fen}');
            if (r == null) continue;
            seen.add(r.kind);
            if (r.by != null) {
              expect(
                p.board.pieceAt(r.by!),
                Piece(color: p.turn.opposite, role: r.byRole!),
                reason: '$r',
              );
            }
            if (r.at != null && r.kind != RefusalKind.castlingThrough) {
              expect(p.board.occupied.has(r.at!), isTrue);
            }
          }
          expect(whyStuck(p, from) == null, legal[from]?.isNotEmpty ?? false, reason: p.fen);
        }
        final all = [
          for (final MapEntry(key: from, value: targets) in p.legalMoves.entries)
            for (final to in targets.squares) NormalMove(from: from, to: to),
        ];
        var m = all[random.nextInt(all.length)];
        if (isPromotion(p, m.from, m.to)) m = m.withPromotion(Role.queen);
        p = p.play(m);
      }
    }
    expect(seen.length, greaterThan(12), reason: '$seen');
  });
}
