import "./globals";
import { STATUS_CODES, createServer } from "node:http";
import type { IncomingMessage, ServerResponse } from "node:http";
import { once } from "node:events";
import type { AddressInfo, BlockList } from "node:net";
import { Readable } from "node:stream";
import type { Duplex } from "node:stream";
import { WebSocketServer } from "ws";
import type { WebSocket as NetSocket } from "ws";
import worker, { GameDO, PlayerDO } from "#worker";
import { Host } from "./host";
import { LIMITS, Limiter, callerOf } from "./limits";
import type { SocketEnd } from "./sockets";

const SECOND = 1000;
const MINUTE = 60 * SECOND;
const HEARTBEAT = 5 * SECOND;
/** Phones ping every 15 seconds, so a connection that says nothing for this long is dead. */
const DEAD_AFTER = 2 * MINUTE;
const MOST_CONNECTIONS = 10_000;
const MOST_UNSENT_BYTES = 256 * 1024;
const LARGEST_MESSAGE = 8 * 1024;
/** Per connection, pings included. A game itself allows fewer and says so; this only protects everybody else. */
const MESSAGES_AT_ONCE = 60;
const MESSAGES_PER_SECOND = 10;
const SERVICE_RESTART = 1012;

export interface ServerOptions {
  /** The database file. */
  file: string;
  host: string;
  /** Where else than on localhost the web server in front may be. */
  proxies?: BlockList;
  port: number;
  /** How the world reaches this server, such as https://chess.example.com. By default the address it listens on. */
  origin?: string;
  /** Who runs the server and how to reach them, for the privacy policy. */
  owner?: string;
  contact?: string;
  /** Where the source code is. */
  source?: string;
  /** The Android app that opens invite links, and the fingerprints of its keys. */
  app?: string;
  appCerts?: string;
  /** "yes" once everybody can get the app from Google Play. */
  appInStore?: string;
  /** For tests: no limits per address. */
  unlimited?: boolean;
  onBroken: (error: unknown) => void;
}

export interface RunningServer {
  /** Where it listens on this machine. */
  address: string;
  host: Host;
  stop(): Promise<void>;
}

