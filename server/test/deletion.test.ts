import { runDurableObjectAlarm, runInDurableObject } from "cloudflare:test";
import { beforeEach, describe, expect, it } from "vitest";
import type { GameDO } from "../src/game";
import type { PlayerDO } from "../src/player";
import type { Env } from "../src/env";
import { DAY } from "../src/protocol";
import { Player, env, eventually, gameStub, http, pass, play, startGame, stopTime, stored } from "./helpers";
import type { Pair } from "./helpers";

beforeEach(() => void stopTime());

const erase = (player: Player) => player.call("DELETE", "/v1/me");

/** Fails if anything that belongs to the player is stored anywhere. First make sure the search can find it. */
async function expectNoTraceOf(player: Player): Promise<void> {
  const text = await stored();
  expect(text).not.toContain(player.playerId);
  expect(text).not.toContain(player.secret);
}

/** Makes one object's calls of `method` on games reach the game, but only once `release` is called. */
async function slowGames(
  stub: DurableObjectStub<GameDO> | DurableObjectStub<PlayerDO>,
  method: "join" | "openRematch",
) {
  let release = () => {};
  let arrived = () => {};
  const released = new Promise<void>((resolve) => (release = resolve));
  const reached = new Promise<void>((resolve) => (arrived = resolve));
  await runInDurableObject(stub, (object) => {
    const getByName = (name: string) => {
      const game = env.GAMES.getByName(name) as unknown as Record<string, (...args: unknown[]) => Promise<unknown>>;
      const slow = async (...args: unknown[]) => {
        arrived();
        await released;
        return game[method]!(...args);
      };
      const direct = (key: string) => (...args: unknown[]) => game[key]!(...args);
      return new Proxy(game, { get: (_, key: string) => (key === method ? slow : direct(key)) });
    };
    (object as unknown as { env: Env }).env = { ...env, GAMES: { getByName } as unknown as Env["GAMES"] };
  });
  return { release: () => release(), reached };
}

async function finishedGame(): Promise<Pair> {
  const pair = await startGame();
  await play(pair, "f2f3 e7e5 g2g4 d8h4");
  return pair;
}

