import { Chess } from "chessops/chess";
import { perft } from "chessops/debug";
import { parseFen } from "chessops/fen";
import { describe, expect, it } from "vitest";
import clocks from "../../test_vectors/clocks.json";
import rules from "../../test_vectors/rules.json";
import { openMatch, runCommand, settleClock, startIfBothHere, takeSeat, turnOf } from "../src/match";
import type { Player } from "../src/match";
import { Board } from "../src/rules";
import type { GameResult, Side } from "../src/rules";

type Action = { do: string; side?: string } | null;

function resultAfter(board: Board, action: Action): GameResult | null {
  switch (action?.do) {
    case undefined:
      return board.automaticEnd();
    case "flag":
      return board.flagged(action!.side as Side);
    case "resign":
      return { winner: action!.side === "white" ? "black" : "white", end: "resignation" };
    case "agreeDraw":
      return { winner: null, end: "agreement" };
    case "claimDraw":
      return board.claimableDraw();
    default:
      throw new Error(`Unknown action ${action?.do}`);
  }
}

describe("rules.json", () => {
  it.each(rules.perft)("perft: $name", ({ fen, depth, nodes }) => {
    expect(perft(Chess.fromSetup(parseFen(fen).unwrap()).unwrap(), depth)).toBe(nodes);
  });

  it.each(rules.games)("$name", (game) => {
    const start = game.startFen ?? undefined;
    const board = Board.start(start);
    for (const move of game.moves) expect(board.play(move), move).not.toBeNull();
    expect(board.fen).toBe(game.fen);
    const over = board.automaticEnd() !== null;
    const accepts = (move: string) => !over && Board.replay(game.moves, start).play(move) !== null;
    expect(game.legal.filter((move) => !accepts(move))).toEqual([]);
    expect(game.illegal.filter(accepts)).toEqual([]);
    expect(!over && board.claimableDraw() !== null).toBe(game.canClaimDraw);
    expect(resultAfter(board, game.action as Action)).toEqual(game.result);
  });
});

describe("castling", () => {
  it.each(["w", "b"])("is only the king's two-square move or king takes rook (%s)", (turn) => {
    const start = `r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R ${turn} KQkq - 0 1`;
    const king = turn === "w" ? "e1" : "e8";
    const accepted: string[] = [];
    for (const file of "abcdefgh") {
      for (const rank of "12345678") {
        const played = Board.start(start).play(`${king}${file}${rank}`);
        if (played) accepted.push(`${file}${rank}:${played.slice(2)}`);
      }
    }
    const r = king[1];
    expect(accepted).toEqual(["a:c", "c:c", "d:d", "f:f", "g:g", "h:g"].map((m) => m.replace(/\w/g, `$&${r}`)));
  });
});

describe("clocks.json", () => {
  // An online clock starts with the game and never pauses.
  const isOnline = ({ steps }: (typeof clocks.cases)[number]) =>
    steps[0]!.do === "start" && steps.every((step) => step.do !== "pause");
  const player = (playerId: string): Player => ({ playerId, name: "Quiet Rook", avatar: "fox" });

  it("only pauses and free first moves are left out", () => {
    const leftOut = clocks.cases.filter((c) => !isOnline(c));
    expect(leftOut.every(({ steps }) => steps[0]!.do !== "start" || steps.some((s) => s.do === "pause"))).toBe(true);
    expect(clocks.cases.length - leftOut.length).toBeGreaterThanOrEqual(8);
  });

  it.each(clocks.cases.filter(isOnline))("$name", ({ initial, increment, steps }) => {
    const board = Board.start();
    const time = { initialMs: initial, incrementMs: increment };
    const match = openMatch("ABCDEFGH", "request-1", time, "white", player("a"), 0);
    takeSeat(match, "black", player("b"), 0);
    match.seats.white!.awaySince = match.seats.black!.awaySince = null;
    const quietMoves = ["g1f3", "g8f6", "f3g1", "f6g8"];
    for (const [index, step] of steps.entries()) {
      settleClock(match, board, step.at);
      if (step.do === "start") startIfBothHere(match, step.at);
      if (step.do === "move") {
        const side = turnOf(match);
        const ply = match.moves.length;
        const move = { id: `command-${index}`, c: "move", ply, uci: quietMoves[ply % 4]! } as const;
        expect(runCommand(match, board, side, move, step.at)).toBe(step.timeUp ? "game_over" : null);
      }
      const running = match.turnStartedAt === null ? null : turnOf(match);
      const left = { ...match.left };
      if (running) left[running] -= Math.max(0, step.at - match.turnStartedAt!);
      const timeUp = match.result ? (match.result.winner === "white" ? "black" : "white") : null;
      const { at: _at, do: _do, ...expected } = step;
      expect({ ...left, running, timeUp }, `step ${index}`).toEqual(expected);
    }
  });
});
