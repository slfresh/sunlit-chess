import { DurableObject } from "cloudflare:workers";
import { newInviteCode } from "./codes";
import type { Env } from "./env";
import {
  SIDES,
  describe,
  eraseTime,
  flagTime,
  turnOf,
  forgetPlayer,
  openMatch,
  other,
  rememberedOutcome,
  runCommand,
  settleClock,
  sideOf,
  startIfBothHere,
  takeSeat,
} from "./match";
import type { Match, Player } from "./match";
import {
  CLOSE_GONE,
  CLOSE_REPLACED,
  CLOSE_SILENT,
  CLOSE_TOO_FAST,
  MAX_MESSAGE_LENGTH,
  MINUTE,
  REMATCH_VALID,
  SECOND,
  SILENT_AFTER,
  readCommand,
} from "./protocol";
import type { HttpError, Profile, SideChoice, TimeControl } from "./protocol";
import { Board } from "./rules";
import type { Side } from "./rules";

const RECORD = "match";
/** As long as a phone may take to notice that our own server is back: a wait of 20 seconds and a slow connection. */
const TIME_TO_RETURN = 45_000;
const BURST = 20;
const PER_SECOND = 5;

export interface Preview {
  from: Profile;
  time: TimeControl;
  side: Side;
  expiresAt: number;
}

/**
 * One game, from invite to erasure, named by its invite code.
 *
 * Every handler first settles the clock and presence, then changes the record in one go without waiting for anything in
 * between, so no two events can mix. Nothing important lives only in memory: the object may hibernate at any time.
 */
