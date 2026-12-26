part of 'chess_game.dart';

const _version = 1;

/// All times are whole microseconds, so nothing is rounded.
Map<String, Object?> _gameToJson(ChessGame game) {
  final ChessGame(:time, :clock, :result) = game;
  return {
    'version': _version,
    'startFen': game.startFen,
    'moves': [for (final played in game.moves) played.move.uci],
    'clocksAfter': [for (final played in game.moves) played.clockAfter?.inMicroseconds],
    'time': time == null ? null : {'initial': time.initial.inMicroseconds, 'increment': time.increment.inMicroseconds},
    'clock': clock == null
        ? null
        : {
            'white': clock.white.inMicroseconds,
            'black': clock.black.inMicroseconds,
            'running': clock.running?.name,
            'startedAt': clock.startedAt?.microsecondsSinceEpoch,
          },
    'result': result == null ? null : {'winner': result.winner?.name, 'end': result.end.name},
  };
}

ChessGame _gameFromJson(Map<String, Object?> json) {
  final version = _read<int>(json, 'version');
  if (version != _version) {
    throw InvalidGameData('This game was saved in a format this version cannot read: $version.');
  }

  final moves = _read<List<Object?>>(json, 'moves');
  final clocksAfter = _read<List<Object?>>(json, 'clocksAfter');
  if (clocksAfter.length != moves.length) throw const InvalidGameData('The moves and their clock times do not match.');
  final timeJson = _read<Map<String, Object?>?>(json, 'time');
  final clockJson = _read<Map<String, Object?>?>(json, 'clock');
  if ((timeJson == null) != (clockJson == null)) throw const InvalidGameData('Half of the clock is missing.');

  final time = timeJson == null
      ? null
      : TimeControl(initial: _duration(timeJson, 'initial'), increment: _duration(timeJson, 'increment'));
  if (time?.initial == Duration.zero) throw const InvalidGameData('The clock has no time to start with.');

  var game = ChessGame.start(time: time, startFen: _read<String>(json, 'startFen'));
  for (final (i, uci) in moves.indexed) {
    if (uci is! String || !_uci.hasMatch(uci)) throw InvalidGameData('Move ${i + 1} cannot be read: $uci');
    final left = clocksAfter[i];
    try {
      game = game._add(NormalMove.fromUci(uci), clockAfter: left == null ? null : _toDuration(left, 'clocksAfter'));
    } on IllegalMove catch (error) {
      throw InvalidGameData('Move ${i + 1} is wrong. $error');
    }
  }

  final saved = _readResult(_read<Map<String, Object?>?>(json, 'result'));
  final automatic = game.result;
  final problem = automatic != null
      ? (saved == automatic ? null : 'The board shows a $automatic.')
      : (saved == null ? null : game._problemWith(saved));
  if (problem != null) throw InvalidGameData('The saved result is wrong ($saved). $problem');

  final clock = clockJson == null ? null : _readClock(clockJson, time!, running: saved == null ? game.turn : null);
  return game._copy(clock: clock, decided: saved);
}

final _uci = RegExp(r'^[a-h][1-8][a-h][1-8][nbrq]?$');

GameResult? _readResult(Map<String, Object?>? json) {
  if (json == null) return null;
  return GameResult(winner: _readName(Side.values, json, 'winner'), end: _readName(GameEnd.values, json, 'end')!);
}

/// [running] is the only side whose clock may run, or null when the game is over.
ChessClock _readClock(Map<String, Object?> json, TimeControl time, {required Side? running}) {
  final saved = _readName(Side.values, json, 'running');
  final startedAt = _read<int?>(json, 'startedAt');
  final white = _duration(json, 'white'), black = _duration(json, 'black');
  if (saved != null && saved != running) throw InvalidGameData('The clock of ${saved.name} cannot be running.');
  if ((saved == null) != (startedAt == null)) throw const InvalidGameData('The clock has no clear start time.');
  if (running != null && (white == Duration.zero || black == Duration.zero)) {
    throw const InvalidGameData('A player has no time left, but the game is not over.');
  }
  return ChessClock(
    white: white,
    black: black,
    increment: time.increment,
    running: saved,
    startedAt: startedAt == null
        ? null
        : DateTime.fromMicrosecondsSinceEpoch(_whole(startedAt, 'startedAt'), isUtc: true),
  );
}

T _read<T>(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is T && (value != null || json.containsKey(key))) return value;
  throw InvalidGameData(json.containsKey(key) ? 'The value of "$key" is wrong: $value' : '"$key" is missing.');
}

T? _readName<T extends Enum>(List<T> values, Map<String, Object?> json, String key) {
  // Only "winner" and "running" may be empty.
  final name = key == 'end' ? _read<String>(json, key) : _read<String?>(json, key);
  if (name == null) return null;
  return values.asNameMap()[name] ?? (throw InvalidGameData('The value of "$key" is wrong: $name'));
}

Duration _duration(Map<String, Object?> json, String key) => _toDuration(_read<int>(json, key), key);

Duration _toDuration(Object value, String key) => Duration(microseconds: _whole(value, key));

int _whole(Object value, String key) {
  const largest = 0x1FFFFFFFFFFFFF; // the largest whole number every JSON reader keeps exactly
  if (value is int && value >= 0 && value <= largest) return value;
  throw InvalidGameData('The value of "$key" is wrong: $value');
}
