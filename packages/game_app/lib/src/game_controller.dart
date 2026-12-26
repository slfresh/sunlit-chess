import 'dart:async';

import 'package:board_api/board_api.dart';
import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import 'feedback.dart';
import 'moves.dart';
import 'opponents.dart';
import 'settings.dart';
import 'store.dart';
import 'text/texts.dart';
import 'why_not.dart';

/// Who plays whom. Does not change during a game.
@immutable
class GameSetup {
  const GameSetup({required this.id, required this.human, this.level = OpponentLevel.casual, this.friend, this.time});
  factory GameSetup.start({
    required OpponentLevel level,
    required Side human,
    TimeControl? time,
    required DateTime now,
  }) => GameSetup(
    id: now.toUtc().millisecondsSinceEpoch.toString().padLeft(15, '0'),
    level: level,
    human: human,
    time: time,
  );

  /// The start time, so that names sort by age.
  final String id;
  final OpponentLevel level;

  /// The other player's name in an online game, or nothing when it is not known. [level] means nothing then.
  final String? friend;
  final Side human;

  /// Null for a friend without a name.
  String? get opponentName => switch (friend) {
    null => level.playerName,
    '' => null,
    final name => name,
  };
  final TimeControl? time;

  DateTime get started => DateTime.fromMillisecondsSinceEpoch(int.parse(id));
}

/// A game together with who played it, as it is kept on the phone.
@immutable
class SavedGame {
  const SavedGame(this.setup, this.game);
  final GameSetup setup;
  final ChessGame game;

  Map<String, Object?> toJson() => {
    'id': setup.id,
    'level': setup.level.name,
    'friend': ?setup.friend,
    'human': setup.human.name,
    'game': game.toJson(),
  };

  /// Null when the data is damaged.
  static SavedGame? fromJson(Map<String, Object?>? j) {
    if (j == null) return null;
    final id = j['id'],
        level = OpponentLevel.values.asNameMap()[j['level']],
        human = Side.values.asNameMap()[j['human']];
    final data = j['game'], friend = j['friend'];
    if (id is! String || int.tryParse(id) == null || level == null || human == null || data is! Map) return null;
    try {
      final game = ChessGame.fromJson(data.cast<String, Object?>());
      return SavedGame(
        GameSetup(id: id, level: level, friend: friend is String ? friend : null, human: human, time: game.time),
        game,
      );
    } on InvalidGameData {
      return null;
    }
  }
}

/// The game being played, and every finished one.
class GameLibrary {
  GameLibrary(this._store);
  final JsonStore _store;

  /// The unfinished game, if any. Follows every move; call [current] once at the start to fill it.
  final ongoing = ValueNotifier<SavedGame?>(null);

  /// Whether there are finished games. Call [count] once at the start to fill it.
  final anyFinished = ValueNotifier(false);

  Future<SavedGame?> current() async => ongoing.value = _stopped(SavedGame.fromJson(await _store.read('current')));

  /// A clock that was still running when the app died. The time until now was not spent thinking.
  static SavedGame? _stopped(SavedGame? g) => switch (g?.game.clock?.startedAt) {
    null => g,
    final t => SavedGame(g!.setup, g.game.pauseClock(t)),
  };

  String? _lastFinished;

  Future<void> save(SavedGame g) async {
    ongoing.value = g.game.isOver ? null : g;
    if (!g.game.isOver) {
      // Decided now: by the time this is written the game may have ended again.
      final takenBack = _lastFinished == g.setup.id;
      if (takenBack) _lastFinished = null;
      await _store.write('current', g.toJson());
      // The finished game and its review are no longer true, unless it ended again meanwhile.
      if (takenBack && _lastFinished != g.setup.id) await delete(g);
      return;
    }
    _lastFinished = g.setup.id;
    // The finished game first: if the phone stops in between, the game exists twice, not never.
    if (g.game.moves.isNotEmpty) await keep(g);
    // Unless the end was taken back, or a new game began, while this was being written.
    if (ongoing.value == null) await _store.delete('current');
  }

  /// Keeps a finished game from elsewhere, such as online, without touching the unfinished one here.
  Future<void> keep(SavedGame g) async {
    await _store.write('games/${g.setup.id}', g.toJson());
    anyFinished.value = true;
  }

  /// All that are kept, also those that cannot be read.
  Future<int> count() async {
    final n = (await _store.list('games')).length;
    anyFinished.value = n > 0;
    return n;
  }

  /// The newest first.
  Future<List<SavedGame>> finished({int skip = 0, int limit = 100}) async => [
    for (final name in (await _store.list('games')).skip(skip).take(limit))
      ?SavedGame.fromJson(await _store.read(name)),
  ];

