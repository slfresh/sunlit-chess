import 'package:dartchess/dartchess.dart';

import 'online_error.dart';

enum OnlineConnection {
  /// Trying for the first time, or again after the connection was lost.
  connecting,
  online,

  /// Over for good; [OnlineGameState.problem] says why.
  closed,
}

/// [open]: waiting for a friend to join. [starting]: waiting for both to be connected.
enum OnlineStatus { open, starting, playing, finished }

/// How a game ended. The same names as `GameEnd` in chess_core.
enum OnlineEnd {
  checkmate,
  stalemate,
  resignation,
  timeout,
  timeoutDraw,
  agreement,
  threefold,
  fivefold,
  fiftyMoves,
  seventyFiveMoves,
  insufficientMaterial,
  abandoned,
}

class OnlineResult {
  const OnlineResult({required this.winner, required this.end});

  /// Null for a draw.
  final Side? winner;
  final OnlineEnd end;

  @override
  bool operator ==(Object other) => other is OnlineResult && other.winner == winner && other.end == end;
  @override
  int get hashCode => Object.hash(winner, end);
  @override
  String toString() => 'OnlineResult(${winner?.name ?? 'draw'}, ${end.name})';
}

class OnlineTime {
  const OnlineTime({required this.initial, this.increment = Duration.zero});

  /// One minute to three hours, and nothing to one minute, both in whole seconds.
  final Duration initial, increment;

  @override
  bool operator ==(Object other) => other is OnlineTime && other.initial == initial && other.increment == increment;
  @override
  int get hashCode => Object.hash(initial, increment);
  @override
  String toString() => 'OnlineTime($initial + $increment)';
}

class OnlinePlayer {
  const OnlinePlayer({required this.name, required this.avatar});

  /// Null once this player has deleted their data.
  final String? name, avatar;
}

/// The game as the server last described it.
class GameSnapshot {
  const GameSnapshot({
    required this.gameId,
    required this.version,
    required this.you,
    required this.status,
    required this.time,
    required this.white,
    required this.black,
    required this.moves,
    required this.positions,
    required this.serverTime,
    required this.whiteLeft,
    required this.blackLeft,
    required this.running,
    required this.whiteAwaySince,
    required this.blackAwaySince,
    required this.drawOffer,
    required this.canClaimDraw,
    required this.rematchOffer,
    required this.rematchGameId,
    required this.result,
    required this.expiresAt,
  });

  final String gameId;
  final int version;
  final Side you;
  final OnlineStatus status;
  final OnlineTime time;

  /// Null while the seat is empty.
  final OnlinePlayer? white, black;

  /// Every move so far, castling as the king's own move.
  final List<Move> moves;

  /// The start position and the one after each move.
  final List<Position> positions;

  /// The server's time when it sent this. All times here are by the server's clock.
  final DateTime serverTime;

  /// What was left at [serverTime].
  final Duration whiteLeft, blackLeft;
  final Side? running;
  final DateTime? whiteAwaySince, blackAwaySince;

  /// Who has offered a draw that is still open.
  final Side? drawOffer;
  final bool canClaimDraw;
  final Side? rematchOffer;

  /// The next game, once both want one. Open it with `OnlineApi.openGame`.
  final String? rematchGameId;
  final OnlineResult? result;

  /// Until when a friend can join, or both have to be here.
  final DateTime? expiresAt;

  Position get position => positions.last;
  bool get isYourTurn => status == OnlineStatus.playing && position.turn == you;
  OnlinePlayer? player(Side side) => side == Side.white ? white : black;
  OnlinePlayer? get opponent => player(you.opposite);
  DateTime? get opponentAwaySince => you == Side.white ? blackAwaySince : whiteAwaySince;
}

/// What the app shows: the connection, the game, and what the player has done that the server has not confirmed yet.
class OnlineGameState {
  const OnlineGameState({
    required this.connection,
    this.problem,
    this.game,
    this.pendingMove,
    this.serverAhead = Duration.zero,
  });

  /// A win can be claimed when the opponent has been away for this long.
  static const claimAfter = Duration(seconds: 60);

  final OnlineConnection connection;

  /// Why the connection is closed for good.
  final OnlineError? problem;

  /// Null until the server has answered for the first time.
  final GameSnapshot? game;

