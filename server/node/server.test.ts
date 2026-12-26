import { spawn } from "node:child_process";
import type { ChildProcess } from "node:child_process";
import { once } from "node:events";
import { mkdtempSync, readFileSync, readdirSync, statSync, writeFileSync } from "node:fs";
import { connect as dial } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { afterEach, beforeAll, describe, expect, it } from "vitest";
import { WebSocket as Line } from "ws";
import { LIMITS, Limiter, callerOf, networkOf } from "./limits";
import { Store } from "./store";

const fail = (error: unknown) => {
  throw error;
};
const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));
const folder = () => mkdtempSync(join(tmpdir(), "chess-own-"));

let program: string;
beforeAll(async () => {
  // The trial on Linux brings the finished program along.
  // @ts-ignore: a script
  program = process.env.CHESS_PROGRAM ?? (await (await import("./build.mjs")).buildServer());
});

const running = new Set<Own>();
afterEach(async () => {
  for (const server of running) await server.kill();
});

/** The finished program in its own process, as it will run on the real server. */
class Own {
  output = "";
  private constructor(
    readonly process: ChildProcess,
    readonly address: string,
  ) {}

  static async start(file: string, settings: Record<string, string> = {}): Promise<Own> {
    const child = spawn(process.execPath, [program], {
      env: { ...process.env, CHESS_DB: file, CHESS_PORT: "0", ...settings },
      stdio: ["ignore", "pipe", "pipe"],
    });
    let output = "";
    const ready = await new Promise<string>((resolve, reject) => {
      child.stdout!.on("data", (text) => {
        output += text;
        const address = /READY (\S+)/.exec(output)?.[1];
        if (address) resolve(address);
      });
      child.stderr!.on("data", (text) => (output += text));
      child.on("exit", () => reject(new Error(`Ended: ${output}`)));
    });
    const server = new Own(child, ready);
    server.output = output;
    child.stderr!.on("data", (text) => (server.output += text));
    running.add(server);
    return server;
  }

  get port(): number {
    return Number(new URL(this.address).port);
  }

  /** Like a power cut: no chance to tidy up. */
  async kill(): Promise<void> {
    running.delete(this);
    if (this.process.exitCode !== null || this.process.signalCode !== null) return;
    this.process.kill("SIGKILL");
    await once(this.process, "exit");
  }

  async call(method: string, path: string, json?: unknown, headers: Record<string, string> = {}): Promise<any> {
    const response = await fetch(this.address + path, {
      method,
      headers,
      ...(json === undefined ? {} : { body: JSON.stringify(json) }),
    });
    return { status: response.status, ...((await response.json()) as object) };
  }
}

let guests = 0;
/** One phone. It may talk to another process later, as after a restart. */
class Phone {
  line: Line | null = null;
  states: any[] = [];
  /** All moves: a state brings only those from `fromPly` on. */
  moves: string[] = [];
  answers: any[] = [];
  closed: number | null = null;

  private constructor(
    public server: Own,
    readonly authorization: string,
    readonly playerId: string,
    readonly deletionCode: string,
  ) {}

  static async create(server: Own): Promise<Phone> {
    const from = { "x-forwarded-for": `10.1.0.${++guests}` };
    const made = await server.call("POST", "/v1/guests", { name: "Quiet Rook", avatar: "fox" }, from);
    expect(made.status).toBe(201);
    return new Phone(server, `Bearer ${made.playerId}.${made.secret}`, made.playerId, made.deletionCode);
  }

  call = (method: string, path: string, json?: unknown) =>
    this.server.call(method, path, json, { authorization: this.authorization });

  async connect(gameId: string, ply = 0): Promise<void> {
    this.closed = null;
    this.states = [];
    this.moves = this.moves.slice(0, ply);
    const url = `${this.server.address.replace("http", "ws")}/v1/games/${gameId}/socket?ply=${ply}`;
    const line = (this.line = new Line(url, { headers: { authorization: this.authorization } }));
    line.on("error", () => {});
    line.on("message", (data) => {
      const text = data.toString();
      if (text === "pong") return void this.answers.push(text);
      const message = JSON.parse(text);
      if (message.t === "state") this.moves = [...this.moves.slice(0, message.fromPly), ...message.moves];
      (message.t === "state" ? this.states : this.answers).push(message);
    });
    line.on("close", (code) => (this.closed = code));
    await this.until(() => this.states.length > 0);
  }

