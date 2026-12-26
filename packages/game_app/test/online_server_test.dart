@Tags(['server'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:game_app/game_app.dart';
import 'package:online_client/online_client.dart';

import 'fakes.dart';
import 'online_fakes.dart' show MemorySecrets;

/// Two copies of the app's own code against the real server on this PC.
void main() {
  late Process server;
  late Uri address;
  setUpAll(() async {
    server = await Process.start('node', [
      'tools/local.mjs',
      '--port',
      '0',
      '--test',
    ], workingDirectory: '../../server');
    server.stderr.transform(utf8.decoder).listen(debugPrint);
    final ready = await server.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .firstWhere((l) => l.startsWith('READY '));
    address = Uri.parse(ready.substring(6)).replace(host: '127.0.0.1');
  });
  tearDownAll(() async {
    await server.stdin.close();
    await server.exitCode.timeout(const Duration(seconds: 10), onTimeout: () => server.kill() ? 0 : 1);
  });

  Future<OnlineAccount> player(String name, String avatar) async {
    final a = OnlineAccount(api: OnlineApi(address), secrets: MemorySecrets(), store: MemoryStore());
    await a.load();
    await a.saveProfile(name, avatar);
    return a;
  }

  Future<void> until(bool Function() ok, String what) async {
    for (var i = 0; i < 500; i++) {
      if (ok()) return;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    fail('Waited too long for: $what');
  }

  test('invite, join, play to checkmate, lose the connection on the way, rematch, delete', () async {
    final a = await player('Quiet Rook', 'otter'), b = await player('Swift Knight', 'fox');
    await a.invite(const OnlineTime(initial: Duration(minutes: 5), increment: Duration(seconds: 3)), Side.white);
    final code = a.open!.gameId;
    expect(a.open!.link.toString(), contains(code));
    await expectLater(a.join(code), throwsA(isA<OnlineException>()), reason: 'nobody plays against themselves');
    await b.join(code);

    GameSnapshot? endA, endB;
    FriendGameController live(OnlineAccount who, void Function(GameSnapshot) end) => FriendGameController(
      game: who.api.openGame(who.me!, who.open!.gameId),
      settings: ValueNotifier(const Settings()),
      onFinished: end,
    );
    var white = live(a, (g) => endA = g);
    final black = live(b, (g) => endB = g);
    await until(() => white.yourTurn, 'the start');
    expect(white.snapshot!.opponent!.name, 'Swift Knight');

    white.drag(Square.f2, Square.f3);
    await until(() => black.yourTurn, 'f3');
    black.drag(Square.e7, Square.e5);
    await until(() => white.yourTurn, 'e5');

    // White's app is closed and opened again.
    white.dispose();
    white = live(a, (g) => endA = g);
    await until(() => white.yourTurn, 'coming back');
    expect(white.moves, ['f3', 'e5']);

    white.drag(Square.g2, Square.g4);
    await until(() => black.yourTurn, 'g4');
    black.drag(Square.d8, Square.h4);
    await until(() => endA != null && endB != null, 'checkmate on both sides');
    expect(white.moves.last, 'Qh4#');
    expect(endA!.result, const OnlineResult(winner: Side.black, end: OnlineEnd.checkmate));
    expect(savedFriendGame(endB!, DateTime.now())!.game.moves, hasLength(4));

    await white.run(white.game.offerRematch);
    await until(() => black.snapshot!.rematchOffer == Side.white, 'the offer');
    await black.run(black.game.offerRematch);
    await until(() => white.snapshot!.rematchGameId != null && black.snapshot!.rematchGameId != null, 'the rematch');
    final next = white.snapshot!.rematchGameId!;
    white.dispose();
    black.dispose();
    await a.enter(next);
    await b.enter(next);
    final asBlack = live(a, (_) {}), asWhite = live(b, (_) {});
    await until(() => asWhite.yourTurn, 'the second game');
    expect(asBlack.you, Side.black);
    await asWhite.run(asWhite.game.offerDraw);
    expect(asWhite.notice, isNull);
    await until(() => asBlack.snapshot!.drawOffer == Side.white, 'the draw offer');
    await asBlack.run(asBlack.game.declineDraw);
    await until(() => asWhite.snapshot!.drawOffer == null, 'the refusal');
    await asWhite.run(asWhite.game.offerDraw);
    expect(asWhite.notice, OnlineError.offerTooSoon.message);
    await asBlack.run(asBlack.game.resign);
    await until(() => asWhite.snapshot!.result?.end == OnlineEnd.resignation, 'the resignation');
    asBlack.dispose();
    asWhite.dispose();

    await a.deleteEverything();
    expect(a.me, isNull);
    await b.deleteEverything();
  });
}
