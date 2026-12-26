import 'dart:async';

import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:game_app/game_app.dart';
import 'package:game_app/src/ui/friend_screens.dart';
import 'package:game_app/src/ui/home.dart';
import 'package:game_app/src/ui/invite_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:online_client/online_client.dart';

import 'fakes.dart';
import 'online_fakes.dart';
import 'screens_test.dart' show loadFonts, shots;

void main() {
  setUpAll(loadFonts);
  group('live game', () {
    late RecordedCues cues;
    late FakeOnlineGame game;
    GameSnapshot? finished;
    FriendGameController open(GameSnapshot? first, {Settings settings = const Settings(), DateTime Function()? now}) {
      cues = RecordedCues();
      finished = null;
      game = FakeOnlineGame(first);
      final c = FriendGameController(
        game: game,
        settings: ValueNotifier(settings),
        feedback: cues,
        onFinished: (g) => finished = g,
        now: now ?? DateTime.now,
      );
      addTearDown(c.dispose);
      return c;
    }

    test('your move is on the board at once and stays when the server agrees', () async {
      final c = open(snap(''));
      c
        ..tap(Square.e2)
        ..tap(Square.e4);
      expect(game.sent, ['e2e4']);
      expect(c.moves, ['e4']);
      expect(c.view.position.board.pieceAt(Square.e4), isNotNull);
      expect(c.yourTurn, isFalse);
      expect(c.view.legalMoves, isEmpty);
      game
        ..show(snap('e2e4'))
        ..answer!.complete();
      await pumpEventQueue();
      expect(c.moves, ['e4']);
      game.show(snap('e2e4 e7e5'));
      expect(c.moves, ['e4', 'e5']);
      expect(c.yourTurn, isTrue);
      expect(c.view.animate, isTrue);
    });

    test('a move that is not possible is explained and not sent', () {
      final c = open(snap(''))
        ..tap(Square.b1)
        ..tap(Square.b3);
      expect(c.notice, 'A knight goes two squares straight and one to the side.');
      c.tap(Square.a1);
      expect(c.notice, 'This rook cannot move right now.');
      c.refuse(Square.b1, Square.d2);
      expect(c.notice, 'Your own piece stands there.');
      expect(game.sent, isEmpty);
      c.drag(Square.e2, Square.e4);
      expect(c.notice, isNull);
    });

    test('the reason of a refused move does not hide an offer or a lost friend', () {
      final c = open(snap('e2e4 e7e5'))..refuse(Square.b1, Square.b3);
      expect(c.notice, isNotNull);
      game.show(snap('e2e4 e7e5', drawOffer: Side.black));
      expect(c.notice, isNull);
      c.refuse(Square.b1, Square.b3);
      game.show(snap('e2e4 e7e5', drawOffer: Side.black, awaySince: DateTime.now()));
      expect(c.notice, isNull);
      expect(c.view.arrows, isEmpty);
    });

    test('a refused move goes back with a reason', () async {
      final c = open(snap(''))..drag(Square.e2, Square.e4);
      game.answer!.completeError(const OnlineException(OnlineError.illegalMove));
      await pumpEventQueue();
      expect(c.moves, isEmpty);
      expect(c.notice, OnlineError.illegalMove.message);
      expect(c.yourTurn, isTrue);
    });

    test('an answer that comes too late never hides the result or an offer', () async {
      final c = open(snap(''))..drag(Square.e2, Square.e4);
      game
        ..show(
          snap(
            '',
            result: const OnlineResult(winner: Side.black, end: OnlineEnd.timeout),
          ),
        )
        ..answer!.completeError(const OnlineException(OnlineError.gameOver));
      await pumpEventQueue();
      expect(c.notice, isNull);
      await c.run(() async => throw const OnlineException(OnlineError.opponentGone));
      expect(c.notice, OnlineError.opponentGone.message, reason: 'this answers the rematch');

      final d = open(snap('e2e4 e7e5'));
      await d.run(() async => throw const OnlineException(OnlineError.offerTooSoon));
      expect(d.notice, isNotNull);
      game.show(snap('e2e4 e7e5', drawOffer: Side.black));
      expect(d.notice, isNull);
    });

    test('nothing can be moved on the friend\'s turn or while looking back', () {
      final c = open(snap('e2e4'))..drag(Square.d2, Square.d4);
      expect(game.sent, isEmpty);
      game.show(snap('e2e4 e7e5'));
      c
        ..goTo(0)
        ..drag(Square.d2, Square.d4);
      expect(game.sent, isEmpty);
      c.tap(Square.d2);
      expect(c.lookingBack, isFalse);
    });

    test('many moves after a break appear without a parade', () {
      final c = open(null);
      game.show(snap('e2e4 e7e5 g1f3 b8c6'));
      expect(c.view.animate, isFalse);
      game.show(snap('e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6'));
      expect(c.view.animate, isFalse);
    });

    test('a turn that ends takes the half-made promotion with it', () {
      const before = 'e2e4 d7d5 e4d5 c7c6 d5c6 d8d7 c6b7 d7d8';
      final c = open(snap(before))..drag(Square.b7, Square.a8);
      expect(c.promoting, isNotNull);
      game.show(
        snap(
          before,
          result: const OnlineResult(winner: Side.black, end: OnlineEnd.timeout),
        ),
      );
      expect(c.promoting, isNull);
      c.promote(Role.queen);
      expect(game.sent, isEmpty);
    });

    test('the end is heard and kept once; opening a finished game is silent', () {
      final over = snap(
        'e2e4',
        result: const OnlineResult(winner: Side.white, end: OnlineEnd.resignation),
      );
      open(snap('e2e4'));
      game
        ..show(over)
        ..show(over);
      expect(cues.cues, [Cue.win]);
      expect(finished, isNotNull);
      open(over);
      expect(cues.cues, isEmpty);
    });

    test('an absent friend can be claimed against after a minute', () {
      final start = DateTime.utc(2026, 12, 26, 12);
      var now = start.add(const Duration(seconds: 20));
      final c = open(
        snap('', awaySince: start, at: start),
        now: () => now,
      );
      expect(c.secondsUntilClaim, 40);
      now = start.add(const Duration(seconds: 61));
      expect(c.secondsUntilClaim, 0);
      game.show(snap('', at: start));
      expect(c.secondsUntilClaim, isNull);
    });

    test('every way an online game can end becomes a saved game', () {
      for (final (moves, winner, end) in [
        ('f2f3 e7e5 g2g4 d8h4', Side.black, OnlineEnd.checkmate),
        ('e2e4', Side.white, OnlineEnd.resignation),
        ('e2e4', Side.white, OnlineEnd.timeout),
        ('e2e4', Side.white, OnlineEnd.abandoned),
        ('e2e4', null, OnlineEnd.agreement),
        ('e2e4', null, OnlineEnd.timeoutDraw),
        ('g1f3 g8f6 f3g1 f6g8 g1f3 g8f6 f3g1 f6g8', null, OnlineEnd.threefold),
      ]) {
        final g = savedFriendGame(
          snap(
            moves,
            result: OnlineResult(winner: winner, end: end),
          ),
          DateTime.utc(2026),
        );
        expect(
          g?.game.result,
          GameResult(winner: winner, end: GameEnd.values.byName(end.name)),
          reason: end.name,
        );
        expect(SavedGame.fromJson(g!.toJson())!.setup.opponentName, 'Swift Knight');
      }
    });
  });

  group('pages', () {
    late AppServices services;
    late FakeApi api;
    late MemorySecrets secrets;
    late RecordedPhone phone;
    setUp(() {
      final store = MemoryStore();
      api = FakeApi();
      secrets = MemorySecrets();
      phone = RecordedPhone();
      services = AppServices(
        store: store,
        settings: SettingsController(store, const Settings()),
        opponent: FakeOpponent([]),
        analyst: FakeAnalyst(),
        online: OnlineAccount(api: api, secrets: secrets, store: store),
        phone: phone,
        website: Uri.parse('https://chess.example'),
      );
    });

    const won = OnlineResult(winner: Side.white, end: OnlineEnd.resignation);

    const away = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
    const back = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];

    Future<void> show(WidgetTester t, Widget page, {Size size = const Size(360, 820), double text = 1}) async {
      t.view
        ..physicalSize = size * 2
        ..devicePixelRatio = 2;
      t.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      await t.pumpWidget(
        MaterialApp(debugShowCheckedModeBanner: false, theme: services.settings.value.look.material, home: page),
      );
      await t.pump(const Duration(milliseconds: 300));
    }

    /// The status bar and the three buttons of Android take their part of the screen.
    void systemBars(WidgetTester t) {
      const bars = FakeViewPadding(top: 60, bottom: 96);
      t.view
        ..padding = bars
        ..viewPadding = bars;
    }

    Future<void> settle(WidgetTester t) async {
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    /// The page of an open friend game, on top of the page it is opened from.
    Future<void> open(WidgetTester t, FakeOnlineGame game) async {
      api.games['K7M2QX4P'] = game;
      final account = services.online!;
      await account.load();
      await account.saveProfile('Wandering Knight', 'fox');
      await account.enter('K7M2QX4P');
      await show(t, FriendScreen(services: services));
      await t.tap(find.text('Continue'));
      await settle(t);
    }

    Future<void> life(WidgetTester t, List<AppLifecycleState> states) async {
      for (final s in states) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await settle(t);
    }

    Future<void> shot(WidgetTester t, String name) async {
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

    testWidgets('from no player to an invite, a game, its end and a rematch', (t) async {
      final game = api.games['K7M2QX4P'] = FakeOnlineGame(snap('', status: OnlineStatus.open));
      await show(t, HomeScreen(services: services));
      await t.tap(find.text('Play a friend'));
      await settle(t);
      await shot(t, 'online_profile');
      await t.tap(find.text('Continue'));
      await settle(t);
      expect(secrets.values, hasLength(1));
      await shot(t, 'online_invite');
      await t.tap(find.text('Send an invite link'));
      await settle(t);
      expect(phone.shared, [
        'Play chess with me in Sunlit Chess. Tap the link to start:\nhttps://example.test/i/K7M2QX4P',
      ]);
      expect(find.textContaining('K7M2\u00a0QX4P'), findsOneWidget);
      await t.tap(find.text('Send the link'));
      expect(phone.shared, hasLength(2));
      await shot(t, 'online_waiting');
      game.show(snap('', status: OnlineStatus.starting));
      await settle(t);
      expect(find.textContaining('Swift Knight is not in the app right now'), findsOneWidget);
      game.show(snap('e2e4 e7e5'));
      await settle(t);
      expect(find.text('White, your move'), findsOneWidget);
      await shot(t, 'online_game');
      game.show(snap('e2e4 e7e5', drawOffer: Side.black));
      await settle(t);
      await t.tap(find.text('Accept'));
      expect(game.sent, contains('acceptDraw'));
      const draw = OnlineResult(winner: null, end: OnlineEnd.agreement);
      game.show(snap('e2e4 e7e5', result: draw, rematchOffer: Side.black));
      await settle(t);
      expect(find.text('Draw. Swift Knight wants a rematch'), findsOneWidget);
      expect(await services.library.finished(), hasLength(1));
      api.games['ABCDEFGH'] = FakeOnlineGame(snap('', gameId: 'ABCDEFGH', you: Side.black));
      game.show(snap('e2e4 e7e5', result: draw, rematchGameId: 'ABCDEFGH'));
      await settle(t);
      expect(api.calls, contains('open ABCDEFGH'));
      expect(game.closed, isTrue);
      expect(find.text('Black, waiting for Quiet Rook'), findsOneWidget);
      await t.tap(find.byType(BackButton));
      await settle(t);
      expect(find.text('Your open game'), findsOneWidget, reason: 'the rematch is still running');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a code: mistakes are explained, and capital letters do not matter', (t) async {
      secrets.values['online_identity'] = '{"playerId":"p","secret":"s","deletionCode":"c"}';
      api.games['K7M2QX4P'] = FakeOnlineGame(snap('', you: Side.black));
      await show(t, FriendScreen(services: services));
      await settle(t);
      expect(find.byType(TextField), findsNothing, reason: 'the link is the way; a code is only the way out');
      await t.tap(find.text('I have a code'));
      await settle(t);
      Future<void> join(String code) async {
        await t.enterText(find.byType(TextField), code);
        await t.ensureVisible(find.text('Join'));
        await t.tap(find.text('Join'));
        await settle(t);
      }

      await join('hello');
      expect(find.textContaining('8 letters'), findsOneWidget);
      api.wrong = OnlineError.inviteUsed;
      await join('k7m2qx4p');
      expect(find.text(OnlineError.inviteUsed.message), findsOneWidget);
      api.wrong = null;
      await join('k7m2 qx4p');
      expect(find.text('Black, waiting for Quiet Rook'), findsOneWidget);
      await t.tap(find.byType(BackButton));
      await settle(t);
      await services.online!.leave();
      await settle(t);
      await join('Play chess with me: https://chess.example/i/K7M2QX4P\nOr type this code in Sunlit Chess: K7M2QX4P');
      expect(
        find.text('Black, waiting for Quiet Rook'),
        findsOneWidget,
        reason: 'the whole message, as a friend copies it',
      );
      await t.pumpWidget(const SizedBox());
    });

    /// The whole app, as a link finds it.
    Future<void> start(WidgetTester t, {String? link, bool known = true}) async {
      if (known) {
        await services.online!.load();
        await services.online!.saveProfile('Wandering Knight', 'fox');
        api.calls.clear();
      }
      if (link != null) phone.tapLink(link);
      t.view
        ..physicalSize = const Size(720, 1640)
        ..devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(ChessApp(services: services));
      await settle(t);
    }

    const link = 'https://chess.example/i/K7M2QX4P';

    testWidgets('a link opens the app, shows who invites, and one tap plays', (t) async {
      api.games['K7M2QX4P'] = FakeOnlineGame(snap(''));
      await start(t, link: link);
      expect(find.text('Swift Knight wants to play chess with you'), findsOneWidget);
      expect(find.text('You play White\n10 min + 5 sec each'), findsOneWidget);
      expect(api.calls, ['look K7M2QX4P'], reason: 'looking does not join');
      await shot(t, 'invite_shown');
      await t.tap(find.text('Play'));
      await settle(t);
      expect(api.calls, ['look K7M2QX4P', 'join K7M2QX4P', 'open K7M2QX4P']);
      expect(find.text('White, your move'), findsOneWidget);
      phone.tapLink(link);
      await settle(t);
      expect(find.text('White, your move').hitTestable(), findsOneWidget, reason: 'this game is open already');
      phone.tapLink('https://chess.example/i/ABCDEFGH');
      await settle(t);
      await settle(t);
      expect(find.text('White, your move').hitTestable(), findsOneWidget, reason: 'its clock runs');
      expect(find.text('Finish this game first, then tap the link again.'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      await settle(t);
      await t.tap(find.byType(BackButton));
      await settle(t);
      expect(find.text('Play a friend').hitTestable(), findsOneWidget);
      phone.tapLink(link);
      await settle(t);
      expect(find.text('White, your move').hitTestable(), findsOneWidget, reason: 'the link leads back to the game');
      expect(api.calls.where((c) => c.startsWith('join')), hasLength(1));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a new player who was invited picks a picture and is asked nothing else', (t) async {
      api.games['K7M2QX4P'] = FakeOnlineGame(snap('', you: Side.black));
      await start(t, link: link, known: false);
      expect(find.textContaining('A friend invites you to a game.'), findsOneWidget);
      expect(find.textContaining('kept on our server in Germany').hitTestable(), findsOneWidget);
      expect(api.calls, isEmpty);
      await shot(t, 'invite_new_player');
      await t.tap(find.text('Continue'));
      await settle(t);
      await t.tap(find.text('Play'));
      await settle(t);
      expect(api.calls, ['guest', 'look K7M2QX4P', 'join K7M2QX4P', 'open K7M2QX4P']);
      expect(find.text('Black, waiting for Quiet Rook'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('an invite that cannot be played says why and has a way on', (t) async {
      await start(t);
      api.wrong = OnlineError.offline;
      phone.tapLink(link);
      await settle(t);
      expect(find.text(OnlineError.offline.message), findsOneWidget);
      api.wrong = null;
      await t.tap(find.text('Try again'));
      await settle(t);
      api.wrong = OnlineError.inviteUsed;
      await t.tap(find.text('Play'));
      await settle(t);
      expect(find.text(OnlineError.inviteUsed.message), findsOneWidget);
      expect(services.online!.open, isNull);
      phone.tapLink(link);
      await settle(t);
      expect(find.text(OnlineError.inviteUsed.message), findsOneWidget);
      await shot(t, 'invite_used');
      await t.tap(find.text('Back'));
      await settle(t);
      expect(find.text('Play a friend').hitTestable(), findsOneWidget);
      api
        ..wrong = null
        ..forgotten = true;
      phone.tapLink(link);
      await settle(t);
      expect(find.textContaining('no longer exists'), findsOneWidget);
      await t.tap(find.text('Continue'));
      await settle(t);
      expect(find.text('Play'), findsOneWidget, reason: 'the invite was not forgotten');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('links that are not invites change nothing', (t) async {
      await start(t);
      for (final other in [
        'https://evil.example/i/K7M2QX4P',
        'http://chess.example/i/K7M2QX4P',
        'https://chess.example/i/K7M2',
        'https://chess.example/delete',
        'mailto:somebody',
      ]) {
        phone.tapLink(other);
        await settle(t);
        expect(find.byType(InviteScreen), findsNothing, reason: other);
        expect(find.textContaining('not complete'), other.endsWith('/K7M2') ? findsOneWidget : findsNothing);
        await t.pump(const Duration(seconds: 5));
        await settle(t);
      }
      expect(api.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('an own invite gives way to a friend\'s, a friend who waits in it does not', (t) async {
      api.games['AAAAAAAA'] = FakeOnlineGame(snap('', gameId: 'AAAAAAAA', status: OnlineStatus.starting));
      api.games['K7M2QX4P'] = FakeOnlineGame(snap(''));
      await start(t);
      await services.online!.enter('AAAAAAAA', link: Uri.parse('https://chess.example/i/AAAAAAAA'));
      phone.tapLink(link);
      await settle(t);
      expect(find.text('The invite you have sent yourself is then cancelled.'), findsOneWidget);
      api.answers['cancel AAAAAAAA open'] = OnlineError.alreadyStarted;
      await t.tap(find.text('Play'));
      await settle(t);
      expect(services.online!.open?.gameId, 'AAAAAAAA');
      expect(api.calls, isNot(contains('join K7M2QX4P')));
      await shot(t, 'invite_other');
      await t.tap(find.text('Go to my other game'));
      await settle(t);
      expect(find.text('Almost ready'), findsOneWidget);
      api
        ..answers.clear()
        ..calls.clear();
      phone.tapLink(link);
      await settle(t);
      await t.tap(find.text('Play'));
      await settle(t);
      expect(api.calls, ['look K7M2QX4P', 'look K7M2QX4P', 'cancel AAAAAAAA open', 'join K7M2QX4P', 'open K7M2QX4P']);
      expect(services.online!.open?.gameId, 'K7M2QX4P');
      expect(find.text('White, your move'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('two friends who send each other links do not lose both games', (t) async {
      // The friend has taken back K7M2QX4P and sits in AAAAAAAA, the game of this phone.
      api.games['AAAAAAAA'] = FakeOnlineGame(snap('', gameId: 'AAAAAAAA', status: OnlineStatus.starting));
      await start(t);
      await services.online!.enter('AAAAAAAA', link: Uri.parse('https://chess.example/i/AAAAAAAA'));
      phone.tapLink(link);
      await settle(t);
      api.answers['look K7M2QX4P'] = OnlineError.notFound;
      await t.tap(find.text('Play'));
      await settle(t);
      expect(api.calls.where((c) => c.startsWith('cancel')), isEmpty);
      expect(find.textContaining('But you have another friend game open'), findsOneWidget);
      phone.tapLink(link);
      await settle(t);
      await t.tap(find.text('Go to my other game'));
      await settle(t);
      expect(find.text('Almost ready'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a game that ended unseen is kept and does not block the next invite', (t) async {
      api.games['AAAAAAAA'] = FakeOnlineGame(snap('e2e4 e7e5', gameId: 'AAAAAAAA', result: won));
      api.games['K7M2QX4P'] = FakeOnlineGame(snap(''));
      api.answers['cancel AAAAAAAA open'] = OnlineError.gameOver;
      await start(t);
      await services.online!.enter('AAAAAAAA');
      phone.tapLink(link);
      await settle(t);
      await t.tap(find.text('Play'));
      await settle(t);
      expect(find.text('White, your move'), findsOneWidget);
      expect(await services.library.finished(), hasLength(1));
      expect(services.online!.open?.gameId, 'K7M2QX4P');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a link tapped while a finished game is on screen opens the next one', (t) async {
      final game = api.games['AAAAAAAA'] = FakeOnlineGame(snap('e2e4 e7e5', gameId: 'AAAAAAAA'));
      api.games['K7M2QX4P'] = FakeOnlineGame(snap(''));
      await start(t);
      await services.online!.enter('AAAAAAAA');
      await t.tap(find.text('Play a friend'));
      await settle(t);
      await t.tap(find.text('Continue'));
      await settle(t);
      // The friend has resigned, but this phone hears of it only after coming back with the link.
      phone.tapLink(link);
      await t.pump(const Duration(milliseconds: 300));
      game.show(snap('e2e4 e7e5', gameId: 'AAAAAAAA', result: won));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 50));
      await t.pump(const Duration(milliseconds: 250));
      await t.tap(find.text('Play'));
      await settle(t);
      expect(find.text('White, your move'), findsOneWidget);
      expect(api.calls.where((c) => c.startsWith('cancel')), isEmpty);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a player whose answer got lost comes in with the same link', (t) async {
      api.games['K7M2QX4P'] = FakeOnlineGame(snap(''));
      api.answers['look K7M2QX4P'] = OnlineError.inviteUsed;
      await start(t, link: link);
      expect(find.text('White, your move'), findsOneWidget);
      api.answers['join ABCDEFGH'] = OnlineError.inviteUsed;
      api.answers['look ABCDEFGH'] = OnlineError.inviteUsed;
      await t.tap(find.byType(BackButton));
      await settle(t);
      await services.online!.leave();
      phone.tapLink('https://chess.example/i/ABCDEFGH');
      await settle(t);
      expect(find.text(OnlineError.inviteUsed.message), findsOneWidget, reason: 'somebody else has it');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a game opened again at once stays protected', (t) async {
      final game = FakeOnlineGame(snap('e2e4 e7e5'));
      await open(t, game);
      await t.tap(find.byType(BackButton));
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      api.games['K7M2QX4P'] = FakeOnlineGame(snap('e2e4 e7e5'));
      await t.tap(find.text('Continue'));
      await settle(t);
      expect(services.online!.shown?.status, OnlineStatus.playing);
      await t.tap(find.byType(BackButton));
      await settle(t);
      expect(services.online!.shown, isNull);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('the app list opens once for a new invite and not again on coming back', (t) async {
      api.games['K7M2QX4P'] = FakeOnlineGame(snap('', status: OnlineStatus.open));
      await start(t);
      await t.tap(find.text('Play a friend'));
      await settle(t);
      await t.tap(find.text('Send an invite link'));
      await settle(t);
      expect(phone.shared, hasLength(1));
      await life(t, away);
      api.games['K7M2QX4P'] = FakeOnlineGame(snap('', status: OnlineStatus.open));
      await life(t, back);
      expect(find.text('Waiting for your friend'), findsOneWidget);
      phone.tapLink(link);
      await settle(t);
      expect(find.text('Waiting for your friend').hitTestable(), findsOneWidget, reason: 'trying the own link');
      await t.tap(find.byType(BackButton));
      await settle(t);
      await t.tap(find.text('Continue'));
      await settle(t);
      expect(phone.shared, hasLength(1));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('an unknown player starts afresh, and deleting asks first', (t) async {
      secrets.values['online_identity'] = '{"playerId":"p","secret":"s","deletionCode":"AAAA-BBBB"}';
      final game = api.games['K7M2QX4P'] = FakeOnlineGame();
      await show(t, FriendScreen(services: services));
      await settle(t);
      await t.tap(find.text('Send an invite link'));
      await settle(t);
      game.fail(OnlineError.unauthorized);
      await settle(t);
      await t.tap(find.text('Back'));
      await settle(t);
      expect(find.text('Choose your player'), findsOneWidget);
      expect(secrets.values, isEmpty);
      await t.tap(find.text('Continue'));
      await settle(t);
      await t.tap(find.text('Change'));
      await settle(t);
      await t.scrollUntilVisible(find.text('Delete my online data'), 200, scrollable: find.byType(Scrollable).first);
      await t.ensureVisible(find.text('Delete my online data'));
      await settle(t);
      await shot(t, 'online_data');
      await t.tap(find.text('Delete my online data'));
      await settle(t);
      expect(api.calls, isNot(contains('delete')));
      expect(find.textContaining('Your friend can still see the moves for up to 30 days'), findsOneWidget);
      await shot(t, 'online_delete');
      await t.tap(find.widgetWithText(FilledButton, 'Delete'));
      await settle(t);
      expect(api.calls, contains('delete'));
      expect(secrets.values, isEmpty);
      await t.pumpWidget(const SizedBox());
    });

    for (final (error, next) in [
      (OnlineError.unauthorized, 'Choose your player'),
      (OnlineError.notFound, 'Invite a friend'),
    ]) {
      testWidgets('the back arrow leads on after ${error.name}, not round in circles', (t) async {
        final game = FakeOnlineGame();
        await open(t, game);
        game.fail(error);
        await settle(t);
        expect(find.text(error.message), findsOneWidget);
        await t.tap(find.byType(BackButton));
        await settle(t);
        expect(find.text(next), findsOneWidget);
        expect(find.text('Continue'), error == OnlineError.unauthorized ? findsOneWidget : findsNothing);
        expect(services.online!.open, isNull);
        expect(services.online!.me, error == OnlineError.unauthorized ? isNull : isNotNull);
        expect(services.online!.gone, error == OnlineError.unauthorized);
        await t.pumpWidget(const SizedBox());
      });
    }

    testWidgets('a game open on another screen stays open here after going back', (t) async {
      final game = FakeOnlineGame();
      await open(t, game);
      game.fail(OnlineError.replaced);
      await settle(t);
      await t.tap(find.byType(BackButton));
      await settle(t);
      expect(find.text('Continue'), findsOneWidget);
      expect(services.online!.me, isNotNull);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a saved player that cannot be read is not replaced by a new one', (t) async {
      secrets
        ..values['online_identity'] = '{"playerId":"p","secret":"s","deletionCode":"c"}'
        ..locked = true;
      await show(t, FriendScreen(services: services));
      await settle(t);
      expect(find.text('Choose your player'), findsNothing);
      expect(find.textContaining('on the web page chess.example/delete.'), findsOneWidget);
      await shot(t, 'online_unreadable');
      secrets.locked = false;
      await t.tap(find.text('Try again'));
      await settle(t);
      expect(find.text('Invite a friend'), findsOneWidget);
      expect(api.calls, isNot(contains('guest')));
      await t.pumpWidget(const SizedBox());
    });

    test('a server that forgot the player gets no new one unasked, and the name and picture stay', () async {
      final account = services.online!;
      await account.load();
      for (final (ask, name) in [
        (() => account.invite(const OnlineTime(initial: Duration(minutes: 5)), null), 'Wandering Knight'),
        (() => account.join('K7M2QX4P'), 'Wandering Knight'),
        (() => account.saveProfile('Quiet Rook', 'fox'), 'Quiet Rook'),
      ]) {
        await account.saveProfile('Wandering Knight', 'fox');
        api
          ..calls.clear()
          ..forgotten = true;
        await expectLater(ask(), throwsA(isA<OnlineException>()));
        expect(api.calls, isNot(contains('guest')));
        expect(secrets.values, isEmpty);
        expect((account.me, account.gone, account.name, account.avatar), (null, true, name, 'fox'));
        final later = OnlineAccount(api: api, secrets: secrets, store: services.store);
        await later.load();
        expect((later.me, later.name, later.avatar), (null, name, 'fox'), reason: 'also after a new start');
      }
      await account.saveProfile('Quiet Rook', 'fox');
      expect(account.gone, isFalse);
      await account.enter('K7M2QX4P');
      api.forgotten = true;
      await account.cancelInvite();
      expect(account.open, isNull);
    });

    for (final way in ['invite', 'join', 'save']) {
      testWidgets('a server that forgot the player leads to a new one without a dead end: $way', (t) async {
        const gone = 'Your online player no longer exists. Continue to make a new one.';
        final account = services.online!;
        await account.load();
        await account.saveProfile('Wandering Knight', 'fox');
        await show(t, FriendScreen(services: services));
        api
          ..calls.clear()
          ..forgotten = true;
        if (way == 'invite') {
          await t.tap(find.text('Send an invite link'));
        } else if (way == 'join') {
          await t.tap(find.text('I have a code'));
          await settle(t);
          await t.enterText(find.byType(TextField), 'K7M2QX4P');
          await t.ensureVisible(find.text('Join'));
          await t.tap(find.text('Join'));
        } else {
          await t.tap(find.text('Change'));
          await settle(t);
          expect(find.text('Privacy policy'), findsNothing);
          await t.tap(find.text('Save'));
        }
        await settle(t);
        expect(find.text('Choose your player'), findsOneWidget);
        expect(find.text(gone), findsOneWidget);
        expect(find.text('Your player'), findsNothing);
        expect(api.calls, isNot(contains('guest')));
        await shot(t, 'online_gone_$way');
        await t.tap(find.text('Continue'));
        await settle(t);
        expect(api.calls, contains('guest'));
        expect(find.text('Wandering Knight'), findsOneWidget, reason: 'it was the first choice');
        expect(find.text(OnlineError.unauthorized.message), findsNothing);
        if (way == 'join') {
          expect(find.text('K7M2QX4P'), findsOneWidget, reason: 'nobody likes to type it twice');
          await t.ensureVisible(find.text('Join'));
          await t.tap(find.text('Join'));
        } else {
          await t.tap(find.text('Send an invite link'));
        }
        await settle(t);
        expect(account.open?.gameId, 'K7M2QX4P');
        await t.pumpWidget(const SizedBox());
      });
    }

    testWidgets('what the server keeps is said before the first player is made', (t) async {
      for (final look in Look.values) {
        services.settings.value = Settings(look: look);
        for (final (size, text) in [
          (const Size(360, 640), 1.0),
          (const Size(360, 720), 1.3),
          (const Size(360, 760), 1.3),
          (const Size(360, 780), 1.3),
          (const Size(411, 914), 1.6),
          (const Size(360, 820), 1.0),
          (const Size(360, 820), 1.3),
        ]) {
          await t.pumpWidget(const SizedBox());
          systemBars(t);
          await show(
            t,
            FriendScreen(services: services),
            size: size,
            text: text,
          );
          await settle(t);
          expect(find.textContaining('kept on our server in Germany').hitTestable(), findsOneWidget);
          expect(find.text('Privacy policy').hitTestable(), findsOneWidget);
          expect(t.getSize(find.byType(ListView)).height, greaterThanOrEqualTo(300), reason: 'room to choose');
          await shot(t, 'online_choose_${look.name}_${size.width.toInt()}x${size.height.toInt()}_$text');
        }
      }
      await t.tap(find.text('Privacy policy'));
      await settle(t);
      expect(phone.opened, [Uri.parse('https://chess.example/privacy')]);
      expect(find.text('https://chess.example/privacy'), findsNothing);
      phone.browser = false;
      await t.tap(find.text('Privacy policy'));
      await settle(t);
      expect(find.text('https://chess.example/privacy').hitTestable(), findsOneWidget);
      await shot(t, 'online_choose_address');
      expect(api.calls, isEmpty);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('without a website there is no button for it', (t) async {
      services = AppServices(
        store: services.store,
        settings: services.settings,
        opponent: services.opponent,
        analyst: services.analyst,
        online: services.online,
      );
      await show(t, FriendScreen(services: services));
      await settle(t);
      expect(find.textContaining('server in Germany'), findsOneWidget);
      expect(find.text('Privacy policy'), findsNothing);
      secrets.locked = true;
      services.online!.dispose();
      services = AppServices(
        store: services.store,
        settings: services.settings,
        opponent: services.opponent,
        analyst: services.analyst,
        online: OnlineAccount(api: api, secrets: secrets, store: services.store),
      );
      await t.pumpWidget(const SizedBox());
      await show(t, FriendScreen(services: services));
      await settle(t);
      expect(find.text('Start with a new player'), findsOneWidget);
      expect(find.textContaining('/delete'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('all of the new words can be reached on a small screen with large text', (t) async {
      const size = Size(320, 568);
      systemBars(t);
      await show(t, FriendScreen(services: services), size: size, text: 2);
      await settle(t);
      final list = find.byType(Scrollable).first;
      await shot(t, 'online_choose_320_top');
      await t.scrollUntilVisible(find.text('Privacy policy'), 200, scrollable: list);
      await settle(t);
      await shot(t, 'online_choose_320_end');
      await t.tap(find.text('Privacy policy'));
      expect(phone.opened, hasLength(1));
      await services.online!.saveProfile('Wandering Knight', 'fox');
      await services.online!.enter('K7M2QX4P');
      await show(t, ProfileScreen(services: services, editing: true), size: size, text: 2);
      await t.scrollUntilVisible(find.text('Delete my online data'), 200, scrollable: list);
      await settle(t);
      await t.tap(find.text('Delete my online data'));
      await settle(t);
      await shot(t, 'online_delete_320');
      final words = find.textContaining('This cannot be undone.');
      expect(t.getBottomLeft(words).dy, greaterThan(size.height), reason: 'longer than the screen');
      await t.drag(find.text('Delete your online data?'), const Offset(0, -2000));
      await settle(t);
      expect(t.getBottomLeft(words).dy, lessThan(t.getTopLeft(find.text('Keep it')).dy));
      await t.tap(find.text('Keep it'));
      await settle(t);
      secrets.locked = true;
      services = AppServices(
        store: services.store,
        settings: services.settings,
        opponent: services.opponent,
        analyst: services.analyst,
        online: OnlineAccount(api: api, secrets: secrets, store: services.store),
        website: services.website,
      );
      await show(t, FriendScreen(services: services), size: size, text: 2);
      await t.scrollUntilVisible(find.text('Start with a new player'), 200, scrollable: list);
      await shot(t, 'online_unreadable_320');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('an accepted rematch comes to the front, also over a review', (t) async {
      final game = FakeOnlineGame(snap('e2e4 e7e5', result: won, rematchOffer: Side.white));
      await open(t, game);
      await t.tap(find.text('Review'));
      await settle(t);
      api.games['ABCDEFGH'] = FakeOnlineGame(snap('', gameId: 'ABCDEFGH', you: Side.black));
      game.show(snap('e2e4 e7e5', result: won, rematchGameId: 'ABCDEFGH'));
      await settle(t);
      expect(find.text('Black, waiting for Quiet Rook').hitTestable(), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a rematch accepted behind a locked screen comes to the front, also over a review', (t) async {
      final game = FakeOnlineGame(snap('e2e4 e7e5', result: won, rematchOffer: Side.white));
      await open(t, game);
      await t.tap(find.text('Review'));
      await settle(t);
      await life(t, away);
      api.games['ABCDEFGH'] = FakeOnlineGame(snap('', gameId: 'ABCDEFGH', you: Side.black));
      game.show(snap('e2e4 e7e5', result: won, rematchGameId: 'ABCDEFGH'));
      await settle(t);
      await life(t, back);
      expect(find.text('Black, waiting for Quiet Rook').hitTestable(), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a rematch accepted while the page slides away starts nothing and closes nothing else', (t) async {
      final game = FakeOnlineGame(snap('e2e4 e7e5', result: won, rematchOffer: Side.white));
      await open(t, game);
      await t.tap(find.byType(BackButton));
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      api.games['ABCDEFGH'] = FakeOnlineGame(snap('', gameId: 'ABCDEFGH'));
      game.show(snap('e2e4 e7e5', result: won, rematchGameId: 'ABCDEFGH'));
      await settle(t);
      expect(find.text('Continue').hitTestable(), findsOneWidget);
      expect(services.online!.open?.gameId, 'ABCDEFGH');
      expect(api.calls, isNot(contains('open ABCDEFGH')));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('leaving takes a rematch back that the server has not confirmed yet', (t) async {
      for (final (offer, label) in [(null, 'Rematch'), (Side.black, 'Accept')]) {
        final game = FakeOnlineGame(snap('e2e4 e7e5', result: won, rematchOffer: offer));
        await open(t, game);
        await t.tap(find.text(label));
        await t.pump();
        await t.tap(find.byType(BackButton));
        await settle(t);
        expect(game.sent, containsAllInOrder(['offerRematch', 'declineRematch']), reason: label);
        expect(game.closed, isTrue);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a sentence about the last game does not follow into the rematch', (t) async {
      final game = FakeOnlineGame(snap('', status: OnlineStatus.starting));
      await open(t, game);
      api.wrong = OnlineError.alreadyStarted;
      await t.tap(find.text('Leave this game'));
      await settle(t);
      expect(find.text(OnlineError.alreadyStarted.message), findsOneWidget);
      api.wrong = null;
      game.show(snap('e2e4 e7e5', result: won));
      await settle(t);
      api.games['ABCDEFGH'] = FakeOnlineGame(snap('', gameId: 'ABCDEFGH', status: OnlineStatus.starting));
      game.show(snap('e2e4 e7e5', result: won, rematchGameId: 'ABCDEFGH'));
      await settle(t);
      expect(find.text('Almost ready'), findsOneWidget);
      expect(find.text(OnlineError.alreadyStarted.message), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('no game starts while the app is not on screen', (t) async {
      final game = FakeOnlineGame(snap('', status: OnlineStatus.open));
      await open(t, game);
      await life(t, away);
      expect(game.closed, isTrue);
      final again = api.games['K7M2QX4P'] = FakeOnlineGame(snap('', status: OnlineStatus.open));
      await life(t, back);
      expect(find.text('Waiting for your friend'), findsOneWidget);
      again.show(snap('e2e4 e7e5'));
      await settle(t);
      await life(t, away);
      expect(again.closed, isFalse, reason: 'a running game stays connected');
      again.show(snap('e2e4 e7e5', result: won, rematchGameId: 'ABCDEFGH'));
      await settle(t);
      expect(api.calls, isNot(contains('open ABCDEFGH')));
      api.games['ABCDEFGH'] = FakeOnlineGame(snap('', gameId: 'ABCDEFGH'));
      await life(t, back);
      expect(api.calls, contains('open ABCDEFGH'));
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('leaving takes a rematch offer back', (t) async {
      final game = FakeOnlineGame(snap('e2e4 e7e5', result: won, rematchOffer: Side.white));
      await open(t, game);
      await t.tap(find.byType(BackButton));
      await settle(t);
      expect(game.sent, contains('declineRematch'));
      expect(game.closed, isTrue);
      expect(services.online!.open, isNull);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('the same finished game is kept once, also when its code is used again', (t) async {
      final over = snap('e2e4 e7e5', result: won);
      var game = FakeOnlineGame();
      await open(t, game);
      game.show(over);
      await settle(t);
      final kept = await services.library.finished();
      expect(kept, hasLength(1));
      Future<void> again() async {
        await t.tap(find.byType(BackButton));
        await settle(t);
        game = api.games['K7M2QX4P'] = FakeOnlineGame();
        await services.online!.enter('K7M2QX4P');
        await settle(t);
        await t.tap(find.text('Continue'));
        await settle(t);
        game.show(over);
        await settle(t);
      }

      await again();
      expect(await services.library.finished(), hasLength(1));
      await services.library.delete(kept.single);
      await again();
      expect(await services.library.finished(), isEmpty, reason: 'deleted stays deleted');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a slow cancel shows no error, closes one page, and leaves a newer invite alone', (t) async {
      final game = FakeOnlineGame(snap('', status: OnlineStatus.open));
      await open(t, game);
      final slow = api.cancelling = Completer<void>();
      await t.tap(find.text('Cancel the invite'));
      await t.pump();
      game.fail(OnlineError.notFound);
      await settle(t);
      expect(find.text(OnlineError.notFound.message), findsNothing);
      slow.complete();
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text(OnlineError.notFound.message), findsNothing);
      await settle(t);
      expect(find.text('Send an invite link'), findsOneWidget);

      final account = services.online!, second = api.cancelling = Completer<void>();
      await account.enter('AAAAAAAA');
      final cancelled = account.cancelInvite();
      await account.enter('BBBBBBBB');
      second.complete();
      await cancelled;
      expect(account.open?.gameId, 'BBBBBBBB');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a phone that cannot save the player says so and leaves nothing on the server', (t) async {
      secrets.full = true;
      await show(t, FriendScreen(services: services));
      await settle(t);
      await t.tap(find.text('Continue'));
      await settle(t);
      expect(find.textContaining('went wrong on this phone'), findsOneWidget);
      expect(api.calls, ['guest', 'delete']);
      secrets.full = false;
      await t.tap(find.text('Continue'));
      await settle(t);
      expect(find.text('Invite a friend'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('the screen stays on only while a game runs, also when pages overlap', (t) async {
      final game = FakeOnlineGame(snap('', status: OnlineStatus.open));
      await open(t, game);
      expect(phone.awake, isEmpty);
      game.show(snap('e2e4 e7e5'));
      await settle(t);
      expect(phone.awake, [true]);
      await t.tap(find.byType(BackButton));
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      final again = api.games['K7M2QX4P'] = FakeOnlineGame();
      await t.tap(find.text('Continue'));
      again.show(snap('e2e4 e7e5'));
      await settle(t);
      again.show(snap('e2e4 e7e5 g1f3'));
      await settle(t);
      expect(phone.awake.last, isTrue);
      again.show(snap('e2e4 e7e5 g1f3', result: won));
      await settle(t);
      expect(phone.awake.last, isFalse);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a friend game does not touch the unfinished computer game', (t) async {
      final own = SavedGame(
        GameSetup.start(level: OpponentLevel.club, human: Side.white, now: DateTime.now()),
        ChessGame.start().play(NormalMove.fromUci('e2e4')),
      );
      await services.library.save(own);
      final over = snap(
        'e2e4',
        result: const OnlineResult(winner: Side.white, end: OnlineEnd.resignation),
      );
      await services.library.keep(savedFriendGame(over, DateTime.utc(2026))!);
      expect((await services.library.current())!.setup.id, own.setup.id);
      expect(await services.library.finished(), hasLength(1));
    });

    for (final (size, text) in [(const Size(320, 568), 2.0), (const Size(820, 1180), 1.0)]) {
      testWidgets('online pages fit ${size.width.toInt()} wide with text x$text', (t) async {
        secrets.values['online_identity'] = '{"playerId":"p","secret":"s","deletionCode":"AAAA-BBBB-CCCC-DDDD"}';
        final game = api.games['K7M2QX4P'] = FakeOnlineGame(snap('', status: OnlineStatus.open));
        await services.online!.load();
        await services.online!.saveProfile('Wandering Knight', 'fox');
        await services.online!.invite(const OnlineTime(initial: Duration(minutes: 5)), null);
        for (final page in [
          FriendScreen(services: services),
          ProfileScreen(services: services, editing: true),
          InviteScreen(services: services, code: 'ABCDEFGH'),
          FriendGameScreen(services: services),
        ]) {
          await show(t, page, size: size, text: text);
          await settle(t);
        }
        await shot(t, 'online_wait_${size.width.toInt()}');
        game.show(snap('e2e4 e7e5', drawOffer: Side.black));
        await settle(t);
        await shot(t, 'online_draw_${size.width.toInt()}');
        await t.pumpWidget(const SizedBox());
      });
    }
  });
}