  get state(): any {
    return this.states.at(-1);
  }

  async until(check: () => unknown): Promise<void> {
    for (const end = performance.now() + 8000; !check(); await sleep(2)) {
      if (performance.now() > end) throw new Error(`Still waiting: ${JSON.stringify(this.state)} ${this.server.output}`);
    }
  }

  async send(c: string, extra: object = {}, id: string = crypto.randomUUID()): Promise<string> {
    this.line!.send(JSON.stringify({ t: "cmd", id, c, ...extra }));
    let answer: any;
    await this.until(() => (answer = this.answers.find((a) => a.id === id)));
    return answer.error ?? answer.t;
  }
}

async function game(server: Own, initialMs = 300_000) {
  const [white, black] = [await Phone.create(server), await Phone.create(server)];
  const { gameId, link } = await white.call("POST", "/v1/games", {
    id: crypto.randomUUID(),
    time: { initialMs, incrementMs: 0 },
    side: "white",
  });
  expect((await black.call("POST", `/v1/invites/${gameId}/join`)).status).toBe(200);
  await white.connect(gameId);
  await black.connect(gameId);
  await white.until(() => white.state.status === "playing");
  return { white, black, gameId: gameId as string, link: link as string };
}

const OPENING = "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6".split(" ");

async function play(white: Phone, black: Phone, moves = OPENING, from = 0): Promise<void> {
  for (const [i, uci] of moves.entries()) {
    expect(await ((from + i) % 2 ? black : white).send("move", { ply: from + i, uci })).toBe("ack");
  }
}