  Future<void> delete(SavedGame g) async {
    await _store.delete('reviews/${g.setup.id}');
    await _store.delete('games/${g.setup.id}');
    await count();
  }
}

class GameController extends ChangeNotifier {
  GameController({
    required SavedGame saved,
    required this.opponent,
    required this.analyst,
    required this.library,
    required this.settings,
    this.feedback = const SilentFeedback(),
    this.now = DateTime.now,
    this.thinkingTime = const Duration(milliseconds: 550),
  }) : setup = saved.setup,
       _game = saved.game,
       _endSaid = saved.game.isOver {
    _refresh();
    if (_game.moves.isEmpty && !_game.isOver) feedback.play(Cue.start);
    resume();
  }

  final GameSetup setup;
  final ChessOpponent opponent;
  final ChessAnalyst analyst;
  final GameLibrary library;
  final ValueListenable<Settings> settings;
  final FeedbackPlayer feedback;
  final DateTime Function() now;

  /// The computer never answers faster than this, so that its move can be followed.
  final Duration thinkingTime;

  ChessGame _game;
  Square? _selected;
  (Square, Square)? _promoting;
  int? _ply;
  bool _thinking = false, _paused = true, _closed = false, _jump = true, _lowTimeSaid = false;
  int _turnId = 0, _hintId = 0;
  Square? _hint;
  BoardArrow? _hintArrow;
  bool _hinting = false;

  /// Why the last try was not possible.
  Refusal? _refusal;

  /// The end is heard once, not each time the last move is shown again.
  bool _endSaid;

  /// Asked for the words each time, so that they follow the language.
  String Function()? _problem, _notice;
  Timer? _clockTimer;
  late BoardView _view;

  ChessGame get game => _game;
  BoardView get view => _view;
  bool get thinking => _thinking;
  bool get hinting => _hinting;

  /// The computer could not move. [retry] tries again.
  String? get problem => _problem?.call();

  /// A short message for the player, such as a declined draw.
  String? get notice => (_refusal == null ? null : texts.refusal(_refusal!)) ?? _notice?.call() ?? _hintWords;

  /// What the hint on the board shows, in words.
  String? get _hintWords {
    if (_ply != null) return null;
    Role piece(Square s) => _game.position.board.roleAt(s)!;
    if (_shownArrow case final a?) return texts.hintTo(piece(a.from), a.from, a.to);
    if (_hint case final s?) return texts.hintFrom(piece(s), s);
    return null;
  }

  /// The pawn move that waits for the player to choose a piece.
  (Square, Square)? get promoting => _promoting;

  /// The move on screen: 0 is the start. Differs from the last one while looking back.
  int get ply => _ply ?? _game.moves.length;
  bool get lookingBack => _ply != null;
  bool get yourTurn => !_game.isOver && _game.turn == setup.human;
  bool get canUndo => _undoPlies > 0;

  /// Changes several times a second while a clock runs.
  final clockTick = ValueNotifier<int>(0);

  Duration? timeLeft(Side side) => _game.clock?.remaining(side, now());

  // ---- the player ----

  void tap(Square? square) {
    if (_ply != null) return goTo(_game.moves.length);
    if (!yourTurn || _promoting != null) return;
    final from = _selected;
    if (from != null && square != null && (_view.legalMoves[from]?.has(square) ?? false)) return _try(from, square);
    final own = square != null && _game.position.board.bySide(setup.human).has(square);
    if (from != null && square != null && !own) return refuse(from, square);
    _selected = own && square != from ? square : null;
    _refusal = _selected == null ? null : whyStuck(_game.position, _selected!);
    _refresh();
  }

  /// A move that is not possible: says why.
  void refuse(Square from, Square to) {
    if (!yourTurn || _ply != null || _promoting != null) return;
    if (castlesOnto(_game.position, from, to) case final target?) return drag(from, target);
    _selected = null;
    _refusal = whyNot(_game.position, from, to);
    feedback.play(Cue.illegal);
    _refresh();
  }

  void drag(Square from, Square to) {
    if (!yourTurn || _ply != null || _promoting != null) return;
    _try(from, to);
  }

  void _try(Square from, Square to) {
    _refusal = null;
    if (!isPromotion(_game.position, from, to)) return _play(NormalMove(from: from, to: to));
    if (settings.value.alwaysQueen) return _play(NormalMove(from: from, to: to, promotion: Role.queen));
    _promoting = (from, to);
    _refresh();
  }

  /// The piece for the waiting pawn, or null to take the move back.
  void promote(Role? role) {
    final waiting = _promoting;
    if (waiting == null) return;
    _promoting = null;
    _selected = null;
    if (role == null || !yourTurn) return _refresh();
    _play(NormalMove(from: waiting.$1, to: waiting.$2, promotion: role));
  }

