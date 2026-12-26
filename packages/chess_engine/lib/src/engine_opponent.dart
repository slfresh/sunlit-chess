import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';

import 'choice.dart';
import 'host.dart';
import 'notation.dart';
import 'openings.dart';
import 'process.dart';
import 'types.dart';
import 'uci.dart';

/// How a level finds its moves.
sealed class LevelPlan {
  const LevelPlan();
}

/// Fairy-Stockfish judges several moves, and one is picked the way a person might.
class HumanPlan extends LevelPlan {
  const HumanPlan({required this.skill, required this.depth, required this.lines, required this.style});
  final int skill, depth, lines;
  final HumanStyle style;
}

/// The network that plays like people. One node is its first thought; more nodes look ahead.
class MaiaPlan extends LevelPlan {
  const MaiaPlan({this.varied = false, this.nodes = 1});
  final bool varied;
  final int nodes;
}

class StockfishPlan extends LevelPlan {
  const StockfishPlan({required this.milliseconds, this.elo});
  final int milliseconds;
  final int? elo;
}

/// Measured on a phone with `apps/mobile/lib/dev/strength_check.dart`, 24 to 40 games each: every level wins about
/// 85% against the one below; casual and maximum win nearly always. Measure again after changing anything here.
const levelPlans = <OpponentLevel, LevelPlan>{
  OpponentLevel.beginner: HumanPlan(
    skill: -5,
    depth: 3,
    lines: 16,
    style: HumanStyle(carelessness: 0.10, worstLoss: 0.5),
  ),
  OpponentLevel.casual: HumanPlan(
    skill: 3,
    depth: 4,
    lines: 10,
    style: HumanStyle(carelessness: 0.08, worstLoss: 0.35),
  ),
  OpponentLevel.club: MaiaPlan(varied: true),
  OpponentLevel.strongClub: MaiaPlan(nodes: 8),
  OpponentLevel.expert: StockfishPlan(milliseconds: 700, elo: 2200),
  OpponentLevel.maximum: StockfishPlan(milliseconds: 2000),
};

/// Six computer opponents.
///
/// - beginner, casual: Fairy-Stockfish looks a few moves ahead, then a line is picked as a person would.
/// - club, strongClub: the Maia network, which has learned from people's games.
/// - expert, maximum: Stockfish, held back and at full strength.
class EngineOpponent implements ChessOpponent {
  /// [hosts] and [random] are for tests.
  EngineOpponent({EngineHost Function(EngineKind kind)? hosts, Random? random, this.plans = levelPlans})
    : _hosts = hosts ?? EngineHost.shared,
      _random = random ?? Random();

  final EngineHost Function(EngineKind kind) _hosts;
  final Random _random;

  /// How each level plays. Others than [levelPlans] are for measuring.
  final Map<OpponentLevel, LevelPlan> plans;
  final _running = <SearchCancel>{};
  EngineHost? _host;
  Future<void>? _disposal;

  @override
  Future<Move> chooseMove(ChessPositionRequest r) async {
    if (_disposal != null) throw StateError('This opponent has been disposed');
    final game = EngineGame(r.startFen, r.uciMoves);
    final moves = allMoves(game.position);
    if (moves.isEmpty) throw ArgumentError('The game is over, there is no move to choose');

    final easy = _easyMove(game, moves, r.level);
    if (easy != null) return easy;

    final cancel = SearchCancel();
    _running.add(cancel);
    try {
      return await _search(game, moves.length, r.level, cancel);
    } finally {
      _running.remove(cancel);
    }
  }

  @override
  Future<void> stop() async {
    for (final cancel in _running) {
      cancel.cancel();
    }
  }

  @override
  Future<void> dispose() => _disposal ??= () async {
    await stop();
    await _host?.release();
  }();

  /// Moves that need no engine.
  NormalMove? _easyMove(EngineGame game, List<NormalMove> moves, OpponentLevel level) {
    if (moves.length == 1) return moves.single;
    // A beginner overlooks some mates in one. Nobody else does.
    if (level != OpponentLevel.beginner || _random.nextDouble() < 0.6) {
      final mate = mateInOne(game.position, moves);
      if (mate != null) return mate;
    }
    // The levels below vary by themselves.
    if (level.index < OpponentLevel.strongClub.index || !game.isFromStandardStart) return null;
    final known = openingMove(game.moves, _random);
    return known == null ? null : readMove(game.position, known);
  }

