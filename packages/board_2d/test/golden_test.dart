import 'package:board_2d/board_2d.dart';
import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

BoardView playing() {
  final table = TestGame('rn2kb1r/pp2qppp/2p2n2/4p1B1/2B1P3/1QN5/PPP2PPP/R3K2R b KQkq - 0 9')..play('b7b5');
  return table.view(selected: Square.c4);
}

BoardView checked() {
  final table = TestGame('rnb1k1nr/ppp2ppp/3p4/2b1p2q/2B1P3/3P1N2/PPP2PPP/RNBQ1RK1 w kq - 0 6')..play('c4b5');
  final view = table.view(orientation: Side.black);
  return BoardView(
    position: view.position,
    orientation: Side.black,
    lastMove: view.lastMove,
    hint: Square.c7,
    arrows: const [
      BoardArrow(Square.c7, Square.c6),
      BoardArrow(Square.c8, Square.d7, ArrowKind.played),
      BoardArrow(Square.f3, Square.e5, ArrowKind.threat),
      BoardArrow(Square.h5, Square.f3),
    ],
  );
}

void main() {
  setUpAll(loadFont);

  Future<void> shoot(WidgetTester tester, Widget child, Size size, String name) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => Future.wait(BoardTheme2D.values.map(Board2D.preload)));
    await tester.pumpWidget(
      MediaQuery.fromView(
        view: tester.view,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: DefaultTextStyle(
            style: const TextStyle(fontFamily: 'Roboto'),
            child: RepaintBoundary(child: child),
          ),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('goldens/$name.png'));
  }

  for (final theme in BoardTheme2D.values) {
    testWidgets('${theme.name}: in play, and in check', (tester) async {
      final boards = Row(
        children: [
          for (final view in [playing(), checked()])
            SizedBox.square(
              dimension: 800,
              child: Board2D(view: view, theme: theme),
            ),
        ],
      );
      await shoot(tester, boards, const Size(1600, 800), theme.id);
    });
  }

  testWidgets('a capture in the player\'s hand', (tester) async {
    final board = Board2D(view: playing(), theme: BoardTheme2D.windowLight, onMoveDragged: (_, _) {});
    await shoot(tester, board, const Size(800, 800), 'resting');
    final finger = await tester.startGesture(const Offset(250, 450));
    await finger.moveTo(const Offset(400, 300));
    await finger.moveTo(const Offset(560, 170));
    await tester.pump();
    await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('goldens/dragging.png'));
    await finger.cancel();
    await tester.pumpAndSettle();
    await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('goldens/resting.png'));
  });

  testWidgets('every piece on both squares at 40 and 120', (tester) async {
    final sheet = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final size in [120.0, 40.0])
          for (final theme in BoardTheme2D.values)
            for (final color in Side.values)
              Row(
                children: [
                  for (final square in [theme.lightSquare, theme.darkSquare])
                    for (final role in [Role.king, Role.queen, Role.bishop, Role.knight, Role.rook, Role.pawn])
                      ColoredBox(
                        color: square,
                        child: PieceImage(
                          piece: Piece(color: color, role: role),
                          theme: theme,
                          size: size,
                        ),
                      ),
                ],
              ),
      ],
    );
    await shoot(tester, sheet, const Size(1440, 960), 'pieces');
  });
}
