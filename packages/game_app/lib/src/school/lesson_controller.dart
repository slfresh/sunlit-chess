import 'dart:async';

import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import '../feedback.dart';
import '../moves.dart';
import '../settings.dart';
import '../why_not.dart';
import 'school.dart';
import 'school_library.dart';

enum LessonState {
  /// The board plays by itself.
  playing,

  /// The player has to do something.
  yourTurn,

  /// A wrong try; the player can try again.
  wrong,

  /// This step is done: Next.
  done,

  /// The whole lesson is done.
  finished,
}

/// What stands under the board besides the text of the lesson.
enum LessonNote {
  /// A wrong move the lesson has no words for.
  notThat,

  /// The shown moves are the only ones to choose from.
  chooseShown,

  /// The piece could be taken there.
  guarded,

  /// The one move that is right, shown as an arrow.
  shown,
}

/// Leads through one lesson.
class LessonController extends ChangeNotifier {
  LessonController({
    required this.lesson,
    required this.progress,
    this.feedback = const SilentFeedback(),
    this.settings,
    this.pause = const Duration(milliseconds: 900),
  }) {
    _open(0);
  }
  final Lesson lesson;
  final SchoolProgress progress;
  final FeedbackPlayer feedback;
  final ValueListenable<Settings>? settings;

  /// Between two moves the board plays by itself.
  final Duration pause;

  int _index = 0, _id = 0, _done = 0, _moves = 0, _hints = 0, _mistakes = 0;
  LessonState _state = LessonState.yourTurn;
  late Position _position;
  NormalMove? _last;
  Square? _selected, _piece;
  (Square, Square)? _promoting;
  LocalText? _said;
  LessonNote? _note;
  Refusal? _refusal;
  int? _picked;
  final _wrongPicks = <int>{};
  bool _closed = false, _jump = true;

  Step get step => lesson.steps[_index];
  int get index => _index;
  LessonState get state => _state;
  Side get you => lesson.side;
  (Square, Square)? get promoting => _promoting;

  /// What the lesson says to the last try, to a hint or at the end of a step. Null: only the step's own text.
  LocalText? get said => _said;
  LessonNote? get note => _note;

  /// Why the last move was not possible.
  Refusal? get refusal => _refusal;

  /// The option or answer that was picked last, and those that were wrong.
  int? get picked => _picked;
  Set<int> get wrongPicks => _wrongPicks;

  /// Moves made in a [CollectStep].
  int get moves => _moves;

  int get stars => _mistakes == 0 ? 3 : (_mistakes <= 2 ? 2 : 1);
  bool get canGoBack => _index > 0 || _state == LessonState.finished;
  bool get canMove => (_state == LessonState.yourTurn || _state == LessonState.wrong) && _promoting == null;
  bool get canHint => step is FindStep && canMove && _hints < 2;
  bool get canRestart => step is CollectStep && canMove && _moves > 0;

  // ---- going through the lesson ----

  void _open(int index) {
    _id++;
    _index = index;
    _position = step.start;
    _piece = step.piece;
    _last = null;
    _done = _moves = _hints = 0;
    _selected = _promoting = null;
    _picked = null;
    _wrongPicks.clear();
    _jump = true;
    _quiet();
    switch (step) {
      case ShowStep():
        _to(LessonState.done);
      case PlayStep(:final moves):
        _to(LessonState.playing);
        unawaited(_playAll(moves));
      case FindStep() || ChooseStep() || AskStep() || CollectStep():
        _to(LessonState.yourTurn);
    }
  }

  /// To the next step; while the board plays, to the end of its moves.
  void next() {
    if (_state == LessonState.playing) return _finishMoves();
    if (_state != LessonState.done) return;
    if (_index + 1 < lesson.steps.length) return _open(_index + 1);
    progress.record(lesson.id, stars).ignore();
    feedback.play(Cue.win);
    _to(LessonState.finished);
  }

  void back() {
    if (!canGoBack) return;
    _open(_state == LessonState.finished ? _index : _index - 1);
  }

  void restart() {
    if (step is CollectStep) _open(_index);
  }

  /// The whole lesson again.
  void again() {
    _mistakes = 0;
    _open(0);
  }

  Future<void> _playAll(List<NormalMove> moves) async {
    final id = _id;
    for (final m in moves) {
      await Future<void>.delayed(pause);
      if (id != _id || _closed) return;
      _play(m);
      notifyListeners();
    }
    // Time for the last piece to arrive before something else moves.
    if (id == _id) _afterMoves();
  }

