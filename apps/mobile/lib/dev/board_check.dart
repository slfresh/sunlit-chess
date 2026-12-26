// ignore_for_file: avoid_print
// Runs the 3D board through every kind of move on a real phone. Not part of the app.
//   flutter build apk --profile -t lib/dev/board_check.dart
// Prints CHECK lines, and SHOT <name> when the picture is ready to be captured, then CHECK_DONE or CHECK_FAILED.
import 'dart:io';

import 'package:board_3d/board_3d.dart';
import 'package:board_api/board_api.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/widgets.dart';

void main() => runApp(const Directionality(textDirection: TextDirection.ltr, child: _Check()));

class _Check extends StatefulWidget {
  const _Check();
  @override
  State<_Check> createState() => _CheckState();
}

class _CheckState extends State<_Check> {
  Board3DEngine? _engine;
  BoardView _view = BoardView(position: Chess.initial);
  final _landed = <String>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.endOfFrame.then((_) => _run());
  }

  static Future<void> _wait(num s) => Future<void>.delayed(Duration(milliseconds: (s * 1000).round()));

  Future<void> _show(BoardView v, [num seconds = .6]) async {
    setState(() => _view = v);
    await _wait(seconds);
  }

  Future<void> _shot(String name) async {
    print('SHOT $name');
    await _wait(2.5);
  }

  void _expect(String what, Object? got, Object? want) {
    if ('$got' != '$want') throw StateError('$what: got $got, wanted $want');
    print('CHECK $what ok');
  }

  Future<void> _play(String name, String fen, String uci, {Side side = Side.white, bool shot = false}) async {
    final before = Chess.fromSetup(Setup.parseFen(fen)), move = NormalMove.fromUci(uci), after = before.play(move);
    await _show(BoardView(position: before, orientation: side, animate: false), .3);
    _landed.clear();
    await _show(BoardView(position: after, orientation: side, lastMove: move));
    _expect(
      '$name lands once',
      _landed.join(' '),
      '$uci${before.board.pieceAt(move.to)?.color == before.turn.opposite || name == 'en passant' ? ' x' : ''}${after.isCheck ? '+' : ''}',
    );
    if (shot) await _shot(name.replaceAll(' ', '_'));
  }

  Future<void> _run() async {
    try {
      final clock = Stopwatch()..start();
      final e = await Board3DEngine.open();
      print('CHECK opened in ${clock.elapsedMilliseconds} ms');
      setState(() => _engine = e);
      await _wait(1.5);
      final fps = await e.measureSpeed();
      final q = BoardQuality.forSpeed(fps);
      print('CHECK medium runs at ${fps.toStringAsFixed(1)} fps, so quality is ${q.name}');
      await e.setQuality(q);
      setState(() {});
      await _wait(1);
      await _shot('start');
      await _show(BoardView(position: Chess.initial, orientation: Side.black));
      await _shot('black_side');
      await _play('capture', 'r1bqkbnr/pppp1ppp/2n5/4p3/3PP3/5N2/PPP2PPP/RNBQKB1R b KQkq - 0 3', 'e5d4');
      await _play(
        'castling',
        'r1bqk1nr/pppp1ppp/2n5/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 0 4',
        'e1g1',
        shot: true,
      );
      await _play(
        'long castling',
        'r3kbnr/pppqpppp/2n5/3p1b2/3P1B2/2N5/PPPQPPPP/R3KBNR b KQkq - 0 5',
        'e8a8',
        side: Side.black,
      );
      await _play('en passant', 'rnbqkbnr/ppp1pppp/8/8/3pP3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 3', 'd4e3');
      await _play('promotion', '1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1', 'a7b8q', shot: true);
      const middle = 'rn2kb1r/p3qppp/2p2n2/1p2p1B1/2B1P3/1QN5/PPP2PPP/R3K2R w KQkq - 0 10';
      final p = Chess.fromSetup(Setup.parseFen(middle));
      await _show(
        BoardView(
          position: p,
          legalMoves: p.legalMoves,
          selected: Square.c4,
          lastMove: NormalMove.fromUci('b7b5'),
          hint: Square.f7,
          arrows: const [BoardArrow(Square.c3, Square.b5), BoardArrow(Square.b3, Square.f7)],
        ),
      );
      await _shot('marks');
      final many = Chess.fromSetup(Setup.parseFen('QQQQQQQk/QQ6/8/8/8/8/8/K7 b - - 0 1'));
      await _show(BoardView(position: many, animate: false));
      print('CHECK nine queens shown');
      // Changing twice within one slide must still land both moves exactly once.
      _landed.clear();
      final a = Chess.initial, m1 = NormalMove.fromUci('e2e4'), m2 = NormalMove.fromUci('e7e5');
      await _show(BoardView(position: a, animate: false), .3);
      await _show(BoardView(position: a.play(m1), lastMove: m1), .08);
      await _show(BoardView(position: a.play(m1).play(m2), lastMove: m2));
      _expect('quick moves', _landed.join(' '), 'e2e4 e7e5');
      await _wait(1.5);
      _expect('asleep when still', e.isIdle, true);
      await e.setFlat(true);
      await _wait(1.2);
      await _shot('flat');
      await e.setFlat(false);
      await _wait(1.2);
      print('CHECK memory ${ProcessInfo.currentRss ~/ 1048576} MB');
      setState(() => _engine = null);
      await WidgetsBinding.instance.endOfFrame;
      await e.close();
      for (final (name, look) in [
        ('window', BoardLook.window),
        ('porcelain', BoardLook.porcelain),
        ('quarry', BoardLook.quarry),
      ]) {
        final c = Stopwatch()..start();
        final e = await Board3DEngine.open(look: look, quality: q);
        print('CHECK $name opened in ${c.elapsedMilliseconds} ms');
        await _show(BoardView(position: p, animate: false), 0);
        setState(() => _engine = e);
        await _wait(1);
        await _shot('${name}_plain');
        await _show(
          BoardView(
            position: p,
            legalMoves: p.legalMoves,
            selected: Square.c4,
            lastMove: NormalMove.fromUci('b7b5'),
            hint: Square.f7,
            arrows: const [BoardArrow(Square.b3, Square.f7)],
          ),
        );
        await _shot('${name}_marks');
        await e.setQuality(BoardQuality.low);
        setState(() {});
        await _wait(1);
        await _shot('${name}_low');
        print('CHECK $name low ${(await e.measureSpeed()).toStringAsFixed(1)} fps');
        await e.setQuality(BoardQuality.high);
        setState(() {});
        await _wait(.5);
        print('CHECK $name high ${(await e.measureSpeed()).toStringAsFixed(1)} fps');
        // Scholar's mate, so that a pawn is taken and the king falls.
        final before = Chess.fromSetup(
          Setup.parseFen('r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4'),
        );
        final mate = NormalMove.fromUci('h5f7');
        await _show(BoardView(position: before, animate: false), .5);
        await _show(BoardView(position: before.play(mate), lastMove: mate), .8);
        await _shot('${name}_falling');
        await _shot('${name}_mate');
        await _wait(1);
        _expect('$name asleep after mate', e.isIdle, true);
        print('CHECK memory ${ProcessInfo.currentRss ~/ 1048576} MB');
        if (name == 'quarry') break;
        setState(() => _engine = null);
        await WidgetsBinding.instance.endOfFrame;
        await e.close();
      }
      print('CHECK_DONE');
    } catch (e, s) {
      print('CHECK_FAILED $e\n$s');
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF2A1B10),
    child: MediaQuery.fromView(
      view: View.of(context),
      child: _engine == null
          ? const SizedBox.expand()
          : Board3D(
              key: ObjectKey(_engine),
              engine: _engine!,
              view: _view,
              onSquareTapped: (s) => print('CHECK tapped ${s?.name}'),
              onMoveDragged: (a, b) => print('CHECK dragged ${a.name}${b.name}'),
              onLanded: (l) => _landed.add('${l.move.uci}${l.capture ? ' x' : ''}${l.check ? '+' : ''}'),
            ),
    ),
  );
}
