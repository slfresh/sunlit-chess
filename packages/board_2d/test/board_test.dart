import 'package:board_2d/board_2d.dart';
import 'package:board_2d/src/motion.dart';
import 'package:board_2d/src/painters.dart';
import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const theme = BoardTheme2D.windowLight;

void main() {
  late List<String> log;
  late List<BoardLanding> landings;
  setUp(() {
    log = [];
    landings = [];
  });

  Widget board(BoardView view, {bool still = false}) => frame(
    still: still,
    Board2D(
      view: view,
      theme: theme,
      onSquareTapped: (square) => log.add('tap ${square?.name}'),
      onMoveDragged: (from, to) => log.add('drag ${from.name}${to.name}'),
      onMoveRefused: (from, to) => log.add('refused ${from.name}${to.name}'),
      onLanded: landings.add,
    ),
  );

  Future<void> show(WidgetTester tester, BoardView view, {bool still = false}) async {
    await tester.runAsync(() => Board2D.preload(theme));
    await tester.pumpWidget(board(view, still: still));
  }

  group('touch', () {
    testWidgets('a tap names the square, whichever side is at the bottom', (tester) async {
      for (final side in Side.values) {
        await show(tester, TestGame().view(orientation: side));
        for (final square in ['a1', 'h8', 'e2', 'c6']) {
          await tester.tapAt(at(tester, square, orientation: side));
        }
      }
      expect(log, [
        for (var i = 0; i < 2; i++) ...['tap a1', 'tap h8', 'tap e2', 'tap c6'],
      ]);
    });

    testWidgets('dragging to a legal square reports the move and no tap', (tester) async {
      await show(tester, TestGame().view());
      await tester.dragFrom(at(tester, 'g1'), at(tester, 'f3') - at(tester, 'g1'));
      expect(log, ['drag g1f3']);
      await tester.pumpAndSettle();
    });

    testWidgets('dragging works from Black\'s side', (tester) async {
      final game = TestGame()..play('e2e4');
      await show(tester, game.view(orientation: Side.black));
      final from = at(tester, 'e7', orientation: Side.black), to = at(tester, 'e5', orientation: Side.black);
      await tester.dragFrom(from, to - from);
      expect(log, ['drag e7e5']);
      await tester.pumpAndSettle();
    });

    testWidgets('an illegal drop is reported, one off the board is not, and the piece goes home', (tester) async {
      await show(tester, TestGame().view());
      for (final target in [at(tester, 'g5'), at(tester, 'g1') + const Offset(0, 300)]) {
        await tester.dragFrom(at(tester, 'g1'), target - at(tester, 'g1'));
        await tester.pump();
        expect(cellsOf(tester, 'white knight'), isNot(contains(cell('g1'))), reason: 'still on its way back');
        await tester.pumpAndSettle();
        expect(cellsOf(tester, 'white knight'), unorderedEquals([cell('b1'), cell('g1')]));
      }
      expect(log, ['refused g1g5']);
      expect(landings, isEmpty);
    });

    testWidgets('one of your pieces that cannot move is lifted, so that somebody can say why', (tester) async {
      await show(tester, TestGame().view());
      await tester.dragFrom(at(tester, 'a1'), at(tester, 'a4') - at(tester, 'a1'));
      expect(log, ['refused a1a4']);
      await tester.pumpAndSettle();
      expect(cellsOf(tester, 'white rook'), unorderedEquals([cell('a1'), cell('h1')]));
    });

    testWidgets('a tap with an unsteady finger is still a tap', (tester) async {
      await show(tester, TestGame().view());
      for (final square in ['a1', 'e2']) {
        await tester.dragFrom(at(tester, square), const Offset(9, 0));
        await tester.pumpAndSettle();
      }
      expect(log, ['tap a1', 'tap e2']);
    });

    testWidgets('a piece that may not move is not lifted', (tester) async {
      await show(tester, TestGame().view());
      await tester.dragFrom(at(tester, 'e7'), at(tester, 'e5') - at(tester, 'e7'));
      expect(log, isEmpty);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('the lifted piece is enlarged, above the finger, and its target is lit only when legal', (
      tester,
    ) async {
      await show(tester, TestGame().view());
      final finger = await tester.startGesture(at(tester, 'e2'));
      await finger.moveTo(at(tester, 'e4'));
      await tester.pump();
      final lifted = painter<LiftedPainter>(tester), origin = tester.getTopLeft(find.byType(Board2D));
      expect(lifted.piece, const Piece(color: Side.white, role: Role.pawn));
      expect(lifted.scale, greaterThan(1.3));
      expect(lifted.center.value.dy, lessThan((at(tester, 'e4') - origin).dy - 20));
      final marks = painter<MarksPainter>(tester);
      expect(marks.hovered.value, Square.e4);
      expect(marks.marks.moves, SquareSet.fromSquares(const [Square.e3, Square.e4]));
      await finger.moveTo(at(tester, 'd4'));
      expect(marks.hovered.value, isNull);
      await finger.cancel();
      await tester.pumpAndSettle();
      expect(log, isEmpty);
    });

    testWidgets('a second finger does not disturb the drag', (tester) async {
      await show(tester, TestGame().view());
      final first = await tester.startGesture(at(tester, 'e2'), pointer: 11);
      await first.moveTo(at(tester, 'e3'));
      final second = await tester.startGesture(at(tester, 'a7'), pointer: 12);
      await second.up();
      await first.moveTo(at(tester, 'e4'));
      await first.up();
      await tester.pumpAndSettle();
      // Something around the board that also wants taps must not get this one.
      await tester.pumpWidget(GestureDetector(onTap: () => log.add('page'), child: board(TestGame().view())));
      final tap = await tester.startGesture(at(tester, 'c6'), pointer: 13);
      final other = await tester.startGesture(at(tester, 'h5'), pointer: 14);
      await other.up();
      await tap.up();
      expect(log, ['drag e2e4', 'tap c6']);
      await tester.pumpAndSettle();
    });

    testWidgets('losing the right to move in mid-drag puts the piece back', (tester) async {
      final view = TestGame().view();
      await show(tester, view);
      final finger = await tester.startGesture(at(tester, 'e2'));
      await finger.moveTo(at(tester, 'e4'));
      await tester.pump();
      await tester.pumpWidget(board(BoardView(position: view.position)));
      await finger.up();
      await tester.pumpAndSettle();
      expect(log, isEmpty);
      expect(cellsOf(tester, 'white pawn'), contains(cell('e2')));
    });

    testWidgets('in a scrolling page, a piece is dragged but the rest of the board scrolls', (tester) async {
      await tester.runAsync(() => Board2D.preload(theme));
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: boardSize,
                child: ListView(
                  controller: scroll,
                  children: [
                    Board2D(
                      view: TestGame().view(),
                      theme: theme,
                      onSquareTapped: (square) => log.add('tap ${square?.name}'),
                      onMoveDragged: (from, to) => log.add('drag ${from.name}${to.name}'),
                    ),
                    const SizedBox(height: 2000),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(Board2D)), const Size.square(boardSize));
      await tester.dragFrom(at(tester, 'e2'), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(log, ['drag e2e4']);
      expect(scroll.offset, 0);
      await tester.tapAt(at(tester, 'e5'));
      await tester.dragFrom(at(tester, 'e5'), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(log, ['drag e2e4', 'tap e5']);
      expect(scroll.offset, greaterThan(50));
    });

    testWidgets('a screen reader can tap squares', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, TestGame().view());
      final square = find.semantics.byLabel('g1, white knight');
      tester.semantics.tap(square);
      expect(log, ['tap g1']);
      semantics.dispose();
    });
  });

  group('motion', () {
    /// Shows [ply], then plays on to [next], and stops halfway.
    Future<void> halfway(WidgetTester tester, TestGame game, {required int from, required int to}) async {
      await show(tester, game.view(ply: from));
      await tester.pumpWidget(board(game.view(ply: to)));
      await tester.pump(const Duration(milliseconds: 110));
    }

    testWidgets('a move travels in a straight line and takes 220 ms', (tester) async {
      await halfway(tester, TestGame()..play('e2e4'), from: 0, to: 1);
      expect(cellsOf(tester, 'white pawn').where((c) => c.dx == 4).single.dy, closeTo(5, .1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(cellsOf(tester, 'white pawn'), isNot(contains(cell('e4'))));
      await tester.pump(const Duration(milliseconds: 11));
      expect(cellsOf(tester, 'white pawn'), contains(cell('e4')));
      expect(drawn(tester), hasLength(32));
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    for (final (name, uci) in [('king to g1', 'e1g1'), ('king takes rook', 'e1h1')]) {
      testWidgets('castling written as $name moves both pieces and marks where the king went', (tester) async {
        final game = TestGame('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1')..play(uci);
        await halfway(tester, game, from: 0, to: 1);
        expect(cellsOf(tester, 'white king').single.dx, closeTo(5, .1));
        expect(cellsOf(tester, 'white rook').map((c) => c.dx), unorderedEquals([0, closeTo(6, .1)]));
        await tester.pumpAndSettle();
        expect(cellsOf(tester, 'white king'), [cell('g1')]);
        expect(cellsOf(tester, 'white rook'), unorderedEquals([cell('a1'), cell('f1')]));
        expect(painter<MarksPainter>(tester).marks.lastMove, SquareSet.fromSquares(const [Square.e1, Square.g1]));
      });
    }

    testWidgets('en passant: the taken pawn stays until contact', (tester) async {
      final game = TestGame('4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1')..play('e5d6');
      await show(tester, game.view(ply: 0, selected: Square.e5));
      expect(painter<MarksPainter>(tester).marks.captures, SquareSet.fromSquares(const [Square.d6]));
      await tester.pumpWidget(board(game.view()));
      await tester.pump(const Duration(milliseconds: 110));
      expect(drawn(tester), contains((name: 'black pawn', cell: cell('d5'), opacity: 1.0)));
      await tester.pumpAndSettle();
      expect(drawn(tester).singleWhere((p) => p.name == 'black pawn').opacity, 0);
      expect(cellsOf(tester, 'white pawn'), [cell('d6')]);
      expect(landings.single.capture, isTrue);
    });

    testWidgets('promotion with a capture: a pawn sets off, a queen arrives', (tester) async {
      final game = TestGame('1r2k3/P7/8/8/8/8/8/4K3 w - - 0 1')..play('a7b8q');
      await halfway(tester, game, from: 0, to: 1);
      expect(cellsOf(tester, 'white pawn').single, within(distance: .1, from: const Offset(.5, .5)));
      expect(cellsOf(tester, 'white queen'), isEmpty);
      await tester.pumpAndSettle();
      expect(cellsOf(tester, 'white queen'), [cell('b8')]);
      expect(cellsOf(tester, 'white pawn'), isEmpty);
      expect((landings.single.capture, landings.single.check), (true, true));
    });

    testWidgets('taking back a promotion turns the queen into a pawn and returns the captured rook', (tester) async {
      final game = TestGame('1r2k3/P7/8/8/8/8/8/4K3 w - - 0 1')..play('a7b8q');
      await halfway(tester, game, from: 1, to: 0);
      expect(cellsOf(tester, 'white queen').single, within(distance: .1, from: const Offset(.5, .5)));
      expect(cellsOf(tester, 'black rook'), [cell('b8')]);
      await tester.pumpAndSettle();
      expect(cellsOf(tester, 'white pawn'), [cell('a7')]);
      expect(cellsOf(tester, 'white queen'), isEmpty);
      expect(landings, isEmpty);
    });

    testWidgets('a jump over many moves slides each piece to its own place, both ways', (tester) async {
      final game = TestGame()..playAll('e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5c6 d7c6 e1g1 c8g4');
      await halfway(tester, game, from: 0, to: 10);
      // Each bishop keeps to its own colour: c8 goes to g4, and f8 does not stir.
      expect(
        cellsOf(tester, 'black bishop'),
        unorderedEquals([cell('f8'), within(distance: .1, from: const Offset(4, 2))]),
      );
      expect(drawn(tester), hasLength(32));
      await tester.pumpAndSettle();
      expect(cellsOf(tester, 'white rook'), unorderedEquals([cell('a1'), cell('f1')]));
      expect(drawn(tester).where((p) => p.opacity > 0), hasLength(30));
      expect(landings, hasLength(1));
      await tester.pumpWidget(board(game.view(ply: 0)));
      await tester.pumpAndSettle();
      expect(cellsOf(tester, 'white king'), [cell('e1')]);
      expect(cellsOf(tester, 'white bishop'), unorderedEquals([cell('c1'), cell('f1')]));
      expect(drawn(tester).where((p) => p.opacity == 1), hasLength(32));
      expect(landings, hasLength(1));
    });

    testWidgets('a new view in mid-flight carries on from where the piece is', (tester) async {
      final game = TestGame()..play('e2e4');
      await halfway(tester, game, from: 0, to: 1);
      final there = cellsOf(tester, 'white pawn').where((c) => c.dx == 4).single;
      await tester.pumpWidget(board(game.view(ply: 0)));
      expect(cellsOf(tester, 'white pawn').where((c) => c.dx == 4).single, within(distance: .01, from: there));
      await tester.pumpAndSettle();
      expect(cellsOf(tester, 'white pawn'), contains(cell('e2')));
      expect(landings, isEmpty, reason: 'the pawn never reached e4');
    });

    testWidgets('without animations the piece is there at once and still lands', (tester) async {
      final game = TestGame()..play('e2e4');
      await show(tester, game.view(ply: 0), still: true);
      await tester.pumpWidget(board(game.view(), still: true));
      expect(cellsOf(tester, 'white pawn'), contains(cell('e4')));
      expect(landings, hasLength(1));
      await tester.pumpAndSettle();
      expect(landings, hasLength(1));
    });

    testWidgets('a view that asks for no animation shows the position at once and in silence', (tester) async {
      final game = TestGame()..playAll('e2e4 e7e5');
      await show(tester, game.view(ply: 0));
      await tester.pumpWidget(board(game.view(animate: false)));
      expect(cellsOf(tester, 'white pawn'), contains(cell('e4')));
      await tester.pumpAndSettle();
      expect(landings, isEmpty);
    });
  });

  group('landing', () {
    testWidgets('taking back a move is silent, though the move before it is marked again', (tester) async {
      final game = TestGame()..playAll('e2e4 e7e5');
      await show(tester, game.view());
      await tester.pumpWidget(board(game.view(ply: 1)));
      await tester.pumpAndSettle();
      expect(cellsOf(tester, 'black pawn'), contains(cell('e7')));
      expect(landings, isEmpty);
    });

    testWidgets('comes at contact, once, however often the board is rebuilt', (tester) async {
      final game = TestGame()..play('e2e4');
      await show(tester, game.view(ply: 0));
      await tester.pumpWidget(board(game.view()));
      await tester.pump(const Duration(milliseconds: 210));
      expect(landings, isEmpty);
      await tester.pumpWidget(board(game.view(selected: Square.d7)));
      await tester.pump(const Duration(milliseconds: 11));
      expect(landings.single.move, NormalMove.fromUci('e2e4'));
      expect((landings.single.capture, landings.single.check), (false, false));
      await tester.pumpWidget(board(game.view()));
      await tester.pumpAndSettle();
      expect(landings, hasLength(1));
    });

    testWidgets('a move overtaken by the reply still lands, and first', (tester) async {
      final game = TestGame()..playAll('e2e4 e7e5');
      await show(tester, game.view(ply: 0));
      await tester.pumpWidget(board(game.view(ply: 1)));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(board(game.view(ply: 2)));
      await tester.pumpAndSettle();
      expect(landings.map((l) => l.move.uci), ['e2e4', 'e7e5']);
    });

    testWidgets('a dragged move settles quickly and lands once', (tester) async {
      final game = TestGame();
      await tester.runAsync(() => Board2D.preload(theme));
      await tester.pumpWidget(
        frame(
          StatefulBuilder(
            builder: (context, setState) => Board2D(
              view: game.view(),
              theme: theme,
              onMoveDragged: (from, to) => setState(() => game.play('${from.name}${to.name}')),
              onLanded: landings.add,
            ),
          ),
        ),
      );
      await tester.dragFrom(at(tester, 'e2'), at(tester, 'e4') - at(tester, 'e2'));
      await tester.pump();
      expect(
        cellsOf(tester, 'white pawn').where((c) => c.dx == 4).single.dy,
        closeTo(3.3, .05),
        reason: 'from the hand',
      );
      await tester.pump(const Duration(milliseconds: 80));
      expect(landings, isEmpty);
      await tester.pump(const Duration(milliseconds: 11));
      expect(landings, hasLength(1));
      await tester.pumpAndSettle();
      expect(landings, hasLength(1));
      expect(cellsOf(tester, 'white pawn'), contains(cell('e4')));
    });

    testWidgets('a dropped piece that is not played goes home without landing', (tester) async {
      await show(tester, TestGame('4k3/P7/8/8/8/8/8/4K3 w - - 0 1').view());
      await tester.dragFrom(at(tester, 'a7'), at(tester, 'a8') - at(tester, 'a7'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 91));
      expect(cellsOf(tester, 'white pawn').single, within(distance: .01, from: cell('a8')));
      await tester.pumpAndSettle();
      expect(cellsOf(tester, 'white pawn'), [cell('a7')]);
      expect(landings, isEmpty);
    });
  });

  test('bishops never swap colours, even when the other one is nearer', () {
    const bishop = Piece(color: Side.white, role: Role.bishop);
    final plan = planMotion(
      [Sprite.still(bishop, Square.c1), Sprite.still(bishop, Square.f1)],
      1,
      {Square.f4: bishop, Square.b5: bishop},
    );
    expect({for (final s in plan) s.from: s.to}, {cell('c1'): cell('f4'), cell('f1'): cell('b5')});
  });

  testWidgets('an idle board draws nothing, even when the page around it rebuilds', (tester) async {
    final game = TestGame()..play('e2e4');
    await show(tester, game.view(selected: Square.e7));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    var painted = 0;
    debugOnProfilePaint = (object) => painted += object is RenderCustomPaint ? 1 : 0;
    addTearDown(() => debugOnProfilePaint = null);
    await tester.pumpWidget(board(game.view(selected: Square.e7)));
    expect(painted, 0);
    await tester.pumpWidget(board(game.view(selected: Square.d7)));
    expect(painted, 1, reason: 'only the marks');
    debugOnProfilePaint = null;
  });

  test('marks can be told from every square by brightness alone', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
      return x > y ? x / y : y / x;
    }

    for (final theme in BoardTheme2D.values) {
      for (final square in [theme.lightSquare, theme.darkSquare, theme.lastMove]) {
        for (final (what, inner, outer) in [
          ('mark', theme.mark, theme.markEdge),
          ('hint', theme.hint, theme.markEdge),
          // The king in check never made the last move.
          if (square != theme.lastMove) ('check', theme.check, theme.markEdge),
          ('threat', theme.threatArrow, theme.markEdge),
          ('white piece', theme.whitePieces.edge, theme.whitePieces.rim),
          ('black piece', theme.blackPieces.edge, theme.blackPieces.rim),
        ]) {
          final best = [contrast(inner, square), contrast(outer, square)].reduce((a, b) => a > b ? a : b);
          expect(best, greaterThan(3), reason: '${theme.name}: $what on $square');
        }
      }
    }
  });
}
