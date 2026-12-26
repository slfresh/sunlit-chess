import 'package:dartchess/dartchess.dart';

/// A checked game: where it stands and the words that tell an engine so.
class EngineGame {
  /// Throws [ArgumentError] when the start or a move is not legal.
  ///
  /// This check must stay strict: Stockfish 19 ends the whole app when it is sent a position it does not accept.
  factory EngineGame(String startFen, List<String> uciMoves) {
    final Position start;
    try {
      // Some programs mark promoted pieces with "~", which Stockfish does not accept.
      start = Chess.fromSetup(Setup.parseFen(startFen.replaceAll('~', '')));
    } catch (error) {
      throw ArgumentError.value(startFen, 'startFen', 'Not a legal chess position ($error)');
    }
    _checkSupported(start, startFen);

    var position = start;
    Square? captureSquare;
    final moves = <String>[];
    for (final uci in uciMoves) {
      final move = readMove(position, uci);
      if (move == null) throw ArgumentError.value(uci, 'uciMoves', 'Not a legal move after ${moves.join(' ')}');
      captureSquare = isCapture(position, move) ? move.to : null;
      position = position.playUnchecked(move);
      moves.add(move.uci);
    }
    final fromStart = start.fen == kInitialFEN;
    final base = fromStart ? 'position startpos' : 'position fen ${start.fen}';
    return EngineGame._(
      position,
      moves,
      moves.isEmpty ? base : '$base moves ${moves.join(' ')}',
      fromStart,
      captureSquare,
    );
  }

  const EngineGame._(this.position, this.moves, this.command, this.isFromStandardStart, this.lastCapture);

  final Position position;

  /// The moves with castling as the king moving two squares, which every engine here reads.
  final List<String> moves;
  final String command;
  final bool isFromStandardStart;

  /// Where the last move took something.
  final Square? lastCapture;
}

/// What dartchess allows but Stockfish refuses.
void _checkSupported(Position start, String fen) {
  Never refuse(String why) => throw ArgumentError.value(fen, 'startFen', why);
  if (start.pockets != null) refuse('Only standard chess is supported');
  for (final side in Side.values) {
    int count(Role role) => start.board.piecesOf(side, role).size;
    int extra(Role role, int normal) => count(role) > normal ? count(role) - normal : 0;
    final pawns = count(Role.pawn);
    final promoted = extra(Role.knight, 2) + extra(Role.bishop, 2) + extra(Role.rook, 2) + extra(Role.queen, 1);
    if (pawns > 8 || promoted > 8 - pawns) refuse('More pieces than a real game can have');
    for (final wing in CastlingSide.values) {
      final rook = start.castles.rookOf(side, wing);
      if (rook == null) continue;
      final kingAtHome = start.board.kingOf(side)?.file == File.e;
      final rookAtHome = rook.file == (wing == CastlingSide.king ? File.h : File.a);
      if (!kingAtHome || !rookAtHome) refuse('Only standard castling is supported');
    }
  }
}

final _uciMove = RegExp(r'^[a-h][1-8][a-h][1-8][qrbn]?$');

/// The legal move behind [uci], or null. Reads castling both as e1g1 and as e1h1, and always returns e1g1.
NormalMove? readMove(Position position, String uci) {
  if (!_uciMove.hasMatch(uci)) return null;
  final move = NormalMove.fromUci(uci);
  final promotes = position.board.pawns.has(move.from) && SquareSet.backranks.has(move.to);
  if (promotes != (move.promotion != null) || !position.isLegal(move)) return null;
  return _kingTwoSquares(position, move);
}

NormalMove _kingTwoSquares(Position position, NormalMove move) {
  final takesOwnRook = position.board.kings.has(move.from) && position.board.bySide(position.turn).has(move.to);
  if (!takesOwnRook) return move;
  final file = move.to.file > move.from.file ? File.g : File.c;
  return NormalMove(from: move.from, to: Square.fromCoords(file, move.from.rank));
}

/// Whether [move], written as by [readMove], takes something. En passant counts.
bool isCapture(Position position, NormalMove move) =>
    position.board.occupied.has(move.to) || position.board.pawns.has(move.from) && move.from.file != move.to.file;

const _promotions = [Role.queen, Role.rook, Role.bishop, Role.knight];

/// Every legal move, castling as e1g1, each promotion on its own.
List<NormalMove> allMoves(Position position) => {
  for (final MapEntry(key: from, value: targets) in position.legalMoves.entries)
    for (final to in targets.squares)
      if (position.board.pawns.has(from) && SquareSet.backranks.has(to))
        for (final role in _promotions) NormalMove(from: from, to: to, promotion: role)
      else
        _kingTwoSquares(position, NormalMove(from: from, to: to)),
}.toList();