  /// Everything that would still be played, at once.
  void _finishMoves() {
    final rest = switch (step) {
      PlayStep(:final moves) => moves.skip(_done),
      ChooseStep(:final options) when _picked != null => options[_picked!].reply.skip(_done - 1),
      _ => null,
    };
    if (rest == null) return; // The answer in a FindStep comes in a moment.
    _id++;
    if (rest.length > 1) _jump = true;
    for (final m in rest.toList()) {
      _play(m, keepJump: true);
    }
    _afterMoves();
  }

  void _afterMoves() {
    final good = switch (step) {
      ChooseStep(:final options) => options[_picked!].good,
      _ => true,
    };
    _to(good ? LessonState.done : LessonState.wrong);
  }

  void _play(NormalMove m, {bool keepJump = false}) {
    if (!keepJump) _jump = false;
    _position = _position.play(m);
    _last = m;
    _done++;
  }

  // ---- the player ----

  void tap(Square? square) {
    if (!canMove || step is AskStep) return;
    if (step is ChooseStep && _state == LessonState.wrong) return reset();
    // The one piece of a [CollectStep] is always ready.
    final from = step is CollectStep ? _piece : _selected;
    if (from != null && square != null && (view.legalMoves[from]?.has(square) ?? false)) return drag(from, square);
    final own = square != null && _position.board.bySide(you).has(square);
    if (from != null && square != null && !own) return refuse(from, square);
    _calm();
    _selected = own && square != from ? square : null;
    if (_selected case final s? when step is! CollectStep) _refusal = whyStuck(_position, s);
    notifyListeners();
  }

  /// A move that is not possible: says why.
  void refuse(Square from, Square to) {
    if (!canMove || step is AskStep) return;
    if (castlesOnto(_position, from, to) case final target?) return drag(from, target);
    _calm();
    _selected = null;
    _refusal = whyNot(_position, from, to);
    feedback.play(Cue.illegal);
    notifyListeners();
  }

  void drag(Square from, Square to) {
    if (!canMove) return;
    if (step is CollectStep) return _collect(from, to);
    if (isPromotion(_position, from, to)) {
      _calm();
      _promoting = (from, to);
      return notifyListeners();
    }
    _try(NormalMove(from: from, to: to));
  }

  void promote(Role? role) {
    final waiting = _promoting;
    _promoting = null;
    if (waiting == null || role == null) return notifyListeners();
    _try(NormalMove(from: waiting.$1, to: waiting.$2, promotion: role));
  }

  void _try(NormalMove m) {
    _selected = null;
    switch (step) {
      case FindStep():
        _find(m);
      case ChooseStep(:final options):
        final i = options.indexWhere((o) => sameMove(_position, m, o.move));
        if (i >= 0 && _state != LessonState.wrong && !_wrongPicks.contains(i)) return pick(i);
        _quiet();
        _note = LessonNote.chooseShown;
        notifyListeners();
      default:
    }
  }

  void _find(NormalMove m) {
    final FindStep(:line, :also, :wrong, :right) = step as FindStep;
    final last = _done == line.length - 1, after = _position.play(m);
    final fits =
        sameMove(_position, m, line[_done]) ||
        (last && also.any((a) => sameMove(_position, m, a))) ||
        after.isCheckmate;
    _quiet();
    if (!fits) {
      _mistakes++;
      _said = _done == 0 ? wrong.entries.where((w) => sameMove(_position, m, w.key)).firstOrNull?.value : null;
      if (_said == null) _note = LessonNote.notThat;
      feedback.play(Cue.puzzleWrong);
      return _to(LessonState.wrong);
    }
    _hints = 0;
    _play(m);
    if (last || after.isCheckmate) {
      _said = right;
      feedback.play(Cue.puzzleRight);
      return _to(LessonState.done);
    }
    _to(LessonState.playing);
    unawaited(_reply(line[_done]));
  }

  Future<void> _reply(NormalMove m) async {
    final id = _id;
    await Future<void>.delayed(pause);
    if (id != _id || _closed) return;
    _play(m);
    _to(LessonState.yourTurn);
  }

  /// First words, then the move itself.
  void hint() {
    if (!canHint) return;
    if (_hints == 0) _mistakes++;
    _hints++;
    // The words are about the first move.
    if (_hints == 1 && _done > 0) _hints = 2;
    _calm();
    notifyListeners();
  }

  /// An option of a [ChooseStep] or an answer of an [AskStep].
  void pick(int i) {
    if (!canMove || _wrongPicks.contains(i)) return;
    if (step is ChooseStep && _state == LessonState.wrong) reset();
    _quiet();
    _selected = null;
    _picked = i;
    final good = switch (step) {
      ChooseStep(:final options) => options[i].good,
      AskStep(:final answers) => answers[i].good,
      _ => throw StateError('nothing to pick'),
    };
    if (!good) {
      _mistakes++;
      _wrongPicks.add(i);
    }
    feedback.play(good ? Cue.puzzleRight : Cue.puzzleWrong);
    switch (step) {
      case ChooseStep(:final options):
        _said = options[i].text;
        _play(options[i].move);
        if (options[i].reply.isEmpty) return _afterMoves();
        _to(LessonState.playing);
        unawaited(_playAll(options[i].reply));
      case AskStep(:final answers):
        _said = answers[i].text;
        _to(good ? LessonState.done : LessonState.wrong);
      default:
    }
  }

