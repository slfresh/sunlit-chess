import 'dart:async';
import 'dart:io';

import 'package:board_2d/board_2d.dart';
import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:game_app/game_app.dart';
import 'package:game_app/src/material_count.dart';
import 'package:game_app/src/moves.dart';
import 'package:game_app/src/ui/about_screen.dart';
import 'package:game_app/src/ui/game_screen.dart';
import 'package:game_app/src/ui/home.dart';
import 'package:game_app/src/ui/learn_screen.dart';
import 'package:game_app/src/ui/past_games.dart';
import 'package:game_app/src/ui/puzzle_screen.dart';
import 'package:game_app/src/ui/review_screen.dart';
import 'package:game_app/src/ui/settings_screen.dart';
import 'package:game_app/src/ui/widgets.dart';
import 'package:game_app/src/words.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'online_fakes.dart' show FakeApi, MemorySecrets, RecordedPhone;

/// Pictures for looking at, not for comparing: SHOTS=folder flutter test test/screens_test.dart
final shots = Platform.environment['SHOTS'];

Future<void> loadFonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(File('$dir/$f').readAsBytes().then((b) => b.buffer.asByteData()));
    }
    await loader.load();
  }

  await load('MaterialIcons', ['materialicons-regular.otf']);
  for (final (look, files) in [
    (Look.window, ['AlegreyaSans-Regular', 'AlegreyaSans-Medium', 'AlegreyaSans-Bold']),
    (Look.porcelain, ['Petrona']),
    (Look.quarry, ['SairaCondensed-Regular', 'SairaCondensed-Medium', 'SairaCondensed-Bold']),
  ]) {
    final loader = FontLoader('packages/game_app/${look.font}');
    for (final f in files) {
      loader.addFont(File('assets/fonts/$f.ttf').readAsBytes().then((b) => b.buffer.asByteData()));
    }
    await loader.load();
  }
}