export async function serve(options: ServerOptions): Promise<RunningServer> {
  const http = createServer({
    headersTimeout: 10 * SECOND,
    requestTimeout: 15 * SECOND,
    // Longer than Caddy's two minutes, so that no request meets a connection that is just closing.
    keepAliveTimeout: 150 * SECOND,
    maxHeaderSize: 8 * 1024,
  });
  http.maxConnections = MOST_CONNECTIONS;
  // The port comes first: a second server on the same database stops here, before it touches anything.
  http.listen(options.port, options.host);
  await once(http, "listening");
  const { port } = http.address() as AddressInfo;
  const address = `http://${options.host}:${port}`;
  const origin = options.origin ?? address;

  const limits = Object.entries(LIMITS).map(([name, { limit, period }]) => [
    name,
    new Limiter(options.unlimited ? Infinity : limit, period),
  ]);
  const host = new Host({
    file: options.file,
    objects: { GAMES: GameDO, PLAYERS: PlayerDO },
    env: {
      ...Object.fromEntries(limits),
      OWNER: options.owner,
      CONTACT: options.contact,
      SOURCE: options.source,
      APP: options.app,
      APP_CERTS: options.appCerts,
      APP_IN_STORE: options.appInStore,
    },
    onBroken: options.onBroken,
  });
  await giveTimeBack(host);
  await dateOldPlayers(host);
  host.start();
  const alive = () => host.store.setFact("alive", Date.now());
  alive();
  const timers = [
    setInterval(alive, HEARTBEAT),
    setInterval(() => host.store.tidy(), 60 * MINUTE),
    setInterval(() => cutDead(lines), 30 * SECOND),
  ];

  const lines = new Map<NetSocket, number>();
  const sockets = new WebSocketServer({ noServer: true, perMessageDeflate: false, maxPayload: LARGEST_MESSAGE });
  http.on("request", (incoming, outgoing) => void answer(incoming, outgoing));
  http.on("upgrade", (incoming, socket, head) => void connect(incoming, socket, head));

  /** Null when it is not something a browser or the app would send. */
  function read(incoming: IncomingMessage): Request | null {
    const { method = "GET", url = "", headers } = incoming;
    if (!url.startsWith("/")) return null;
    try {
      const kept = new Headers({ "cf-connecting-ip": callerOf(incoming.socket.remoteAddress, headers["x-forwarded-for"], options.proxies) });
      // The kind of phone decides which buttons the invite page has. It is not kept.
      for (const name of ["authorization", "content-type", "upgrade", "user-agent"] as const) {
        const value = headers[name];
        if (value) kept.set(name, value);
      }
      const body = method === "GET" || method === "HEAD" ? null : (Readable.toWeb(incoming) as any);
      return new Request(origin + url, { method, headers: kept, body, duplex: "half" } as RequestInit);
    } catch {
      return null;
    }
  }

  async function handle(incoming: IncomingMessage): Promise<Response> {
    if (incoming.url === "/health") return Response.json({ ok: host.store.nextAlarm() !== undefined });
    const request = read(incoming);
    if (!request) return Response.json({ error: "bad_request" }, { status: 400 });
    const response = await worker.fetch(request as any, host.env as any);
    await host.store.saved();
    return response;
  }

  async function answer(incoming: IncomingMessage, outgoing: ServerResponse): Promise<void> {
    outgoing.on("error", () => {});
    try {
      const response = await handle(incoming);
      const body = Buffer.from(await response.arrayBuffer());
      const headers: Record<string, string | number> = { ...Object.fromEntries(response.headers) };
      headers["content-length"] = body.byteLength;
      // What was not read of a request must not be taken for the next one.
      if (!incoming.complete) headers["connection"] = "close";
      outgoing.writeHead(response.status, headers).end(incoming.method === "HEAD" ? undefined : body);
    } catch (error) {
      console.error("answer failed", error);
      if (!outgoing.headersSent) outgoing.writeHead(500);
      outgoing.end();
    }
  }

  async function connect(incoming: IncomingMessage, socket: Duplex, head: Buffer): Promise<void> {
    let end: SocketEnd | null = null;
    // Also when the caller leaves before the connection is made.
    socket.on("error", () => {});
    socket.once("close", () => end?.cut());
    try {
      const response = await handle(incoming);
      end = response.webSocket as SocketEnd | null;
      if (!end) return refuse(socket, response.status, await response.text(), response.headers.get("content-type"));
      if (socket.destroyed) return end.cut();
      const accepted = end;
      sockets.handleUpgrade(incoming, socket, head, (line) => join(line, accepted));
    } catch (error) {
      console.error("connection failed", error);
      socket.destroy();
    }
  }

  function refuse(socket: Duplex, status: number, body: string, type: string | null): void {
    // Whatever else the caller sends would otherwise keep the connection for ever.
    socket.once("finish", () => socket.destroy());
    socket.end(
      `HTTP/1.1 ${status} ${STATUS_CODES[status] ?? ""}\r\nconnection: close\r\n` +
        `content-type: ${type ?? "application/json"}\r\ncontent-length: ${Buffer.byteLength(body)}\r\n\r\n${body}`,
    );
  }

  /** Joins the network connection to the end that the game talks to. */
  function join(line: NetSocket, end: SocketEnd): void {
    let [heardAt, allowed] = [performance.now(), MESSAGES_AT_ONCE];
    lines.set(line, heardAt);
    line.on("error", () => {});
    line.on("message", (data: Buffer, isBinary: boolean) => {
      const now = performance.now();
      allowed = Math.min(MESSAGES_AT_ONCE, allowed + ((now - heardAt) / SECOND) * MESSAGES_PER_SECOND) - 1;
      heardAt = now;
      if (allowed < 0) return line.terminate();
      lines.set(line, now);
      end.send(isBinary ? new Uint8Array(data).buffer : data.toString());
    });
    line.on("close", () => {
      lines.delete(line);
      end.cut();
    });
    end.addEventListener("message", ({ data }) => {
      if (line.bufferedAmount > MOST_UNSENT_BYTES) return line.terminate();
      line.send(data);
    });
    end.addEventListener("close", ({ code, reason }) => {
      if (code === 1006) line.terminate();
      else if (code === 1005) line.close();
      else line.close(code, reason);
    });
    end.accept();
  }

  async function stop(): Promise<void> {
    timers.forEach(clearInterval);
    alive();
    // Before the connections, so that no player counts as having left.
    host.stop();
    http.close();
    for (const line of lines.keys()) line.close(SERVICE_RESTART, "restart");
    http.closeIdleConnections();
    await Promise.race([once(http, "close"), new Promise((resolve) => setTimeout(resolve, 2 * SECOND))]);
    for (const line of lines.keys()) line.terminate();
    http.closeAllConnections();
  }

  return { address, host, stop };
}

/** Nobody could move while the server was away, so nobody loses that time. */
async function giveTimeBack(host: Host): Promise<void> {
  const alive = host.store.fact("alive");
  const away = alive === null ? 0 : Date.now() - alive;
  if (alive === null) return;
  const playing = host.store.find("GAMES", "match", "$.status", "playing");
  console.log(`away for ${Math.round(away / SECOND)} s, ${playing.length} games go on`);
  for (const name of playing) await host.run("GAMES", name, (game: GameDO) => game.serverWasAway(away));
}

/** Players from before unused ones were erased get their date, and with it their alarm, when they are loaded. */
async function dateOldPlayers(host: Host): Promise<void> {
  for (const name of host.store.names("PLAYERS")) {
    if (host.store.alarm("PLAYERS", name) === null) await host.run("PLAYERS", name, () => {});
  }
}

function cutDead(lines: Map<NetSocket, number>): void {
  const now = performance.now();
  for (const [line, heardAt] of lines) if (now - heardAt > DEAD_AFTER) line.terminate();
}
