part of 'chess_game.dart';

const _draw = '1/2-1/2';

String _gameToPgn(ChessGame game, Map<String, String> tags) {
  final ChessGame(:time, :result) = game;
  final headers = {
    'Event': '?',
    'Site': '?',
    'Date': '????.??.??',
    'Round': '?',
    'White': '?',
    'Black': '?',
    'Result': '*',
    for (final MapEntry(:key, :value) in tags.entries) _tagName(key): value.replaceAll(RegExp(r'\s+'), ' '),
    'Termination': switch (result?.end) {
      null => 'Unterminated',
      GameEnd.timeout || GameEnd.timeoutDraw => 'Time forfeit',
      GameEnd.abandoned => 'Abandoned',
      _ => 'Normal',
    },
  };
  headers['Result'] = switch (result) {
    null => '*',
    GameResult(winner: null) => _draw,
    GameResult(winner: Side.white) => '1-0',
    GameResult(winner: Side.black) => '0-1',
  };
  // These describe the game itself, so a tag from outside must not contradict them.
  for (final own in ['SetUp', 'FEN', 'TimeControl', 'Variant']) {
    headers.remove(own);
  }
  if (game._start != Chess.initial) headers.addAll({'SetUp': '1', 'FEN': game.startFen});
  if (time != null) headers['TimeControl'] = '${_seconds(time.initial)}+${_seconds(time.increment)}';

  final root = PgnNode<PgnNodeData>();
  var node = root;
  for (final played in game.moves) {
    final clock = played.clockAfter;
    final comments = clock == null ? null : [PgnComment(clock: clock).makeComment()];
    final next = PgnChildNode(PgnNodeData(san: played.san, comments: comments));
    node.children.add(next);
    node = next;
  }
  return PgnGame(headers: headers, moves: root, comments: const []).makePgn();
}

ChessGame _gameFromPgn(String pgn) {
  final (:headers, :moves, :score) = _scanPgn(pgn);
  if (Rule.fromPgn(headers['Variant']) != Rule.chess) {
    throw InvalidGameData('Only standard chess can be read, not ${headers['Variant']}.');
  }

  final time = _readTimeControl(headers['TimeControl']);
  var game = ChessGame.start(time: time, startFen: headers['FEN']);
  for (final (:text, :clock) in moves) {
    final san = text.replaceFirstMapped(_barePromotion, (m) => '${m[1]}=${m[2]}');
    final number = '${game.position.fullmoves}${game.turn == Side.white ? '.' : '...'}';
    final move = _san.hasMatch(san) ? game.position.parseSan(san) : null;
    if (move == null) throw InvalidGameData('Move $number $text is not possible.');
    try {
      game = game._add(move, clockAfter: clock);
    } on IllegalMove catch (error) {
      throw InvalidGameData('Move $number $text is wrong. ${error.message}');
    }
  }
  final decided = game.isOver ? null : _readScore(game, score, headers['Termination'] ?? '');
  return game._copy(clock: _clockAfter(game.moves, time), decided: decided);
}

/// The tags, main line and result of the first game in [pgn].
///
/// dartchess has a PGN reader too, but it joins several games into one and leaves out every word it cannot read, which
/// can turn a damaged game into a different one.
({Map<String, String> headers, List<({String text, Duration? clock})> moves, String score}) _scanPgn(String pgn) {
  final headers = <String, String>{};
  final moves = <({String text, Duration? clock})>[];
  String? score;
  var sideLines = 0;
  var at = 0;
  while (at < pgn.length && score == null) {
    final match = _pgnPart.matchAsPrefix(pgn, at) as RegExpMatch?;
    if (match == null) throw InvalidGameData('This PGN cannot be read from here: ${_shorten(pgn.substring(at))}');
    at = match.end;
    if (match.namedGroup('tag') case final tag?) {
      if (moves.isNotEmpty) break; // the next game
      headers[tag] = match.namedGroup('value')!.replaceAllMapped(RegExp(r'\\(["\\])'), (m) => m[1]!);
    } else if (match.namedGroup('comment') case final comment? when sideLines == 0 && moves.isNotEmpty) {
      final clock = PgnComment.fromPgn(comment).clock;
      if (clock != null) moves.last = (text: moves.last.text, clock: clock);
    } else if (match.namedGroup('bracket') case final bracket?) {
      sideLines += bracket == '(' ? 1 : -1;
      if (sideLines < 0) throw const InvalidGameData('A side line in this PGN ends before it starts.');
    } else if (match.namedGroup('word') case final word? when sideLines == 0) {
      if (const ['1-0', '0-1', _draw, '*'].contains(word)) {
        score = word;
      } else {
        final text = word
            .replaceFirst(_moveNumber, '')
            .replaceFirst(_remark, '')
            .replaceFirstMapped(_zeros, (m) => m[0]!.replaceAll('0', 'O'));
        if (text.isNotEmpty) moves.add((text: text, clock: null));
      }
    }
  }
  if (sideLines > 0) throw const InvalidGameData('A side line in this PGN does not end.');
  if (headers.isEmpty && moves.isEmpty) throw const InvalidGameData('There is no chess game in this text.');
  return (headers: headers, moves: moves, score: score == null || score == '*' ? headers['Result'] ?? '*' : score);
}