describe("a restart", () => {
  it.each(["SIGKILL", "SIGTERM"] as const)("by %s loses no move and no time", async (signal) => {
    const file = join(folder(), "chess.db");
    const first = await Own.start(file);
    const { white, black, gameId } = await game(first);
    await play(white, black);
    const before = white.state.clock;
    if (signal === "SIGKILL") {
      await sleep(100);
      await first.kill();
    } else {
      // Windows knows no friendly end from outside; the Linux trial covers it.
      if (process.platform === "win32") return;
      first.process.kill("SIGTERM");
      await once(first.process, "exit");
      expect(white.closed).toBe(1012);
    }
    await sleep(4000);

    const second = await Own.start(file);
    white.server = black.server = second;
    await black.connect(gameId, 6);
    await white.connect(gameId, 0);
    expect(white.moves).toEqual(OPENING);
    // Up to five seconds before a crash are not known to have been lived through, and are given back too.
    expect(white.state.clock.white).toBeGreaterThan(before.white - 1500);
    expect(white.state.clock.white).toBeLessThanOrEqual(300_000);
    expect(white.state.clock.black).toBe(before.black);
    await play(white, black, ["b5a4", "g8f6"], 6);
    await black.until(() => black.state.away.white === null && black.state.away.black === null);
    expect(await white.send("resign")).toBe("ack");
  });

  it("waits for the phone of a player who has little time left, and gives no used time back", async () => {
    const file = join(folder(), "chess.db");
    const first = await Own.start(file);
    const { white, black, gameId } = await game(first);
    await play(white, black);
    await first.kill();
    // White has 32 seconds and had used 30 of them when the server broke off, half a minute ago.
    const db = new DatabaseSync(file);
    const now = Date.now();
    db.prepare(
      "UPDATE records SET value = json_set(value, '$.left.white', 32000, '$.turnStartedAt', ?) WHERE space = 'GAMES' AND key = 'match'",
    ).run(now - 60_000);
    db.prepare("UPDATE facts SET value = ? WHERE key = 'alive'").run(now - 30_000);
    db.close();

    const second = await Own.start(file);
    white.server = black.server = second;
    await black.connect(gameId);
    await sleep(4000);
    expect(black.state.status).toBe("playing");
    // Black sees a clock that stands still.
    expect(black.state.clock.running).toBeNull();
    expect(black.state.clock.white).toBeGreaterThan(1000);
    await white.connect(gameId);
    expect(white.state.clock.running).toBe("white");
    expect(white.state.clock.white).toBeGreaterThan(1000);
    expect(white.state.clock.white).toBeLessThanOrEqual(2000);
    await black.until(() => black.state.away.white === null && black.state.clock.running === "white");
    // From here on the clock runs as always.
    await black.until(() => black.state.status !== "playing");
  });

  it("in the middle of many games, again and again, keeps every move that was confirmed", async () => {
    const file = join(folder(), "chess.db");
    let server = await Own.start(file);
    const games = await Promise.all(Array.from({ length: 12 }, () => game(server)));
    const confirmed = games.map(() => 0);
    const shuffle = ["g1f3", "g8f6", "f3g1", "f6g8", "b1c3", "b8c6", "c3b1", "c6b8", "g1h3", "g8h6", "h3g1", "h6g8"];
    for (let round = 0; round < 4; round++) {
      let stop = false;
      const players = games.map(async ({ white, black }, i) => {
        while (!stop && confirmed[i]! < shuffle.length) {
          const ply = confirmed[i]!;
          const phone = ply % 2 ? black : white;
          const id = `game-${i}-ply-${ply}`;
          phone.line!.send(JSON.stringify({ t: "cmd", id, c: "move", ply, uci: shuffle[ply] }));
          while (!stop && !phone.answers.some((a) => a.id === id)) await sleep(1);
          if (phone.answers.some((a) => a.id === id)) confirmed[i]!++;
          await sleep(3);
        }
      });
      await sleep(15 + round * 10);
      await server.kill();
      stop = true;
      await Promise.all(players);
      server = await Own.start(file);
      for (const [i, { white, black, gameId }] of games.entries()) {
        white.server = black.server = server;
        await Promise.all([white.connect(gameId), black.connect(gameId)]);
        const { moves } = white;
        // The last move may have been stored although its answer was lost, never the other way round.
        expect(moves.length).toBeGreaterThanOrEqual(confirmed[i]!);
        expect(moves.length).toBeLessThanOrEqual(confirmed[i]! + 1);
        expect(moves).toEqual(shuffle.slice(0, moves.length));
        confirmed[i] = moves.length;
      }
    }
    expect(confirmed.some((n) => n > 4)).toBe(true);
    expect(new DatabaseSync(file).prepare("PRAGMA integrity_check").get()).toEqual({ integrity_check: "ok" });
  });

  it("rings the alarms that came due while the server was away", async () => {
    const file = join(folder(), "chess.db");
    const first = await Own.start(file);
    const alice = await Phone.create(first);
    const time = { initialMs: 300_000, incrementMs: 0 };
    const { gameId } = await alice.call("POST", "/v1/games", { id: "request-1", time, side: "white" });
    await first.kill();
    const db = new DatabaseSync(file);
    const row = db.prepare("SELECT value FROM records WHERE name = ?").get(gameId) as { value: string };
    const old = JSON.stringify({ ...JSON.parse(row.value), expiresAt: Date.now() - 1000 });
    db.prepare("UPDATE records SET value = ? WHERE name = ?").run(old, gameId);
    db.prepare("UPDATE alarms SET at = ? WHERE name = ?").run(Date.now() - 1000, gameId);
    db.close();
    await Own.start(file);
    const look = new DatabaseSync(file, { readOnly: true });
    const left = () => look.prepare("SELECT count(*) AS n FROM records WHERE name = ?").get(gameId) as { n: number };
    for (let i = 0; i < 100 && left().n; i++) await sleep(20);
    expect(left().n).toBe(0);
    // The player keeps the one that erases it after 12 months without friend games.
    expect(look.prepare("SELECT name FROM alarms").all()).toEqual([{ name: alice.playerId }]);
    const player = look.prepare("SELECT value FROM records WHERE name = ?").get(alice.playerId) as { value: string };
    expect(JSON.parse(player.value).games).toEqual([]);
    look.close();
  });

  it("gives players from before unused ones were erased their date at the start", async () => {
    const file = join(folder(), "chess.db");
    const first = await Own.start(file);
    const { playerId } = await Phone.create(first);
    await first.kill();
    const db = new DatabaseSync(file);
    db.prepare("UPDATE records SET value = json_remove(value, '$.usedOn') WHERE name = ?").run(playerId);
    db.prepare("DELETE FROM alarms").run();
    db.close();
    await Own.start(file);
    const look = new DatabaseSync(file, { readOnly: true });
    const alarm = () => look.prepare("SELECT at FROM alarms WHERE name = ?").get(playerId) as { at: number } | undefined;
    for (let i = 0; i < 100 && !alarm(); i++) await sleep(20);
    const at = alarm()?.at ?? 0;
    look.close();
    expect(at - Date.now()).toBeGreaterThan(360 * 24 * 3600 * 1000);
  });
});

