import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Backwards with EnglishBoardWords {
  @override
  String squareName(Square square, Piece? piece) => super.squareName(square, piece).split('').reversed.join();
}

void main() {
  tearDown(() => boardWords = const EnglishBoardWords());

  test('squares and hints in English', () {
    expect(describeSquare(Chess.initial, Square.g1), 'g1, white knight');
    expect(describeSquare(Chess.initial, Square.e4), 'e4, empty');
    expect(boardWords.pieceName(Piece.blackQueen), 'Black queen');
    String? hint({bool target = false, bool check = false, Suggested? suggested}) =>
        boardWords.squareHint(target: target, check: check, suggested: suggested);
    expect(hint(), isNull);
    expect(hint(target: true, suggested: Suggested.square), 'Move here, Suggested square');
    expect(hint(check: true, suggested: Suggested.piece), 'In check, Suggested piece');
    expect(hint(target: true, check: true), 'Move here');
  });

  testWidgets('a board reads what was set', (t) async {
    boardWords = _Backwards();
    final semantics = t.ensureSemantics();
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: BoardSemantics(
          view: const BoardView(position: Chess.initial),
          rectOf: (s) => Rect.fromLTWH(s.file * 50.0, (7 - s.rank) * 50.0, 50, 50),
          onTap: (_) {},
        ),
      ),
    );
    expect(find.semantics.byLabel('nwap etihw ,2e'), findsOne);
    semantics.dispose();
  });
}
