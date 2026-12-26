import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = Chess.initial;
  BoardView view({Square? selected}) => BoardView(position: start, legalMoves: start.legalMoves, selected: selected);

  test('a legal target wins over the piece in front of it', () {
    final v = view(selected: Square.e2);
    expect(resolveTap(view: v, piece: Square.d2, ground: Square.e4), Square.e4);
    expect(resolveTap(view: v, piece: Square.d2, ground: Square.e5), Square.d2);
    expect(resolveTap(view: view(), piece: Square.d2, ground: Square.d3), Square.d2);
  });

  test('a pawn behind the king can be taken hold of, because the king cannot move', () {
    expect(resolveTap(view: view(), piece: Square.e1, ground: Square.e2), Square.e2);
    expect(resolveTap(view: view(), piece: Square.g1, ground: Square.g2), Square.g1);
    expect(resolveTap(view: view(), piece: Square.e1, ground: Square.e4), Square.e1);
  });

  testWidgets('a screen reader can tap a square, and touches still pass through', (tester) async {
    final semantics = tester.ensureSemantics();
    final read = <Square?>[];
    var touches = 0;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 400,
            height: 400,
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => touches++),
                ),
                BoardSemantics(
                  view: view(),
                  rectOf: (s) => Rect.fromLTWH(s.file * 50.0, (7 - s.rank) * 50.0, 50, 50),
                  onTap: read.add,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    tester.semantics.tap(find.semantics.byLabel('e2, white pawn'));
    expect(read, [Square.e2]);
    await tester.tapAt(tester.getCenter(find.byType(BoardSemantics)));
    expect(touches, 1);
    semantics.dispose();
  });
}
