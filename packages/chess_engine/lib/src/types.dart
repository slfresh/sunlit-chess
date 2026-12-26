import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

/// From gentlest to strongest.
enum OpponentLevel { beginner, casual, club, strongClub, expert, maximum }

@immutable
class ChessPositionRequest {
  const ChessPositionRequest({required this.startFen, required this.uciMoves, required this.level});

  final String startFen;

  /// Every move since [startFen]. Castling may be written e1g1 or e1h1.
  final List<String> uciMoves;
  final OpponentLevel level;
}

abstract interface class ChessOpponent {
  /// Picks a legal move for the side to move. Castling is returned as the king moving two squares (e1g1).
  ///
  /// Fails with [EngineStopped] after [stop] or [dispose], with [EngineException] when the engine does not work, and
  /// with [ArgumentError] when the position is not legal or the game is already over.
  Future<Move> chooseMove(ChessPositionRequest r);

  /// Gives up every move this opponent is still choosing.
  Future<void> stop();

  Future<void> dispose();
}

abstract interface class ChessAnalyst {
  /// Better and better evaluations, best line first, until [depth] or [time] is reached or the listener cancels.
  Stream<List<AnalysisLine>> analyse(
    String startFen,
    List<String> uciMoves, {
    int lines = 1,
    int? depth,
    Duration? time,
  });

  /// Ends every running analysis. Their streams close normally.
  Future<void> stop();

  Future<void> dispose();
}

/// How good a position is, always from White's side: positive is good for White.
@immutable
class Evaluation {
  const Evaluation({this.centipawns, this.mateIn});

  /// Checkmate is already on the board. [mateIn] is 0, so [centipawns] tells who won.
  const Evaluation.checkmated({required Side winner})
    : mateIn = 0,
      centipawns = winner == Side.white ? mateCentipawns : -mateCentipawns;

  static const mateCentipawns = 10000;

  final int? centipawns;

  /// Moves until mate: positive when White mates, negative when Black mates.
  final int? mateIn;

  @override
  bool operator ==(Object other) => other is Evaluation && other.centipawns == centipawns && other.mateIn == mateIn;

  @override
  int get hashCode => Object.hash(centipawns, mateIn);

  @override
  String toString() => mateIn != null ? 'mate $mateIn' : 'cp $centipawns';
}

@immutable
class AnalysisLine {
  const AnalysisLine({required this.eval, required this.pv, required this.depth});

  final Evaluation eval;

  /// Legal moves from the analysed position. Empty only when the game is over.
  final List<Move> pv;
  final int depth;

  @override
  String toString() => 'AnalysisLine($eval, depth $depth, ${pv.map((move) => move.uci).join(' ')})';
}

/// The engine did not start, stopped answering, or answered nonsense, also after one restart.
class EngineException implements Exception {
  const EngineException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => 'EngineException: $message${cause == null ? '' : ' ($cause)'}';
}

/// The caller stopped the request. This is not a fault.
class EngineStopped extends EngineException {
  const EngineStopped() : super('The request was stopped');
}
