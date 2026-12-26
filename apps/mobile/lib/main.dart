import 'dart:async';
import 'dart:io';

import 'package:board_2d/board_2d.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:game_app/game_app.dart';
import 'package:online_client/online_client.dart';
import 'package:path_provider/path_provider.dart';

import 'board_3d_provider.dart';
import 'phone.dart';
import 'sounds.dart';

/// Set with --dart-define=CHESS_SERVER=https://... Without it the app has no friend games.
const _server = String.fromEnvironment('CHESS_SERVER');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _setUpWindow();
  AppLifecycleListener(onResume: _setUpWindow);
  final store = JsonStore(Directory('${(await getApplicationSupportDirectory()).path}/chess'));
  final settings = await SettingsController.load(store);
  final feedback = PhoneFeedback(settings);
  final services = AppServices(
    store: store,
    settings: settings,
    opponent: EngineOpponent(),
    analyst: EngineAnalyst(),
    feedback: feedback,
    board3D: await PhoneBoard3D.prepare(store, settings),
    puzzles: await _puzzles(),
    phone: const AndroidPhone(),
    website: _server.isEmpty ? null : Uri.parse(_server),
    online: _server.isEmpty
        ? null
        : OnlineAccount(api: OnlineApi(Uri.parse(_server)), secrets: const PhoneSecrets(), store: store),
  );
  for (final theme in BoardTheme2D.values) {
    Board2D.preload(theme).ignore();
  }
  addFontLicences();
  runApp(ChessApp(services: services));
  await feedback.load();
}

/// Also when the app comes back: Android may have made a new window, which knows nothing of this.
void _setUpWindow() {
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge).ignore();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]).ignore();
}

/// Null in a build without the puzzle files; see tools/puzzles.
Future<PuzzleLibrary?> _puzzles() async {
  try {
    await rootBundle.load('assets/puzzles/index.json');
  } on Object {
    return null;
  }
  return PuzzleLibrary((name) => rootBundle.load('assets/puzzles/$name'));
}