  void _play(NormalMove move) {
    _clearHelp();
    _change(_game.play(move, now: now()));
  }

  /// Shows the board after [ply] moves, without changing the game.
  void goTo(int ply) {
    final p = ply.clamp(0, _game.moves.length);
    _jump = (p - this.ply).abs() > 1;
    _ply = p == _game.moves.length ? null : p;
    _selected = null;
    _notice = null;
    _refusal = null;
    _refresh();
  }

  int get _undoPlies {
    final n = _game.moves.length;
    if (n == 0) return 0;
    final afterYou = _game.position.turn != setup.human;
    return afterYou ? 1 : (n >= 2 ? 2 : 0);
  }

  void undo() {
    final n = _undoPlies;
    if (n == 0) return;
    _cancelTurn();
    _clearHelp();
    _change(_game.undo(n).resumeClock(now()));
  }

  void resign() {
    if (_game.isOver) return;
    _cancelTurn();
    _clearHelp();
    _change(_game.resign(setup.human, now: now()));
  }

  void claimDraw() {
    if (!_game.canClaimDraw) return;
    _cancelTurn();
    _clearHelp();
    _change(_game.claimDraw(now: now()));
  }

  /// The computer agrees when it does not think it is winning and the opening is over.
  Future<void> offerDraw() async {
    if (!yourTurn || _hinting) return;
    final asked = _game;
    if (_game.moves.length < 30) return _say(() => texts.wantsToPlayOn(_name));
    final eval = (await _analyse())?.eval;
    if (_closed || !identical(asked, _game)) return;
    final forWhite = eval?.mateIn != null ? eval!.mateIn!.sign * 10000 : eval?.centipawns;
    if (forWhite == null) return _say(() => texts.wantsToPlayOn(_name));
    final forComputer = setup.human == Side.black ? forWhite : -forWhite;
    if (forComputer > 30) return _say(() => texts.wantsToPlayOn(_name));
    _cancelTurn();
    _clearHelp();
    _change(_game.agreeDraw(now: now()));
  }

  String get _name => setup.level.playerName;

  /// First which piece to move; asked again, where to.
  Future<void> hint() async {
    if (!yourTurn || _ply != null || _hinting) return;
    _refusal = null;
    if (_hintArrow case final arrow? when _hint != null) {
      _hint = null;
      _shownArrow = arrow;
      _notice = null;
      return _refresh();
    }
    _notice = null; // Another message may hide the words of the hint.
    if (_shownArrow != null) return _refresh();
    final id = _hintId + 1, best = (await _analyse())?.pv.firstOrNull;
    // Something else happened meanwhile, so nobody waits for this hint any more.
    if (_closed || !yourTurn || id != _hintId) return;
    if (best is! NormalMove) return _ply == null ? _say(() => texts.noHint) : null;
    _refusal = null; // The help is what was asked for last.
    _hint = best.from;
    final to = playerMoves(_game.position)[best.from]?.has(best.to) ?? false
        ? best.to
        : kingCastlesTo(setup.human, best.to > best.from ? CastlingSide.king : CastlingSide.queen);
    _hintArrow = BoardArrow(best.from, to);
    _refresh();
  }

  BoardArrow? _shownArrow;

  Future<AnalysisLine?> _analyse() async {
    final id = ++_hintId;
    _hinting = true;
    _refresh();
    AnalysisLine? line;
    try {
      await for (final lines in analyst.analyse(_game.startFen, _uci, time: const Duration(milliseconds: 1200))) {
        if (id != _hintId || _closed) return null;
        line = lines.firstOrNull ?? line;
      }
    } on EngineException {
      line = null;
    }
    if (id != _hintId || _closed) return null;
    _hinting = false;
    _refresh();
    return line;
  }

  void _clearHelp() {
    _hintId++;
    if (_hinting) analyst.stop().ignore();
    _hinting = false;
    _hint = null;
    _hintArrow = _shownArrow = null;
    _notice = null;
    _refusal = null;
  }

  void _say(String Function() words) {
    _notice = words;
    _refusal = null;
    _refresh();
  }

  // ---- the computer ----

  List<String> get _uci => [for (final m in _game.moves) m.move.uci];

