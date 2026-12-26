import { Chess, castlingSide } from "chessops/chess";
import { makeFen, parseFen } from "chessops/fen";
import { kingCastlesTo, makeUci, opposite, parseUci } from "chessops/util";

export type Side = "white" | "black";

/** The names of `GameEnd` in chess_core. */
export type GameEnd =
  | "checkmate"
  | "stalemate"
  | "resignation"
  | "timeout"
  | "timeoutDraw"
  | "agreement"
  | "threefold"
  | "fivefold"
  | "fiftyMoves"
  | "seventyFiveMoves"
  | "insufficientMaterial"
  | "abandoned";

export interface GameResult {
  winner: Side | null;
  end: GameEnd;
}

/** A standard chess game: the position and how often each position has been on the board. */
export class Board {
  private readonly seen = new Map<string, number>();
  private repetitions = 0;

  private constructor(private readonly position: Chess) {
    this.count();
  }

  static start(fen?: string): Board {
    return new Board(fen === undefined ? Chess.default() : Chess.fromSetup(parseFen(fen).unwrap()).unwrap());
  }

  static replay(moves: readonly string[], fen?: string): Board {
    const board = Board.start(fen);
    for (const move of moves) {
      if (board.play(move) === null) throw new Error(`Stored move ${move} is not legal`);
    }
    return board;
  }

  get turn(): Side {
    return this.position.turn;
  }

  get fen(): string {
    return makeFen(this.position.toSetup());
  }

  /** Plays a move in UCI and returns it with castling as the king's own move, or null if it is not legal. */
  play(uci: string): string | null {
    const move = parseUci(uci);
    if (!move || !("from" in move) || !this.position.isLegal(move)) return null;
    const castles = castlingSide(this.position, move);
    const played = castles ? { from: move.from, to: kingCastlesTo(this.turn, castles) } : move;
    // chessops takes a king that stays put, or goes onto its own pawn, for castling.
    if (move.to !== played.to && move.to !== this.position.castles.rook[this.turn][castles!]) return null;
    this.position.play(move);
    this.count();
    return makeUci(played);
  }

  /** How the position on the board ends the game by itself, or null. */
  automaticEnd(): GameResult | null {
    if (this.position.isCheckmate()) return { winner: opposite(this.turn), end: "checkmate" };
    if (this.position.isStalemate()) return { winner: null, end: "stalemate" };
    if (this.position.isInsufficientMaterial()) return { winner: null, end: "insufficientMaterial" };
    if (this.repetitions >= 5) return { winner: null, end: "fivefold" };
    if (this.position.halfmoves >= 150) return { winner: null, end: "seventyFiveMoves" };
    return null;
  }

  /** The draw a player may claim now, or null. */
  claimableDraw(): GameResult | null {
    if (this.repetitions >= 3) return { winner: null, end: "threefold" };
    if (this.position.halfmoves >= 100) return { winner: null, end: "fiftyMoves" };
    return null;
  }

  /** The result when `side` runs out of time. */
  flagged(side: Side): GameResult {
    const winner = opposite(side);
    return this.canMate(winner) ? { winner, end: "timeout" } : { winner: null, end: "timeoutDraw" };
  }

  canMate(side: Side): boolean {
    return !this.position.hasInsufficientMaterial(side);
  }

  private count(): void {
    // Pieces, side to move, castling rights, and en passant only when the capture is legal.
    const key = makeFen(this.position.toSetup(), { epd: true });
    this.repetitions = (this.seen.get(key) ?? 0) + 1;
    this.seen.set(key, this.repetitions);
  }
}