export class GameDO extends DurableObject<Env> {
  private match: Match | null;
  private replayed: Board | null = null;
  private alarmAt: number | null = null;
  private rematching: Promise<void> | null = null;
  private readonly allowance = new Map<Side, { left: number; at: number }>();

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
    this.match = ctx.storage.kv.get<Match>(RECORD) ?? null;
  }

  // Called by PlayerDO and by other games.

  /** Makes the game, or does nothing if this very request made it before. False if the code is taken. */
  open(requestId: string, time: TimeControl, choice: SideChoice, player: Player, now: number): boolean {
    if (this.match) return this.match.requestId === requestId && sideOf(this.match, player.playerId) !== null;
    const side = choice === "random" ? (crypto.getRandomValues(new Uint8Array(1))[0]! % 2 ? "white" : "black") : choice;
    this.match = openMatch(this.ctx.id.name!, requestId, time, side, player, now);
    this.save();
    return true;
  }

  openRematch(requestId: string, time: TimeControl, white: Player, black: Player): boolean {
    if (this.match) return this.match.requestId === requestId;
    const now = Date.now();
    this.match = openMatch(this.ctx.id.name!, requestId, time, "white", white, now);
    takeSeat(this.match, "black", black, now);
    this.match.expiresAt = now + REMATCH_VALID;
    this.save();
    return true;
  }

  preview(): Preview | HttpError {
    const match = this.current(Date.now());
    if (!match) return "not_found";
    if (match.status !== "open") return "invite_used";
    const seat = (match.seats.white ?? match.seats.black)!;
    const from = { name: seat.name!, avatar: seat.avatar! };
    return { from, time: match.time, side: match.seats.white ? "black" : "white", expiresAt: match.expiresAt! };
  }

  join(player: Player): Side | HttpError {
    const now = Date.now();
    const match = this.current(now);
    if (!match) return "not_found";
    const seated = sideOf(match, player.playerId);
    if (match.status === "open") {
      if (seated) return "own_invite";
      const side = match.seats.white ? "black" : "white";
      this.change(now, () => takeSeat(match, side, player, now));
      return side;
    }
    return seated ?? "invite_used";
  }

  /** With `onlyOpen` a friend who has joined already is not thrown out. */
  async cancel(playerId: string, onlyOpen = false): Promise<HttpError | null> {
    const match = this.current(Date.now());
    if (!match || sideOf(match, playerId) === null) return "not_found";
    if (match.status === "finished") return "game_over";
    if (match.status !== "open" && (onlyOpen || match.status !== "starting")) return "already_started";
    await this.erase();
    return null;
  }

  /** Removes every trace of a player who deletes their data. */
  async forget(playerId: string): Promise<void> {
    await this.rematching;
    // A rematch that was left half-way: this player is being deleted, so another try takes it apart.
    if (this.rematchPending) await this.makeRematch();
    const now = Date.now();
    const match = this.match;
    const side = match && sideOf(match, playerId);
    if (!match || !side) return;
    for (const socket of this.ctx.getWebSockets(side)) socket.close(CLOSE_GONE, "deleted");
    if (match.status === "open" || match.status === "starting") return this.erase(playerId);
    this.change(now, () => forgetPlayer(match, side, now));
    if (match.seats[other(side)]!.playerId === null) await this.erase();
  }

  /**
   * Called by our own server after a restart, never on Cloudflare. The clocks and the wait for a claim stood still. The
   * clock goes on when the player to move is back, or after a while without them: phones try again only now and then.
   */
  serverWasAway(ms: number): void {
    const { match } = this;
    if (match?.status !== "playing") return;
    const now = Date.now();
    if (match.turnStartedAt !== null) {
      const side = turnOf(match);
      const used = now - Math.min(now, match.turnStartedAt + ms);
      match.turnStartedAt = now - used;
      if (used < match.left[side]) {
        match.left[side] -= used;
        match.turnStartedAt = now + TIME_TO_RETURN;
        match.waiting = true;
      }
    }
    for (const side of SIDES) {
      const seat = match.seats[side]!;
      if (seat.awaySince !== null) seat.awaySince = Math.min(now, seat.awaySince + ms);
    }
    this.save();
  }

  // The live connection.

  /** Only the Worker can reach this. It has checked who the player is and says so in `x-player-id`. */
  override async fetch(request: Request): Promise<Response> {
    const now = Date.now();
    const match = this.current(now);
    const side = match && sideOf(match, request.headers.get("x-player-id") ?? "");
    if (!match || !side) return Response.json({ error: "not_found" satisfies HttpError }, { status: 404 });

    for (const socket of this.ctx.getWebSockets(side)) socket.close(CLOSE_REPLACED, "replaced");
    const { 0: client, 1: server } = new WebSocketPair();
    this.ctx.acceptWebSocket(server, [side]);
    server.serializeAttachment(now);
    const known = Number(new URL(request.url).searchParams.get("ply"));
    this.change(now, () => {
      match.seats[side]!.awaySince = null;
      startIfBothHere(match, now);
      if (match.waiting && turnOf(match) === side) match.turnStartedAt = Math.min(now, match.turnStartedAt!);
    }, server);
    this.sendState(server, side, Number.isInteger(known) && known > 0 ? known : 0, now);
    return new Response(null, { status: 101, webSocket: client });
  }

  override async webSocketMessage(socket: WebSocket, data: string | ArrayBuffer): Promise<void> {
    const now = Date.now();
    const side = this.ctx.getTags(socket)[0] as Side;
    if (socket.readyState !== WebSocket.OPEN) return;
    if (typeof data !== "string") return socket.close(1003, "text only");
    if (data.length > MAX_MESSAGE_LENGTH) return socket.close(1009, "too long");
    if (!this.allow(side, now)) return socket.close(CLOSE_TOO_FAST, "too many messages");
    const match = this.current(now);
    if (!match) return socket.close(CLOSE_GONE, "gone");
    socket.serializeAttachment(now);

    const command = readCommand(data);
    if (!command) return socket.send(JSON.stringify({ t: "error", error: "bad_message" }));

    let outcome = rememberedOutcome(match, side, command.id);
    const isNew = outcome === undefined;
    if (command.c === "sync") {
      this.change(now);
      this.sendState(socket, side, command.ply, now);
      outcome = null;
    } else if (isNew) {
      this.change(now, () => {
        outcome = runCommand(match, this.board, side, command, now);
      });
    } else {
      this.change(now);
    }
    const answer = outcome ? { t: "nack", id: command.id, now, error: outcome } : { t: "ack", id: command.id, now };
    socket.send(JSON.stringify(answer));

    if (isNew && command.c === "offerRematch" && match.rematch.offer === other(side)) await this.makeRematch();
  }

  override async webSocketClose(_socket: WebSocket): Promise<void> {
    if (this.current(Date.now())) this.change(Date.now());
  }

  override async webSocketError(socket: WebSocket): Promise<void> {
    await this.webSocketClose(socket);
  }

  /** The one timer: flag falls, silent connections, unfinished rematches and erasure. It may come late. */
  override async alarm(): Promise<void> {
    this.alarmAt = null;
    if (!this.match) return;
    const now = Date.now();
    if (!this.current(now)) return this.erase();
    this.change(now);
    if (this.rematchPending) await this.makeRematch();
  }

  /** When this connection last sent a ping. Answering pings does not wake the object, so the runtime notes the time. */
  protected lastPing(socket: WebSocket): number {
    return this.ctx.getWebSocketAutoResponseTimestamp(socket)?.getTime() ?? 0;
  }

  // Shared by all handlers.

  /** The game, or null if it is not there or its time to be erased has come, even if the alarm is late. */
  private current(now: number): Match | null {
    return this.match && now < (eraseTime(this.match) ?? Infinity) ? this.match : null;
  }

  private get board(): Board {
    return (this.replayed ??= Board.replay(this.match!.moves));
  }

  private get rematchPending(): boolean {
    return this.match !== null && this.match.rematch.gameId !== null && !this.match.rematch.ready;
  }

  /** Settles clock and presence, makes the change, stores it, and tells the players if there is something new. */
  private change(now: number, edit?: () => void, except?: WebSocket): void {
    const match = this.match!;
    const plies = match.moves.length;
    const before = JSON.stringify(describe(match, this.board, "white", 0, 0));
    settleClock(match, this.board, now);
    this.settlePresence(now);
    edit?.();
    if (match.waiting && (match.turnStartedAt === null || match.turnStartedAt <= now)) delete match.waiting;
    const changed = JSON.stringify(describe(match, this.board, "white", 0, 0)) !== before;
    if (changed) match.version++;
    this.save();
    if (!changed) return;
    for (const side of SIDES) {
      for (const socket of this.liveSockets(side)) {
        if (socket !== except) this.sendState(socket, side, plies, now);
      }
    }
  }

  private settlePresence(now: number): void {
    for (const side of SIDES) {
      const seat = this.match!.seats[side];
      if (!seat || seat.awaySince !== null) continue;
      const heard = this.lastHeard(side);
      if (heard === null) {
        seat.awaySince = now;
      } else if (now - heard >= SILENT_AFTER) {
        for (const socket of this.liveSockets(side)) socket.close(CLOSE_SILENT, "silent");
        seat.awaySince = heard;
      }
    }
  }

  private liveSockets(side: Side): WebSocket[] {
    return this.ctx.getWebSockets(side).filter((socket) => socket.readyState === WebSocket.OPEN);
  }

  /** When a connected side was last heard from, or null if it is not connected. */
  private lastHeard(side: Side): number | null {
    const times = this.liveSockets(side).map((s) => Math.max(s.deserializeAttachment() as number, this.lastPing(s)));
    return times.length === 0 ? null : Math.max(...times);
  }

  private sendState(socket: WebSocket, side: Side, fromPly: number, now: number): void {
    socket.send(JSON.stringify(describe(this.match!, this.board, side, fromPly, now)));
  }

  private save(): void {
    if (!this.match) return;
    this.ctx.storage.kv.put(RECORD, this.match);
    const next = this.nextAlarm();
    if (next === this.alarmAt) return;
    this.alarmAt = next;
    void this.ctx.storage.setAlarm(next);
  }

  private nextAlarm(): number {
    const match = this.match!;
    const times = [eraseTime(match), flagTime(match), match.waiting ? match.turnStartedAt : null];
    if (match.status === "playing") {
      times.push(...SIDES.map((side) => this.lastHeard(side)).map((heard) => heard && heard + SILENT_AFTER));
    }
    if (this.rematchPending) times.push(Date.now() + 5 * SECOND);
    return Math.min(...times.filter((time) => time !== null));
  }

  /** A few messages at once are fine, a flood is not. Kept in memory: a flood keeps the object awake. */
  private allow(side: Side, now: number): boolean {
    const known = this.allowance.get(side) ?? { left: BURST, at: now };
    const left = Math.min(BURST, known.left + (Math.max(0, now - known.at) / SECOND) * PER_SECOND);
    this.allowance.set(side, { left: Math.max(0, left - 1), at: now });
    return left >= 1;
  }

  private makeRematch(): Promise<void> {
    return (this.rematching ??= this.tryRematch().finally(() => (this.rematching = null)));
  }

  /**
   * Makes the next game with colours swapped. The new game is noted with both players before it holds their ids, so
   * that a deletion always finds it. If anything fails half-way, the alarm tries again.
   */
  private async tryRematch(): Promise<void> {
    const match = this.match!;
    if (match.rematch.ready) return;
    const ids = { white: match.seats.white!.playerId, black: match.seats.black!.playerId };
    try {
      for (;;) {
        const code = (match.rematch.gameId ??= newInviteCode());
        this.save();
        const join = async (id: string | null): Promise<Player | null> => {
          const profile = id && (await this.env.PLAYERS.getByName(id).addGame(code));
          return profile ? { ...profile, playerId: id } : null;
        };
        const [white, black] = await Promise.all([join(ids.black), join(ids.white)]);
        const made =
          white && black && (await this.env.GAMES.getByName(code).openRematch(match.gameId, match.time, white, black));
        if (made) {
          this.change(Date.now(), () => (match.rematch.ready = true));
          return;
        }
        for (const id of SIDES.map((side) => ids[side])) {
          if (!id) continue;
          // An earlier try may have made the game although its answer was lost.
          if (!white || !black) await this.env.GAMES.getByName(code).forget(id);
          await this.env.PLAYERS.getByName(id).removeGame(code);
        }
        match.rematch.gameId = null;
        if (!white || !black) {
          this.change(Date.now(), () => (match.rematch.offer = null));
          return;
        }
      }
    } catch (error) {
      console.error("rematch will be tried again", error);
      this.save();
    }
  }

  /** Erases the game. The players' lists come first, so an interrupted erasure can be repeated. */
  private async erase(alreadyForgotten?: string): Promise<void> {
    const match = this.match;
    if (!match) return;
    match.gone = true;
    this.ctx.storage.kv.put(RECORD, match);
    this.alarmAt = null;
    await this.ctx.storage.setAlarm(Date.now() + MINUTE);
    for (const socket of this.ctx.getWebSockets()) socket.close(CLOSE_GONE, "gone");
    for (const side of SIDES) {
      const id = match.seats[side]?.playerId;
      if (id && id !== alreadyForgotten) await this.env.PLAYERS.getByName(id).removeGame(match.gameId);
    }
    this.match = null;
    this.replayed = null;
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
  }
}
