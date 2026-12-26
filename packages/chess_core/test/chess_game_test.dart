import 'dart:convert';

import 'package:chess_core/chess_core.dart';
import 'package:dartchess/dartchess.dart';
import 'package:test/test.dart';

const blitz = TimeControl(initial: Duration(minutes: 5), increment: Duration(seconds: 3));
final t0 = DateTime(2026, 5, 1, 12);
DateTime at(num seconds) => t0.add(Duration(microseconds: (seconds * 1000000).round()));
Duration s(num seconds) => Duration(microseconds: (seconds * 1000000).round());

ChessGame playAll(ChessGame game, String moves) =>
    moves.split(' ').fold(game, (game, uci) => game.play(NormalMove.fromUci(uci)));

/// 1. e4 e5 with clocks: White used 10 s, Black used 20.5 s, and White has been thinking since then.
ChessGame timedGame() =>
    ChessGame.start(time: blitz)
        .resumeClock(t0)
        .play(NormalMove.fromUci('e2e4'), now: at(10))
        .play(NormalMove.fromUci('e7e5'), now: at(30.5));

ChessGame saveAndRestore(ChessGame game) =>
    ChessGame.fromJson(jsonDecode(jsonEncode(game.toJson())) as Map<String, Object?>);

final throwsInvalidData = throwsA(isA<InvalidGameData>());

