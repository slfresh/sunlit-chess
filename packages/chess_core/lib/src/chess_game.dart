import 'dart:math';

import 'package:dartchess/dartchess.dart';

import 'chess_clock.dart';
import 'game_result.dart';

part 'game_json.dart';
part 'game_pgn.dart';

class PlayedMove {
  const PlayedMove({required this.move, required this.san, required this.after, this.clockAfter});

  /// Castling is always the king's own two-square move, such as e1g1.
  final Move move;
  final String san;
  final Position after;

  /// What the player had left after the move, with the increment. Null without a clock.
  final Duration? clockAfter;

  @override
  bool operator ==(Object other) =>
      other is PlayedMove &&
      other.move == move &&
      other.san == san &&
      other.after == after &&
      other.clockAfter == clockAfter;
  @override
  int get hashCode => Object.hash(move, san, after, clockAfter);
  @override
  String toString() => san;
}

/// One game of standard chess. It never changes: every move or decision returns a new game.
///
/// Changing a finished game throws: [IllegalMove] for a move, [StateError] for anything else. Only [undo] is allowed.
///
/// With a [TimeControl] the clock stands still until [resumeClock] or the first move.
class ChessGame {
  ChessGame._(this._start, this.moves, {this.time, this.clock, this._decided});

  /// Throws [InvalidGameData] if [startFen] is not a position of standard chess.
  factory ChessGame.start({TimeControl? time, String? startFen}) {
    if (time != null && (time.initial <= Duration.zero || time.increment.isNegative)) {
      throw ArgumentError.value(time, 'time', 'A clock needs some time to start with.');
    }
    final start = startFen == null ? Chess.initial : _readFen(startFen);
    final game = ChessGame._(start, const [], time: time);
    return game._copy(clock: time == null ? null : ChessClock.full(time));
  }

  /// Throws [InvalidGameData] if the data is damaged or does not add up.
  factory ChessGame.fromJson(Map<String, Object?> json) => _gameFromJson(json);

  /// Reads the main line of the first game. Comments other than clock times, and side lines, are left out.
  ///
  /// The board decides over the result tag when it shows checkmate or an automatic draw. PGN has no exact place for
  /// the reason of other results: without a hint a win reads as resignation and a draw as agreement.
  /// Throws [InvalidGameData] if there is no game, a move is not legal, or some of the text cannot be read.
  factory ChessGame.fromPgn(String pgn) => _gameFromPgn(pgn);

  final Position _start;
  final GameResult? _decided;

  /// Cannot be changed.
  final List<PlayedMove> moves;
  final TimeControl? time;

  /// Null without a [time].
  final ChessClock? clock;

  late final GameResult? result = _decided ?? _automaticResult();

  /// How often the current position has been on the board, this time included.
  late final int _repetitions = _countRepetitions();

  Position get position => positionAt(moves.length);
  Side get turn => position.turn;
  bool get isOver => result != null;
  String get startFen => _start.fen;

  /// The position after [ply] moves; 0 is the start.
  Position positionAt(int ply) {
    RangeError.checkValueInInterval(ply, 0, moves.length, 'ply');
    return ply == 0 ? _start : moves[ply - 1].after;
  }

  /// Plays [move]; castling may be written as king-to-rook or as the king's two-square move.
  ///
  /// A game with a clock needs [now]. If the time was already used up the move does not count, and the game comes back
  /// lost on time (or drawn). Throws [IllegalMove].
  ChessGame play(Move move, {DateTime? now}) {
    if (isOver) throw IllegalMove(move, 'The game is already over.');
    final clock = this.clock;
    if (clock == null) return _add(move);
    if (now == null) throw ArgumentError.notNull('now');
    if (clock.isTimeUp(now)) return flag(turn);
    final next = clock.afterMove(turn, now);
    return _add(move, clockAfter: turn == Side.white ? next.white : next.black, clock: next);
  }

  /// Takes back moves, and any result. The clock goes back too and stands still until [resumeClock] or the next move.
  ChessGame undo([int plies = 1]) {
    RangeError.checkValueInInterval(plies, 1, moves.length, 'plies');
    final kept = List<PlayedMove>.unmodifiable(moves.take(moves.length - plies));
    return ChessGame._(_start, kept, time: time, clock: _clockAfter(kept, time));
  }