  /// Puts the position of a [ChooseStep] back after a move that was not good.
  void reset() {
    if (step is! ChooseStep || _state != LessonState.wrong) return;
    _id++;
    _position = step.start;
    _last = null;
    _done = 0;
    _picked = null;
    _jump = true;
    _quiet();
    _to(LessonState.yourTurn);
  }

  void _collect(Square from, Square to) {
    final CollectStep(:right) = step as CollectStep;
    _quiet();
    _selected = null;
    final board = _position.board;
    if (CollectStep.guarded(board, from, to)) {
      _mistakes++;
      _note = LessonNote.guarded;
      final by = board
          .removePieceAt(from)
          .setPieceAt(to, board.pieceAt(from)!)
          .attacksTo(to, you.opposite)
          .squares
          .first;
      _refusal = Refusal(RefusalKind.kingGuarded, board.roleAt(from)!, by: by, byRole: board.roleAt(by), target: to);
      feedback.play(Cue.puzzleWrong);
      return _to(LessonState.wrong);
    }
    _jump = false;
    _moves++;
    _last = NormalMove(from: from, to: to);
    _piece = to;
    // The other side stands still, so it is the player's turn again.
    _position = _position.copyWith(
      board: board.removePieceAt(from).setPieceAt(to, board.pieceAt(from)!),
      fullmoves: _position.fullmoves + 1,
    );
    if (_position.board.bySide(you.opposite).isEmpty) {
      _said = right;
      feedback.play(Cue.puzzleRight);
      return _to(LessonState.done);
    }
    _to(LessonState.yourTurn);
  }

  void landed(BoardLanding l) {
    if (_state == LessonState.done && step is! PlayStep) return; // The success sound is enough.
    feedback.play(l.check ? Cue.check : (l.capture ? Cue.capture : Cue.move));
  }

  void _quiet() {
    _said = null;
    _note = null;
    _refusal = null;
  }

  /// Something new begins, and a wrong try is forgotten. The help that was asked for stays until the move is found.
  void _calm() {
    _quiet();
    if (step case FindStep(:final hint)) {
      if (_state == LessonState.wrong) _state = LessonState.yourTurn;
      if (_hints == 1) _said = hint;
      if (_hints == 2) _note = LessonNote.shown;
    }
  }

  void _to(LessonState s) {
    _state = s;
    if (!_closed) notifyListeners();
  }

  // ---- the board ----

  BoardView get view {
    final s = step, waiting = canMove && s is! AskStep && s is! ShowStep;
    final fresh = identical(_position, s.start), over = _state == LessonState.done || _state == LessonState.finished;
    final next = _hints == 2 && canMove && s is FindStep ? s.line[_done] : null;
    // A hint often speaks of the arrows that stand there.
    final still = _said == null || (s is FindStep && identical(_said, s.hint));
    // A question is about its marks as long as it stands there.
    final untouched = s is AskStep || (fresh && still && _refusal == null && next == null);
    return BoardView(
      position: _position,
      orientation: you,
      legalMoves: switch (s) {
        CollectStep() when waiting => {_piece!: CollectStep.reach(_position.board, _piece!)},
        ShowStep(:final piece?) => {piece: playerMoves(_position)[piece] ?? SquareSet.empty},
        // A wrong option stands on the board until it is put back.
        ChooseStep() when _state == LessonState.wrong => const {},
        _ when waiting => playerMoves(_position),
        _ => const {},
      },
      lastMove: _last,
      selected: s is ShowStep ? s.piece : (s is CollectStep && waiting ? _selected ?? _piece : _selected),
      hint: untouched || s is ShowStep ? s.mark : null,
      arrows: [
        if (untouched || (over && s is PlayStep))
          for (final a in s.arrows) BoardArrow(a.from, a.to, a.threat ? ArrowKind.threat : ArrowKind.best),
        if (untouched && s is ChooseStep)
          for (final (i, o) in s.options.indexed)
            if (!_wrongPicks.contains(i)) BoardArrow(o.move.from, playerTarget(_position, o.move)),
        ?_refusal?.arrow,
        if (next != null) BoardArrow(next.from, playerTarget(_position, next)),
      ],
      showTargets: s is ShowStep || s is CollectStep || (settings?.value.showTargets ?? true),
      animate: !_jump,
    );
  }

  @override
  void dispose() {
    _closed = true;
    _id++;
    super.dispose();
  }
}
