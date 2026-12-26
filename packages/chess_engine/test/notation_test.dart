import 'dart:math';

import 'package:chess_engine/src/notation.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';

Position at(String fen) => Chess.fromSetup(Setup.parseFen(fen));

void main() {
  const castling = 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1';

  test('reads castling both ways and always gives the king two squares', () {
    final white = at(castling);
    final black = at(castling.replaceFirst(' w ', ' b '));
    for (final (position, uci, expected) in [
      (white, 'e1g1', 'e1g1'),
      (white, 'e1h1', 'e1g1'),
      (white, 'e1a1', 'e1c1'),
      (white, 'e1c1', 'e1c1'),
      (black, 'e8h8', 'e8g8'),
      (black, 'e8a8', 'e8c8'),
    ]) {
      final move = readMove(position, uci)!;
      expect(move.uci, expected);
      final after = position.play(move);
      expect(after.board.kingOf(position.turn), move.to, reason: uci);
      expect(after.castles.rookOf(position.turn, CastlingSide.king), isNull);
    }
  });

  test('a promotion must say which piece, and nothing else may', () {
    final position = at('8/P6k/8/8/8/8/8/K7 w - - 0 1');
    expect(readMove(position, 'a7a8n')!.promotion, Role.knight);
    expect(readMove(position, 'a7a8'), isNull);
    expect(readMove(position, 'a1b1q'), isNull);
  });

  test('nonsense is not a move', () {
    for (final uci in ['', '(none)', '0000', 'e2', 'e2e5', 'e7e5', 'e2e4 ', 'e2e9', 'P@e4', 'a1a1']) {
      expect(readMove(Chess.initial, uci), isNull, reason: uci);
    }
  });

  test('lists every legal move once', () {
    expect(allMoves(Chess.initial), hasLength(20));
    // Known move counts of two standard test positions, with castling, en passant and promotions.
    expect(allMoves(at('r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1')), hasLength(48));
    expect(allMoves(at('rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8')), hasLength(44));
  });

  test('tells the engine the start and the moves', () {
    expect(EngineGame(kInitialFEN, const []).command, 'position startpos');
    final game = EngineGame(castling, const ['e1h1', 'e8a8']);
    expect(game.command, 'position fen $castling moves e1g1 e8c8');
    expect(game.position.turn, Side.white);
    expect(EngineGame(kInitialFEN, const ['e2e4', 'd7d5', 'e4d5']).lastCapture, Square.d5);
    expect(EngineGame(kInitialFEN, const ['e2e4', 'a7a6', 'e4e5', 'd7d5', 'e5d6']).lastCapture, Square.d6);
    expect(EngineGame(castling, const ['e1h1']).lastCapture, isNull);
  });

  test('leaves out the mark for promoted pieces, which would make Stockfish end the app', () {
    final game = EngineGame('k7/8/8/8/8/8/8/KQ~6 w - - 0 1', const ['b1b2']);
    expect(game.command, 'position fen k7/8/8/8/8/8/8/KQ6 w - - 0 1 moves b1b2');
  });

  test('every legal move of random games is read back as itself', () {
    final random = Random(5);
    for (var game = 0; game < 30; game++) {
      final moves = <String>[];
      Position position = Chess.initial;
      while (moves.length < 160) {
        final legal = allMoves(position);
        if (legal.isEmpty) break;
        for (final move in legal) {
          expect(readMove(position, move.uci), move);
        }
        final move = legal[random.nextInt(legal.length)];
        moves.add(move.uci);
        position = position.play(move);
      }
      expect(EngineGame(kInitialFEN, moves).position.fen, position.fen);
      expect(EngineGame(position.fen, const []).position.fen, position.fen);
    }
  });

  test('refuses what would make Stockfish end the app', () {
    for (final fen in [
      'nonsense',
      '8/8/8/8/8/8/8/K7 w - - 0 1', // One king.
      'k6R/8/8/8/8/8/8/K7 w - - 0 1', // The king could be taken.
      'k7/pppppppp/p7/8/8/8/8/K7 w - - 0 1', // Nine pawns.
      'k7/8/8/8/8/8/PPPPPPPP/KQQ5 w - - 0 1', // Two queens and all pawns.
      '1k6/8/8/8/8/8/8/1K5R w H - 0 1', // Chess960 castling.
    ]) {
      expect(() => EngineGame(fen, const []), throwsArgumentError, reason: fen);
    }
    expect(() => EngineGame(kInitialFEN, const ['e2e4', 'e2e4']), throwsArgumentError);
    expect(() => EngineGame(kInitialFEN, const ['e']), throwsArgumentError);
  });
}
