// The app with two famous games in it, for the store pictures. Not part of the app.
// flutter build apk --release -P shots=1 -t lib/dev/shots.dart --dart-define=CHESS_SERVER=https://...
import 'dart:io';

import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:game_app/game_app.dart';
import 'package:path_provider/path_provider.dart';

import '../main.dart' as app;

/// Morphy against the Duke of Brunswick and Count Isouard, Paris 1858.
const _opera = 'e4 e5 Nf3 d6 d4 Bg4 dxe5 Bxf3 Qxf3 dxe5 Bc4 Nf6 Qb3 Qe7 Nc3 c6 Bg5 b5 Nxb5 cxb5 Bxb5+ Nbd7 O-O-O Rd8 '
    'Rxd7 Rxd7 Rd1 Qe6 Bxd7+ Nxd7 Qb8+ Nxb8 Rd8#';

ChessGame _play(String moves) {
  var g = ChessGame.start();
  for (final m in moves.split(' ')) {
    g = g.play(g.position.parseSan(m)!);
  }
  return g;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = JsonStore(Directory('${(await getApplicationSupportDirectory()).path}/chess'));
  if (await store.read('settings') == null) {
    final library = GameLibrary(store);
    GameSetup setup(String id, OpponentLevel level) => GameSetup(id: id, level: level, human: Side.white);
    await library.save(SavedGame(setup('1798000000000', OpponentLevel.values[2]), _play(_opera)));
    await library.save(
      SavedGame(setup('1798100000000', OpponentLevel.values[3]), _play(_opera.split(' ').take(22).join(' '))),
    );
    await store.write('settings', const Settings(seenIntro: true).toJson());
  }
  await app.main();
}
