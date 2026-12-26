import 'dart:async';

import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

import 'feedback.dart';
import 'moves.dart';
import 'puzzles.dart';
import 'settings.dart';
import 'text/move_text.dart';
import 'text/texts.dart';
import 'why_not.dart';

enum PuzzleState { loading, opponentMoves, yourMove, wrong, solved, shown, empty, failed }

class PuzzleController extends ChangeNotifier {
  PuzzleController({
    required this.library,
    required this.progress,
    this.feedback = const SilentFeedback(),
    this.settings,
    this.pause = const Duration(milliseconds: 650),
    this._theme = PuzzleTheme.any,
  }) {
    unawaited(next());
  }
  final PuzzleLibrary library;
  final PuzzleProgress progress;
  final FeedbackPlayer feedback;
  final ValueListenable<Settings>? settings;

  /// Time to look before the opponent moves.
  final Duration pause;

  PuzzleState _state = PuzzleState.loading;
  PuzzleTheme _theme;
  Puzzle? _puzzle;
  Position _position = Chess.initial;
  NormalMove? _last;
  int _done = 0, _id = 0, _hints = 0;
  bool _counted = false, _closed = false, _showing = false;
  int? _change;
  String? _san;
  Square? _selected;
  (Square, Square)? _promoting;
  Refusal? _refusal;

  PuzzleState get state => _state;
  PuzzleTheme get theme => _theme;
  Puzzle? get puzzle => _puzzle;

  /// How the rating changed with this puzzle. Null until it is decided.
  int? get change => _change;
  Side get you => _puzzle == null ? Side.white : Setup.parseFen(_puzzle!.fen).turn.opposite;
  (Square, Square)? get promoting => _promoting;

  /// The player has found at least one move of this puzzle, or is being shown them.
  bool get started => _done > 1;
  bool get showing => _showing;
  bool get over => _state == PuzzleState.solved || _state == PuzzleState.shown;

  set theme(PuzzleTheme t) {
    if (t == _theme) return;
    _theme = t;
    unawaited(next());
  }

  Future<void> next() async {
    final id = ++_id;
    _state = PuzzleState.loading;
    _selected = null;
    _promoting = null;
    _refusal = null;
    if (!_closed) notifyListeners();
    final Puzzle? p;
    final Position start;
    try {
      await progress.load();
      p = await library.next(rating: progress.rating, theme: _theme, seen: progress.seen);
      if (id != _id || _closed) return;
      if (p == null) return _to(PuzzleState.empty);
      start = Chess.fromSetup(Setup.parseFen(p.fen));
    } on Object catch (e) {
      debugPrint('PUZZLE $e');
      if (id == _id && !_closed) _to(PuzzleState.failed);
      return;
    }
    _puzzle = p;
    _position = start;
    _last = null;
    _san = null;
    _done = _hints = 0;
    _counted = _showing = false;
    _change = null;
    _to(PuzzleState.opponentMoves);
    await _reply(id);
  }

  /// Plays the opponent's move after a moment.
  Future<void> _reply(int id) async {
    await Future<void>.delayed(pause);
    if (id != _id || _closed) return;
    _advance();
    _to(PuzzleState.yourMove);
  }

  void _advance() {
    final m = _puzzle!.moves[_done++];
    _san = _position.makeSan(m).$2;
    _position = _position.play(m);
    _last = m;
  }

  void tap(Square? square) {
    if (!_canMove) return;
    final from = _selected;
    if (from != null && square != null && (view.legalMoves[from]?.has(square) ?? false)) return drag(from, square);
    final own = square != null && _position.board.bySide(you).has(square);
    if (from != null && square != null && !own) return refuse(from, square);
    _selected = own && square != from ? square : null;
    _refusal = _selected == null ? null : whyStuck(_position, _selected!);
    notifyListeners();
  }

  /// A move that is not possible: says why. It does not count as a try.
  void refuse(Square from, Square to) {
    if (!_canMove) return;
    if (castlesOnto(_position, from, to) case final target?) return drag(from, target);
    _selected = null;
    _refusal = whyNot(_position, from, to);
    feedback.play(Cue.illegal);
    notifyListeners();
  }

  /// Why the last move was not possible, in words.
  String? get refusalWords => _refusal == null || !_canMove ? null : texts.refusal(_refusal!);

  bool get _canMove => (_state == PuzzleState.yourMove || _state == PuzzleState.wrong) && _promoting == null;

  void drag(Square from, Square to) {
    if (!_canMove) return;
    _refusal = null;
    if (isPromotion(_position, from, to)) {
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
    final after = _position.play(m);
    // Any checkmate wins, also one the puzzle does not name.
    if (!sameMove(_position, m, _puzzle!.moves[_done]) && !after.isCheckmate) {
      _count(right: false);
      feedback.play(Cue.puzzleWrong);
      return _to(PuzzleState.wrong);
    }
    _hints = 0;
    _done++;
    _position = after;
    _last = m;
    if (_done >= _puzzle!.moves.length || after.isCheckmate) {
      _count(right: true);
      feedback.play(Cue.puzzleRight);
      return _to(PuzzleState.solved);
    }
    _to(PuzzleState.opponentMoves);
    unawaited(_reply(_id));
  }

  /// Only the first result counts.
  void _count({required bool right}) {
    if (_counted) return;
    _counted = true;
    _change = progress.record(_puzzle!, right: right);
  }

  /// First the piece, then its square. A puzzle with help does not raise the rating.
  void hint() {
    if (!_canMove || _hints >= 2) return;
    _count(right: false);
    _refusal = null;
    _hints++;
    notifyListeners();
  }

  int get hintsLeft => 2 - _hints;

  /// The help so far, in words.
  String? get hintWords {
    if (_hints == 0 || !_canMove) return null;
    final m = _puzzle!.moves[_done], piece = _position.board.roleAt(m.from)!;
    return _hints == 1 ? texts.hintFrom(piece, m.from) : texts.hintTo(piece, m.from, playerTarget(_position, m));
  }

  /// The opponent's last move, for screen readers.
  MoveParts? get opponentMoved => _san == null || _state != PuzzleState.yourMove ? null : MoveParts.of(_san!);

  Future<void> showSolution() async {
    if (!_canMove) return;
    _count(right: false);
    final id = ++_id;
    _selected = null;
    _refusal = null;
    _hints = 0;
    _showing = true;
    _to(PuzzleState.opponentMoves);
    while (_done < _puzzle!.moves.length) {
      _advance();
      notifyListeners();
      await Future<void>.delayed(pause);
      if (id != _id || _closed) return;
    }
    _to(PuzzleState.shown);
  }

  void landed(BoardLanding l) {
    if (_state == PuzzleState.solved) return; // The success sound is enough.
    feedback.play(l.check ? Cue.check : (l.capture ? Cue.capture : Cue.move));
  }

  void _to(PuzzleState s) {
    _state = s;
    notifyListeners();
  }

  BoardView get view {
    final next = _puzzle != null && _canMove ? _puzzle!.moves[_done] : null;
    return BoardView(
      position: _position,
      orientation: you,
      legalMoves: _canMove ? playerMoves(_position) : const {},
      lastMove: _last,
      selected: _selected,
      hint: _hints == 1 ? next?.from : null,
      arrows: [if (_hints == 2 && next != null) BoardArrow(next.from, playerTarget(_position, next)), ?_refusal?.arrow],
      showTargets: settings?.value.showTargets ?? true,
      animate: _last != null, // A new puzzle is simply there.
    );
  }

  @override
  void dispose() {
    _closed = true;
    _id++;
    super.dispose();
  }
}