describe("the database", () => {
  it("has stored a change before anybody hears of it", async () => {
    const file = join(folder(), "chess.db");
    const store = new Store(file, fail);
    const other = new DatabaseSync(file, { readOnly: true });
    const seen: unknown[] = [];
    const look = () => seen.push(other.prepare("SELECT value FROM records").all().map((r: any) => r.value));
    store.put("GAMES", "A", "match", "1");
    store.setAlarm("GAMES", "A", 5);
    look();
    store.afterSaving(look);
    store.put("GAMES", "A", "match", "2");
    expect(seen).toEqual([[]]);
    await sleep(5);
    expect(seen).toEqual([[], ["2"]]);
    store.close();
    other.close();
  });

  it("that refuses a write ends the server, and nobody is told", async () => {
    let broken: unknown = null;
    const file = join(folder(), "chess.db");
    const store = new Store(file, (error) => (broken = error));
    const other = new DatabaseSync(file);
    other.exec("DROP TABLE records");
    let told = false;
    expect(() => store.put("GAMES", "A", "match", "1")).toThrow();
    store.afterSaving(() => (told = true));
    await sleep(5);
    expect(broken).toBeInstanceOf(Error);
    expect(told).toBe(false);
    other.close();
  });

  it("of a newer server is left alone", () => {
    const file = join(folder(), "chess.db");
    const db = new DatabaseSync(file);
    db.exec("PRAGMA user_version = 9");
    db.close();
    expect(() => new Store(file, fail)).toThrow("newer server");
  });

  it("is copied while a game goes on, and the copy works", async () => {
    const [file, copies] = [join(folder(), "chess.db"), folder()];
    for (const day of ["01", "02", "03", "04"]) writeFileSync(join(copies, `chess-2026-01-${day}.db`), "old");
    writeFileSync(join(copies, "mine.txt"), "not a copy");
    const server = await Own.start(file);
    const { white, black, gameId } = await game(server);
    await play(white, black);
    // Twice on one day keeps the newer one.
    for (let i = 0; i < 2; i++) {
      const child = spawn(process.execPath, [program, "backup", copies], { env: { ...process.env, CHESS_DB: file } });
      expect((await once(child, "exit"))[0]).toBe(0);
    }
    const today = `chess-${new Date().toISOString().slice(0, 10)}.db`;
    expect(readdirSync(copies).sort()).toEqual(["chess-2026-01-03.db", "chess-2026-01-04.db", today, "mine.txt"]);
    await play(white, black, ["b5a4"], 6);
    await server.kill();
    white.server = await Own.start(join(copies, today));
    await white.connect(gameId);
    expect(white.moves).toEqual(OPENING);
  });

  it("keeps nothing of a deleted player, not even in unused parts of the file", async () => {
    const file = join(folder(), "chess.db");
    const server = await Own.start(file);
    const { white, black, gameId } = await game(server);
    await play(white, black);
    expect((await white.call("DELETE", "/v1/me")).status).toBe(200);
    await white.until(() => white.closed === 4004);
    await server.kill();
    // What the hourly tidying does.
    const store = new Store(file, fail);
    store.tidy();
    store.close();
    expect(statSync(file).size).toBeGreaterThan(0);
    const bytes = readFileSync(file, "latin1");
    expect(bytes).toContain(gameId);
    expect(bytes).not.toContain(white.playerId);
  });
});

