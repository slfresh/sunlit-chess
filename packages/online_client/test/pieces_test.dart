import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:online_client/online_client.dart';
import 'package:online_client/src/online_state.dart' show GameSnapshotReader;
import 'package:test/test.dart';

Map<String, Object?> stateJson({List<String> moves = const [], int fromPly = 0, int version = 1}) => {
  't': 'state',
  'version': version,
  'now': 1766700000000,
  'gameId': 'K7M2QX4P',
  'you': 'white',
  'status': 'playing',
  'time': {'initialMs': 60000, 'incrementMs': 0},
  'players': {'white': null, 'black': null},
  'fromPly': fromPly,
  'moves': moves,
  'clock': {'white': 50000, 'black': 60000, 'running': 'white'},
  'away': {'white': null, 'black': 1766699990000},
  'drawOffer': null,
  'canClaimDraw': false,
  'rematch': {'offer': null, 'gameId': null},
  'result': null,
  'expiresAt': null,
};

void main() {
  test('names and avatars are the server\'s', () {
    final json = jsonDecode(File('../../server/src/presets.json').readAsStringSync()) as Map<String, Object?>;
    expect(onlineNames, json['names']);
    expect(onlineAvatars, json['avatars']);
  });

  test('invite codes are read from typing and from links', () {
    for (final text in [
      'K7M2QX4P',
      'k7m2-qx4p',
      ' K7M2 QX4P\n',
      'https://chess.example/i/K7M2QX4P',
      'Join me: https://chess.example/i/k7m2qx4p?x=1',
      'Join me (https://chess.example/i/K7M2QX4P).',
      'Play chess with me: https://chess.example/i/K7M2QX4P\nOr type this code in Sunlit Chess: K7M2QX4P',
      'Play chess with me: https://chess.example/i/K7M2QX4POr type this code in Sunlit Chess: K7M2QX4P',
      'Or type this code in Sunlit Chess: K7M2QX4P',
    ]) {
      expect(readInviteCode(text), 'K7M2QX4P', reason: text);
    }
    for (final text in [
      '',
      'K7M2QX4',
      'K7M2QX4PP',
      'K7M2QX4O',
      'K7M2QX41',
      'https://chess.example/',
      'https://chess.example/i/',
    ]) {
      expect(readInviteCode(text), isNull, reason: text);
    }
  });

  test('an identity survives storage and does not show itself', () {
    const me = OnlineIdentity(playerId: 'abc', secret: 'very-secret', deletionCode: 'AAAA-BBBB');
    final read = OnlineIdentity.fromJson(jsonDecode(jsonEncode(me)) as Map<String, Object?>);
    expect([read.playerId, read.secret, read.deletionCode], ['abc', 'very-secret', 'AAAA-BBBB']);
    expect('$me', isNot(anyOf(contains('secret'), contains('abc'), contains('AAAA'))));
  });

  test('secrets only travel over https', () {
    expect(() => OnlineApi(Uri.parse('http://chess.example')), throwsArgumentError);
    expect(OnlineApi(Uri.parse('https://chess.example')).server.host, 'chess.example');
  });

  test('waits grow, are spread, and stop growing', () {
    const timings = OnlineTimings();
    for (final (failures, longest) in [(0, 500), (1, 1000), (3, 4000), (6, 20000), (1000, 20000)]) {
      final waits = [for (var i = 0; i < 200; i++) timings.wait(failures).inMilliseconds];
      expect(waits, everyElement(inInclusiveRange(longest ~/ 2, longest)));
      expect(waits.toSet().length, greaterThan(20));
    }
  });

  test('moves are added from the ply the server names; a gap is noticed', () {
    const GameSnapshot? nothing = null;
    final first = nothing.next(stateJson(moves: ['e2e4', 'e7e5']))!;
    expect(first.next(stateJson(fromPly: 3, moves: ['b8c6'])), isNull);
    final more = first.next(stateJson(fromPly: 2, moves: ['g1f3']))!;
    expect(more.moves.map((m) => m.uci), ['e2e4', 'e7e5', 'g1f3']);
    final repeated = more.next(stateJson(fromPly: 1, moves: ['e7e5', 'g1f3', 'b8c6']))!;
    expect(repeated.moves.map((m) => m.uci), ['e2e4', 'e7e5', 'g1f3', 'b8c6']);
    expect(() => more.next(stateJson(fromPly: 3, moves: ['e2e4'])), throwsFormatException);
  });

  test('clocks and the claim follow the server\'s time', () {
    const GameSnapshot? nothing = null;
    final game = nothing.next(stateJson());
    final sent = game!.serverTime;
    final phone = sent.subtract(const Duration(hours: 3));
    final state = OnlineGameState(
      connection: OnlineConnection.online,
      game: game,
      serverAhead: const Duration(hours: 3),
    );
    expect(state.remaining(Side.white, now: phone.add(const Duration(seconds: 4))), const Duration(seconds: 46));
    expect(state.remaining(Side.white, now: phone.add(const Duration(minutes: 4))), Duration.zero);
    expect(state.remaining(Side.white, now: phone.subtract(const Duration(seconds: 4))), const Duration(seconds: 50));
    expect(state.remaining(Side.black, now: phone.add(const Duration(seconds: 4))), const Duration(seconds: 60));
    expect(state.untilClaim(now: phone), const Duration(seconds: 50));
    expect(state.untilClaim(now: phone.add(const Duration(seconds: 51))), Duration.zero);
  });

  group('test_vectors/rules.json, as moves from the server', () {
    final file = File('../../test_vectors/rules.json');
    final games = (jsonDecode(file.readAsStringSync()) as Map<String, Object?>)['games'] as List<Object?>;
    for (final game in games.cast<Map<String, Object?>>().where((g) => g['startFen'] == null)) {
      test(game['name'], () {
        const GameSnapshot? nothing = null;
        final read = nothing.next(stateJson(moves: (game['moves'] as List<Object?>).cast<String>()))!;
        expect(read.position.fen, game['fen']);
      });
    }
  });
}