  Future<void> _think() async {
    final id = ++_turnId;
    _thinking = true;
    _problem = null;
    _refresh();
    final watch = Stopwatch()..start();
    Move? move;
    try {
      move = await opponent.chooseMove(
        ChessPositionRequest(startFen: _game.startFen, uciMoves: _uci, level: setup.level),
      );
    } on EngineStopped {
      // Either this turn is over, or something else stopped it; then the player can ask again.
      if (id == _turnId) _problem = () => texts.stoppedThinking(_name);
    } on Exception {
      if (id == _turnId) _problem = () => texts.foundNoMove(_name);
    }
    final wait = thinkingTime - watch.elapsed;
    if (move != null && wait > Duration.zero) await Future<void>.delayed(wait);
    if (id != _turnId || _closed) return;
    _thinking = false;
    if (move == null) return _refresh();
    try {
      _change(_game.play(move, now: now()));
    } on IllegalMove {
      _problem = () => texts.foundNoMove(_name);
      _refresh();
    }
  }

  void retry() {
    if (_problem != null && !_thinking && !_paused && !_game.isOver && !yourTurn) _think();
  }

  void _cancelTurn() {
    _turnId++;
    if (_thinking) opponent.stop().ignore();
    _thinking = false;
    _problem = null;
  }

  // ---- the game ----

  void _change(ChessGame next) {
    final ended = next.isOver && !_game.isOver;
    // Moves are heard when the piece lands; other endings have no landing.
    final byMove = next.moves.length > _game.moves.length;
    _game = next;
    _selected = null;
    _promoting = null;
    _refusal = null;
    _ply = null;
    library.save(SavedGame(setup, _game)).ignore();
    _refresh();
    if (!next.isOver) _endSaid = false;
    if (ended && !byMove) _sayEnd();
    if (!_game.isOver && !yourTurn && !_paused) unawaited(_think());
    _runClock();
  }

  void _sayEnd() {
    _endSaid = true;
    feedback.play(_endCue());
  }

  Cue _endCue() => switch (_game.result?.winner) {
    null => Cue.draw,
    final w when w == setup.human => Cue.win,
    _ => Cue.lose,
  };

  /// Called by the board at the moment a piece touches it.
  void landed(BoardLanding l) {
    if (_ply == null && _game.isOver && !_endSaid) return _sayEnd();
    final i = ply - 1, san = i >= 0 && i < _game.moves.length ? _game.moves[i].san : '';
    feedback.play(
      l.check
          ? Cue.check
          : l.move.promotion != null
          ? Cue.promote
          : san.startsWith('O-O')
          ? Cue.castle
          : l.capture
          ? Cue.capture
          : Cue.move,
    );
  }

  void _runClock() {
    _clockTimer?.cancel();
    if (_game.clock?.running == null || _paused || _game.isOver) return;
    _clockTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      clockTick.value++;
      final settled = _game.settle(now());
      if (!identical(settled, _game)) {
        _cancelTurn();
        _clearHelp();
        return _change(settled);
      }
      final left = timeLeft(setup.human);
      if (left != null && !_lowTimeSaid && yourTurn && left < const Duration(seconds: 15)) {
        _lowTimeSaid = true;
        feedback.play(Cue.lowTime);
      }
    });
  }

  /// The app left the screen: the clock stands still and the computer stops working.
  Future<void> pause() async {
    if (_paused || _closed) return;
    _paused = true;
    _clockTimer?.cancel();
    _cancelTurn();
    _clearHelp();
    _game = _game.pauseClock(now());
    _refresh();
    await library.save(SavedGame(setup, _game));
  }

  void resume() {
    if (!_paused || _closed) return;
    _paused = false;
    if (_game.moves.isNotEmpty) _game = _game.resumeClock(now());
    if (!_game.isOver && !yourTurn) unawaited(_think());
    _runClock();
    notifyListeners(); // Whoever keeps the screen on wants to know that a clock runs.
  }

  void _refresh() {
    if (_closed) return;
    final position = _game.positionAt(ply), last = ply == 0 ? null : _game.moves[ply - 1].move;
    final active = _ply == null && yourTurn && _promoting == null;
    _view = BoardView(
      position: position,
      orientation: setup.human,
      legalMoves: active ? playerMoves(position) : const {},
      lastMove: last is NormalMove ? last : null,
      selected: _selected,
      // Help is for the position in play, not for the ones before it.
      hint: _ply == null ? _hint : null,
      arrows: [
        if (_ply == null) ...[?_shownArrow, ?_refusal?.arrow],
      ],
      animate: !_jump,
      showTargets: settings.value.showTargets,
      start: _game.positionAt(0).board,
    );
    _jump = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _clockTimer?.cancel();
    _turnId++;
    _hintId++;
    // Only our own work: a review that was opened from this game uses the same engine.
    if (_thinking) opponent.stop().ignore();
    if (_hinting) analyst.stop().ignore();
    clockTick.dispose();
    super.dispose();
  }
}
