import 'dart:convert';
import 'dart:io';

import 'package:chess_core/chess_core.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:test/test.dart';

typedef Json = Map<String, Object?>;

/// The cases shared with the server.
List<Json> cases(String file, String list) {
  final text = File('../../test_vectors/$file').readAsStringSync();
  return ((jsonDecode(text) as Json)[list]! as List<Object?>).cast<Json>();
}

List<String> strings(Json json, String key) => (json[key]! as List<Object?>).cast<String>();

Side? side(Object? name) => name == null ? null : Side.values.byName(name as String);

ChessGame act(ChessGame game, Json action) => switch (action['do']) {
  'flag' => game.flag(side(action['side'])!),
  'resign' => game.resign(side(action['side'])!),
  'claimDraw' => game.claimDraw(),
  'agreeDraw' => game.agreeDraw(),
  final other => throw StateError('Unknown action $other'),
};

void main() {
  group('perft', () {
    for (final json in cases('rules.json', 'perft')) {
      test(json['name'], () {
        final position = Chess.fromSetup(Setup.parseFen(json['fen']! as String));
        expect(perft(position, json['depth']! as int), json['nodes']);
      });
    }
  });

  group('rules', () {
    for (final json in cases('rules.json', 'games')) {
      test(json['name'], () {
        var game = ChessGame.start(startFen: json['startFen'] as String?);
        for (final uci in strings(json, 'moves')) {
          game = game.play(NormalMove.fromUci(uci));
        }
        expect([for (final played in game.moves) played.san], strings(json, 'san'));
        expect(game.position.fen, json['fen']);
        expect(game.canClaimDraw, json['canClaimDraw']);
        for (final uci in strings(json, 'legal')) {
          expect(game.play(NormalMove.fromUci(uci)).moves, hasLength(game.moves.length + 1), reason: uci);
        }
        for (final uci in strings(json, 'illegal')) {
          expect(() => game.play(NormalMove.fromUci(uci)), throwsA(isA<IllegalMove>()), reason: uci);
        }
        if (!game.canClaimDraw) expect(game.claimDraw, throwsStateError);

        final action = json['action'] as Json?;
        if (action != null) {
          expect(game.isOver, isFalse, reason: 'over before the action');
          game = act(game, action);
        }
        final result = json['result'] as Json?;
        expect(game.result?.end.name, result?['end']);
        expect(game.result?.winner, side(result?['winner']));
        // Whatever happened, a saved game comes back the same.
        final restored = ChessGame.fromJson(jsonDecode(jsonEncode(game.toJson())) as Json);
        expect(restored.moves, game.moves);
        expect(restored.result, game.result);
        expect(restored.canClaimDraw, game.canClaimDraw);
      });
    }
  });

  group('clocks', () {
    for (final json in cases('clocks.json', 'cases')) {
      test(json['name'], () {
        Duration time(Json from, String key) => Duration(milliseconds: from[key]! as int);
        var game = ChessGame.start(
          time: TimeControl(initial: time(json, 'initial'), increment: time(json, 'increment')),
        );
        final moves = ['g1f3', 'g8f6', 'f3g1', 'f6g8'];
        for (final step in (json['steps']! as List<Object?>).cast<Json>()) {
          final now = DateTime.utc(2026).add(time(step, 'at'));
          final before = game.moves.length;
          game = switch (step['do']) {
            'start' => game.resumeClock(now),
            'pause' => game.pauseClock(now),
            'check' => game.settle(now),
            'move' => game.play(NormalMove.fromUci(moves[before % 4]), now: now),
            final other => throw StateError('Unknown step $other'),
          };
          final timeUp = side(step['timeUp']);
          final clock = game.clock!;
          final reason = '$step';
          expect(clock.remaining(Side.white, now), time(step, 'white'), reason: reason);
          expect(clock.remaining(Side.black, now), time(step, 'black'), reason: reason);
          expect(clock.running, side(step['running']), reason: reason);
          expect(
            game.result,
            timeUp == null ? null : GameResult(winner: timeUp.opposite, end: GameEnd.timeout),
            reason: reason,
          );
          final played = step['do'] == 'move' && timeUp == null;
          expect(game.moves.length, played ? before + 1 : before, reason: reason);
        }
      });
    }
  });
}
