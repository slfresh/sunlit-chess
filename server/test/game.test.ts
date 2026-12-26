import { evictDurableObject, runDurableObjectAlarm, runInDurableObject } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import type { GameDO } from "../src/game";
import { CLAIM_AFTER, DAY, MINUTE, SECOND, SILENT_AFTER } from "../src/protocol";
import { Player, gameStub, pass, play, startGame, stopTime, stored } from "./helpers";

beforeEach(() => void stopTime());

const FOOLS_MATE = "f2f3 e7e5 g2g4 d8h4";
const KNIGHTS = "g1f3 g8f6 f3g1 f6g8";

describe("a whole game", () => {
  it("ends in checkmate, and both players see every move", async () => {
    const pair = await startGame();
    await play(pair, FOOLS_MATE);
    for (const live of [pair.white, pair.black]) {
      const state = await live.until((s) => s.status === "finished");
      expect(state.result).toEqual({ winner: "black", end: "checkmate" });
      expect(live.states.flatMap((s) => s.moves)).toEqual(FOOLS_MATE.split(" "));
      expect(state.clock.running).toBeNull();
    }
    expect(await pair.white.move(4, "e1f2")).toBe("game_over");
  });

  it("castles, takes en passant and promotes; castling may be written as king takes rook", async () => {
    const pair = await startGame();
    await play(pair, "g1f3 b8c6 g2g3 b7b6 f1g2 c8b7 e1h1 d7d5 a2a4 d8d6 a4a5 e8a8");
    await play(pair, "a5a6 d5d4 a6b7 c8b8 c2c4 d4c3 h2h3 c3b2 h3h4 b2a1n", 12);
    const { moves } = await pair.black.until(() => pair.black.state.version >= pair.white.state.version);
    expect(moves).toEqual(["b2a1n"]);
    const fresh = await pair.players.white.connect(pair.gameId);
    expect(fresh.state.moves[6]).toBe("e1g1");
    expect(fresh.state.moves[11]).toBe("e8c8");
  });

  it("refuses what is not allowed and changes nothing", async () => {
    const pair = await startGame();
    expect(await pair.black.move(0, "e2e4")).toBe("not_your_turn");
    expect(await pair.white.move(0, "e2e5")).toBe("illegal_move");
    expect(await pair.white.move(0, "e1g1")).toBe("illegal_move");
    expect(await pair.black.move(1, "e7e5")).toBe("out_of_order");
    expect(await pair.white.send("acceptDraw")).toBe("no_offer");
    expect(await pair.white.send("claimDraw")).toBe("no_claim");
    expect(await pair.white.send("claimAbandoned")).toBe("no_claim");
    expect(await pair.white.send("offerRematch")).toBe("not_finished");
    await play(pair, "e2e4 e7e5");
    expect(await pair.white.move(0, "d2d4")).toBe("stale");
    expect((await pair.white.until((s) => s.fromPly === 1)).moves).toEqual(["e7e5"]);
  });

  it("needs a piece for a pawn on the last rank", async () => {
    const pair = await startGame();
    await play(pair, "a2a4 b7b5 a4b5 a7a6 b5a6 c8b7 a6b7 h7h6");
    expect(await pair.white.move(8, "b7a8")).toBe("illegal_move");
    expect(await pair.white.move(8, "b7a8q")).toBe("ack");
  });

  it("can be resigned, once", async () => {
    const pair = await startGame();
    expect(await pair.black.send("resign")).toBe("ack");
    expect(await pair.white.send("resign")).toBe("game_over");
    const { result } = await pair.white.until((s) => s.status === "finished");
    expect(result).toEqual({ winner: "white", end: "resignation" });
  });
});

