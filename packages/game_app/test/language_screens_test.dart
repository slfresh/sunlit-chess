import 'dart:io';

import 'package:board_2d/board_2d.dart';
import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/rendering.dart' show RenderFittedBox;
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:game_app/game_app.dart';
import 'package:game_app/src/school/school_library.dart';
import 'package:game_app/src/text/languages.dart';
import 'package:game_app/src/ui/about_screen.dart';
import 'package:game_app/src/ui/friend_screens.dart';
import 'package:game_app/src/ui/game_screen.dart';
import 'package:game_app/src/ui/home.dart';
import 'package:game_app/src/ui/learn_screen.dart';
import 'package:game_app/src/ui/lesson_screen.dart';
import 'package:game_app/src/ui/past_games.dart';
import 'package:game_app/src/ui/puzzle_screen.dart';
import 'package:game_app/src/ui/review_screen.dart';
import 'package:game_app/src/ui/school_screen.dart';
import 'package:game_app/src/ui/settings_screen.dart';
import 'package:game_app/src/ui/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'online_fakes.dart' show FakeApi, MemorySecrets;
import 'screens_test.dart' show loadFonts, shots;

/// The pages in every language: nothing overflows, and no button has to shrink its words until they are hard to read.
void main() {
  setUpAll(loadFonts);
  tearDown(() => texts = languages[Language.en]!);

  for (final MapEntry(key: language, value: words) in languages.entries) {
    for (final size in const [Size(360, 780), Size(320, 568)]) {
      testWidgets('${language.name}, ${size.width.toInt()} wide', (t) async {
        t.view
          ..physicalSize = size * 2
          ..devicePixelRatio = 2;
        addTearDown(t.view.reset);
        texts = words;
        final store = MemoryStore(), analyst = FakeAnalyst();
        scriptedReview(analyst);
        final services = AppServices(
          store: store,
          settings: SettingsController(store, Settings(language: language)),
          opponent: FakeOpponent(const [])..hold = true,
          analyst: analyst,
          puzzles: puzzleFiles([
            [twoMoves],
          ]),
          school: SchoolLibrary((name) async => File('assets/school/$name.json').readAsStringSync()),
          online: OnlineAccount(api: FakeApi(), secrets: MemorySecrets(), store: store),
        );
        SavedGame game(String moves, {TimeControl? time}) {
          var g = ChessGame.start(time: time);
          final now = DateTime(2026, 12, 26);
          for (final m in moves.split(' ').where((m) => m.isNotEmpty)) {
            g = g.play(NormalMove.fromUci(m), now: now);
          }
          final setup = GameSetup.start(level: OpponentLevel.club, human: Side.white, time: time, now: now);
          return SavedGame(setup, g.pauseClock(now));
        }

        final done = game(blunderGame), over = SavedGame(done.setup, done.game.resign(Side.white));
        await services.library.keep(over);
        await services.library.save(game('e2e4 e7e5'));
        final chapters = (await t.runAsync(services.school.chapters))!;
        final lessons = [for (final c in chapters) ...c.lessons];
        final small = <String>[];
        Widget lesson(String id) =>
            LessonScreen(services: services, chapters: chapters, lesson: lessons.firstWhere((l) => l.id == id));
        for (final (name, page) in [
          ('home', HomeScreen(services: services)),
          ('new', NewGameScreen(services: services)),
          ('game', GameScreen(services: services, saved: game('e2e4 e7e5'), onNewGame: (_) {})),
          ('over', GameScreen(services: services, saved: over, onNewGame: (_) {})),
          ('review', ReviewScreen(services: services, saved: over)),
          ('past', PastGamesScreen(services: services)),
          ('puzzle', PuzzleScreen(services: services)),
          ('friend', FriendScreen(services: services)),
          ('settings', SettingsScreen(services: services)),
          ('about', AboutScreen(services: services)),
          ('rules', LearnScreen(services: services)),
          ('school', SchoolScreen(services: services)),
          ('chapter', ChapterScreen(services: services, chapters: chapters, chapter: chapters[2])),
          ('lesson', lesson('openings/london')),
          ('opera', lesson('famous/opera')),
        ]) {
          await t.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              debugShowCheckedModeBanner: false,
              locale: Locale(words.languageCode),
              supportedLocales: supportedLocales,
              localizationsDelegates: wordsOfFlutter,
              theme: services.settings.value.look.material,
              home: page,
            ),
          );
          for (var i = 0; i < 25; i++) {
            await t.pump(const Duration(milliseconds: 100));
          }
          for (final b in find.descendant(of: find.byType(PanelButton), matching: find.byType(FittedBox)).evaluate()) {
            final box = b.renderObject! as RenderFittedBox, scale = box.size.width / box.child!.size.width;
            if (scale < (size.width < 360 ? .74 : .8)) small.add('$name: ${(scale * 100).round()} %, ${_wordsIn(b)}');
          }
          if (shots != null && size.width == 360) {
            await t.runAsync(() async {
              for (final e in find.byType(Image).evaluate()) {
                await precacheImage((e.widget as Image).image, e);
              }
              await Board2D.preload(BoardTheme2D.windowLight);
            });
            await t.pump(const Duration(milliseconds: 400));
            await expectLater(
              find.byType(MaterialApp),
              matchesGoldenFile(Uri.file('$shots/${language.name}_$name.png')),
            );
          }
        }
        expect(small, isEmpty, reason: small.join('\n'));
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 2));
      });
    }
  }
}

String _wordsIn(Element e) {
  final found = <String>[];
  void look(Element e) {
    if (e.widget case Text(:final data?)) found.add(data);
    e.visitChildren(look);
  }

  look(e);
  return found.join(' ');
}
