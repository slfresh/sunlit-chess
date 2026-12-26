import { listDurableObjectIds, runInDurableObject } from "cloudflare:test";
import { env as rawEnv, exports } from "cloudflare:workers";
import { vi } from "vitest";
import type { Env } from "../src/env";
import type { GameDO } from "../src/game";
import type { PlayerDO } from "../src/player";
import type { Nack, StateMessage, TimeControl } from "../src/protocol";

export const env = rawEnv as unknown as Env;
const worker = (exports as unknown as { default: Fetcher }).default;
const ORIGIN = "https://chess.test";

/** Stops the server's clock. It then moves only through `pass`. */
export const stopTime = () => vi.useFakeTimers({ toFake: ["Date"], now: Date.now() });
export const pass = (ms: number) => vi.setSystemTime(Date.now() + ms);

/** Waits in real time. `vi.waitFor` would move the stopped clock along. */
export async function eventually<T>(
  look: () => T | null | undefined | false | Promise<T | null | undefined | false>,
  what: () => string,
): Promise<T> {
  for (const end = performance.now() + 5000; performance.now() < end; ) {
    const found = await look();
    if (found !== null && found !== undefined && found !== false) return found;
    await new Promise((resolve) => setTimeout(resolve, 2));
  }
  throw new Error(what());
}

let address = 0;
/** Every request comes from a new address unless one is given, so that limits only matter where they are tested. */
export const http = (path: string, init: RequestInit & { from?: string } = {}) =>
  worker.fetch(ORIGIN + path, {
    ...init,
    headers: { "cf-connecting-ip": init.from ?? `10.0.0.${++address}`, ...(init.headers as Record<string, string>) },
  });

export const body = async <T = Record<string, any>>(response: Promise<Response>) => (await response).json<T>();

type Answer = { t: "ack" | "nack"; id: string; now: number; error?: Nack };

export class Player {
  private constructor(
    readonly playerId: string,
    readonly secret: string,
    readonly deletionCode: string,
  ) {}

  static async create(name = "Quiet Rook", avatar = "fox"): Promise<Player> {
    const guest = await body(http("/v1/guests", { method: "POST", body: JSON.stringify({ name, avatar }) }));
    return new Player(guest.playerId, guest.secret, guest.deletionCode);
  }

  call(method: string, path: string, json?: unknown): Promise<Response> {
    return http(path, {
      method,
      headers: { authorization: `Bearer ${this.playerId}.${this.secret}` },
      ...(json === undefined ? {} : { body: JSON.stringify(json) }),
    });
  }

  async invite(time: TimeControl = { initialMs: 300_000, incrementMs: 2_000 }, side = "white"): Promise<string> {
    const made = await body(this.call("POST", "/v1/games", { id: crypto.randomUUID(), time, side }));
    return made.gameId;
  }

  join = (code: string) => this.call("POST", `/v1/invites/${code}/join`);

  async connect(gameId: string, ply = 0): Promise<Live> {
    const response = await http(`/v1/games/${gameId}/socket?ply=${ply}`, {
      headers: { authorization: `Bearer ${this.playerId}.${this.secret}`, upgrade: "websocket" },
    });
    if (!response.webSocket) throw new Error(`Refused with ${response.status}`);
    const live = new Live(response.webSocket);
    await live.until((state) => state !== undefined);
    return live;
  }
}

/** One live connection, seen from the player's side. */
export class Live {
  readonly received: string[] = [];
  readonly states: StateMessage[] = [];
  readonly answers: Answer[] = [];
  closeCode: number | null = null;

  constructor(readonly socket: WebSocket) {
    socket.accept();
    socket.addEventListener("message", ({ data }) => {
      this.received.push(data as string);
      if (data === "pong") return;
      const message = JSON.parse(data as string);
      if (message.t === "state") this.states.push(message);
      else this.answers.push(message);
    });
    socket.addEventListener("close", ({ code }) => {
      this.closeCode = code;
    });
  }

  get state(): StateMessage {
    return this.states.at(-1)!;
  }