describe("clocks", () => {
  it("start when both are connected, take off the time used, and add the increment", async () => {
    const [creator, friend] = [await Player.create(), await Player.create()];
    const gameId = await creator.invite({ initialMs: 60_000, incrementMs: 2_000 }, "white");
    await friend.join(gameId);
    const black = await friend.connect(gameId);
    expect(black.state.status).toBe("starting");
    pass(10 * MINUTE);
    await black.send("sync", { ply: 0 });
    const white = await creator.connect(gameId);
    expect(white.state).toMatchObject({ status: "playing", clock: { white: 60_000, black: 60_000, running: "white" } });
    pass(5 * SECOND);
    await white.move(0, "e2e4");
    expect(white.state.clock).toEqual({ white: 57_000, black: 60_000, running: "black" });
    pass(1 * SECOND);
    await black.move(1, "e7e5");
    expect(black.state.clock).toEqual({ white: 57_000, black: 61_000, running: "white" });
  });

  it.each([
    [59_999, "ack"],
    [60_000, "game_over"],
    [60_001, "game_over"],
  ])("a move after %i of 60,000 ms gets %s, without any alarm", async (used, answer) => {
    const pair = await startGame({ initialMs: 60_000, incrementMs: 5_000 });
    pass(used);
    expect(await pair.white.move(0, "e2e4")).toBe(answer);
    const { result, moves, clock } = pair.white.state;
    expect(result).toEqual(answer === "ack" ? null : { winner: "black", end: "timeout" });
    expect(moves).toEqual(answer === "ack" ? ["e2e4"] : []);
    expect(clock.white).toBe(answer === "ack" ? 5_001 : 0);
  });

  it("a late alarm ends the game for both", async () => {
    const pair = await startGame({ initialMs: 60_000, incrementMs: 0 });
    pass(3 * MINUTE);
    expect(await runDurableObjectAlarm(gameStub(pair.gameId))).toBe(true);
    // Both have been silent for three minutes as well, so the server let the connections go.
    const back = await pair.players.black.connect(pair.gameId);
    expect(back.state.result).toEqual({ winner: "black", end: "timeout" });
  });

  it("an early alarm changes nothing and is set again", async () => {
    const pair = await startGame();
    pass(SECOND);
    expect(await runDurableObjectAlarm(gameStub(pair.gameId))).toBe(true);
    await runInDurableObject(gameStub(pair.gameId), async (_, state) => {
      expect(await state.storage.getAlarm()).not.toBeNull();
    });
    expect(await pair.white.move(0, "e2e4")).toBe("ack");
  });

  it("resigning after the time ran out is still a loss on time", async () => {
    const pair = await startGame({ initialMs: 60_000, incrementMs: 0 });
    pass(61 * SECOND);
    expect(await pair.black.send("resign")).toBe("game_over");
    expect(pair.black.state.result).toEqual({ winner: "black", end: "timeout" });
  });

  it("is a draw when the other side could never give mate", async () => {
    const pair = await startGame({ initialMs: 60_000, incrementMs: 0 });
    await runInDurableObject(gameStub(pair.gameId), (game: GameDO) => bareKing(game));
    pass(61 * SECOND);
    expect(await pair.black.send("sync", { ply: 0 })).toBe("ack");
    expect(pair.black.state.result).toEqual({ winner: null, end: "timeoutDraw" });
  });
});

/** Swaps in a board where Black has only a king; getting there by play would take a hundred moves. */
async function bareKing(game: GameDO): Promise<void> {
  const { Board } = await import("../src/rules");
  (game as unknown as { replayed: unknown }).replayed = Board.start("4k3/8/8/8/8/8/4P3/4K3 w - - 0 1");
}

