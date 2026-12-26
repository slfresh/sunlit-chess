// Lets every level play the one below it, on a phone, because the engines only run there. Not part of the app.
// Prints one LEVEL line for each pair, then CHECK_DONE.
//   flutter build apk --release -t lib/dev/strength_check.dart --dart-define=GAMES=12
// ignore_for_file: avoid_print
import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

const _games = int.fromEnvironment('GAMES', defaultValue: 12), _longest = 240;
final _news = ValueNotifier('');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: ValueListenableBuilder(valueListenable: _news, builder: (_, text, _) => Text(text)),
        ),
      ),
    ),
  );
  await WakelockPlus.enable();
  try {
    for (final (a, b, plans) in _pairs) {
      await _match(a, b, plans);
    }
    print('CHECK_DONE');
  } on Object catch (e, s) {
    print('CHECK_FAILED $e\n$s');
  }
}

/// What to compare. To try other settings, give a level another plan here.
final _pairs = <(OpponentLevel, OpponentLevel, Map<OpponentLevel, LevelPlan>)>[
  for (var i = 1; i < OpponentLevel.values.length; i++)
    (OpponentLevel.values[i], OpponentLevel.values[i - 1], const {}),
];

Future<void> _match(OpponentLevel strong, OpponentLevel weak, Map<OpponentLevel, LevelPlan> plans) async {
  final all = {...levelPlans, ...plans};
  final players = {strong: EngineOpponent(plans: all), weak: EngineOpponent(plans: all)};
  var wins = 0, draws = 0, losses = 0, plies = 0;
  final watch = Stopwatch()..start();
  for (var n = 0; n < _games; n++) {
    final strongSide = n.isEven ? Side.white : Side.black;
    var game = ChessGame.start();
    while (!game.isOver && game.moves.length < _longest) {
      final level = game.turn == strongSide ? strong : weak;
      final move = await players[level]!.chooseMove(
        ChessPositionRequest(startFen: game.startFen, uciMoves: [for (final m in game.moves) m.move.uci], level: level),
      );
      game = game.play(move);
    }
    plies += game.moves.length;
    final winner = game.result?.winner;
    winner == null ? draws++ : (winner == strongSide ? wins++ : losses++);
    _news.value = '${strong.name} - ${weak.name}: $wins won, $draws drawn, $losses lost';
    print('GAME ${_news.value} (${game.result?.end.name ?? 'stopped'} after ${game.moves.length})');
  }
  for (final p in players.values) {
    await p.dispose();
  }
  final score = (100 * (wins + draws / 2) / _games).round();
  print(
    'LEVEL ${strong.name} against ${weak.name}: $score% ($wins/$draws/$losses), '
    '${plies ~/ _games} plies a game, ${watch.elapsed.inSeconds} s',
  );
}
