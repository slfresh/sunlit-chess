import 'dart:io';

import 'package:board_api/board_api.dart';
import 'package:chess_core/chess_core.dart';
import 'package:chess_engine/chess_engine.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:game_app/src/feedback.dart';
import 'package:game_app/src/game_controller.dart';
import 'package:game_app/src/moves.dart';
import 'package:game_app/src/settings.dart';
import 'package:game_app/src/store.dart';

import 'fakes.dart';

void main() {
  late JsonStore store;
  late GameLibrary library;
  late FakeOpponent opponent;
  late FakeAnalyst analyst;
  late RecordedCues cues;
  late DateTime now;
  GameController? open;

  setUp(() {
    store = temporaryStore();
    library = GameLibrary(store);
    opponent = FakeOpponent([]);
    analyst = FakeAnalyst();
    cues = RecordedCues();
    now = DateTime.utc(2026, 12, 26, 12);
  });
  tearDown(() async {
    open?.dispose();
    open = null;
    await pumpEventQueue();
    await store.settled();
    store.folder.deleteSync(recursive: true);
  });

  GameController start({
    Side human = Side.white,
    TimeControl? time,
    String? fen,
    ChessGame? game,
    Settings settings = const Settings(),
  }) => open = GameController(
    saved: SavedGame(
      GameSetup.start(level: OpponentLevel.club, human: human, time: time, now: now),
      game ?? ChessGame.start(time: time, startFen: fen),
    ),
    opponent: opponent,
    analyst: analyst,
    library: library,
    settings: ValueNotifier(settings),
    feedback: cues,
    now: () => now,
    thinkingTime: Duration.zero,
  );

  void play(GameController c, String uci) {
    final m = NormalMove.fromUci(uci);
    c
      ..tap(m.from)
      ..tap(m.to);
  }

  List<String> san(GameController c) => [for (final m in c.game.moves) m.san];
  Future<void> settle() => pumpEventQueue(times: 50);

  test('you move, the computer answers, and it was asked about the right position', () async {
    opponent.replies.addAll(['e7e5', 'b8c6']);
    final c = start();
    play(c, 'e2e4');
    expect(c.thinking, isTrue);
    expect(c.view.legalMoves, isEmpty, reason: 'nothing may move while the computer thinks');
    await settle();
    play(c, 'g1f3');
    await settle();
    expect(san(c), ['e4', 'e5', 'Nf3', 'Nc6']);
    expect(opponent.asked, [
      ['e2e4'],
      ['e2e4', 'e7e5', 'g1f3'],
    ]);
  });

  test('as Black the computer opens and the board is turned', () async {
    opponent.replies.add('d2d4');
    final c = start(human: Side.black);
    await settle();
    expect(san(c), ['d4']);
    expect(c.view.orientation, Side.black);
    expect(c.yourTurn, isTrue);
  });

  test('tapping: change piece, deselect, and a wrong square', () {
    final c = start()..tap(Square.e2);
    expect(c.view.selected, Square.e2);
    c.tap(Square.g1);
    expect(c.view.selected, Square.g1);
    c.tap(Square.g1);
    expect(c.view.selected, isNull);
    c
      ..tap(Square.g1)
      ..tap(Square.g5);
    expect(c.view.selected, isNull);
    expect(cues.cues, contains(Cue.illegal));
    expect(c.game.moves, isEmpty);
  });

  test('a move that is not possible is explained, on the board and in words', () {
    opponent = FakeOpponent(['e8d7']);
    final c = start(fen: '4k3/8/5K2/8/8/8/8/R7 w - - 0 1')..tap(Square.f6);
    expect(c.notice, isNull);
    c.tap(Square.f7);
    expect(c.notice, 'The other king is next to f7. Two kings may never touch.');
    expect(c.view.arrows, [const BoardArrow(Square.e8, Square.f7, ArrowKind.threat)]);
    expect(cues.cues.last, Cue.illegal);
    c.tap(Square.f6);
    expect(c.notice, isNull);
    expect(c.view.arrows, isEmpty);
    c.refuse(Square.f6, Square.f8);
    expect(c.notice, 'A king moves one square at a time.');
    c.drag(Square.f6, Square.f5);
    expect(c.notice, isNull);
    // Not while it is the other side's turn.
    c.refuse(Square.f5, Square.f8);
    expect(c.notice, isNull);
  });

  test('a king put on its own rook castles', () {
    opponent = FakeOpponent(['e8e7']);
    final c = start(fen: '4k3/8/8/8/8/8/8/4K2R w K - 0 1')..refuse(Square.e1, Square.h1);
    expect(c.game.moves.single.san, 'O-O');
    expect(c.notice, isNull);
    expect(cues.cues, isNot(contains(Cue.illegal)));
  });

  test('a piece that cannot move says why as soon as it is touched', () {
    final c = start(fen: '4r1k1/8/8/8/8/8/4N3/4K3 w - - 0 1')..tap(Square.e2);
    expect(c.view.selected, Square.e2);
    expect(c.notice, 'This piece protects your king from the rook on e8.');
    expect(c.view.arrows, [const BoardArrow(Square.e8, Square.e1, ArrowKind.threat)]);
    c.tap(null);
    expect(c.notice, isNull);
  });

  test('castling is offered as a king move of two squares only', () {
    final p = Chess.fromSetup(Setup.parseFen('4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1'));
    final king = playerMoves(p)[Square.e1]!;
    expect(king.has(Square.g1) && king.has(Square.c1), isTrue);
    expect(king.has(Square.h1) || king.has(Square.a1), isFalse);
  });

  test('castling and its sound', () async {
    opponent.replies.add('e8e7');
    final c = start(fen: '4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1');
    play(c, 'e1g1');
    expect(san(c), ['O-O']);
    c.landed(BoardLanding(move: NormalMove.fromUci('e1g1'), capture: false, check: false));
    expect(cues.cues.last, Cue.castle);
    await settle();
  });

  test('promotion waits for a choice and can be cancelled', () async {
    opponent.replies.add('e8d7');
    final c = start(fen: '4k3/P7/8/8/8/8/8/4K3 w - - 0 1');
    play(c, 'a7a8');
    expect(c.promoting, (Square.a7, Square.a8));
    expect(c.game.moves, isEmpty);
    c.promote(null);
    expect(c.promoting, isNull);
    c.drag(Square.a7, Square.a8);
    c.promote(Role.knight);
    expect(san(c), ['a8=N']);
    await settle();
  });

  test('always queen skips the choice', () async {
    opponent.replies.add('e8d7');
    final c = start(fen: '4k3/P7/8/8/8/8/8/4K3 w - - 0 1', settings: const Settings(alwaysQueen: true));
    play(c, 'a7a8');
    expect(san(c), ['a8=Q+']);
    await settle();
  });

  test('taking back while the computer thinks removes only your move, and its late answer is ignored', () async {
    opponent
      ..hold = true
      ..replies.add('e7e5');
    final c = start();
    play(c, 'e2e4');
    c.undo();
    await settle();
    expect(c.game.moves, isEmpty);
    expect(c.yourTurn, isTrue);
    expect(c.problem, isNull);
    expect(opponent.stops, 1);
  });

  test('taking back after an answer removes both moves', () async {
    opponent.replies.add('e7e5');
    final c = start();
    play(c, 'e2e4');
    await settle();
    c.undo();
    expect(c.game.moves, isEmpty);
    expect(c.canUndo, isFalse);
  });

  test('a broken engine gives a message, and trying again works', () async {
    opponent.broken = true;
    final c = start();
    play(c, 'e2e4');
    await settle();
    expect(c.problem, contains('Theo'));
    expect(c.thinking, isFalse);
    opponent
      ..broken = false
      ..replies.add('e7e5');
    c.retry();
    await settle();
    expect(san(c), ['e4', 'e5']);
    expect(c.problem, isNull);
  });

  test('checkmate ends the game, is heard as a win when the piece lands, and is kept', () async {
    final c = start(fen: '7k/5Q2/6K1/8/8/8/8/8 w - - 0 1');
    play(c, 'f7g7');
    expect(c.game.result, const GameResult(winner: Side.white, end: GameEnd.checkmate));
    expect(cues.cues, isNot(contains(Cue.win)));
    c.landed(BoardLanding(move: NormalMove.fromUci('f7g7'), capture: false, check: true));
    expect(cues.cues.last, Cue.win);
    await pumpEventQueue();
    await store.settled();
    await pumpEventQueue();
    await store.settled();
    expect((await library.finished()).single.game.moves.single.san, 'Qg7#');
    expect(await library.current(), isNull);
  });

  test('every move is on disk, and a new start continues exactly there', () async {
    opponent.replies.add('e7e5');
    final c = start(
      time: const TimeControl(initial: Duration(minutes: 5), increment: Duration(seconds: 3)),
    );
    play(c, 'e2e4');
    await settle();
    now = now.add(const Duration(seconds: 40));
    opponent.hold = true;
    play(c, 'g1f3');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    // The app is killed here: no pause, no goodbye.
    final saved = (await library.current())!;
    expect([for (final m in saved.game.moves) m.san], ['e4', 'e5', 'Nf3']);
    expect(saved.setup.level, OpponentLevel.club);
    expect(saved.game.moves.last.clockAfter, const Duration(minutes: 4, seconds: 26));
  });

  test('running out of time ends the game by itself', () async {
    opponent.replies.add('e7e5');
    final c = start(time: const TimeControl(initial: Duration(minutes: 1)));
    play(c, 'e2e4');
    await settle();
    now = now.add(const Duration(seconds: 61));
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(c.game.result, const GameResult(winner: Side.black, end: GameEnd.timeout));
    expect(cues.cues.last, Cue.lose);
  });

  test('time away does not count, and the computer carries on afterwards', () async {
    opponent
      ..hold = true
      ..replies.add('e7e5');
    final c = start(time: const TimeControl(initial: Duration(minutes: 1)));
    play(c, 'e2e4');
    await c.pause();
    now = now.add(const Duration(hours: 5));
    opponent.hold = false;
    c.resume();
    await settle();
    expect(san(c), ['e4', 'e5']);
    expect(c.game.isOver, isFalse);
    expect(c.timeLeft(Side.white), const Duration(minutes: 1));
  });

  test('a hint shows the piece first and the move second, and a move clears it', () async {
    opponent.replies.add('e7e5');
    final c = start();
    await c.hint();
    expect(c.view.hint, Square.e2);
    expect(c.view.arrows, isEmpty);
    await c.hint();
    expect(c.view.arrows, [const BoardArrow(Square.e2, Square.e4)]);
    play(c, 'd2d4');
    expect(c.view.hint, isNull);
    expect(c.view.arrows, isEmpty);
    await settle();
  });

  test('the words of a hint belong to the position it is for', () async {
    opponent.replies.add('e7e5');
    final c = start();
    play(c, 'd2d4');
    await settle();
    final asked = c.hint();
    c.goTo(1);
    await asked;
    expect(c.notice, isNull, reason: 'an older position is on the board');
    c.goTo(2);
    expect(c.notice, 'Hint: look at your pawn on e2');
    await c.hint();
    expect(c.notice, 'Hint: pawn from e2 to e4');
    c
      ..goTo(1)
      ..goTo(2);
    expect(c.notice, 'Hint: pawn from e2 to e4');
    await c.offerDraw();
    expect(c.notice, isNot(startsWith('Hint')));
    await c.hint();
    expect(c.notice, 'Hint: pawn from e2 to e4', reason: 'asked again');
  });

  test('a hint without an engine says so', () async {
    analyst.broken = true;
    final c = start();
    await c.hint();
    expect(c.notice, isNotNull);
    expect(c.hinting, isFalse);
  });

  test('a draw is refused early and when the computer is winning, and taken when level', () async {
    var g = ChessGame.start();
    for (final m in 'g1f3 g8f6 b1c3 b8c6 e2e3 e7e6 d2d3 d7d6 a2a3 a7a6 h2h3 h7h6 b2b3 b7b6 g2g3 g7g6'.split(' ')) {
      g = g.play(NormalMove.fromUci(m));
    }
    final early = start(game: g);
    await early.offerDraw();
    expect(early.game.isOver, isFalse);
    early.dispose();
    for (final m in 'f1g2 f8g7 e1g1 e8g8 a1b1 a8b8 f1e1 f8e8 e1f1 e8f8 c3e2 c6e7 e2c3 e7c6'.split(' ')) {
      g = g.play(NormalMove.fromUci(m));
    }
    final c = start(game: g);
    analyst.eval = const Evaluation(centipawns: -200);
    await c.offerDraw();
    expect(c.game.isOver, isFalse, reason: 'the computer is two pawns up');
    analyst.eval = const Evaluation(centipawns: 10);
    await c.offerDraw();
    expect(c.game.result, const GameResult.draw(GameEnd.agreement));
  });

  test('looking back changes nothing, and a tap returns to the game', () async {
    opponent.replies.add('e7e5');
    final c = start();
    play(c, 'e2e4');
    await settle();
    c.goTo(0);
    expect(c.view.position.fen, Chess.initial.fen);
    expect(c.view.legalMoves, isEmpty);
    c.tap(Square.e2);
    expect(c.lookingBack, isFalse);
    expect(san(c), ['e4', 'e5']);
  });

  test('dying in the middle of a timed game costs no time', () async {
    const time = TimeControl(initial: Duration(minutes: 5));
    opponent.replies.add('e7e5');
    final c = start(time: time);
    play(c, 'e2e4');
    await settle();
    await store.settled();
    final again = (await GameLibrary(store).current())!;
    now = now.add(const Duration(hours: 2));
    expect(again.game.resumeClock(now).settle(now).isOver, isFalse);
    expect(again.game.clock!.remaining(Side.white, now), const Duration(minutes: 5));
    expect(c.game.moves, hasLength(2));
  });

  test('an old message never hides how the game ended', () async {
    final c = start();
    await c.offerDraw();
    expect(c.notice, isNotNull);
    c.resign();
    expect(c.notice, isNull);
  });

  test('taking the end back removes the finished game and its review', () async {
    opponent.replies.add('e7e5');
    final c = start();
    play(c, 'e2e4');
    await settle();
    c.resign();
    await settle();
    await store.settled();
    await store.write('reviews/${c.setup.id}', {'moves': 'x'});
    expect(await library.finished(), hasLength(1));
    c.undo();
    // The game is written first; the finished one and then its review are deleted after that.
    Future<bool> stillThere() async =>
        (await library.finished()).isNotEmpty || await store.read('reviews/${c.setup.id}') != null;
    for (var i = 0; i < 100 && await stillThere(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await store.settled();
    expect(await library.finished(), isEmpty);
    expect(await store.read('reviews/${c.setup.id}'), isNull);
    expect(await store.read('current'), isNotNull);
  });

  test('the end taken back at once does not lose the game', () async {
    opponent.replies.add('e7e5');
    final c = start();
    play(c, 'e2e4');
    await settle();
    c
      ..resign()
      ..undo();
    await settle();
    await store.settled();
    await settle();
    await store.settled();
    expect(await store.read('current'), isNotNull);
  });

  test('a hint that was overtaken says nothing', () async {
    opponent.replies.add('e7e5');
    final c = start();
    play(c, 'e2e4');
    await settle();
    final hint = c.hint();
    c.undo();
    await hint;
    await settle();
    expect(c.notice, isNull);
    expect(c.hinting, isFalse);
  });

  test('help stays with its own position, and the end is heard once', () async {
    analyst.best = 'g1f3';
    opponent.replies.addAll(['e7e5', 'd8h4']);
    final c = start(human: Side.white);
    play(c, 'f2f3');
    await settle();
    await c.hint();
    expect(c.view.hint, isNotNull);
    c.goTo(1);
    expect(c.view.hint, isNull);
    c.goTo(2);
    play(c, 'g2g4');
    await settle();
    expect(c.game.result?.end, GameEnd.checkmate);
    cues.cues.clear();
    final mate = BoardLanding(move: NormalMove.fromUci('d8h4'), capture: false, check: true);
    c
      ..landed(mate)
      ..goTo(3)
      ..goTo(4)
      ..landed(mate);
    expect(cues.cues, [Cue.lose, Cue.check]);
  });

  test('damaged files are ignored instead of stopping the app', () async {
    store.folder.createSync(recursive: true);
    File('${store.folder.path}/current.json').writeAsStringSync('{"id": "1", "level": "club"');
    File('${store.folder.path}/settings.json').writeAsStringSync('{"look": 5, "sound": "yes"}');
    expect(await library.current(), isNull);
    final s = Settings.fromJson(await store.read('settings'));
    expect((s.look, s.sound), (const Settings().look, true));
  });

  test('writes to one file stay in order', () async {
    for (var i = 0; i < 20; i++) {
      store.write('order', {'n': i}).ignore();
    }
    expect((await store.read('order'))!['n'], 19);
  });
}