  async until(check: (state: StateMessage) => boolean): Promise<StateMessage> {
    await eventually(() => check(this.state), () => `Still waiting; last state: ${JSON.stringify(this.state)}`);
    return this.state;
  }

  untilClosed = () => eventually(() => this.closeCode, () => "Still open");

  untilReceived = (text: string) =>
    eventually(() => this.received.at(-1) === text, () => `Last message: ${this.received.at(-1)}`);

  /** Sends a command and gives back "ack" or the reason it was refused. */
  async send(c: string, extra: object = {}, id: string = crypto.randomUUID()): Promise<string> {
    const known = this.answers.length;
    this.socket.send(JSON.stringify({ t: "cmd", id, c, ...extra }));
    const answer = await eventually(
      () => this.answers.slice(known).find((a) => a.id === id),
      () => `No answer to ${c}`,
    );
    return answer.error ?? answer.t;
  }

  move = (ply: number, uci: string, id?: string) => this.send("move", { ply, uci }, id);
}

export interface Pair {
  gameId: string;
  white: Live;
  black: Live;
  players: { white: Player; black: Player };
}

/** Two new players, seated and connected; White's clock has just started. */
export async function startGame(time?: TimeControl): Promise<Pair> {
  const white = await Player.create("Quiet Rook", "fox");
  const black = await Player.create("Swift Knight", "owl");
  const gameId = await white.invite(time);
  await black.join(gameId);
  const [whiteLive, blackLive] = [await white.connect(gameId), await black.connect(gameId)];
  const pair = { gameId, white: whiteLive, black: blackLive, players: { white, black } };
  await pair.white.until((s) => s.status === "playing");
  return pair;
}

export async function play({ white, black }: Pair, moves: string, from = 0): Promise<void> {
  for (const [i, uci] of moves.split(" ").entries()) {
    const ply = from + i;
    const answer = await (ply % 2 === 0 ? white : black).move(ply, uci);
    if (answer !== "ack") throw new Error(`Move ${ply} ${uci}: ${answer}`);
  }
}

export const gameStub = (gameId: string) => env.GAMES.getByName(gameId);

/** Everything the server has stored in every object of this test file, as text. */
export async function stored(): Promise<string> {
  const all: unknown[] = [];
  for (const namespace of [env.GAMES, env.PLAYERS] as unknown as DurableObjectNamespace[]) {
    for (const id of await listDurableObjectIds(namespace)) {
      await runInDurableObject(namespace.get(id), (_, state) => {
        all.push([...state.storage.kv.list()]);
      });
    }
  }
  return JSON.stringify(all);
}

/**
 * Makes the next call of `method` from this object fail: before it arrives, or after it was carried out, when only the
 * answer is lost.
 */
export async function loseOnce(
  stub: DurableObjectStub<GameDO> | DurableObjectStub<PlayerDO>,
  space: "GAMES" | "PLAYERS",
  method: string,
  what: "call" | "answer",
): Promise<void> {
  await runInDurableObject(stub, (object) => {
    let lost = false;
    const getByName = (name: string) => {
      const target = env[space].getByName(name) as unknown as Record<string, (...args: unknown[]) => Promise<unknown>>;
      const call = (key: string) => async (...args: unknown[]) => {
        if (key !== method || lost) return target[key]!(...args);
        lost = true;
        if (what === "answer") await target[key]!(...args);
        throw new Error("Lost on purpose");
      };
      return new Proxy(target, { get: (_, key: string) => call(key) });
    };
    (object as unknown as { env: unknown }).env = { ...env, [space]: { getByName } };
  });
}

/** The games a player's own object has listed. */
export const listedGames = (player: Player): Promise<string[]> =>
  runInDurableObject(env.PLAYERS.getByName(player.playerId), (object) => [
    ...((object as unknown as { guest: { games: string[] } | null }).guest?.games ?? []),
  ]);

export const isErased = (gameId: string): Promise<boolean> =>
  runInDurableObject(gameStub(gameId), (_, state) => [...state.storage.kv.list()].length === 0);
