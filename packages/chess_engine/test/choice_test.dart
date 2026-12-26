import 'dart:math';

import 'package:chess_engine/src/choice.dart';
import 'package:chess_engine/src/notation.dart';
import 'package:chess_engine/src/openings.dart';
import 'package:chess_engine/src/uci.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

InfoLine cp(String move, int centipawns) => InfoLine(depth: 1, multiPv: 1, centipawns: centipawns, pv: [move]);
InfoLine mate(String move, int mateIn) => InfoLine(depth: 1, multiPv: 1, mateIn: mateIn, pv: [move]);

void main() {
  final start = EngineGame(kInitialFEN, const []);

  test('winning chances are ordered from being mated to mating', () {
    final chances = [
      for (final mateIn in [-1, -5, -60]) mate('a', mateIn),
      for (final centipawns in [-6000, -1000, -300, 0, 300, 1000, 6000]) cp('a', centipawns),
      for (final mateIn in [60, 5, 1]) mate('a', mateIn),
    ];
    final values = chances.map(winChance).toList();
    expect(values, [...values]..sort());
    expect(winChance(cp('a', 0)), 0.5);
  });

  test('a person prefers good moves, errs a little, and never takes the terrible one', () {
    final choices = candidates(start.position, [cp('e2e4', 30), cp('d2d4', 0), cp('g1h3', -150), cp('f2f3', -900)]);
    final random = Random(1);
    final counts = <String, int>{};
    for (var i = 0; i < 2000; i++) {
      final move = pickHuman(start, choices, const HumanStyle(carelessness: 0.1, worstLoss: 0.4), random);
      counts.update(move.uci, (n) => n + 1, ifAbsent: () => 1);
    }
    expect(counts['e2e4']!, greaterThan(counts['d2d4']!));
    expect(counts['d2d4']!, greaterThan(counts['g1h3']!));
    expect(counts['g1h3']!, greaterThan(0));
    expect(counts.containsKey('f2f3'), isFalse);
  });

  test('a careful player errs less than a careless one', () {
    final choices = candidates(start.position, [cp('e2e4', 30), cp('d2d4', -120)]);
    int errors(double carelessness) {
      final random = Random(2);
      final style = HumanStyle(carelessness: carelessness, worstLoss: 1);
      return List.generate(2000, (_) => pickHuman(start, choices, style, random)).where((m) => m.uci == 'd2d4').length;
    }

    expect(errors(0.04), lessThan(errors(0.1) ~/ 2));
  });

  test('natural moves attract, odd ones do not', () {
    double of(EngineGame game, String uci) => appeal(game, readMove(game.position, uci)!);
    final exchange = EngineGame(kInitialFEN, const ['e2e4', 'd7d5', 'e4d5']);
    expect(of(exchange, 'd8d5'), greaterThan(of(exchange, 'a7a6')));
    final open = EngineGame(kInitialFEN, const ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'f8c5']);
    expect(of(open, 'e1g1'), greaterThan(1));
    expect(of(open, 'e1e2'), lessThan(0.5));
    expect(of(open, 'c4f1'), lessThan(of(open, 'b1c3')));
    final passing = EngineGame(kInitialFEN, const ['e2e4', 'a7a6', 'e4e5', 'd7d5']);
    expect(of(passing, 'e5d6'), greaterThan(of(passing, 'd2d4')));
  });

  test('illegal first moves are not candidates', () {
    expect(candidates(start.position, [cp('e2e5', 500), cp('e2e4', 0)]).single.move.uci, 'e2e4');
  });

  test('policy moves are drawn by weight and rare ones are left out', () {
    final policy = {
      for (final (uci, percent) in [('e2e4', 50.0), ('d2d4', 25.0), ('c2c4', 5.5), ('a2a4', 4.0)])
        NormalMove.fromUci(uci): percent,
    };
    final random = Random(3);
    final counts = <String, int>{};
    for (var i = 0; i < 4000; i++) {
      counts.update(pickFromPolicy(policy, random).uci, (n) => n + 1, ifAbsent: () => 1);
    }
    expect(counts.keys.toSet(), {'e2e4', 'd2d4'});
    expect(counts['e2e4']! / counts['d2d4']!, closeTo(2, 0.3));
    // The top move always counts, however flat the policy is.
    expect(pickFromPolicy({NormalMove.fromUci('e2e4'): 3}, random).uci, 'e2e4');
  });

  test('sees mate in one', () {
    final position = Chess.fromSetup(Setup.parseFen('6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1'));
    expect(mateInOne(position, allMoves(position))!.uci, 'a1a8');
    expect(mateInOne(Chess.initial, allMoves(Chess.initial)), isNull);
  });

  test('every opening is legal and written like an engine move', () {
    for (final line in openings) {
      final moves = line.split(' ');
      expect(EngineGame(kInitialFEN, moves).moves, moves);
    }
    expect(openings.toSet(), hasLength(openings.length));
  });

  test('openings vary, continue known lines and then end', () {
    final random = Random(4);
    final first = {for (var i = 0; i < 300; i++) openingMove(const [], random)};
    expect(first, {'e2e4', 'd2d4', 'c2c4', 'g1f3'});
    expect(
      {
        for (var i = 0; i < 100; i++) openingMove(const ['e2e4', 'd7d5'], random),
      },
      {'e4d5'},
    );
    expect(openingMove(const ['a2a4'], random), isNull);
    expect(openingMove(openings.first.split(' '), random), isNull);
  });
}
