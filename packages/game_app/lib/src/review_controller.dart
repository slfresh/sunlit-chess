import 'dart:async';

import 'package:board_api/board_api.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:review_core/review_core.dart';

import 'feedback.dart';
import 'game_controller.dart';
import 'moves.dart';
import 'settings.dart';
import 'store.dart';
import 'text/texts.dart';

/// What the engine said about one position.
class _Found {
  const _Found(this.eval, this.line);
  final ReviewEval eval;
  final List<NormalMove> line;

  Map<String, Object?> toJson() => {
    'cp': eval.centipawns,
    'mate': eval.mateIn,
    'line': [for (final m in line) m.uci],
  };

  static _Found? fromJson(Object? j) {
    if (j is! Map) return null;
    final cp = j['cp'], mate = j['mate'], line = j['line'];
    if ((cp is! int && mate is! int) || line is! List) return null;
    try {
      return _Found(ReviewEval(centipawns: cp as int?, mateIn: mate as int?), [
        for (final m in line) NormalMove.fromUci(m as String),
      ]);
    } on Object {
      return null;
    }
  }
}

/// What came of a try to find a better move.
enum Verdict { best, good, wrong, unchecked }

/// Goes through a finished game with the engine and lets the player look at every move, or try again.
class ReviewController extends ChangeNotifier {
  ReviewController({
    required this.saved,
    required this.analyst,
    required this.store,
    this.feedback = const SilentFeedback(),
    this.settings,
    this.timePerMove = const Duration(milliseconds: 350),
  }) {
    _run();
  }

  final SavedGame saved;
  final ChessAnalyst analyst;
  final JsonStore store;
  final FeedbackPlayer feedback;
  final ValueListenable<Settings>? settings;
  final Duration timePerMove;

  GameReview? _review;
  final _found = <_Found>[];
  bool _stopped = false, _closed = false, _better = false, _trying = false, _checking = false;
  Square? _selected;
  NormalMove? _tried;
  Verdict? _verdict;
  int _ply = 0, _tryId = 0;

  Side get you => saved.setup.human;
  int get length => saved.game.moves.length;
  GameReview? get review => _review;
  String? get problem => _stopped ? texts.reviewStopped : null;

  /// From 0 to 1 while the engine works.
  double get progress => _review != null ? 1 : _found.length / _positions;

  /// Positions the engine has to look at. When the board itself ended the game there is nothing to ask about it.
  int get _positions => saved.game.position.isGameOver ? length : length + 1;

  int get ply => _ply;
  ReviewedMove? get move => _review == null || _ply == 0 ? null : _review!.moves[_ply - 1];
  bool get showingBetter => _better;
  bool get trying => _trying;
  bool get checking => _checking;

  /// What came of the last try, and whether it was right.
  String? get verdict => switch (_verdict) {
    null => null,
    Verdict.best => texts.thatIsBest,
    Verdict.good => texts.worksAsWell,
    Verdict.wrong => texts.somethingBetter,
    Verdict.unchecked => texts.moveNotChecked,
  };
  bool? get right => switch (_verdict) {
    null || Verdict.unchecked => null,
    final v => v != Verdict.wrong,
  };

  /// A better move is known, so it can be shown or looked for.
  bool get canImprove => switch (move) {
    final m? => m.best is NormalMove && m.winLost >= 10,
    null => false,
  };

  /// Which game the saved answers belong to; the same game may have been taken back and played on.
  String get _moves => [for (final m in saved.game.moves) m.move.uci].join(' ');

  String get _file => 'reviews/${saved.setup.id}';

  Future<void> _run() async {
    _stopped = false;
    if (_found.isEmpty) {
      final old = await store.read(_file);
      if (old?['moves'] == _moves && old?['found'] is List) {
        for (final j in old!['found']! as List) {
          final f = _Found.fromJson(j);
          if (f == null || _found.length == _positions) break;
          _found.add(f);
        }
      }
    }
    final uci = [for (final m in saved.game.moves) m.move.uci];
    while (_found.length < _positions && !_closed) {
      final f = await _ask(uci.sublist(0, _found.length));
      if (_closed) return;
      if (f == null) {
        _stopped = true;
        return notifyListeners();
      }
      _found.add(f);
      if (_found.length % 8 == 0 || _found.length == _positions) _save();
      notifyListeners();
    }
    if (_closed) return;
    try {
      _review = reviewGame([
        for (var i = 0; i < length; i++)
          ReviewPly(
            position: saved.game.positionAt(i),
            move: saved.game.moves[i].move,
            evalBefore: _found[i].eval,
            evalAfter: i + 1 < _found.length ? _found[i + 1].eval : null,
            best: _found[i].line.firstOrNull,
            bestLine: _found[i].line,
            replyLine: i + 1 < _found.length ? _found[i + 1].line : const [],
          ),
      ]);
    } on ArgumentError {
      // Saved answers that do not fit this game. Ask again from the start.
      _found.clear();
      store.delete(_file).ignore();
      _stopped = true;
      return notifyListeners();
    }
    // Begin where the player can learn the most.
    _ply = _review!.keyMoments(side: you, max: 1).firstOrNull?.ply ?? length;
    notifyListeners();
  }

