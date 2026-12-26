import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:game_app/game_app.dart';
import 'package:game_app/src/licences.dart';
import 'package:game_app/src/ui/about_screen.dart';
import 'package:game_app/src/ui/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'online_fakes.dart' show RecordedPhone;

/// Pictures for looking at: SHOTS=folder flutter test --update-goldens test/licences_test.dart
final shots = Platform.environment['SHOTS'];

String words(LicenseEntry e) => e.paragraphs.map((p) => p.text).join('\n');

void main() {
  setUpAll(() async {
    final loader = FontLoader('packages/game_app/Alegreya Sans');
    for (final f in const ['Regular', 'Bold']) {
      loader.addFont(File('assets/fonts/AlegreyaSans-$f.ttf').readAsBytes().then((b) => b.buffer.asByteData()));
    }
    await loader.load();
  });

  group('the notices', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late List<LicenseEntry> all;
    setUpAll(() async => all = await partLicences().toList());
    String of(String name) => all.where((e) => e.packages.contains(name)).map(words).join('\n');

    test('name everything that Flutter does not list', () {
      for (final (name, sign) in [
        ('Sunlit Chess', 'Copyright 2026 the Sunlit Chess author'),
        ('Stockfish', 'The Stockfish developers'),
        ('Fairy-Stockfish', 'Copyright (C) 2018-2022 Fabian Fichter'),
        ('Leela Chess Zero', 'The LCZero Authors'),
        ('Stockfish network', 'nn-61e7af4bb97d.nnue'),
        ('Maia network', 'https://github.com/CSSLab/maia-chess'),
        ('Eigen', 'https://gitlab.com/libeigen/eigen'),
        ('Filament', 'v1.77.2'),
        ('Draco', 'The Draco Authors'),
        ('Basis Universal', 'Binomial LLC'),
        ('meshoptimizer', 'Arseny Kapoulkine'),
        ('FidelityFX Super Resolution', 'Advanced Micro Devices'),
        ('SoLoud', 'Jari Komppa'),
        ('miniaudio', 'David Reid'),
        ('Signalsmith Stretch', 'Geraint Luff'),
        ('PFFFT', 'University Corporation for Atmospheric Research'),
        ('Opus', 'Jean-Marc Valin'),
        ('Ogg', 'Xiph.org Foundation'),
        ('Vorbis', 'Xiph.org Foundation'),
        ('FLAC', 'Josh Coalson'),
        ('AndroidX', 'androidx.core:core 1.13.1'),
        ('Kotlin', 'JetBrains'),
        ('Tink', 'tink-android 1.23.0'),
        ('Protocol Buffers', 'Copyright 2008 Google Inc.'),
        ('Gson', '2.13.2'),
        ('ReLinker', 'KeepSafe'),
      ]) {
        expect(of(name), contains(sign), reason: name);
      }
    });

    test('show the long licences with every part that is under them, but keep them once', () {
      for (final (title, names) in [
        ('GNU GENERAL PUBLIC LICENSE Version 3, 29 June 2007', ['Sunlit Chess', 'Stockfish', 'Maia network']),
        ('Mozilla Public License Version 2.0', ['Eigen']),
        ('Apache License Version 2.0, January 2004', ['Filament', 'Tink', 'AndroidX']),
      ]) {
        String flat(LicenseEntry e) => words(e).replaceAll(RegExp(r'\s+'), ' ');
        final found = all.where((e) => flat(e).startsWith(title)).toList();
        expect(found, hasLength(1), reason: title);
        expect(found.single.packages, containsAll(names));
      }
    });

    test('hold the GPL word for word', () {
      final gpl = File('../../LICENSE').readAsStringSync().replaceAll('\r\n', '\n').trim();
      final file = File('assets/licences/notices.txt').readAsStringSync().replaceAll('\r\n', '\n');
      expect(file, contains(gpl));
    });
  });

  test('nothing is read before the list is opened', () async {
    final read = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.allMessagesHandler = (channel, answer, message) {
      if (channel == 'flutter/assets') read.add(utf8.decode(Uint8List.sublistView(message!)));
      return answer?.call(message);
    };
    addTearDown(() => messenger.allMessagesHandler = null);
    addTearDown(LicenseRegistry.reset);
    LicenseRegistry.reset();
    addFontLicences();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(read, isEmpty);
    await LicenseRegistry.licenses.toList();
    expect(read, contains('packages/game_app/assets/licences/notices.txt'));
    expect(read, contains('packages/game_app/assets/fonts/OFL-petrona.txt'));
  });

  group('About', () {
    late RecordedPhone phone;
    setUp(() => phone = RecordedPhone());

    Future<void> show(WidgetTester t, {String? site = 'https://chess.example.org', double text = 1}) async {
      t.view
        ..physicalSize = const Size(360, 820) * 2
        ..devicePixelRatio = 2;
      t.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final store = MemoryStore();
      final services = AppServices(
        store: store,
        settings: SettingsController(store, const Settings()),
        opponent: FakeOpponent(const []),
        analyst: FakeAnalyst(),
        phone: phone,
        website: site == null ? null : Uri.parse(site),
      );
      await t.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: Look.window.material,
          home: AboutScreen(services: services),
        ),
      );
      await t.pump();
    }

    Future<void> press(WidgetTester t, String label) async {
      final button = find.widgetWithText(PanelButton, label);
      await t.scrollUntilVisible(button, 200);
      await t.ensureVisible(button);
      await t.pump();
      await t.tap(button);
      await t.pump();
    }

    Future<void> shot(WidgetTester t, String name) async {
      if (shots == null) return;
      await t.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await t.pump();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$shots/$name.png')));
    }

    testWidgets('leads to the source code and the privacy policy', (t) async {
      await show(t);
      await shot(t, 'about_top');
      await press(t, 'Source code');
      await press(t, 'Privacy policy');
      await shot(t, 'about_end');
      expect(phone.opened.map((u) => '$u'), ['https://chess.example.org/source', 'https://chess.example.org/privacy']);
      expect(find.byType(SelectableText), findsNothing);
    });

    testWidgets('shows the address when the phone has no browser', (t) async {
      phone.browser = false;
      await show(t, text: 2);
      await press(t, 'Source code');
      expect(find.widgetWithText(SelectableText, 'https://chess.example.org/source'), findsOneWidget);
      expect(find.widgetWithText(PanelButton, 'Source code'), findsNothing);
      await shot(t, 'about_no_browser');
    });

    testWidgets('has no web buttons without a server', (t) async {
      await show(t, site: null);
      expect(find.text('Source code'), findsNothing);
      await t.scrollUntilVisible(find.text('All licences'), 200);
      expect(find.text('Privacy policy'), findsNothing);
    });

    testWidgets('opens the list of licences', (t) async {
      LicenseRegistry.reset();
      addTearDown(LicenseRegistry.reset);
      addFontLicences();
      await show(t);
      await press(t, 'All licences');
      for (var i = 0; i < 40 && find.text('AndroidX').evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Copyright 2026 the Sunlit Chess author'), findsOneWidget);
      expect(find.text('Alegreya Sans'), findsOneWidget);
      await shot(t, 'licences_list');
      final entry = find.text('Eigen');
      await t.scrollUntilVisible(entry, 200, scrollable: find.byType(Scrollable).last);
      await t.ensureVisible(entry);
      await t.pump();
      await shot(t, 'licences_list_middle');
      await t.tap(entry);
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining('https://gitlab.com/libeigen/eigen'), findsOneWidget);
      await shot(t, 'licences_eigen');
    });
  });
}
