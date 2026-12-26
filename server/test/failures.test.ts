import { runDurableObjectAlarm, runInDurableObject } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import {
  SIDES,
  describe as tell,
  openMatch,
  rememberedOutcome,
  runCommand,
  settleClock,
  startIfBothHere,
  takeSeat,
} from "../src/match";
import type { Player as Seated } from "../src/match";
import type { Command } from "../src/protocol";
import { Board } from "../src/rules";
import type { Side } from "../src/rules";
import { Player, env, eventually, gameStub, http, isErased, listedGames, loseOnce, startGame } from "./helpers";
import { stopTime, stored } from "./helpers";
import type { Pair } from "./helpers";

beforeEach(() => void stopTime());

const erase = (player: Player) => player.call("DELETE", "/v1/me");

/** A finished game whose players both want a rematch, but making it failed. */
async function halfMadeRematch(what: "call" | "answer"): Promise<Pair & { next: string }> {
  const pair = await startGame();
  await pair.white.send("resign");
  await loseOnce(gameStub(pair.gameId), "GAMES", "openRematch", what);
  await pair.white.send("offerRematch");
  await pair.black.send("offerRematch");
  const listed = await eventually(
    async () => {
      const games = await listedGames(pair.players.black);
      const failed = await runInDurableObject(gameStub(pair.gameId), (game) => {
        return (game as unknown as { rematching: unknown }).rematching === null;
      });
      return failed && games.length === 2 && games;
    },
    () => "The rematch was not begun",
  );
  expect(pair.white.state.rematch.gameId).toBeNull();
  return { ...pair, next: listed[1]! };
}

describe.each(["call", "answer"] as const)("when the %s is lost", (what) => {
  it("a rematch is made by the alarm, and only one", async () => {
    const pair = await halfMadeRematch(what);
    await runDurableObjectAlarm(gameStub(pair.gameId));
    expect((await pair.white.until((s) => s.rematch.gameId !== null)).rematch.gameId).toBe(pair.next);
    for (const player of [pair.players.white, pair.players.black]) {
      expect(await listedGames(player)).toEqual([pair.gameId, pair.next]);
    }
  });

  it("a deletion takes a half-made rematch apart, also from the other player's list", async () => {
    const pair = await halfMadeRematch(what);
    expect((await erase(pair.players.white)).status).toBe(200);
    expect(await stored()).not.toContain(pair.players.white.playerId);
    expect(await isErased(pair.next)).toBe(true);
    expect(await listedGames(pair.players.black)).toEqual([pair.gameId]);
  });

  it("making and joining a game can be repeated", async () => {
    const [creator, friend] = [await Player.create(), await Player.create()];
    await loseOnce(env.PLAYERS.getByName(creator.playerId), "GAMES", "open", what);
    await loseOnce(env.PLAYERS.getByName(friend.playerId), "GAMES", "join", what);
    const time = { initialMs: 60_000, incrementMs: 0 };
    const create = () => creator.call("POST", "/v1/games", { id: "request-1", time, side: "random" });
    expect((await create()).status).toBe(503);
    expect((await create()).status).toBe(201);
    const [code, ...more] = await listedGames(creator);
    expect(more).toEqual([]);
    expect((await friend.join(code!)).status).toBe(503);
    expect((await friend.join(code!)).status).toBe(200);
    await erase(friend);
    expect(await stored()).not.toContain(friend.playerId);
  });

  it("a deletion is finished by the alarm", async () => {
    const { players } = await startGame();
    const stub = env.PLAYERS.getByName(players.white.playerId);
    await loseOnce(stub, "GAMES", "forget", what);
    expect((await erase(players.white)).status).toBe(503);
    await runDurableObjectAlarm(stub);
    expect(await stored()).not.toContain(players.white.playerId);
  });

  it("a cancelled game is erased by the alarm, and is gone at once", async () => {
    const [creator, friend] = [await Player.create(), await Player.create()];
    const code = await creator.invite();
    await friend.join(code);
    await loseOnce(gameStub(code), "PLAYERS", "removeGame", what);
    expect((await creator.call("DELETE", `/v1/games/${code}`)).status).toBe(503);
    expect((await friend.join(code)).status).toBe(404);
    await runDurableObjectAlarm(gameStub(code));
    expect(await isErased(code)).toBe(true);
    expect([...(await listedGames(creator)), ...(await listedGames(friend))]).toEqual([]);
  });
});