describe("repeated and lost commands", () => {
  it("answers the same id the same way and plays the move once", async () => {
    const pair = await startGame();
    expect(await pair.white.move(0, "g1f3", "command-1")).toBe("ack");
    expect(await pair.white.move(0, "g1f3", "command-1")).toBe("ack");
    // Ids belong to one player: Black's own command with this id is judged by itself.
    expect(await pair.black.move(0, "e7e5", "command-1")).toBe("stale");
    await play(pair, "g8f6 f3g1 f6g8", 1);
    // The position is the same again, but the old command is not a new move.
    expect(await pair.white.move(0, "g1f3", "command-1")).toBe("ack");
    expect(pair.white.state.clock.running).toBe("white");
    const fresh = await pair.players.black.connect(pair.gameId);
    expect(fresh.state.moves).toEqual(KNIGHTS.split(" "));
  });

  it("a refused command stays refused, even when it would fit later", async () => {
    const pair = await startGame();
    expect(await pair.black.move(1, "e7e5", "too-early")).toBe("out_of_order");
    await play(pair, "e2e4");
    expect(await pair.black.move(1, "e7e5", "too-early")).toBe("out_of_order");
    expect(await pair.black.move(1, "e7e5", "in-time-now")).toBe("ack");
  });

  it("acknowledges a move already on the board after its id was forgotten", async () => {
    const pair = await startGame();
    await pair.white.move(0, "e2e4", "long-ago-1");
    for (let i = 0; i < 70; i++) {
      expect(await pair.white.send("claimDraw")).toBe("no_claim");
      pass(SECOND);
    }
    expect(await pair.white.move(0, "e2e4", "long-ago-1")).toBe("ack");
    expect(await pair.white.send("claimDraw", {}, "long-ago-1")).toBe("ack");
  });

  it("knows a castling move again in either spelling", async () => {
    const pair = await startGame();
    await play(pair, "g1f3 b8c6 g2g3 b7b6 f1g2 c8b7 e1h1");
    expect(await pair.white.move(6, "e1h1")).toBe("ack");
    expect(await pair.white.move(6, "e1g1")).toBe("ack");
    expect(await pair.white.move(6, "e1f1")).toBe("stale");
  });

  it("a second offer with the same id is not a second offer", async () => {
    const pair = await startGame();
    await pair.white.send("offerDraw", {}, "draw-offer-1");
    await pair.black.until((s) => s.drawOffer === "white");
    await pair.black.send("declineDraw");
    expect(await pair.white.send("offerDraw", {}, "draw-offer-1")).toBe("ack");
    expect(pair.white.state.drawOffer).toBeNull();
  });
});