void main() {
  group('a game never changes', () {
    test('playing, undoing and resigning leave the old game alone', () {
      final start = ChessGame.start();
      final one = start.play(NormalMove.fromUci('e2e4'));
      one.play(NormalMove.fromUci('e7e5'));
      one.undo();
      one.resign(Side.white);
      expect(start.moves, isEmpty);
      expect(one.moves, hasLength(1));
      expect(one.isOver, isFalse);
      expect(() => one.moves.clear(), throwsUnsupportedError);
      expect(() => one.undo().moves.add(one.moves.first), throwsUnsupportedError);
    });

    test('positionAt gives every position', () {
      final game = playAll(ChessGame.start(), 'e2e4 e7e5 g1f3');
      expect(game.positionAt(0), Chess.initial);
      expect(game.positionAt(1).board.pieceAt(Square.e4), Piece.whitePawn);
      expect(game.positionAt(3), game.position);
      expect(() => game.positionAt(4), throwsRangeError);
      expect(() => game.positionAt(-1), throwsRangeError);
    });
  });

  test('both ways to write castling give the same recorded move', () {
    final before = ChessGame.start(startFen: 'r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 1');
    for (final (rook, king) in [('e8h8', 'e8g8'), ('e8a8', 'e8c8')]) {
      expect(playAll(before, rook).moves, playAll(before, king).moves);
      expect(playAll(before, rook).moves.single.move.uci, king);
    }
  });

  test('a king that stays where it is does not castle', () {
    for (final (turn, uci) in [('w', 'e1e1'), ('b', 'e8e8')]) {
      final game = ChessGame.start(startFen: 'r3k2r/8/8/8/8/8/8/R3K2R $turn KQkq - 0 1');
      expect(() => game.play(NormalMove.fromUci(uci)), throwsA(isA<IllegalMove>()), reason: uci);
    }
  });

  group('undo', () {
    test('takes back checkmate and the game goes on', () {
      final mate = playAll(ChessGame.start(), 'f2f3 e7e5 g2g4 d8h4');
      final game = mate.undo();
      expect(game.result, isNull);
      expect(game.turn, Side.black);
      expect(playAll(game, 'd7d5').isOver, isFalse);
    });

    test('takes back a resignation together with the last move', () {
      expect(playAll(ChessGame.start(), 'e2e4 e7e5').resign(Side.white).undo(2).result, isNull);
    });

    test('forgets repetitions that were taken back', () {
      final game = playAll(ChessGame.start(), List.filled(2, 'g1f3 g8f6 f3g1 f6g8').join(' '));
      expect(game.canClaimDraw, isTrue);
      expect(game.undo().canClaimDraw, isFalse);
      expect(playAll(game.undo(), 'f6g8').canClaimDraw, isTrue);
    });

    test('gives the clock back and waits', () {
      final game = timedGame().undo();
      expect(game.clock, ChessClock(white: s(293), black: s(300), increment: s(3)));
      expect(game.resumeClock(at(100)).clock!.remaining(Side.black, at(101)), s(299));
      expect(timedGame().undo(2).clock, ChessClock.full(blitz));
    });

    test('cannot take back more than was played', () {
      expect(() => ChessGame.start().undo(), throwsRangeError);
      expect(() => timedGame().undo(3), throwsRangeError);
      expect(() => timedGame().undo(0), throwsRangeError);
    });
  });

  group('ending', () {
    test('nothing but undo is possible after the end', () {
      final over = ChessGame.start().resign(Side.black);
      expect(over.result, const GameResult(winner: Side.white, end: GameEnd.resignation));
      expect(() => over.play(NormalMove.fromUci('e2e4')), throwsA(isA<IllegalMove>()));
      for (final change in [
        () => over.resign(Side.white),
        over.agreeDraw,
        over.claimDraw,
        () => over.flag(Side.white),
      ]) {
        expect(change, throwsStateError);
      }
    });

    test('a result from elsewhere must be possible', () {
      final game = ChessGame.start();
      const abandoned = GameResult(winner: Side.black, end: GameEnd.abandoned);
      expect(game.finish(abandoned).result, abandoned);
      for (final wrong in const [
        GameResult(winner: Side.white, end: GameEnd.checkmate),
        GameResult.draw(GameEnd.stalemate),
        GameResult.draw(GameEnd.threefold),
        GameResult.draw(GameEnd.fiftyMoves),
        GameResult.draw(GameEnd.resignation),
        GameResult(winner: Side.white, end: GameEnd.agreement),
      ]) {
        expect(() => game.finish(wrong), throwsArgumentError, reason: '$wrong');
      }
    });

    test('a start position can already be over', () {
      final game = ChessGame.start(time: blitz, startFen: 'R6k/8/6K1/8/8/8/8/8 b - - 0 1');
      expect(game.result, const GameResult(winner: Side.white, end: GameEnd.checkmate));
      expect(game.resumeClock(t0).clock!.running, isNull);
    });

    test('positions that are not standard chess are refused', () {
      for (final fen in [
        '',
        'nonsense',
        'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR x KQkq - 0 1',
        '4k3/8/8/8/8/8/8/9K w - - 0 1', // too wide
        '4k3/8/8/8/8/8/8/-K7 w - - 0 1', // crashes dartchess
        '4k3/8/7/8/8/8/8/4K3 w - - 0 1', // a short row
        '8/8/8/8/8/8/8/K7 w - - 0 1', // one king
        '4k3/8/8/8/8/8/8/P3K3 w - - 0 1', // pawn on the first rank
        '4k3/4R3/8/8/8/8/8/4K3 w - - 0 1', // the side that waits is in check
        '4k3/8/8/8/8/8/8/1R2K3 w B - 0 1', // castling with a rook on b1
        '4k3/8/8/8/8/8/8/R2K4 w Q - 0 1', // castling with a king on d1
        'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR[Q] w KQkq - 0 1', // pieces in hand
      ]) {
        expect(() => ChessGame.start(startFen: fen), throwsInvalidData, reason: fen);
      }
    });
  });

  group('clock', () {
    test('a mating move stops both clocks', () {
      var game = ChessGame.start(time: blitz).resumeClock(t0);
      for (final (i, uci) in ['f2f3', 'e7e5', 'g2g4', 'd8h4'].indexed) {
        game = game.play(NormalMove.fromUci(uci), now: at(i + 1));
      }
      expect(game.result!.end, GameEnd.checkmate);
      expect(game.clock, ChessClock(white: s(304), black: s(304), increment: s(3)));
      expect(game.settle(at(9999)), same(game));
      expect(game.pauseClock(at(9999)).clock, game.clock);
    });

    test('an illegal move changes nothing, and a late one loses before it is even looked at', () {
      final illegal = NormalMove.fromUci('e4e6');
      expect(() => timedGame().play(illegal, now: at(40)), throwsA(isA<IllegalMove>()));
      final late = timedGame().play(illegal, now: at(30.5 + 293));
      expect(late.result, const GameResult(winner: Side.black, end: GameEnd.timeout));
      expect(late.moves, hasLength(2));
    });

    test('time that ran out wins over a resignation, a draw or another result', () {
      final late = at(1000);
      final game = timedGame();
      const lost = GameResult(winner: Side.black, end: GameEnd.timeout);
      expect(game.agreeDraw(now: late).result, lost);
      expect(game.resign(Side.black, now: late).result, lost);
      expect(game.agreeDraw(now: at(40.5)).clock!.white, s(283));
      expect(game.agreeDraw().clock!.white, s(293), reason: 'the moment is not known');
    });

    test('time that runs out against a lone king is a draw', () {
      final game = ChessGame.start(time: blitz, startFen: '4k3/8/8/8/8/8/8/R3K3 w - - 0 1').resumeClock(t0);
      final late = game.play(NormalMove.fromUci('a1a2'), now: at(300));
      expect(late.result, const GameResult.draw(GameEnd.timeoutDraw));
      expect(late.clock, ChessClock(white: Duration.zero, black: s(300), increment: s(3)));
    });

    test('a timed game needs the time of the move, and a clock needs time', () {
      expect(() => timedGame().play(NormalMove.fromUci('g1f3')), throwsArgumentError);
      expect(() => ChessGame.start(time: const TimeControl(initial: Duration.zero)), throwsArgumentError);
      expect(
        () => ChessGame.start(
          time: const TimeControl(initial: Duration(seconds: 1), increment: Duration(seconds: -1)),
        ),
        throwsArgumentError,
      );
    });

    test('the clock on its own refuses what would be wrong', () {
      final running = ChessClock.full(blitz).start(Side.white, t0);
      expect(() => running.afterMove(Side.black, at(1)), throwsStateError);
      expect(() => running.start(Side.black, at(1)), throwsStateError);
      expect(() => running.afterMove(Side.white, at(300)), throwsStateError);
    });
  });

  group('saving', () {
    test('a running game comes back exactly, to the microsecond', () {
      final game = timedGame().play(NormalMove.fromUci('g1f3'), now: at(33.123457));
      final restored = saveAndRestore(game);
      expect(restored.moves, game.moves);
      expect(restored.time, blitz);
      expect(restored.clock, game.clock);
      expect(restored.clock!.running, Side.black);
      expect(restored.clock!.remaining(Side.black, at(40)), game.clock!.remaining(Side.black, at(40)));
      expect(restored.moves.last.clockAfter, s(293.376543));
      expect(restored.toJson(), game.toJson());
    });

    test('a game paused in the middle of a turn comes back', () {
      final paused = timedGame().pauseClock(at(40.5));
      final restored = saveAndRestore(paused);
      expect(restored.clock, ChessClock(white: s(283), black: s(282.5), increment: s(3)));
      final next = restored.resumeClock(at(90000)).play(NormalMove.fromUci('g1f3'), now: at(90001));
      expect(next.moves.last.clockAfter, s(285));
    });

    test('repetitions are remembered', () {
      final game = playAll(ChessGame.start(), 'g1f3 g8f6 f3g1 f6g8 g1f3 g8f6 f3g1');
      expect(playAll(saveAndRestore(game), 'f6g8').canClaimDraw, isTrue);
    });

    test('the start position with its move counter is remembered', () {
      const fen = '4k3/8/8/8/8/8/8/R3K3 b Q - 98 60';
      final game = playAll(ChessGame.start(startFen: fen), 'e8e7');
      expect(saveAndRestore(game).startFen, fen);
      expect(playAll(saveAndRestore(game), 'a1a2').canClaimDraw, isTrue);
    });

    test('a start with move number 0 or an en passant that means nothing comes back the same', () {
      const board = 'rnbqkbnr/pppp1ppp/8/8/4p3/8/PPPPPPPP/RNBQKBNR';
      for (final (fen, move) in [
        ('$board b KQkq - 0 0', 'd7d5'),
        ('rnbqkbnr/ppp1pppp/8/3p4/8/8/PPPPPPPP/RNBQKBNR w KQkq d6 0 2', 'e2e4'),
      ]) {
        final game = playAll(ChessGame.start(startFen: fen), move);
        final restored = saveAndRestore(game);
        expect(restored.positionAt(0), game.positionAt(0));
        expect(restored.position, game.position);
        expect(ChessGame.fromPgn(game.toPgn()).position, game.position);
      }
    });

    test('damaged data is refused', () {
      final good = jsonEncode(timedGame().toJson());
      final damage = <String, void Function(Map<String, Object?>)>{
        for (final key in (jsonDecode(good) as Map<String, Object?>).keys) ...{
          '$key missing': (json) => json.remove(key),
          '$key of the wrong kind': (json) => json[key] = true,
        },
        'newer version': (json) => json['version'] = 2,
        'bad start': (json) => json['startFen'] = '8/8/8 w',
        'unreadable move': (json) => json['moves'] = ['e2e4', 'e7'],
        'move of the wrong kind': (json) => json['moves'] = ['e2e4', 5],
        'illegal move': (json) => json['moves'] = ['e2e4', 'e7e4'],
        'lost move': (json) => json['moves'] = ['e2e4'],
        'negative clock time': (json) => json['clocksAfter'] = [1, -1],
        'clock without time control': (json) => json['time'] = null,
        'time control without clock': (json) => json['clock'] = null,
        'no time to start with': (json) => (json['time']! as Map<String, Object?>)['initial'] = 0,
        'negative clock': (json) => (json['clock']! as Map<String, Object?>)['white'] = -5,
        'no time left in a running game': (json) => (json['clock']! as Map<String, Object?>)['black'] = 0,
        'wrong side running': (json) => (json['clock']! as Map<String, Object?>)['running'] = 'black',
        'unknown side running': (json) => (json['clock']! as Map<String, Object?>)['running'] = 'red',
        'running without start': (json) => (json['clock']! as Map<String, Object?>)['startedAt'] = null,
        'impossible start time': (json) => (json['clock']! as Map<String, Object?>)['startedAt'] = 1 << 60,
        'running clock after the end': (json) => json['result'] = {'winner': 'white', 'end': 'resignation'},
        'checkmate that is not there': (json) => json['result'] = {'winner': 'white', 'end': 'checkmate'},
        'repetition that is not there': (json) => json['result'] = {'winner': null, 'end': 'threefold'},
        'resignation without winner': (json) => json['result'] = {'winner': null, 'end': 'resignation'},
        'unknown end': (json) => json['result'] = {'winner': null, 'end': 'boredom'},
        'result without winner field': (json) => json['result'] = {'end': 'agreement'},
      };
      damage.forEach((name, change) {
        final json = jsonDecode(good) as Map<String, Object?>;
        change(json);
        expect(() => ChessGame.fromJson(json), throwsInvalidData, reason: name);
      });
      expect(ChessGame.fromJson(jsonDecode(good) as Map<String, Object?>).moves, hasLength(2));
    });

    test('a finished game with its result removed is refused', () {
      final json = playAll(ChessGame.start(), 'f2f3 e7e5 g2g4 d8h4').toJson()..['result'] = null;
      expect(() => ChessGame.fromJson(json), throwsInvalidData);
    });
  });

  group('PGN', () {
    test('is written in the usual form', () {
      final pgn = playAll(ChessGame.start(), 'e2e4 e7e5 g1f3')
          .resign(Side.black)
          .toPgn(tags: {'White': 'Ann "A" \\ B', 'Black': 'two\nlines', 'Opening': 'Open game', 'Result': '0-1'});
      expect(pgn, r'''
[Event "?"]
[Site "?"]
[Date "????.??.??"]
[Round "?"]
[White "Ann \"A\" \\ B"]
[Black "two lines"]
[Result "1-0"]
[Opening "Open game"]
[Termination "Normal"]

1. e4 e5 2. Nf3 1-0
''');
    });

    test('keeps clocks, time control and an unfinished game', () {
      final pgn = timedGame().toPgn();
      expect(pgn, contains('[TimeControl "300+3"]'));
      expect(pgn, contains('1. e4 { [%clk 0:04:53] } e5 { [%clk 0:04:42.5] } *'));
      final read = ChessGame.fromPgn(pgn);
      expect(read.moves, timedGame().moves);
      expect(read.time, blitz);
      expect(read.clock, ChessClock(white: s(293), black: s(282.5), increment: s(3)));
      expect(read.isOver, isFalse);
      expect(saveAndRestore(read).clock, read.clock);
    });

    test('keeps every result', () {
      final repeated = playAll(ChessGame.start(), List.filled(2, 'g1f3 g8f6 f3g1 f6g8').join(' '));
      final loneKing = ChessGame.start(startFen: '4k3/8/8/8/8/8/8/R3K3 w - - 0 1');
      for (final game in [
        ChessGame.start().resign(Side.white),
        ChessGame.start().agreeDraw(),
        ChessGame.start().flag(Side.black),
        loneKing.flag(Side.white),
        repeated.claimDraw(),
        playAll(repeated, 'g1f3 g8f6 f3g1 f6g8 g1f3 g8f6 f3g1 f6g8'),
        playAll(ChessGame.start(), 'f2f3 e7e5 g2g4 d8h4'),
        playAll(ChessGame.start(startFen: '4k3/8/8/8/8/8/8/R3K3 b - - 99 80'), 'e8e7').claimDraw(),
        ChessGame.start().finish(const GameResult(winner: Side.black, end: GameEnd.abandoned)),
      ]) {
        final read = ChessGame.fromPgn(game.toPgn());
        expect(read.result, game.result);
        expect(read.moves, game.moves);
        expect(read.startFen, game.startFen);
      }
    });

    test('starts from another position with Black to move', () {
      final game = playAll(ChessGame.start(startFen: 'r3k2r/8/8/8/8/8/8/R3K2R b KQkq - 0 7'), 'e8c8 e1h1');
      expect(game.toPgn(), contains('7... O-O-O 8. O-O *'));
      expect(ChessGame.fromPgn(game.toPgn()).moves, game.moves);
    });

    test('reads what other programs write', () {
      final game = ChessGame.fromPgn('''
[Event "Club"]
[Result "1/2-1/2"]
[TimeControl "600"]

1. e4 {best by test} e5 2.Nf3 (2. f4 exf4) 2... Nc6 \$1 3. Bb5 a6?! 4. 0-0 Nf6
5. Bxc6 dxc6 1/2-1/2
''');
      expect(game.moves.map((m) => m.san).join(' '), 'e4 e5 Nf3 Nc6 Bb5 a6 O-O Nf6 Bxc6 dxc6');
      expect(game.result, const GameResult.draw(GameEnd.agreement));
      expect(game.time, const TimeControl(initial: Duration(minutes: 10)));
      expect(game.moves.first.clockAfter, isNull);
      expect(ChessGame.fromPgn('1. e4 e5 1/2-1/2').result, const GameResult.draw(GameEnd.agreement));
      expect(ChessGame.fromPgn('1. e4 e5 0-1').result, const GameResult(winner: Side.black, end: GameEnd.resignation));
      final promoted = ChessGame.fromPgn('[FEN "8/P6k/8/8/8/8/8/K7 w - - 0 1"]\n\n1. a8Q Kg7 *');
      expect(promoted.moves.first.move.uci, 'a7a8q');
    });

    test('a clock written as zero can still be played on', () {
      final game = ChessGame.fromPgn('[TimeControl "60+0"]\n\n1. e4 {[%clk 0:00:00]} e5 {[%clk 0:00:09]} *');
      expect(game.moves.first.clockAfter, Duration.zero);
      expect(game.clock!.white, s(1));
      expect(saveAndRestore(game).clock, game.clock);
    });

    test('reads only the first of several games', () {
      const next = '\n\n[White "B"]\n[Result "0-1"]\n\n1. d4 d5 0-1\n';
      const white = GameResult(winner: Side.white, end: GameEnd.resignation);
      for (final (first, result) in [
        ('[White "A"]\n[Result "1-0"]\n\n1. e4 e5 1-0', white),
        ('[White "A"]\n[Result "1-0"]\n\n1. e4 e5', white),
        ('1. e4 e5 1/2-1/2', const GameResult.draw(GameEnd.agreement)),
        ('1. e4 e5 *', null),
      ]) {
        final game = ChessGame.fromPgn('$first$next');
        expect(game.moves.map((m) => m.san), ['e4', 'e5'], reason: first);
        expect(game.result, result, reason: first);
      }
      expect(ChessGame.fromPgn('1. e4 e5 1-0\n\n1. d4 d5 0-1').result, white);
    });

    test('reads the many ways to write the same game', () {
      const moves = 'e4 d5 e5 f5 exf6 Kf7 fxg7 Ke6 gxh8=Q';
      for (final pgn in [
        '1.e4 d5 2.e5 f5 3.exf6 Kf7 4.fxg7 Ke6 5.gxh8=Q *',
        '1. e4 1... d5 2. e5 2. ...f5 3. exf6 e.p. Kf7 4. fxg7 Ke6 5. gxh8Q',
        '\ufeff[White-Elo "1"] [Site "C:\\dir"]\r\n\r\n1 e4 d5 2 e5 f5?! 3 exf6e.p.!\r\nKf7?? +- 4 fxg7 Ke6 5 gxh8=Q!!\r\n*',
        '% made by hand\n1. e4 (1. d4 {(} d5 (1... Nf6 1-0)) d5 ; 2. d4\n2. e5 {} f5 \$6 3. exf6 {two\n\nlines) 1-0} Kf7 4. fxg7 Ke6 5. gxh8=Q *',
      ]) {
        final game = ChessGame.fromPgn(pgn);
        expect(game.moves.map((m) => m.san).join(' '), moves, reason: pgn);
        expect(game.isOver, isFalse, reason: pgn);
      }
    });

    test('a draw is found wherever it is written', () {
      const draw = GameResult.draw(GameEnd.agreement);
      expect(ChessGame.fromPgn('1. e4 e5 1/2-1/2 {agreed}').result, draw);
      expect(ChessGame.fromPgn('[Result "*"]\n\n1. e4 e5 1/2-1/2').result, draw);
      expect(ChessGame.fromPgn('[Result "1/2-1/2"]\n\n1. e4 e5').result, draw);
    });

    test('never leaves out what it cannot read', () {
      for (final pgn in [
        '1. e4 e5 2. Sf3 Nc6 *', // a German knight, once read as f3
        '1. e4 e5 2. Nf9 Nf3 *',
        '1. e4 Zz e5 *',
        '1. e4 e5 2. Ngf33 *',
        '1. e4 e5 {no end 2. Nf3 *',
        '1. e4 e5 (2. d4 2. Nf3 *',
        '1. e4 e5 2. d4) 2... d5 *',
        '[FEN "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1]\n\n1. e4 *',
      ]) {
        expect(() => ChessGame.fromPgn(pgn), throwsInvalidData, reason: pgn);
      }
    });

    test('refuses what is not a legal game of standard chess', () {
      for (final pgn in [
        '',
        'hello there',
        '1. e4 e5 2. Ke3 *',
        '1. e4 -- 2. d4 *',
        '1. a4 b5 2. 4xb5 *',
        '[FEN "8/P6k/8/8/8/8/8/K7 w - - 0 1"]\n\n1. a8 *',
        '[FEN "broken"]\n\n1. e4 *',
        '[Variant "Atomic"]\n\n1. e4 *',
        '1. f3 e5 2. g4 Qh4# 3. a3 *',
      ]) {
        expect(() => ChessGame.fromPgn(pgn), throwsInvalidData, reason: pgn);
      }
    });

    test('a bad tag name is refused', () {
      for (final name in ['My tag', '_tag', '']) {
        expect(() => ChessGame.start().toPgn(tags: {name: 'x'}), throwsArgumentError, reason: name);
      }
    });
  });
}