it("a rematch that was made unnoticed does not keep a player whose deletion has just begun", async () => {
  const pair = await halfMadeRematch("answer");
  expect(await isErased(pair.next)).toBe(false);
  await runInDurableObject(env.PLAYERS.getByName(pair.players.white.playerId), (player) => {
    (player as unknown as { guest: { deleting: boolean } }).guest.deleting = true;
  });
  await runDurableObjectAlarm(gameStub(pair.gameId));
  expect(await isErased(pair.next)).toBe(true);
});

it("both players delete everything at the same time, in two ways, in every kind of game", async () => {
  const { gameId, players } = await startGame();
  const { white, black } = players;
  const [open, starting] = [await white.invite(), await black.invite()];
  await white.join(starting);
  const withCode = ({ deletionCode }: Player) =>
    http("/v1/delete", { method: "POST", body: JSON.stringify({ deletionCode }) });
  await Promise.all([erase(white), withCode(white), withCode(black), erase(black), black.join(open)]);
  const text = await stored();
  for (const gone of [white.playerId, black.playerId, gameId, open, starting]) expect(text).not.toContain(gone);
});

it("repeated commands change nothing, whatever happens in between", () => {
  let seed = 5;
  const random = (below: number) => (seed = (seed * 48271) % 2147483647) % below;
  const player = (playerId: string): Seated => ({ playerId, name: "Quiet Rook", avatar: "fox" });
  const plain = ["offerDraw", "acceptDraw", "declineDraw", "claimDraw", "claimAbandoned"] as const;
  const late = ["resign", "offerRematch", "declineRematch"] as const;
  const moves = ["g1f3", "g8f6", "f3g1", "f6g8", "e2e4", "e7e5"];
  const start = () => {
    const time = { initialMs: 60_000, incrementMs: 1_000 };
    const match = openMatch("ABCDEFGH", "request-1", time, "white", player("a"), 0);
    takeSeat(match, "black", player("b"), 0);
    match.seats.white!.awaySince = match.seats.black!.awaySince = null;
    startIfBothHere(match, 0);
    return { match, board: Board.start() };
  };
  const ends = new Set<string>();
  for (let round = 0; round < 300; round++) {
    const [once, often] = [start(), start()];
    const sent: [Side, Command][] = [];
    let now = 0;
    const run = ({ match, board }: typeof once, [side, command]: [Side, Command]) => {
      settleClock(match, board, now);
      const known = rememberedOutcome(match, side, command.id);
      return known === undefined ? runCommand(match, board, side, command, now) : known;
    };
    for (let i = 0; i < 40; i++) {
      now += random(4_000);
      const id = `command-${i}`;
      const ply = Math.max(0, once.match.moves.length + random(3) - 1);
      const choices = i > 25 ? [...plain, ...late] : plain;
      const command: Command = random(3)
        ? { id, c: "move", ply, uci: moves[random(moves.length)]! }
        : { id, c: choices[random(choices.length)]! };
      sent.push([SIDES[random(2)]!, command]);
      expect(run(often, sent[i]!)).toBe(run(once, sent[i]!));
      for (let again = 0; again < 2; again++) run(often, sent[random(sent.length)]!);
      for (const side of SIDES) {
        expect(tell(often.match, often.board, side, 0, now)).toEqual(tell(once.match, once.board, side, 0, now));
      }
    }
    ends.add(once.match.result?.end ?? "none");
  }
  expect([...ends]).toEqual(expect.arrayContaining(["timeout", "agreement", "resignation"]));
});
