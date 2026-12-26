import 'package:board_api/change.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BoardChange play(String fen, String uci) {
    final a = Chess.fromSetup(Setup.parseFen(fen)), m = NormalMove.fromUci(uci);
    expect(a.isLegal(m), isTrue, reason: '$uci must be legal');
    return planChange(a.board, a.play(m).board, m);
  }

  List<String> text(BoardChange c) => [for (final s in c.slides) '${s.from.name}${s.to.name}'];

  test('a capture slides one piece and removes the other', () {
    final c = play('4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1', 'e4d5');
    expect(text(c), ['e4d5']);
    expect(c.removed, [Square.d5]);
    expect(c.added, isEmpty);
  });

  test('capturing the same kind of piece still removes the captured one', () {
    final c = play('3rk3/8/8/8/8/8/8/3RK3 w - - 0 1', 'd1d8');
    expect(text(c), ['d1d8']);
    expect(c.removed, [Square.d8]);
  });

  test('castling moves king and rook, in both notations', () {
    for (final uci in ['e1g1', 'e1h1']) {
      expect(text(play('4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1', uci)), ['e1g1', 'h1f1']);
    }
    expect(text(play('4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1', 'e1c1')), ['e1c1', 'a1d1']);
  });

  test('en passant removes the pawn beside the target', () {
    final c = play('4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1', 'e5d6');
    expect(text(c), ['e5d6']);
    expect(c.removed, [Square.d5]);
  });

  test('promotion slides the pawn, which then changes', () {
    final c = play('1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'a7b8q');
    expect(text(c), ['a7b8']);
    expect(c.slides.single.becomes, Piece.whiteQueen);
    expect(c.removed, [Square.b8]);
    expect(c.added, isEmpty);
  });

  test('taking a move back puts the captured piece back', () {
    final a = Chess.fromSetup(Setup.parseFen('4k3/8/8/3p4/4P3/8/8/4K3 w - - 0 1'));
    final b = a.play(NormalMove.fromUci('e4d5'));
    final c = planChange(b.board, a.board);
    expect(text(c), ['d5e4']);
    expect(c.added, [Square.d5]);
  });

  test('nothing changes between equal positions', () {
    expect(planChange(Chess.initial.board, Chess.initial.board).isEmpty, isTrue);
  });
}