  /// Your move on its way to the server. Show it on the board already; it goes away if the server refuses it.
  final Move? pendingMove;

  /// How far the server's clock is ahead of the phone's.
  final Duration serverAhead;

  /// The position to show, with [pendingMove].
  Position? get shownPosition {
    final position = game?.position;
    final move = pendingMove;
    return move == null ? position : position?.playUnchecked(move);
  }

  /// What [side] has left. Only for showing: the server alone decides when time is up.
  Duration remaining(Side side, {DateTime? now}) {
    final game = this.game;
    if (game == null) return Duration.zero;
    final left = side == Side.white ? game.whiteLeft : game.blackLeft;
    if (side != game.running) return left;
    final used = (now ?? DateTime.now()).add(serverAhead).difference(game.serverTime);
    if (used.isNegative) return left;
    return used >= left ? Duration.zero : left - used;
  }

  /// How long until a win can be claimed because the opponent is gone. Zero: now. Null: the opponent is here.
  Duration? untilClaim({DateTime? now}) {
    final since = game?.status == OnlineStatus.playing ? game?.opponentAwaySince : null;
    if (since == null) return null;
    final left = since.add(claimAfter).difference((now ?? DateTime.now()).add(serverAhead));
    return left.isNegative ? Duration.zero : left;
  }
}

/// Reads `state` messages. Throws [FormatException] or [TypeError] if one is not as the protocol says.
extension GameSnapshotReader on GameSnapshot? {
  /// The game after [json], or null if moves are missing between what is known and what [json] brings.
  GameSnapshot? next(Map<String, Object?> json) {
    final fromPly = json['fromPly'] as int;
    final known = this?.positions ?? const <Position>[Chess.initial];
    if (fromPly < 0) throw FormatException('Not a ply', fromPly);
    if (fromPly >= known.length) return null;

    final positions = known.take(fromPly + 1).toList();
    final moves = [...?this?.moves.take(fromPly)];
    for (final uci in (json['moves'] as List<Object?>).cast<String>()) {
      final move = Move.parse(uci);
      if (move == null || !positions.last.isLegal(move)) throw FormatException('Not a legal move', uci);
      moves.add(move);
      positions.add(positions.last.playUnchecked(move));
    }

    final time = json['time'] as Map<String, Object?>;
    final players = json['players'] as Map<String, Object?>;
    final clock = json['clock'] as Map<String, Object?>;
    final away = json['away'] as Map<String, Object?>;
    final rematch = json['rematch'] as Map<String, Object?>;
    final result = json['result'] as Map<String, Object?>?;
    return GameSnapshot(
      gameId: json['gameId'] as String,
      version: json['version'] as int,
      you: Side.values.byName(json['you'] as String),
      status: OnlineStatus.values.byName(json['status'] as String),
      time: readTime(time),
      white: _player(players['white']),
      black: _player(players['black']),
      moves: List.unmodifiable(moves),
      positions: List.unmodifiable(positions),
      serverTime: readDate(json['now'])!,
      whiteLeft: Duration(milliseconds: clock['white'] as int),
      blackLeft: Duration(milliseconds: clock['black'] as int),
      running: readSide(clock['running']),
      whiteAwaySince: readDate(away['white']),
      blackAwaySince: readDate(away['black']),
      drawOffer: readSide(json['drawOffer']),
      canClaimDraw: json['canClaimDraw'] as bool,
      rematchOffer: readSide(rematch['offer']),
      rematchGameId: rematch['gameId'] as String?,
      result: result == null
          ? null
          : OnlineResult(winner: readSide(result['winner']), end: OnlineEnd.values.byName(result['end'] as String)),
      expiresAt: readDate(json['expiresAt']),
    );
  }

  static OnlinePlayer? _player(Object? json) => json is Map<String, Object?>
      ? OnlinePlayer(name: json['name'] as String?, avatar: json['avatar'] as String?)
      : null;
  static Side? readSide(Object? name) => name == null ? null : Side.values.byName(name as String);
  static DateTime? readDate(Object? ms) =>
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms as int, isUtc: true);
  static OnlineTime readTime(Map<String, Object?> json) => OnlineTime(
    initial: Duration(milliseconds: json['initialMs'] as int),
    increment: Duration(milliseconds: json['incrementMs'] as int),
  );
}