describe("from the network", () => {
  /** Sends exactly these bytes and gives back everything that comes. */
  const raw = (server: Own, text: string, wait = 3000) =>
    new Promise<string>((resolve) => {
      const socket = dial(server.port, "127.0.0.1", () => socket.write(text));
      let answer = "";
      const timer = setTimeout(() => socket.destroy(), wait);
      socket.on("data", (data) => (answer += data)).on("error", () => {});
      socket.on("close", () => {
        clearTimeout(timer);
        resolve(answer);
      });
    });

  it("strange requests get an answer and harm nobody", async () => {
    const server = await Own.start(join(folder(), "chess.db"), { CHESS_ORIGIN: "https://chess.example.com/" });
    const end = "host: x\r\nconnection: close\r\n\r\n";
    const upgrade = "host: x\r\nconnection: upgrade\r\nupgrade: websocket\r\n";
    const status = async (text: string) => Number(/^HTTP\/1.1 (\d+)/.exec(await raw(server, text))?.[1] ?? 0);
    expect(await status(`GET //evil.example/v1/guests HTTP/1.1\r\n${end}`)).toBe(404);
    expect(await status(`GET http://evil.example/ HTTP/1.1\r\n${end}`)).toBe(400);
    expect(await status(`OPTIONS * HTTP/1.1\r\n${end}`)).toBe(400);
    expect(await status(`TRACE / HTTP/1.1\r\n${end}`)).toBe(400);
    expect(await status(`GET /%00%ff HTTP/1.1\r\n${end}`)).toBe(404);
    expect(await status(`GET /delete HTTP/1.1\r\n${end}`)).toBe(200);
    expect(await status(`GET / HTTP/1.1\r\n${upgrade}\r\n`)).toBe(404);
    expect(await status(`GET /v1/games/ABCDEFGH/socket HTTP/1.1\r\n${upgrade}\r\n`)).toBe(401);
    expect(await status(`GET / HTTP/1.1\r\nx: ${"a".repeat(20_000)}\r\n${end}`)).toBe(431);
    expect(await status("nonsense\r\n\r\n")).toBe(400);
    const head = await raw(server, `HEAD /delete HTTP/1.1\r\n${end}`);
    expect(head).toMatch(/content-length: \d{3}/);
    expect(head.endsWith("\r\n\r\n")).toBe(true);
    const large = `POST /v1/guests HTTP/1.1\r\nhost: x\r\ncontent-length: 5000000\r\n\r\n${"a".repeat(5000)}`;
    expect(await status(large)).toBe(413);
    expect(await server.call("GET", "/health")).toEqual({ status: 200, ok: true });
    expect(server.output).not.toMatch(/failed|error/i);
  });

  it("the privacy policy names who runs the server, and is missing until that is known", async () => {
    const path = "/privacy";
    const plain = await Own.start(join(folder(), "chess.db"));
    expect((await fetch(plain.address + path)).status).toBe(404);
    const owned = await Own.start(join(folder(), "chess.db"), { CHESS_OWNER: "Ann <b>", CHESS_CONTACT: "ann@example.com" });
    const response = await fetch(owned.address + path);
    expect(response.status).toBe(200);
    const text = await response.text();
    expect(text).toContain("Ann &#60;b&#62;");
    expect(text).toContain('href="mailto:ann@example.com"');
    expect((await fetch(owned.address + "/source")).status).toBe(404);
  });

  it("the source page leads to the source code", async () => {
    const server = await Own.start(join(folder(), "chess.db"), { CHESS_SOURCE: "https://example.com/a?b=1&c" });
    const response = await fetch(server.address + "/source");
    expect(response.status).toBe(200);
    expect(await response.text()).toContain('href="https://example.com/a?b=1&#38;c"');
  });

  it("a game link leads to the public address", async () => {
    const server = await Own.start(join(folder(), "chess.db"), { CHESS_ORIGIN: "https://chess.example.com/" });
    const { gameId, link } = await game(server);
    expect(link).toBe(`https://chess.example.com/i/${gameId}`);
  });

  it("invite links open the app once the server knows it", async () => {
    const cert = Array(32).fill("AB").join(":"), other = Array(32).fill("0F").join(":");
    const server = await Own.start(join(folder(), "chess.db"), {
      CHESS_ORIGIN: "https://chess.example.com",
      CHESS_APP: "com.example.chess",
      CHESS_APP_CERTS: `${cert},${other}`,
    });
    const links = await fetch(server.address + "/.well-known/assetlinks.json");
    expect(links.headers.get("content-type")).toContain("application/json");
    expect(await links.json()).toEqual([
      {
        relation: ["delegate_permission/common.handle_all_urls"],
        target: { namespace: "android_app", package_name: "com.example.chess", sha256_cert_fingerprints: [cert, other] },
      },
    ]);
    const page = async (from: Own, agent: string) =>
      (await fetch(from.address + "/i/abcd2345", { headers: { "user-agent": agent } })).text();
    const android = "Mozilla/5.0 (Linux; Android 16) Chrome/148", iPhone = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_2)";
    const tested = await page(server, android);
    expect(tested).toContain('href="intent://chess.example.com/i/ABCD2345#Intent;scheme=https;package=com.example.chess;end"');
    expect(tested).not.toContain("play.google");
    const elsewhere = await page(server, iPhone);
    expect(elsewhere).not.toContain("intent:");
    expect(elsewhere).toContain("for Android phones");
    const open = await Own.start(join(folder(), "chess.db"), { CHESS_APP: "com.example.chess", CHESS_APP_IN_STORE: "yes" });
    const inStore = await page(open, android);
    expect(inStore).toContain('href="https://play.google.com/store/apps/details?id=com.example.chess"');
    expect(inStore).toContain("S.browser_fallback_url=https%3A%2F%2Fplay.google.com%2F");
    await expect(Own.start(join(folder(), "chess.db"), { CHESS_APP_CERTS: "ab:cd" })).rejects.toThrow();
  });

  it("answers pings, refuses floods and huge messages, and only the sender is cut off", async () => {
    const server = await Own.start(join(folder(), "chess.db"));
    const { white, black, gameId } = await game(server);
    white.line!.send("ping");
    await white.until(() => white.answers.includes("pong"));
    for (let i = 0; i < 40; i++) white.line!.send(JSON.stringify({ t: "cmd", id: `flood-${i}`, c: "sync", ply: 0 }));
    await white.until(() => white.closed === 4008);
    await black.until(() => black.state.away.white !== null);
    await white.connect(gameId);
    white.line!.send("a".repeat(100_000));
    await white.until(() => white.closed === 1009);
    await white.connect(gameId);
    white.line!.terminate();
    await black.until(() => black.state.away.white !== null);
    // After a flood the allowance grows back by five messages a second.
    await sleep(1500);
    await white.connect(gameId);
    await play(white, black);
    expect(black.closed).toBeNull();
  });

  it("a flood of pings is cut off, and nobody else has to wait", async () => {
    const server = await Own.start(join(folder(), "chess.db"));
    const { white, black } = await game(server);
    await play(white, black);
    for (let i = 0; i < 20; i++) black.line!.send("ping");
    for (let i = 0; i < 50_000; i++) white.line!.send("ping");
    await white.until(() => white.closed !== null);
    const from = performance.now();
    expect((await server.call("GET", "/health")).status).toBe(200);
    expect(performance.now() - from).toBeLessThanOrEqual(500);
    expect(white.answers.filter((answer) => (answer as any) === "pong").length).toBeLessThanOrEqual(70);
    expect(black.closed).toBeNull();
  });

  it.each(["20000", "66000", "300000"])("a refused connection that sends %s bytes more is let go", async (size) => {
    const server = await Own.start(join(folder(), "chess.db"));
    const line = dial({ port: server.port, host: "127.0.0.1", allowHalfOpen: true });
    let gone = false;
    let text = "";
    line.on("error", () => (gone = true)).on("data", (data) => (text += data));
    line.write(`GET /x HTTP/1.1\r\nhost: x\r\nconnection: upgrade\r\nupgrade: websocket\r\ncontent-length: ${size}\r\n\r\n`);
    for (let sent = 0; sent < Number(size) && !gone; sent += 4000) {
      line.write("a".repeat(Math.min(4000, Number(size) - sent)));
      await sleep(1);
    }
    // Only a connection that the server has really given up refuses what comes now.
    for (let i = 0; i < 40 && !gone; i++) {
      line.write("a");
      await sleep(50);
    }
    line.destroy();
    expect(gone).toBe(true);
  });

  it("callers who hang up while connecting leave nothing behind", async () => {
    const server = await Own.start(join(folder(), "chess.db"));
    const { white, black, gameId } = await game(server);
    const text =
      `GET /v1/games/${gameId}/socket HTTP/1.1\r\nhost: x\r\nconnection: upgrade\r\nupgrade: websocket\r\n` +
      `authorization: ${white.authorization}\r\n`;
    // Without a key it is no real live connection, but it comes from White and takes the place of the old one.
    expect(await raw(server, `${text}\r\n`)).toContain("400");
    for (let i = 0; i < 5; i++) await raw(server, `${text}sec-websocket-key: ${"A".repeat(22)}==\r\n\r\n`, i);
    await black.until(() => black.state.away.white !== null);
    await white.connect(gameId);
    await play(white, black);
  });

  it("a second server on the same port stops before it touches the database", async () => {
    const [file, other] = [join(folder(), "chess.db"), join(folder(), "other.db")];
    const server = await Own.start(file);
    await expect(Own.start(other, { CHESS_PORT: String(server.port) })).rejects.toThrow("EADDRINUSE");
    expect(() => statSync(other)).toThrow();
  });
});