describe("connections", () => {
  it("resumes from the last known move", async () => {
    const pair = await startGame();
    await play(pair, "e2e4 e7e5 g1f3");
    pair.black.socket.close();
    await pair.white.until((s) => s.away.black !== null);
    const back = await pair.players.black.connect(pair.gameId, 1);
    expect(back.state).toMatchObject({ fromPly: 1, moves: ["e7e5", "g1f3"], away: { white: null, black: null } });
    await pair.white.until((s) => s.away.black === null);
    expect(await back.move(3, "b8c6")).toBe("ack");
  });

  it("goes on after hibernation, with the same connections", async () => {
    const pair = await startGame();
    await play(pair, KNIGHTS);
    pass(7 * SECOND);
    await evictDurableObject(gameStub(pair.gameId));
    expect(await pair.white.move(4, "g1f3")).toBe("ack");
    expect(pair.white.state.clock.white).toBe(300_000 + 3 * 2_000 - 7_000);
    await evictDurableObject(gameStub(pair.gameId));
    await play(pair, "g8f6 f3g1 f6g8", 5);
    // The third time the first position is there: the count has survived too.
    await pair.black.until((s) => s.canClaimDraw);
    await evictDurableObject(gameStub(pair.gameId));
    expect(await pair.black.send("claimDraw")).toBe("ack");
    expect((await pair.white.until((s) => s.status === "finished")).result).toEqual({ winner: null, end: "threefold" });
  });

  it("remembers commands across a restart that also cut the connections", async () => {
    const pair = await startGame();
    await pair.white.move(0, "e2e4", "before-restart");
    await evictDurableObject(gameStub(pair.gameId), { webSockets: "close" });
    const white = await pair.players.white.connect(pair.gameId, 1);
    expect(await white.move(0, "e2e4", "before-restart")).toBe("ack");
    expect(white.state.away.black).not.toBeNull();
  });

  it("a second connection of the same player replaces the first", async () => {
    const pair = await startGame();
    const second = await pair.players.white.connect(pair.gameId);
    expect(await pair.white.untilClosed()).toBe(4000);
    expect(await second.move(0, "e2e4")).toBe("ack");
    expect((await pair.black.until((s) => s.moves.length === 1)).away.white).toBeNull();
  });

  it("notices a phone that silently disappeared, and only that one", async () => {
    const pair = await startGame();
    const silentSince = Date.now();
    pass(SILENT_AFTER - 1);
    await pair.white.send("sync", { ply: 0 });
    expect(pair.white.state.away.black).toBeNull();
    pass(1);
    await runDurableObjectAlarm(gameStub(pair.gameId));
    expect((await pair.white.until((s) => s.away.black !== null)).away).toEqual({ white: null, black: silentSince });
    expect(await pair.black.untilClosed()).toBe(4001);
  });

  it("answers pings without waking up, and they count as being there", async () => {
    const pair = await startGame();
    pair.black.socket.send("ping");
    await pair.black.untilReceived("pong");
    // The runtime notes the real time of a ping. Read the note as if it had been made just now.
    pass(SILENT_AFTER + 5 * SECOND);
    await runInDurableObject(gameStub(pair.gameId), (game: GameDO, state) => {
      const pinged = (socket: WebSocket) => (state.getWebSocketAutoResponseTimestamp(socket) ? Date.now() : 0);
      (game as unknown as { lastPing: unknown }).lastPing = pinged;
    });
    await pair.black.send("sync", { ply: 0 });
    expect(pair.black.state.away.black).toBeNull();
    expect(pair.black.state.away.white).not.toBeNull();
  });

  it("an opponent gone for 60 seconds can be claimed against, not earlier", async () => {
    const pair = await startGame();
    pair.white.socket.close();
    await pair.black.until((s) => s.away.white !== null);
    pass(CLAIM_AFTER - 1);
    expect(await pair.black.send("claimAbandoned")).toBe("no_claim");
    pass(1);
    expect(await pair.black.send("claimAbandoned")).toBe("ack");
    expect(pair.black.state.result).toEqual({ winner: "black", end: "abandoned" });
  });

  it("an opponent who came back cannot be claimed against", async () => {
    const pair = await startGame();
    pair.white.socket.close();
    await pair.black.until((s) => s.away.white !== null);
    pass(CLAIM_AFTER + SECOND);
    await pair.black.send("sync", { ply: 0 });
    await pair.players.white.connect(pair.gameId);
    expect(await pair.black.send("claimAbandoned")).toBe("no_claim");
  });

  it("refuses strangers", async () => {
    const pair = await startGame();
    const stranger = await Player.create();
    await expect(stranger.connect(pair.gameId)).rejects.toThrow("404");
    const response = await gameStub(pair.gameId).fetch("https://game/", { headers: { upgrade: "websocket" } });
    expect(response.status).toBe(404);
  });

  it("closes floods and messages that are too long or not text", async () => {
    const pair = await startGame();
    pair.white.socket.send("x".repeat(513));
    expect(await pair.white.untilClosed()).toBe(1009);
    pair.black.socket.send(new Uint8Array([1, 2, 3]));
    expect(await pair.black.untilClosed()).toBe(1003);
    const white = await pair.players.white.connect(pair.gameId);
    for (let i = 0; i < 30; i++) white.socket.send("{}");
    expect(await white.untilClosed()).toBe(4008);
    expect(white.received.filter((m) => m.includes("bad_message")).length).toBeLessThanOrEqual(20);
  });

  it.each([
    "nonsense",
    "[]",
    "null",
    '{"t":"cmd","id":"short","c":"resign"}',
    '{"t":"cmd","id":"12345678","c":"explode"}',
    '{"t":"cmd","id":"12345678","c":"move","ply":0,"uci":"P@e4"}',
    '{"t":"cmd","id":"12345678","c":"move","ply":0.5,"uci":"e2e4"}',
    '{"t":"cmd","id":"12345678","c":"move","ply":"0","uci":"e2e4"}',
    '{"t":"cmd","id":"12345678","c":"constructor"}',
  ])("answers %s with an error and carries on", async (text) => {
    const pair = await startGame();
    pair.white.socket.send(text);
    await pair.white.untilReceived('{"t":"error","error":"bad_message"}');
    expect(await pair.white.move(0, "e2e4")).toBe("ack");
  });
});