  /// With [now], time that ran out before the resignation wins over it. The same goes for the other ways to end a game.
  ChessGame resign(Side side, {DateTime? now}) => finish(
    GameResult(winner: side.opposite, end: GameEnd.resignation),
    now: now,
  );

  ChessGame agreeDraw({DateTime? now}) => finish(const GameResult.draw(GameEnd.agreement), now: now);

  /// Threefold repetition or fifty moves without a capture or pawn move.
  bool get canClaimDraw => !isOver && (_repetitions >= 3 || position.halfmoves >= 100);

  /// Throws [StateError] unless [canClaimDraw].
  ChessGame claimDraw({DateTime? now}) {
    if (!canClaimDraw) throw StateError('There is no draw to claim.');
    return finish(GameResult.draw(_repetitions >= 3 ? GameEnd.threefold : GameEnd.fiftyMoves), now: now);
  }

  /// [side] ran out of time. A draw if the other side could not mate with any sequence of legal moves, judged by the
  /// pieces on the board.
  ChessGame flag(Side side) {
    final winner = side.opposite;
    final result = position.hasInsufficientMaterial(winner)
        ? const GameResult.draw(GameEnd.timeoutDraw)
        : GameResult(winner: winner, end: GameEnd.timeout);
    final ended = finish(result);
    return ended._copy(clock: clock?.flag(side));
  }

  /// Ends the game with a result decided elsewhere, such as by the server.
  ///
  /// Throws [ArgumentError] for a result that cannot be true here, such as checkmate when it is not.
  ChessGame finish(GameResult result, {DateTime? now}) {
    if (isOver) throw StateError('The game is already over.');
    if (now != null && (clock?.isTimeUp(now) ?? false)) return flag(turn);
    final problem = _problemWith(result);
    if (problem != null) throw ArgumentError.value(result, 'result', problem);
    return _copy(clock: now == null ? clock?.stop() : clock?.pause(now), decided: result);
  }

  /// Ends the game if the side to move has no time left; otherwise returns this game. Call it whenever a clock may have
  /// run out.
  ChessGame settle(DateTime now) => !isOver && (clock?.isTimeUp(now) ?? false) ? flag(turn) : this;

  /// Stops the clock, or ends the game if the time was already used up. Does nothing without a running clock.
  ChessGame pauseClock(DateTime now) {
    final settled = settle(now);
    return settled.isOver ? settled : _copy(clock: clock?.pause(now));
  }

  /// Starts the clock of the side to move. Does nothing if it is running, the game is over or there is no clock.
  ChessGame resumeClock(DateTime now) => isOver ? this : _copy(clock: clock?.start(turn, now));

  /// Everything needed to continue the game exactly. Save `pauseClock(now)` if time away should not count.
  Map<String, Object?> toJson() => _gameToJson(this);

  /// [tags] such as White, Black and Date. Result, start position, time control and termination come from the game.
  String toPgn({Map<String, String> tags = const {}}) => _gameToPgn(this, tags);

  ChessGame _copy({ChessClock? clock, GameResult? decided}) =>
      ChessGame._(_start, moves, time: time, clock: clock, decided: decided ?? _decided);

  ChessGame _add(Move move, {Duration? clockAfter, ChessClock? clock}) {
    if (isOver) throw IllegalMove(move, 'The game is already over.');
    final legal = _checkMove(position, move);
    final (after, san) = position.makeSanUnchecked(legal);
    final played = PlayedMove(move: legal, san: san, after: after, clockAfter: clockAfter);
    final next = ChessGame._(_start, List.unmodifiable([...moves, played]), time: time, clock: clock);
    return next.isOver ? next._copy(clock: clock?.stop()) : next;
  }

  GameResult? _automaticResult() {
    final now = position;
    if (now.isCheckmate) return GameResult(winner: now.turn.opposite, end: GameEnd.checkmate);
    if (now.isStalemate) return const GameResult.draw(GameEnd.stalemate);
    if (now.isInsufficientMaterial) return const GameResult.draw(GameEnd.insufficientMaterial);
    if (_repetitions >= 5) return const GameResult.draw(GameEnd.fivefold);
    if (now.halfmoves >= 150) return const GameResult.draw(GameEnd.seventyFiveMoves);
    return null;
  }