describe("deleting my online data", () => {
  it("leaves the opponent the finished game without name, avatar or id", async () => {
    const pair = await finishedGame();
    const { white, black } = pair.players;
    expect((await stored()).split(white.playerId).length - 1).toBeGreaterThanOrEqual(2);

    expect((await erase(white)).status).toBe(200);
    await expectNoTraceOf(white);
    expect(await pair.white.untilClosed()).toBe(4004);
    const state = await pair.black.until((s) => s.players.white!.name === null);
    expect(state.players.white).toEqual({ name: null, avatar: null });
    expect(state.result).toEqual({ winner: "black", end: "checkmate" });
    expect((await black.connect(pair.gameId)).state.moves).toHaveLength(4);
    expect(await pair.black.untilClosed()).toBe(4000);
  });

  it("the secret stops working, and asking again says it is gone", async () => {
    const pair = await finishedGame();
    const { white } = pair.players;
    await erase(white);
    expect((await erase(white)).status).toBe(401);
    expect((await white.join("ABCDEFGH")).status).toBe(401);
    await expect(white.connect(pair.gameId)).rejects.toThrow("401");
  });

  it("ends a running game, which the opponent wins", async () => {
    const pair = await startGame();
    await play(pair, "e2e4");
    await erase(pair.players.black);
    const state = await pair.white.until((s) => s.status === "finished");
    expect(state.result).toEqual({ winner: "white", end: "abandoned" });
    expect(await pair.white.send("offerRematch")).toBe("opponent_gone");
    await expectNoTraceOf(pair.players.black);
  });

  it("erases invites and games that have not started", async () => {
    const [creator, friend] = [await Player.create(), await Player.create()];
    const [open, joined] = [await creator.invite(), await creator.invite()];
    await friend.join(joined);
    await erase(creator);
    await expectNoTraceOf(creator);
    const text = await stored();
    expect(text).not.toContain(open);
    expect(text).not.toContain(joined);
    expect((await friend.join(open)).status).toBe(404);
  });

  it("erases the game when both players are gone", async () => {
    const pair = await finishedGame();
    await erase(pair.players.white);
    expect(await stored()).toContain(pair.gameId);
    await erase(pair.players.black);
    const text = await stored();
    expect(text).not.toContain(pair.gameId);
    await expectNoTraceOf(pair.players.black);
  });

  it("works on the web page with the deletion code alone, in any spelling", async () => {
    const pair = await finishedGame();
    const { white } = pair.players;
    const send = (code: string) =>
      http("/delete", {
        method: "POST",
        headers: { "content-type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({ code }).toString(),
      });
    expect((await send("AAAA-BBBB-CCCC-DDDD")).status).toBe(404);
    const done = await send(` ${white.deletionCode.toLowerCase().replaceAll("-", " ")}`);
    expect(await done.text()).toContain("Your online data is deleted");
    await expectNoTraceOf(white);
    expect((await send(white.deletionCode)).status).toBe(404);
  });

  it("happens by itself after 12 months without friend games", async () => {
    const pair = await finishedGame();
    const { white, black } = pair.players;
    const alarm = (player: Player) => runDurableObjectAlarm(env.PLAYERS.getByName(player.playerId));
    pass(200 * DAY);
    expect((await white.call("PUT", "/v1/me", { name: "Quiet Rook", avatar: "fox" })).status).toBe(200);
    pass(165 * DAY);
    // Both alarms may ring: only the player who stayed away is erased.
    await alarm(white);
    await alarm(black);
    await expectNoTraceOf(black);
    expect((await white.call("GET", "/v1/invites/AAAAAAAA")).status).toBe(404);
    pass(366 * DAY);
    await alarm(white);
    await expectNoTraceOf(white);
    expect((await white.call("GET", "/v1/invites/AAAAAAAA")).status).toBe(401);
  });

  it("works through the API with the deletion code", async () => {
    const guest = await Player.create();
    const body = JSON.stringify({ deletionCode: guest.deletionCode });
    const send = () => http("/v1/delete", { method: "POST", body });
    expect((await send()).status).toBe(200);
    await expectNoTraceOf(guest);
  });

  it("waits for a join that is under way, and then undoes it", async () => {
    const [creator, friend] = [await Player.create(), await Player.create()];
    const code = await creator.invite();
    const slow = await slowGames(env.PLAYERS.getByName(friend.playerId), "join");
    const joining = friend.join(code);
    await slow.reached;
    const erasing = erase(friend);
    await eventually(async () => (await friend.join("ABCDEFGH")).status === 401, () => "Deletion has not begun");
    // Time enough for a deletion that does not wait to run to its end.
    await new Promise((resolve) => setTimeout(resolve, 150));
    slow.release();
    expect((await joining).status).toBe(200);
    expect((await erasing).status).toBe(200);
    await expectNoTraceOf(friend);
  });

  it("waits for a rematch that is being made, and then leaves it too", async () => {
    const pair = await finishedGame();
    const { white } = pair.players;
    const slow = await slowGames(gameStub(pair.gameId), "openRematch");
    await pair.white.send("offerRematch");
    await pair.black.send("offerRematch");
    await slow.reached;
    const erasing = erase(white);
    await eventually(async () => (await white.join("ABCDEFGH")).status === 401, () => "Deletion has not begun");
    // Time enough for a deletion that does not wait to run to its end.
    await new Promise((resolve) => setTimeout(resolve, 150));
    slow.release();
    expect((await erasing).status).toBe(200);
    await expectNoTraceOf(white);
  });

  it("finishes by itself if it was interrupted", async () => {
    const pair = await finishedGame();
    const { white } = pair.players;
    const stub = env.PLAYERS.getByName(white.playerId);
    await runInDurableObject(stub, async (player, state) => {
      const { guest } = player as unknown as { guest: { deleting: boolean } };
      guest.deleting = true;
      await state.storage.setAlarm(Date.now() + 60_000);
    });
    expect((await white.join("ABCDEFGH")).status).toBe(401);
    expect(await runDurableObjectAlarm(stub)).toBe(true);
    await expectNoTraceOf(white);
  });
});

describe("what players learn about each other", () => {
  it("never includes an id, a secret or a deletion code", async () => {
    const [creator, friend] = [await Player.create("Quiet Rook"), await Player.create("Bold Rook")];
    const code = await creator.invite();
    const seen: string[] = [await (await friend.call("GET", `/v1/invites/${code}`)).text()];
    seen.push(await (await friend.join(code)).text());
    const pair = { gameId: code, white: await creator.connect(code), black: await friend.connect(code) };
    await play({ ...pair, players: { white: creator, black: friend } }, "f2f3 e7e5 g2g4 d8h4");
    await pair.white.send("offerRematch");
    await pair.black.send("offerRematch");
    await pair.black.until((s) => s.rematch.gameId !== null);
    seen.push(...pair.white.received, ...pair.black.received);
    const text = seen.join("\n");
    expect(text).toContain("Bold Rook");
    for (const { playerId, secret, deletionCode } of [creator, friend]) {
      for (const hidden of [playerId, secret, deletionCode, deletionCode.replaceAll("-", "")]) {
        expect(text).not.toContain(hidden);
      }
    }
    expect((await gameStub(code).preview()) as unknown).toBe("invite_used");
  });
});
