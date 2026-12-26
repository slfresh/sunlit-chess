import 'package:chess_engine/src/uci.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseInfo', () {
    test('reads a full Stockfish line', () {
      final info = parseInfo(
        'info depth 12 seldepth 18 multipv 2 score cp -34 nodes 5000 nps 90000 hashfull 3 tbhits 0 time 55 pv e2e4 e7e5',
      )!;
      expect((info.depth, info.multiPv, info.centipawns, info.mateIn), (12, 2, -34, null));
      expect(info.pv, ['e2e4', 'e7e5']);
    });

    test('reads mate scores and a missing multipv', () {
      final info = parseInfo('info depth 5 score mate -2 pv g8h8')!;
      expect((info.multiPv, info.centipawns, info.mateIn), (1, null, -2));
    });

    test('drops everything that is not an exact, complete evaluation', () {
      for (final line in [
        '',
        'info depth 12 currmove e2e4 currmovenumber 1',
        'info depth 0 score mate 0',
        'info depth 12 multipv 1 score cp 30 lowerbound nodes 1 pv e2e4',
        'info depth 12 multipv 1 score cp 30 upperbound nodes 1 pv e2e4',
        'info string depth 1 score cp 3 pv e2e4',
        'info depth 12 multipv 1 score cp nodes 1 pv e2e4',
        'info depth 12 multipv 1 score cp 1x3 pv e2e4',
        'info depth multipv 1 score cp 13 pv e2e4',
        'info depth 12 multipv x score cp 13 pv e2e4',
        'info depth 12 score cp 13 pv',
        'nfo depth 12 score cp 13 pv e2e4',
        'bestmove e2e4',
      ]) {
        expect(parseInfo(line), isNull, reason: line);
      }
    });
  });

  group('LineCollector', () {
    InfoLine line(int depth, int multiPv) =>
        InfoLine(depth: depth, multiPv: multiPv, centipawns: 0, pv: const ['e2e4']);

    test('never mixes two moments', () {
      final collector = LineCollector(2);
      expect(collector.add(line(1, 1)), isFalse);
      expect(collector.add(line(1, 2)), isTrue);
      expect(collector.add(line(2, 1)), isFalse);
      expect(collector.lines.map((info) => info.depth), [1, 1]);
    });

    test('a lost line spoils only its own set', () {
      final collector = LineCollector(3);
      for (final n in [1, 2, 3]) {
        collector.add(line(1, n));
      }
      expect(collector.add(line(2, 1)), isFalse);
      expect(collector.add(line(2, 3)), isFalse);
      expect(collector.lines.map((info) => info.depth), [1, 1, 1]);
      collector
        ..add(line(3, 1))
        ..add(line(3, 2));
      expect(collector.add(line(3, 3)), isTrue);
    });
  });

  group('parsePolicy', () {
    test('reads lc0 move statistics', () {
      expect(
        parsePolicy(
          'info string e1h1  (103 ) N:       0 (+ 0) (P: 24.71%) (WL:  -.-----) (D: -.---) (M:  -.-) '
          '(Q: -0.12345) (U: 0.43123) (S:  0.30000) (V:  -.----) ',
        ),
        ('e1h1', 24.71),
      );
      expect(parsePolicy('info string a7a8q (1792) N:       0 (+ 0) (P: 100.0%) (WL: 0)'), ('a7a8q', 100.0));
    });

    test('skips the summary and broken lines', () {
      expect(parsePolicy('info string node  (  20) N:       1 (+ 0) (P:  0.00%) (WL:  0.01)'), isNull);
      expect(parsePolicy('info string e2e4 (322 ) N: 0 (+ 0) (P: %)'), isNull);
      expect(parsePolicy('info depth 1 score cp 3 pv e2e4'), isNull);
    });
  });
}