describe("draws", () => {
  it("by agreement", async () => {
    const pair = await startGame();
    expect(await pair.white.send("offerDraw")).toBe("ack");
    await pair.black.until((s) => s.drawOffer === "white");
    expect(await pair.white.send("acceptDraw")).toBe("no_offer");
    expect(await pair.black.send("acceptDraw")).toBe("ack");
    expect((await pair.white.until((s) => s.status === "finished")).result).toEqual({ winner: null, end: "agreement" });
  });

  it("by offering at the same time", async () => {
    const pair = await startGame();
    await pair.white.send("offerDraw");
    await pair.black.send("offerDraw");
    expect(pair.black.state.result).toEqual({ winner: null, end: "agreement" });
  });

  it("an offer ends when it is declined or when the other side moves, and comes at most once a move", async () => {
    const pair = await startGame();
    await pair.white.send("offerDraw");
    await play(pair, "e2e4");
    expect((await pair.black.until((s) => s.moves.length > 0)).drawOffer).toBe("white");
    await play(pair, "e7e5", 1);
    expect((await pair.white.until((s) => s.fromPly === 1)).drawOffer).toBeNull();
    expect(await pair.black.send("acceptDraw")).toBe("no_offer");
    expect(await pair.white.send("offerDraw")).toBe("ack");
    expect(await pair.black.send("declineDraw")).toBe("ack");
    expect(await pair.white.send("offerDraw")).toBe("offer_too_soon");
    await play(pair, "g1f3", 2);
    expect(await pair.white.send("offerDraw")).toBe("ack");
  });

  it("fivefold repetition ends the game by itself", async () => {
    const pair = await startGame();
    for (let round = 0; round < 4; round++) {
      await play(pair, KNIGHTS, round * 4);
      pass(10 * SECOND);
    }
    expect((await pair.white.until((s) => s.status === "finished")).result).toEqual({ winner: null, end: "fivefold" });
  });
});

describe("rematch", () => {
  it("starts a new game with colours swapped, for these two only", async () => {
    const pair = await startGame({ initialMs: 180_000, incrementMs: 1_000 });
    await pair.white.send("resign");
    expect(await pair.black.send("offerRematch")).toBe("ack");
    await pair.white.until((s) => s.rematch.offer === "black");
    expect(await pair.white.send("offerRematch")).toBe("ack");
    const next = (await pair.white.until((s) => s.rematch.gameId !== null)).rematch.gameId!;
    expect((await pair.black.until((s) => s.rematch.gameId !== null)).rematch.gameId).toBe(next);
    expect(next).not.toBe(pair.gameId);

    const black = await pair.players.white.connect(next);
    const white = await pair.players.black.connect(next);
    expect(white.state).toMatchObject({ you: "white", status: "playing", time: { initialMs: 180_000 }, moves: [] });
    expect(black.state).toMatchObject({ you: "black", players: { white: { name: "Swift Knight" } } });
    expect(await white.move(0, "e2e4")).toBe("ack");
    expect((await (await Player.create()).join(next)).status).toBe(409);
  });

  it("can be declined and offered again", async () => {
    const pair = await startGame();
    await pair.white.send("resign");
    expect(await pair.black.send("declineRematch")).toBe("no_offer");
    await pair.white.send("offerRematch");
    expect(await pair.black.send("declineRematch")).toBe("ack");
    expect(pair.black.state.rematch).toEqual({ offer: null, gameId: null });
    expect(await pair.black.send("offerRematch")).toBe("ack");
    expect(pair.black.state.rematch).toEqual({ offer: "black", gameId: null });
  });

  it("is finished by the alarm if the server stopped half-way", async () => {
    const pair = await startGame();
    await pair.white.send("resign");
    await runInDurableObject(gameStub(pair.gameId), (game: GameDO) => {
      const { match } = game as unknown as { match: { rematch: object } };
      match.rematch = { offer: "white", gameId: "ABCDEFGH", ready: false };
    });
    await runDurableObjectAlarm(gameStub(pair.gameId));
    expect((await pair.white.until((s) => s.rematch.gameId !== null)).rematch.gameId).toBe("ABCDEFGH");
    expect((await pair.players.white.connect("ABCDEFGH")).state.you).toBe("black");
  });
});

describe("erasing", () => {
  it("removes a finished game after 30 days, also from the players' lists", async () => {
    const pair = await startGame();
    await pair.white.send("resign");
    pass(30 * DAY - 1);
    await runDurableObjectAlarm(gameStub(pair.gameId));
    expect((await pair.players.white.connect(pair.gameId)).state.status).toBe("finished");
    expect(await stored()).toContain(pair.gameId);
    pass(1);
    await expect(pair.players.white.connect(pair.gameId)).rejects.toThrow("404");
    await runDurableObjectAlarm(gameStub(pair.gameId));
    expect(await stored()).not.toContain(pair.gameId);
  });
});