String _shorten(String text) => text.length <= 40 ? text : '${text.substring(0, 40)}...';

/// White space, a line to skip, a tag, a comment, an annotation number, the start or end of a side line, or a word.
final _pgnPart = RegExp(
  r'\s+|^%.*|;.*|\$\d+'
  r'|\[\s*(?<tag>[\w+#=:-]+)\s+"(?<value>(?:\\.|[^\\\r\n])*?)"\s*\]'
  r'|\{(?<comment>[^}]*)\}'
  r'|(?<bracket>[()])'
  r'|(?<word>[^\s\[\]{}();$]+)',
  multiLine: true,
);

/// "12.", "12..." or "..." before a move, or on its own.
final _moveNumber = RegExp(r'^(?:[1-9]\d*)?[.…]+|^[1-9]\d*$');

/// What people write behind a move, such as "?!", or on its own, such as "+-". Not "--", which is a move left out.
final _remark = RegExp(r'(?:e\.p\.)?[!?]*$|^(?!--)[^A-Za-z0-9]+$');

final _zeros = RegExp(r'^0-0(?:-0)?');

/// "e8Q" instead of "e8=Q".
final _barePromotion = RegExp(r'([a-h][18])([NBRQnbrq])(?=[+#]*$)');

/// dartchess crashes on some text that only resembles a move, such as "4xa5".
final _san = RegExp(r'^(?:O-O(?:-O)?|(?:[NBRQK][a-h]?[1-8]?x?|[a-h]x)?[a-h][1-8](?:=[NBRQnbrq])?)[+#]{0,2}$');

GameResult? _readScore(ChessGame game, String score, String termination) {
  final onTime = RegExp(r'\btime', caseSensitive: false).hasMatch(termination);
  final abandoned = termination.toLowerCase().contains('abandon');
  final winner = switch (score) {
    '1-0' => Side.white,
    '0-1' => Side.black,
    _ => null,
  };
  if (winner == null && score != _draw) return null;
  if (abandoned) return GameResult(winner: winner, end: GameEnd.abandoned);
  if (winner != null) return GameResult(winner: winner, end: onTime ? GameEnd.timeout : GameEnd.resignation);
  if (onTime) return const GameResult.draw(GameEnd.timeoutDraw);
  return game.canClaimDraw ? game.claimDraw().result : const GameResult.draw(GameEnd.agreement);
}

TimeControl? _readTimeControl(String? tag) {
  final match = RegExp(r'^(\d{1,7}(?:\.\d{1,3})?)(?:\+(\d{1,5}(?:\.\d{1,3})?))?$').firstMatch(tag ?? '');
  if (match == null) return null;
  Duration read(String? seconds) => Duration(milliseconds: (double.parse(seconds ?? '0') * 1000).round());
  final initial = read(match[1]);
  return initial == Duration.zero ? null : TimeControl(initial: initial, increment: read(match[2]));
}

String _seconds(Duration time) =>
    time.inMilliseconds % 1000 == 0 ? '${time.inSeconds}' : (time.inMilliseconds / 1000).toStringAsFixed(3);

String _tagName(String name) =>
    RegExp(r'^[A-Za-z0-9]\w*$').hasMatch(name) ? name : throw ArgumentError.value(name, 'tags', 'Not a PGN tag name.');
