import 'package:board_api/board_api.dart';
import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:game_app/game_app.dart';
import 'package:game_app/src/text/languages.dart';
import 'package:game_app/src/text/move_text.dart';
import 'package:game_app/src/text/texts.dart';
import 'package:game_app/src/text/texts_en.dart';
import 'package:game_app/src/ui/settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:online_client/online_client.dart';
import 'package:review_core/review_core.dart';

import 'fakes.dart';

/// Made up for these tests: German letters and dates, and a few words.
class _Other extends TextsEn {
  const _Other([this.languageCode = 'de']);
  @override
  final String languageCode;
  @override
  String get languageName => 'Anders';
  @override
  Map<Role, String> get pieceLetters => const {
    Role.king: 'K',
    Role.queen: 'D',
    Role.rook: 'T',
    Role.bishop: 'L',
    Role.knight: 'S',
  };
  @override
  String get settings => 'Anderes';
  @override
  String get playComputer => 'Computerspiel';
  @override
  String get newGame => 'Neues Spiel';
  @override
  String yourMove(Side you, {required bool check}) => 'Am Zug';
  @override
  String squareName(Square square, Piece? piece) => 'Feld ${square.name}';
}

void main() {
  tearDown(() {
    languages = const {Language.en: TextsEn()};
    texts = const TextsEn();
  });

  group('moves', () {
    test('are shown with the letters of the language', () {
      expect(moveText('Nbxd2+'), 'Nbxd2+');
      expect(moveText('exd8=Q#'), 'exd8=Q#');
      texts = const _Other();
      expect(moveText('Nbxd2+'), 'Sbxd2+');
      expect(moveText('O-O'), 'O-O');
      expect(moveText('O-O-O+'), 'O-O-O+');
      expect(moveText('exd8=Q#'), 'exd8=D#');
      expect(moveText('e4'), 'e4');
      expect(moveText('bxc3'), 'bxc3');
      expect(
        [
          for (final m in ['Kf1', 'Qh5', 'Rad1', 'Bb5']) moveText(m),
        ],
        ['Kf1', 'Dh5', 'Tad1', 'Lb5'],
      );
    });

    test('stand in braces in the texts of the lessons', () {
      expect(withMoves('White plays {Nf3}, then {O-O}.'), 'White plays Nf3, then O-O.');
      texts = const _Other();
      expect(
        withMoves('Black answers {Nf6} or {e8=Q+}. No Bishop here.'),
        'Black answers Sf6 or e8=D+. No Bishop here.',
      );
    });

    test('are taken apart to be said', () {
      final m = MoveParts.of('Qh4xe1#')!;
      expect((m.role, m.from, m.takes, m.to, m.check, m.mate), (Role.queen, 'h4', true, Square.e1, false, true));
      expect(MoveParts.of('O-O-O+')!.castling, CastlingSide.queen);
      expect(MoveParts.of('not a move'), isNull);
    });

    test('have the same letters in the explanations of the review', () {
      final knight = ReviewPly(
        position: Chess.initial,
        move: NormalMove.fromUci('a2a3'),
        evalBefore: const ReviewEval(centipawns: 100),
        evalAfter: const ReviewEval(centipawns: -300),
        best: NormalMove.fromUci('g1f3'),
      );
      final move = reviewGame([knight]).moves.single;
      expect(explainMove(move, words: texts, showMove: moveText), contains('Nf3 was'));
      texts = const _Other();
      expect(explainMove(move, words: texts, showMove: moveText), contains('Sf3 was'));
    });
  });

  group('the language', () {
    test('is saved and restored, and an unknown one means that of the phone', () async {
      final store = MemoryStore();
      final settings = await SettingsController.load(store);
      expect(settings.value.language, Language.system);
      settings.change((s) => s.copyWith(language: Language.hr));
      expect((await SettingsController.load(store)).value.language, Language.hr);
      expect(Settings.fromJson(const {'language': 'xx'}).language, Language.system);
      expect(Settings.fromJson(const {'language': 7}).language, Language.system);
    });

    test('fits the phone unless one is chosen', () {
      Language phone(String code, [String? country]) => languageFor(Language.system, Locale(code, country));
      expect([phone('de'), phone('de', 'AT')], everyElement(Language.de));
      expect([
        for (final c in ['hr', 'bs', 'sh', 'cnr']) phone(c),
      ], everyElement(Language.hr));
      expect([phone('sr'), phone('mk')], everyElement(Language.sr));
      expect([phone('en'), phone('fr'), phone('sl')], everyElement(Language.en));
      expect(languageFor(Language.sr, const Locale('de')), Language.sr);
    });

    test('is English as long as its texts do not exist', () {
      for (final l in Language.values) {
        expect(textsFor(l, const Locale('de')).languageCode, 'en', reason: l.name);
      }
      languages = const {Language.en: TextsEn(), Language.de: _Other()};
      expect(textsFor(Language.system, const Locale('de', 'CH')).languageCode, 'de');
      expect(textsFor(Language.en, const Locale('de')).languageCode, 'en');
      expect(textsFor(Language.sr, const Locale('de')).languageCode, 'en');
    });

    test('goes to the boards as well', () {
      texts = const _Other();
      expect(describeSquare(Chess.initial, Square.e4), 'Feld e4');
    });

    test('chooses a font that has its letters', () {
      expect({for (final l in Look.values) l.font}, hasLength(3));
      texts = const _Other('sr');
      for (final l in Look.values) {
        expect(l.font, 'Alegreya Sans');
        expect(l.material.textTheme.bodyMedium!.fontFamily, 'packages/game_app/Alegreya Sans');
      }
    });
  });

  test('every value has a text of its own', () {
    void differ(Iterable<String> all) {
      expect(all.toSet(), hasLength(all.length));
      expect(all, everyElement(isNotEmpty));
    }

    differ(OpponentLevel.values.map(texts.levelName));
    differ(OpponentLevel.values.map(texts.computerAt));
    differ(MoveLabel.values.map(texts.moveLabel));
    differ(HowTo.values.map(texts.howToText));
    expect(texts.onlineError(OnlineError.offline), 'There is no connection right now.');
    expect(texts.resultWhy(GameEnd.resignation, won: true, opponent: null), 'Your friend resigned');
    expect(texts.puzzleRating(1000, change: 0), 'Your puzzle rating: 1000');
    expect(texts.puzzleRating(1012, change: 12), 'Your puzzle rating: 1012 (+12)');
    expect(texts.puzzleRating(990, change: -10), 'Your puzzle rating: 990 (-10)');
  });

  group('the app', () {
    late AppServices services;
    late MemoryStore store;
    setUp(() {
      languages = const {Language.en: TextsEn(), Language.de: _Other()};
      store = MemoryStore();
      services = AppServices(
        store: store,
        settings: SettingsController(store, const Settings()),
        opponent: FakeOpponent([]),
        analyst: FakeAnalyst(),
      );
    });

    Future<void> open(WidgetTester t) async {
      t.view
        ..physicalSize = const Size(720, 1640)
        ..devicePixelRatio = 2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      await t.pumpWidget(ChessApp(services: services));
      await t.pump(const Duration(seconds: 1));
    }

    SavedGame game(String moves) {
      var g = ChessGame.start();
      for (final m in moves.split(' ')) {
        g = g.play(NormalMove.fromUci(m));
      }
      final setup = GameSetup.start(level: OpponentLevel.club, human: Side.white, now: DateTime(2026, 12, 24));
      return SavedGame(setup, g);
    }

    testWidgets('changes at once, also the game below the settings', (t) async {
      await services.library.save(game('g1f3 g8f6'));
      await open(t);
      await t.tap(find.text('Continue against Theo'));
      await t.pumpAndSettle();
      expect(find.text('White, your move'), findsOneWidget);
      expect(find.text('Nf3'), findsOneWidget);
      await t.tap(find.byTooltip('More'));
      await t.pumpAndSettle();
      await t.tap(find.text('Settings'));
      await t.pumpAndSettle();
      expect(find.text('Automatic'), findsOneWidget);
      await t.tap(find.text('Anders'));
      await t.pump();
      expect(find.text('Anderes'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);
      // Before going back: the page that is covered has changed as well.
      expect(find.text('Am Zug', skipOffstage: false), findsOneWidget);
      await t.pumpAndSettle();
      await t.tap(find.byType(BackButton).last);
      await t.pumpAndSettle();
      expect(find.text('Am Zug'), findsOneWidget);
      expect(find.text('Sf3'), findsOneWidget);
      expect(find.text('Sf6'), findsOneWidget);
      expect((await store.read('settings'))!['language'], 'de');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
    });

    testWidgets('follows the language of the phone, with its dates', (t) async {
      final played = game('g1f3 g8f6');
      await services.library.keep(SavedGame(played.setup, played.game.resign(Side.black, now: DateTime.now())));
      await open(t);
      expect(find.text('Play the computer'), findsOneWidget);
      await t.tap(find.text('Past games'));
      await t.pumpAndSettle();
      expect(find.textContaining('Thu, Dec 24'), findsOneWidget);
      t.platformDispatcher.localeTestValue = const Locale('de', 'AT');
      await t.pumpAndSettle();
      expect(find.textContaining('Do., 24. Dez.'), findsOneWidget);
      await t.tap(find.byTooltip('Zurück'));
      await t.pumpAndSettle();
      expect(find.text('Computerspiel'), findsOneWidget);
    });

    testWidgets('starts in the language that was chosen', (t) async {
      services.settings.value = const Settings(language: Language.de);
      await open(t);
      expect(find.text('Computerspiel'), findsOneWidget);
    });

    testWidgets('offers no choice while there is only one language', (t) async {
      languages = const {Language.en: TextsEn()};
      await t.pumpWidget(
        MaterialApp(
          theme: Look.window.material,
          home: SettingsScreen(services: services),
        ),
      );
      expect(find.text('Look'), findsOneWidget);
      expect(find.text('Language'), findsNothing);
    });
  });

  testWidgets("the framework's own English words are the same as before", (t) async {
    late MaterialLocalizations now;
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: supportedLocales,
        localizationsDelegates: wordsOfFlutter,
        home: Builder(
          builder: (context) {
            now = MaterialLocalizations.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    const before = DefaultMaterialLocalizations();
    List<String> words(MaterialLocalizations l) => [
      l.formatMediumDate(DateTime(2026, 3, 7)),
      l.backButtonTooltip,
      l.showMenuTooltip,
      l.popupMenuLabel,
      l.dialogLabel,
      l.alertDialogLabel,
      l.modalBarrierDismissLabel,
      l.licensesPageTitle,
      l.closeButtonLabel,
      l.copyButtonLabel,
      l.pasteButtonLabel,
      l.cutButtonLabel,
      l.selectAllButtonLabel,
      for (final n in [0, 1, 2, 12]) l.licensesPackageDetailText(n),
    ];
    expect(words(now), words(before));
  });
}