describe("limits", () => {
  it("are the same as on Cloudflare", () => {
    const { ratelimits } = JSON.parse(readFileSync(process.env.CHESS_WRANGLER ?? join(import.meta.dirname, "../wrangler.jsonc"), "utf8"));
    expect(LIMITS).toEqual(Object.fromEntries(ratelimits.map((l: any) => [l.name, l.simple])));
  });

  it("count each caller for a minute and forget them", async () => {
    let now = 0;
    const limiter = new Limiter(2, 60, () => now);
    const ask = async (key: string) => (await limiter.limit({ key })).success;
    expect([await ask("a"), await ask("a"), await ask("a"), await ask("b")]).toEqual([true, true, false, true]);
    now = 60_000;
    expect(await ask("a")).toBe(true);
    expect((limiter as unknown as { seen: Map<string, unknown> }).seen.size).toBe(1);
  });

  it("believe only the proxy on this machine", () => {
    expect(callerOf("127.0.0.1", "6.6.6.6, 9.9.9.9")).toBe("9.9.9.9");
    expect(callerOf("::ffff:127.0.0.1", "9.9.9.9")).toBe("9.9.9.9");
    expect(callerOf("8.8.8.8", "9.9.9.9")).toBe("8.8.8.8");
    const docker = networkOf("172.16.0.0/12");
    expect(callerOf("172.18.0.3", "6.6.6.6, 9.9.9.9", docker)).toBe("9.9.9.9");
    expect(callerOf("::ffff:172.18.0.3", "9.9.9.9", docker)).toBe("9.9.9.9");
    expect(callerOf("172.32.0.3", "9.9.9.9", docker)).toBe("172.32.0.3");
    expect(callerOf("172.18.0.3", "9.9.9.9")).toBe("172.18.0.3");
    for (const wrong of ["172.16.0.0", "0.0.0.0/0", "docker"]) expect(() => networkOf(wrong)).toThrow("CHESS_PROXY");
    expect(callerOf("127.0.0.1", undefined)).toBe("127.0.0.1");
    expect(callerOf("::ffff:8.8.8.8", undefined)).toBe("8.8.8.8");
    const home = callerOf("127.0.0.1", "2A01:4F8:0012:3400:1:2:3:4");
    expect(callerOf("127.0.0.1", "2a01:4f8:12:3400::9")).toBe(home);
    expect(callerOf("127.0.0.1", "2a01:4f8:12:3401::9")).not.toBe(home);
    expect(callerOf("127.0.0.1", "2a01:4f8::1")).toBe("2a01:4f8:0:0::/64");
  });
});