  int _countRepetitions() {
    final now = position;
    // Nothing before the last capture or pawn move can come back.
    final first = max(0, moves.length - now.halfmoves);
    var count = 1;
    // Two at a time, because the same side must be to move.
    for (var ply = moves.length - 2; ply >= first; ply -= 2) {
      if (_samePosition(positionAt(ply), now)) count++;
    }
    return count;
  }

  /// Why [result] cannot be true for this unfinished game, or null if it can.
  String? _problemWith(GameResult result) => switch (result.end) {
    GameEnd.resignation || GameEnd.timeout when result.winner == null => 'Somebody must have won.',
    GameEnd.timeoutDraw || GameEnd.agreement when result.winner != null => 'A draw has no winner.',
    GameEnd.threefold when result.winner != null || _repetitions < 3 => 'The position has not been repeated.',
    GameEnd.fiftyMoves when result.winner != null || position.halfmoves < 100 => 'Fifty moves have not passed.',
    final end when end.isAutomatic => 'The board does not show this.',
    _ => null,
  };
}

/// The same for the repetition rule, if the same side is to move: pieces, castling rights, legal en passant capture.
bool _samePosition(Position a, Position b) =>
    a.board == b.board &&
    a.castles.castlingRights == b.castles.castlingRights &&
    a.epSquareOf(EnPassantMode.legal) == b.epSquareOf(EnPassantMode.legal);

/// Returns [move] with castling as the king's two-square move, or throws [IllegalMove].
Move _checkMove(Position position, Move move) {
  // dartchess takes a king that stays where it is for castling.
  if (move is! NormalMove || move.from == move.to || !position.isLegal(move)) {
    throw IllegalMove(move, 'That move is not allowed here.');
  }
  // dartchess accepts a pawn on the last rank without a new piece.
  if (move.promotion == null && position.board.pawns.has(move.from) && SquareSet.backranks.has(move.to)) {
    throw IllegalMove(move, 'Choose the piece the pawn becomes.');
  }
  final takesOwnRook = position.board.bySide(position.turn).has(move.to);
  if (!takesOwnRook) return move;
  final side = move.to > move.from ? CastlingSide.king : CastlingSide.queen;
  return NormalMove(from: move.from, to: kingCastlesTo(position.turn, side));
}

Position _readFen(String fen) {
  final Setup setup;
  final Position position;
  if (!_boardPart.hasMatch(fen.trim())) throw InvalidGameData('This is not a valid FEN (board): $fen');
  try {
    setup = Setup.parseFen(fen.trim());
    position = Chess.fromSetup(setup);
  } on FenException catch (error) {
    throw InvalidGameData('This is not a valid FEN (${error.cause.name}): $fen');
  } on PositionSetupException catch (error) {
    throw InvalidGameData('This position is not possible (${error.cause.name}): $fen');
  }
  final castling = position.castles.castlingRights;
  final standardCastling = Side.values.every((side) {
    final rooks = castling & SquareSet.backrankOf(side);
    return rooks.isEmpty || position.board.kingOf(side)!.file == File.e && rooks.diff(SquareSet.corners).isEmpty;
  });
  if (setup.remainingChecks != null || !standardCastling) {
    throw InvalidGameData('This is not a position of standard chess: $fen');
  }
  // Written and read once more, so that a saved game starts from exactly this position. It drops a move number of 0 and
  // an en passant square that means nothing.
  return Chess.fromSetup(Setup.parseFen(position.fen));
}

/// Eight rows of pieces and gaps. dartchess crashes on some other text; it checks the length of the rows itself.
final _boardPart = RegExp(r'^[1-8pnbrqkPNBRQK]+(?:/[1-8pnbrqkPNBRQK]+){7}(?:\s|$)');

/// The stopped clock after [moves], from the last time known for each side.
ChessClock? _clockAfter(List<PlayedMove> moves, TimeControl? time) {
  if (time == null) return null;
  Duration left(Side mover) {
    final known = moves.reversed.where((m) => m.after.turn == mover.opposite && m.clockAfter != null).firstOrNull;
    final left = known?.clockAfter ?? time.initial;
    // A PGN rounds down, so a player who was still in the game can have 0:00:00 written there.
    return left > Duration.zero ? left : const Duration(seconds: 1);
  }

  return ChessClock(white: left(Side.white), black: left(Side.black), increment: time.increment);
}