void main() {
  late AppServices services;
  late FakeOpponent opponent;
  late RecordedPhone phone;
  setUpAll(loadFonts);
  setUp(() {
    final store = MemoryStore();
    phone = RecordedPhone();
    opponent = FakeOpponent(['e7e5', 'b8c6', 'g8f6'])..hold = false;
    services = AppServices(
      store: store,
      settings: SettingsController(store, const Settings()),
      opponent: opponent,
      analyst: FakeAnalyst(),
      phone: phone,
    );
  });

  Future<void> show(WidgetTester t, Widget page, {Size size = const Size(360, 820), double text = 1}) async {
    t.view
      ..physicalSize = size * 2
      ..devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(
      ListenableBuilder(
        listenable: services.settings,
        builder: (_, _) =>
            MaterialApp(debugShowCheckedModeBanner: false, theme: services.settings.value.look.material, home: page),
      ),
    );
    await t.pump(const Duration(milliseconds: 50));
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (find.byType(Board2D).evaluate().length == 1) {
      expect(t.getSize(find.byType(Board2D)).shortestSide, greaterThan(230), reason: 'the board must stay playable');
    }
    if (shots == null) return;
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await t.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$shots/$name.png')));
  }

  SavedGame game({
    TimeControl? time = const TimeControl(initial: Duration(minutes: 10), increment: Duration(seconds: 5)),
    String moves = '',
  }) {
    var g = ChessGame.start(time: time);
    final now = DateTime.now();
    for (final m in moves.split(' ').where((m) => m.isNotEmpty)) {
      g = g.play(NormalMove.fromUci(m), now: now);
    }
    return SavedGame(
      GameSetup.start(level: OpponentLevel.club, human: Side.white, time: time, now: now),
      g.pauseClock(now),
    );
  }

  const opera = 'e2e4 e7e5 g1f3 d7d6 d2d4 c8g4 d4e5 g4f3 d1f3 d6e5 f1c4 g8f6 f3b3 d8e7 b1c3 c7c6 c1g5 b7b5';
  Widget gamePage(SavedGame g) => GameScreen(services: services, saved: g, onNewGame: (_) {});
  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());

    await t.pump(const Duration(seconds: 2));
  }

  for (final look in Look.values) {
    testWidgets('pages in ${look.name}', (t) async {
      services.settings.value = Settings(look: look);
      await show(t, HomeScreen(services: services));
      await shot(t, '${look.name}_home');
      await show(t, NewGameScreen(services: services));
      await shot(t, '${look.name}_new');
      await show(t, gamePage(game(moves: opera)));
      await shot(t, '${look.name}_game');
      await show(t, SettingsScreen(services: services));
      await shot(t, '${look.name}_settings');
      await close(t);
    });
  }

  // Any overflow fails these by itself.
  for (final (size, text) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(360, 820), 2.0),
    (const Size(820, 1180), 1.0),
  ]) {
    testWidgets('nothing overflows at ${size.width.toInt()} x ${size.height.toInt()} with text x$text', (t) async {
      for (final (i, page) in [
        HomeScreen(services: services),
        NewGameScreen(services: services),
        gamePage(game(moves: opera)),
        SettingsScreen(services: services),
      ].indexed) {
        await show(t, page, size: size, text: text);
        await shot(t, 'fit_${size.width.toInt()}_${text}_$i');
      }
      await close(t);
    });
  }

  /// The home page with every button it can have.
  Future<Widget> fullHome() async {
    final store = MemoryStore();
    services = AppServices(
      store: store,
      settings: services.settings,
      opponent: opponent,
      analyst: FakeAnalyst(),
      puzzles: puzzleFiles([
        [twoMoves],
      ]),
      online: OnlineAccount(api: FakeApi(), secrets: MemorySecrets(), store: store),
    );
    final done = game(moves: 'e2e4 e7e5');
    await services.library.keep(SavedGame(done.setup, done.game.resign(Side.white)));
    await services.library.save(game());
    return HomeScreen(services: services);
  }

  const allButtons = [
    'New to chess? Learn it here',
    'Continue against Theo',
    'Play the computer',
    'Play a friend',
    'Puzzles',
    'Learn',
    'Past games',
  ];

  for (final (size, text) in [
    (const Size(360, 300), 1.0),
    (const Size(320, 568), 2.0),
    (const Size(360, 300), 2.0),
    (const Size(360, 820), 1.0),
    (const Size(820, 1180), 1.0),
    (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('every button of the home page at ${size.width.toInt()} x ${size.height.toInt()}, text x$text', (
      t,
    ) async {
      final home = await fullHome(), name = 'home_${size.width.toInt()}_${size.height.toInt()}_$text';
      await show(t, home, size: size, text: text);
      await t.pump(const Duration(milliseconds: 300));
      final page = t.state<ScrollableState>(find.byType(Scrollable)).position;
      expect(page.maxScrollExtent, size.height == 300 || (size.height == 568 && text == 2) ? greaterThan(0) : 0);
      await shot(t, name);
      for (final b in allButtons) {
        final button = find.widgetWithText(PanelButton, b);
        await t.ensureVisible(button);
        await t.pump();
        final at = t.getRect(button);
        expect(at.top >= 0 && at.bottom <= size.height, isTrue, reason: '$b at $at');
        expect(button.hitTestable(), findsOneWidget, reason: b);
        expect(at.width, lessThanOrEqualTo(600));
      }
      final wide = t.getRect(find.widgetWithText(PanelButton, allButtons.first));
      expect(wide.center.dx, size.width / 2);
      expect(wide.width, size.width < 640 ? size.width - 40 : 600);
      expect(t.getRect(find.widgetWithText(PanelButton, 'Past games')).bottom, size.height - 20);
      await shot(t, '${name}_end');
      await close(t);
    });
  }

  for (final size in [const Size(1280, 800), const Size(360, 820)]) {
    testWidgets('text pages and buttons are not stretched at ${size.width.toInt()} wide', (t) async {
      await show(t, NewGameScreen(services: services), size: size);
      final play = t.getRect(find.byType(PanelButton));
      expect(play.width, size.width == 360 ? 320 : 600);
      expect(play.center.dx, size.width / 2);
      expect(t.getTopLeft(find.text('Opponent')).dx, play.left);
      await shot(t, 'wide_new_${size.width.toInt()}');
      await show(t, SettingsScreen(services: services), size: size);
      expect(t.getRect(find.byType(SwitchListTile).first).width, play.width);
      await shot(t, 'wide_settings_${size.width.toInt()}');
      await show(t, gamePage(game(moves: opera)), size: size);
      final resign = t.getRect(find.widgetWithText(PanelButton, 'Resign'));
      expect(resign.right, lessThanOrEqualTo(play.right));
      await shot(t, 'wide_game_${size.width.toInt()}');
      await close(t);
    });
  }

  testWidgets('from home to a game, a move, an answer, and back to continue', (t) async {
    await show(t, HomeScreen(services: services));
    await t.tap(find.text('Play the computer'));
    await t.pumpAndSettle();
    await t.tap(find.text('Club'));
    await t.pump();
    await t.tap(find.text('Play Theo'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('White, your move'), findsOneWidget);
    final semantics = t.ensureSemantics();
    await t.tap(find.bySemanticsLabel(RegExp('^e2')), warnIfMissed: false);
    await t.pump();
    await t.tap(find.bySemanticsLabel(RegExp('^e4')), warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Theo is thinking'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('e5'), findsWidgets);
    semantics.dispose();
    await t.tap(find.byType(BackButton));
    await t.pump();
    await t.pump(const Duration(seconds: 1));

    await t.pump(const Duration(seconds: 1));
    expect(find.text('Continue against Theo'), findsOneWidget);
    await close(t);
  });

  test('every lesson shows a real position', () {
    for (final (title, _, fen, piece, _) in LearnScreen.lessons) {
      final p = Chess.fromSetup(Setup.parseFen(fen));
      if (piece != null) expect(playerMoves(p)[piece], isNotNull, reason: title);
      expect(p.isCheckmate, title == 'The aim', reason: title);
      expect(p.isStalemate, title == 'Draws', reason: title);
    }
  });

  for (final (size, text) in [(const Size(360, 820), 1.0), (const Size(320, 568), 2.0)]) {
    testWidgets('how to play and about at ${size.width.toInt()} wide with text x$text', (t) async {
      await show(
        t,
        LearnScreen(services: services),
        size: size,
        text: text,
      );
      await shot(t, 'learn_${size.width.toInt()}');
      await t.scrollUntilVisible(find.text('Draws'), 300, scrollable: find.byType(Scrollable).first);
      await show(
        t,
        AboutScreen(services: services),
        size: size,
        text: text,
      );
      await shot(t, 'about_${size.width.toInt()}');
      await t.scrollUntilVisible(find.text('All licences'), 300, scrollable: find.byType(Scrollable).first);
      await close(t);
    });
  }

  testWidgets('the offer to learn goes away once it was used', (t) async {
    await show(t, HomeScreen(services: services));
    await t.tap(find.textContaining('New to chess?'));
    await t.pumpAndSettle();
    expect(find.text('Chess school'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.textContaining('New to chess?'), findsNothing);
    await close(t);
  });

  testWidgets('past games are offered once there are some', (t) async {
    await show(t, HomeScreen(services: services));
    await t.pumpAndSettle();
    expect(find.text('Past games'), findsNothing);
    final g = game(moves: 'e2e4 e7e5');
    await services.library.save(SavedGame(g.setup, g.game.resign(Side.white)));
    await t.pumpAndSettle();
    expect(find.text('Past games'), findsOneWidget);
    await services.library.delete(g);
    await t.pumpAndSettle();
    expect(find.text('Past games'), findsNothing);
    await services.library.keep(SavedGame(g.setup, g.game.resign(Side.white)));
    await show(t, const SizedBox());
    await show(t, HomeScreen(services: services));
    await t.pumpAndSettle();
    expect(find.text('Past games'), findsOneWidget, reason: 'also after a new start');
    await close(t);
  });

  testWidgets('resigning asks first', (t) async {
    await show(t, gamePage(game(moves: 'e2e4 e7e5')));
    await t.tap(find.text('Resign'));
    await t.pumpAndSettle();
    await t.tap(find.text('Keep playing'));
    await t.pumpAndSettle();
    expect(find.text('New game'), findsNothing);
    await t.tap(find.text('Resign'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Resign'));
    await t.pumpAndSettle();
    expect(find.text('Theo won. You resigned'), findsOneWidget);
    expect(find.text('New game'), findsOneWidget);
    await close(t);
  });

  testWidgets('the clock waits while Settings lie on top, also after leaving the app there', (t) async {
    await show(
      t,
      gamePage(
        game(
          moves: 'e2e4 e7e5',
          time: const TimeControl(initial: Duration(minutes: 3)),
        ),
      ),
    );
    String clock() => t
        .widgetList<Text>(find.byType(Text, skipOffstage: false))
        .map((w) => w.data ?? '')
        .where((s) => RegExp(r'^\d+:\d\d$').hasMatch(s))
        .last;
    await t.tap(find.byIcon(Icons.more_horiz));
    await t.pumpAndSettle();
    await t.tap(find.text('Settings'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    final before = clock();
    expect(phone.awake.last, isFalse, reason: 'no clock runs, so the screen may go dark');
    t.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2200)));
    await t.pump(const Duration(seconds: 3));
    expect(clock(), before);
    await t.tap(find.byType(BackButton).last);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2200)));
    await t.pump(const Duration(seconds: 1));
    expect(clock(), isNot(before), reason: 'and then it runs again');
    expect(phone.awake.last, isTrue);
    await close(t);
  });

  testWidgets('Back while choosing a piece closes only the choice', (t) async {
    var picked = 0;
    await show(t, const Text('home'));
    unawaited(
      Navigator.of(t.element(find.text('home'))).push(
        MaterialPageRoute<void>(
          builder: (_) => PromotionPicker(side: Side.white, onPicked: (r) => picked++),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(picked, 1);
    expect(find.byType(PromotionPicker), findsOneWidget, reason: 'the page itself decides');
    await close(t);
  });

  testWidgets('3D: every look opens it, 2D is one tap away, and it disappears when it fails', (t) async {
    final board = FakeBoard3D();
    services = AppServices(
      store: services.store,
      settings: services.settings,
      opponent: opponent,
      analyst: FakeAnalyst(),
      board3D: board,
    );
    services.settings.value = const Settings(look: Look.porcelain);
    await show(t, gamePage(game(moves: opera)));
    expect(find.byKey(FakeBoard3D.key), findsOneWidget);
    expect(LookTheme.of(t.element(find.text('Theo'))), Look.window, reason: 'the scene is dark wood');
    for (final words in ['Theo', 'You', '10 min + 5 sec', 'White, your move']) {
      final drawn = t.widget<RichText>(find.descendant(of: find.text(words), matching: find.byType(RichText)));
      expect(drawn.text.style!.color!.computeLuminance(), greaterThan(.5), reason: '"$words" lies on dark wood');
      expect(drawn.text.style!.fontFamily, 'packages/game_app/${Look.window.font}');
    }
    await shot(t, 'threeD_layout');
    // A change of mind while the camera was rising: stay in 3D.
    final rising = board.camera = Completer<bool>();
    await t.tap(find.text('2D'));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byKey(FakeBoard3D.key), findsOneWidget, reason: 'the camera is still on its way');
    board.camera = null;
    await t.tap(find.text('3D'));
    rising.complete(false);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(FakeBoard3D.key), findsOneWidget);
    await t.tap(find.text('2D'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(board.flat, [true, false, true]);
    expect(find.byType(Board2D), findsOneWidget);
    expect(LookTheme.of(t.element(find.text('Theo'))), Look.porcelain);
    await t.tap(find.text('3D'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(FakeBoard3D.key), findsOneWidget);
    await t.pump(const Duration(milliseconds: 500)); // The flat board has faded.
    await t.pump();
    expect(find.byType(Board2D), findsNothing);
    board.available.value = false;
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 50));
    await t.pump();
    expect(find.byType(Board2D), findsOneWidget);
    expect(find.text('3D'), findsNothing);
    await close(t);
  });

  testWidgets('review: from the game to the mistake, a better move, and another try', (t) async {
    final analyst = services.analyst as FakeAnalyst;
    scriptedReview(analyst);
    final g = game(moves: blunderGame);
    services.settings.value = const Settings(look: Look.porcelain);
    await show(t, gamePage(SavedGame(g.setup, g.game.resign(Side.white))));
    await t.tap(find.text('Review'));
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('Blunder'), findsWidgets);
    await shot(t, 'review');
    await t.tap(find.text('Show better move'));
    await t.pump(const Duration(milliseconds: 300));
    await shot(t, 'review_better');
    await t.tap(find.text('Try again'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Find a better move for White.'), findsOneWidget);
    await t.tap(find.byTooltip('First position'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('The start of the game'), findsOneWidget);
    await close(t);
  });

  for (final (size, text) in [(const Size(320, 568), 2.0), (const Size(820, 1180), 1.0)]) {
    testWidgets('review and past games fit ${size.width.toInt()} wide with text x$text', (t) async {
      scriptedReview(services.analyst as FakeAnalyst);
      final g = game(moves: blunderGame), done = SavedGame(g.setup, g.game.resign(Side.white));
      await services.library.save(done);
      await show(
        t,
        PastGamesScreen(services: services),
        size: size,
        text: text,
      );
      expect(find.text('You lost to Theo'), findsOneWidget);
      await shot(t, 'past_${size.width.toInt()}');
      await show(
        t,
        ReviewScreen(services: services, saved: done),
        size: size,
        text: text,
      );
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(Board2D), findsOneWidget);
      await shot(t, 'review_${size.width.toInt()}');
      await close(t);
    });
  }

  for (final (size, text) in [(const Size(360, 820), 1.0), (const Size(320, 568), 2.0)]) {
    testWidgets('a puzzle from start to end at ${size.width.toInt()} wide', (t) async {
      services = AppServices(
        store: services.store,
        settings: services.settings,
        opponent: opponent,
        analyst: FakeAnalyst(),
        puzzles: puzzleFiles([
          [twoMoves],
        ]),
      );
      await show(
        t,
        PuzzleScreen(services: services),
        size: size,
        text: text,
      );
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Find the best move for White'), findsOneWidget);
      final board = t.getTopLeft(find.byType(Board2D));
      await t.tap(find.text('Hint'));
      await t.pump(const Duration(milliseconds: 300));
      await shot(t, 'puzzle_${size.width.toInt()}');
      t.widget<Board2D>(find.byType(Board2D)).onMoveDragged!(Square.d2, Square.d3);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Not that one. Try again'), findsOneWidget);
      expect(find.text('Hint: look at your rook on d2'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Not that one. Try again. Hint: ')), findsOneWidget);
      if (text == 1) expect(t.getTopLeft(find.byType(Board2D)), board, reason: 'the board stays where it is');
      await t.tap(find.text('Solution'));
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Next puzzle'), findsOneWidget);
      await close(t);
    });
  }

  test('captured pieces, also after a promotion', () {
    final start = Chess.initial.board;
    Board at(String fen) => Setup.parseFen(fen).board;
    expect(lostPieces(start, start, Side.white), isEmpty);
    final promoted = at('rnbqkbnQ/pppppp1p/8/8/8/8/PPPPPPP1/RNBQKBNR w KQq - 0 5');
    expect(lostPieces(start, promoted, Side.white), isEmpty, reason: 'the pawn became a queen');
    expect(lostPieces(start, promoted, Side.black), [Role.rook, Role.pawn]);
    expect(lead(promoted, Side.white), 14);
  });

  test('clock text', () {
    String at(int ms) => clockText(Duration(milliseconds: ms));
    expect(at(402000), '6:42');
    expect(at(3729000), '1:02:09');
    expect(at(9940), '0:10');
    expect(at(9840), '0:09.9');
    expect(at(40), '0:00.1');
    expect(at(0), '0:00.0');
    expect(at(-5), '0:00.0');
  });
}