  Future<NormalMove> _search(EngineGame game, int legalMoves, OpponentLevel level, SearchCancel cancel) {
    final position = game.position;

    // The skill level only matters when no evaluation could be read and the engine's own choice has to do.
    Future<NormalMove> human({required int skill, required int depth, required int lines, required HumanStyle style}) =>
        _use(EngineKind.fairy).run(
          SearchRequest(
            position: game.command,
            go: 'go depth $depth movetime 1500',
            limit: const Duration(seconds: 5),
            options: {'Skill Level': '$skill', 'MultiPV': '$lines'},
          ),
          () => _HumanReader(game, LineCollector(min(lines, legalMoves)), style, _random),
          cancel,
        );

    Future<NormalMove> maia({required bool varied, required int nodes}) => _use(EngineKind.maia).run(
      SearchRequest(
        position: game.command,
        go: 'go nodes $nodes',
        limit: const Duration(seconds: 10),
        // Forgets the search tree, so that the first node is always the position itself.
        newGame: true,
      ),
      () => _MaiaReader(position, varied ? _random : null),
      cancel,
    );

    Future<NormalMove> stockfish({required int milliseconds, int? elo}) => _use(EngineKind.stockfish).run(
      SearchRequest(
        position: game.command,
        go: 'go movetime $milliseconds',
        limit: Duration(milliseconds: milliseconds + 3000),
        options: {'MultiPV': '1', 'UCI_LimitStrength': '${elo != null}', if (elo != null) 'UCI_Elo': '$elo'},
      ),
      () => _BestMoveReader(position),
      cancel,
    );

    return switch (plans[level]!) {
      final HumanPlan p => human(skill: p.skill, depth: p.depth, lines: p.lines, style: p.style),
      final MaiaPlan p => maia(varied: p.varied, nodes: p.nodes),
      final StockfishPlan p => stockfish(milliseconds: p.milliseconds, elo: p.elo),
    };
  }

  /// Holds one engine at a time: a new level lets go of the engine of the old one.
  EngineHost _use(EngineKind kind) {
    final host = _hosts(kind);
    if (!identical(host, _host)) {
      unawaited(_host?.release());
      _host = host..acquire();
    }
    return host;
  }
}

/// Reads the engine's own choice and insists that it is legal here.
class _BestMoveReader implements SearchReader<NormalMove> {
  _BestMoveReader(this.position);

  final Position position;

  @override
  void add(String line) {}

  @override
  NormalMove finish(String bestMove) =>
      readMove(position, bestMove) ??
      (throw EngineException('The engine answered "$bestMove", which is not a legal move in ${position.fen}'));
}

class _HumanReader extends _BestMoveReader {
  _HumanReader(this.game, this.collector, this.style, this.random) : super(game.position);

  final EngineGame game;
  final LineCollector collector;
  final HumanStyle style;
  final Random random;

  @override
  void add(String line) {
    if (parseInfo(line) case final info?) collector.add(info);
  }

  @override
  NormalMove finish(String bestMove) {
    final own = super.finish(bestMove);
    final choices = candidates(position, collector.lines);
    return choices.isEmpty ? own : pickHuman(game, choices, style, random);
  }
}

/// Takes the network's first choice, or draws from its likely moves when [random] is given.
class _MaiaReader extends _BestMoveReader {
  _MaiaReader(super.position, this.random);

  final Random? random;
  final _policy = <NormalMove, double>{};

  @override
  void add(String line) {
    if (parsePolicy(line) case (final uci, final percent)?) {
      if (readMove(position, uci) case final move?) _policy[move] = percent;
    }
  }

  @override
  NormalMove finish(String bestMove) {
    final own = super.finish(bestMove);
    final random = this.random;
    return random == null || _policy.isEmpty ? own : pickFromPolicy(_policy, random);
  }
}
