import { DurableObject } from "cloudflare:workers";
import { newInviteCode, sameHash } from "./codes";
import type { Env } from "./env";
import { DAY, HOUR, INVITE_VALID, MINUTE, UNUSED_KEPT } from "./protocol";
import type { HttpError, NewGame, Profile } from "./protocol";
import type { Side } from "./rules";

const RECORD = "player";
const GAMES_PER_HOUR = 30;

interface Guest extends Profile {
  playerId: string;
  secretHash: string;
  /** Every game that may hold this player's id. A game is listed before it learns the id. */
  games: string[];
  /** Games made in the last day, so that a repeated request gives the same game. */
  made: { requestId: string; gameId: string; at: number }[];
  deleting: boolean;
  /** The last day the player used friend games. Only the day: nobody needs to know more. */
  usedOn?: number;
}

/** One guest, named by player id. */
export class PlayerDO extends DurableObject<Env> {
  private guest: Guest | null;
  /** Requests that may still write this player's id into a game. */
  private readonly busy = new Set<Promise<unknown>>();

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx, env);
    this.guest = ctx.storage.kv.get<Guest>(RECORD) ?? null;
    if (this.guest && !this.guest.deleting && this.guest.usedOn === undefined) this.markUsed();
  }

  register(playerId: string, secretHash: string, profile: Profile): void {
    if (this.guest) throw new Error("This player id is taken");
    this.guest = { ...profile, playerId, secretHash, games: [], made: [], deleting: false };
    this.markUsed();
  }

  check(secretHash: string): boolean {
    if (!this.guest || this.guest.deleting || !sameHash(this.guest.secretHash, secretHash)) return false;
    this.markUsed();
    return true;
  }

  update(secretHash: string, profile: Profile): HttpError | null {
    if (!this.check(secretHash)) return "unauthorized";
    Object.assign(this.guest!, profile);
    this.save();
    return null;
  }

  createGame(secretHash: string, game: NewGame): Promise<{ gameId: string; expiresAt: number } | HttpError> {
    return this.track(async () => {
      if (!this.check(secretHash)) return "unauthorized";
      const guest = this.guest!;
      const now = Date.now();
      this.forgetOldRequests(now);
      let made = guest.made.find(({ requestId }) => requestId === game.id);
      if (made && !guest.games.includes(made.gameId)) return "not_found";
      if (!made) {
        if (guest.made.filter(({ at }) => now - at < HOUR).length >= GAMES_PER_HOUR) return "rate_limited";
        made = { requestId: game.id, gameId: newInviteCode(), at: now };
        guest.made.push(made);
        guest.games.push(made.gameId);
        this.save();
      }
      const { playerId, name, avatar } = guest;
      const player = { playerId, name, avatar };
      while (!(await this.env.GAMES.getByName(made.gameId).open(game.id, game.time, game.side, player, made.at))) {
        // Somebody else has this code. With 31^8 codes this is a formality.
        this.removeGame(made.gameId);
        made.gameId = newInviteCode();
        guest.games.push(made.gameId);
        this.save();
      }
      return { gameId: made.gameId, expiresAt: made.at + INVITE_VALID };
    });
  }

  join(secretHash: string, gameId: string): Promise<{ gameId: string; side: Side } | HttpError> {
    return this.track(async () => {
      if (!this.check(secretHash)) return "unauthorized";
      const { playerId, name, avatar, games } = this.guest!;
      const known = games.includes(gameId);
      this.addGame(gameId);
      const answer = await this.env.GAMES.getByName(gameId).join({ playerId, name, avatar });
      if (answer === "white" || answer === "black") return { gameId, side: answer };
      if (!known) this.removeGame(gameId);
      return answer;
    });
  }

  /** Lists a game and returns the current name and avatar, or null if the player is gone. */
  addGame(gameId: string): Profile | null {
    const guest = this.guest;
    if (!guest || guest.deleting) return null;
    if (!guest.games.includes(gameId)) {
      guest.games.push(gameId);
      this.save();
    }
    return { name: guest.name, avatar: guest.avatar };
  }

  removeGame(gameId: string): void {
    if (!this.guest?.games.includes(gameId)) return;
    this.guest.games = this.guest.games.filter((known) => known !== gameId);
    this.forgetOldRequests(Date.now());
    this.save();
  }

  async erase(secretHash: string): Promise<HttpError | null> {
    if (!this.check(secretHash)) return "unauthorized";
    await this.eraseEverything();
    return null;
  }

  /** The deletion code led to this player id, which proves that the caller has the code. */
  async eraseByCode(): Promise<HttpError | null> {
    if (!this.guest) return "not_found";
    await this.eraseEverything();
    return null;
  }

  /** Finishes a deletion that was interrupted, or erases a player nobody has used for a long time. */
  override async alarm(): Promise<void> {
    if (!this.guest) return;
    const due = this.guest.usedOn! + UNUSED_KEPT;
    if (this.guest.deleting || Date.now() >= due) await this.eraseEverything();
    else await this.ctx.storage.setAlarm(due);
  }

  private markUsed(): void {
    const today = Math.floor(Date.now() / DAY) * DAY;
    if (this.guest!.usedOn === today) return;
    this.guest!.usedOn = today;
    this.save();
    void this.ctx.storage.setAlarm(today + UNUSED_KEPT);
  }

  private async eraseEverything(): Promise<void> {
    const guest = this.guest!;
    guest.deleting = true;
    this.save();
    await this.ctx.storage.setAlarm(Date.now() + MINUTE);
    await Promise.allSettled(this.busy);
    // One after the other: a game waits for its rematch to be made, and the rematch comes later in this list.
    for (const gameId of [...guest.games]) {
      await this.env.GAMES.getByName(gameId).forget(guest.playerId);
      this.removeGame(gameId);
    }
    this.guest = null;
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
  }

  private track<T>(work: () => Promise<T>): Promise<T> {
    const running = work();
    this.busy.add(running);
    return running.finally(() => this.busy.delete(running));
  }

  private forgetOldRequests(now: number): void {
    this.guest!.made = this.guest!.made.filter(({ at }) => now - at < INVITE_VALID);
  }

  private save(): void {
    this.ctx.storage.kv.put(RECORD, this.guest);
  }
}