  void _save() => store.write(_file, {
    'moves': _moves,
    'found': [for (final f in _found) f.toJson()],
  }).ignore();

  Future<_Found?> _ask(List<String> uci) async {
    // An analysis may end early without an answer when something else stops the engine.
    for (var attempt = 0; attempt < 3 && !_closed; attempt++) {
      AnalysisLine? last;
      try {
        await for (final lines in analyst.analyse(saved.game.startFen, uci, time: timePerMove)) {
          last = lines.firstOrNull ?? last;
          if (_closed) return null;
        }
      } on EngineException {
        continue;
      }
      if (last != null) {
        return _Found(ReviewEval(centipawns: last.eval.centipawns, mateIn: last.eval.mateIn), [
          for (final m in last.pv)
            if (m is NormalMove) m,
        ]);
      }
    }
    return null;
  }

  void retry() {
    if (!_stopped) return;
    _run();
    notifyListeners();
  }

  void goTo(int ply) {
    if (_review == null) return;
    _ply = ply.clamp(0, length);
    _leaveTry();
    _better = false;
    notifyListeners();
  }

  void toggleBetter() {
    if (!canImprove) return;
    _leaveTry();
    _better = !_better;
    notifyListeners();
  }

  // ---- try again ----

  void startTry() {
    if (!canImprove) return;
    _leaveTry();
    _better = false;
    _trying = true;
    notifyListeners();
  }

  void stopTry() {
    _leaveTry();
    notifyListeners();
  }

  void _leaveTry() {
    _tryId++;
    _trying = _checking = false;
    _selected = null;
    _tried = null;
    _verdict = null;
  }

  void tap(Square? square) {
    if (!_trying || _checking) return;
    if (_verdict != null) _clearTried();
    final from = _selected;
    if (from != null && square != null && (view.legalMoves[from]?.has(square) ?? false)) {
      unawaited(tryMove(from, square));
      return;
    }
    _selected = square != null && square != from && (view.legalMoves[square]?.isNotEmpty ?? false) ? square : null;
    notifyListeners();
  }

  void _clearTried() {
    _tried = null;
    _verdict = null;
  }

  Future<void> tryMove(Square from, Square to) async {
    final m = move;
    if (m == null || !_trying || _checking) return;
    final best = m.best! as NormalMove, id = ++_tryId;
    _clearTried();
    _selected = null;
    final promotion = !isPromotion(m.position, from, to) ? null : best.promotion ?? Role.queen;
    final tried = _tried = NormalMove(from: from, to: to, promotion: promotion);
    if (sameMove(m.position, tried, best)) return _judge(Verdict.best);
    _checking = true;
    notifyListeners();
    final after = m.position.play(tried);
    final uci = [for (final p in saved.game.moves.take(m.ply - 1)) p.move.uci, tried.uci];
    final found = after.isGameOver ? null : await _ask(uci);
    if (_closed || id != _tryId) return;
    _checking = false;
    if (found == null && !after.isGameOver) {
      _clearTried();
      _verdict = Verdict.unchecked;
      return notifyListeners();
    }
    final label = reviewGame([
      ReviewPly(
        position: m.position,
        move: tried,
        evalBefore: m.evalBefore,
        evalAfter: found?.eval,
        best: best,
        bestLine: m.bestLine,
      ),
    ]).moves.single.label;
    final good = label == MoveLabel.best || label == MoveLabel.good;
    _judge(good ? Verdict.good : Verdict.wrong);
  }

  void _judge(Verdict verdict) {
    _verdict = verdict;
    final right = verdict != Verdict.wrong;
    if (!right) _tried = null; // Back on its square, ready for another try.
    feedback.play(right ? Cue.puzzleRight : Cue.puzzleWrong);
    notifyListeners();
  }

  BoardView get view {
    final m = move, best = m?.best;
    if (m != null && _trying) {
      final tried = _tried;
      final open = !_checking && !(right ?? false);
      final position = tried == null ? m.position : m.position.play(tried);
      return BoardView(
        position: position,
        orientation: you,
        legalMoves: open && tried == null ? playerMoves(m.position) : const {},
        selected: _selected,
        lastMove: tried,
        showTargets: settings?.value.showTargets ?? true,
      );
    }
    if (m != null && _better && best is NormalMove) {
      return BoardView(
        position: m.position,
        orientation: you,
        arrows: [
          if (m.played case final NormalMove p) BoardArrow(p.from, playerTarget(m.position, p), ArrowKind.played),
          BoardArrow(best.from, playerTarget(m.position, best)),
        ],
      );
    }
    final last = _ply == 0 ? null : saved.game.moves[_ply - 1].move;
    return BoardView(
      position: saved.game.positionAt(_ply),
      orientation: you,
      lastMove: last is NormalMove ? last : null,
    );
  }

  @override
  void dispose() {
    _closed = true;
    _tryId++;
    super.dispose();
  }
}
