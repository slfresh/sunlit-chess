import presets from "./presets.json";
import type { GameResult, Side } from "./rules";

export const SECOND = 1000;
export const MINUTE = 60 * SECOND;
export const HOUR = 60 * MINUTE;
export const DAY = 24 * HOUR;

export const INVITE_VALID = DAY;
export const REMATCH_VALID = 15 * MINUTE;
export const FINISHED_KEPT = 30 * DAY;
/** A player who has not used friend games for this long is erased. */
export const UNUSED_KEPT = 365 * DAY;
export const SILENT_AFTER = 40 * SECOND;
export const CLAIM_AFTER = 60 * SECOND;
export const MAX_BODY_BYTES = 1024;
export const MAX_MESSAGE_LENGTH = 512;

export const CLOSE_REPLACED = 4000;
export const CLOSE_SILENT = 4001;
export const CLOSE_GONE = 4004;
export const CLOSE_TOO_FAST = 4008;

export type HttpError =
  | "bad_request"
  | "unauthorized"
  | "not_found"
  | "own_invite"
  | "invite_used"
  | "already_started"
  | "game_over"
  | "too_large"
  | "rate_limited"
  | "unavailable";

export type Nack =
  | "game_over"
  | "not_started"
  | "stale"
  | "out_of_order"
  | "not_your_turn"
  | "illegal_move"
  | "no_offer"
  | "offer_too_soon"
  | "no_claim"
  | "not_finished"
  | "opponent_gone";

export interface TimeControl {
  initialMs: number;
  incrementMs: number;
}

export interface Profile {
  name: string;
  avatar: string;
}

export type SideChoice = Side | "random";

export interface StateMessage {
  t: "state";
  version: number;
  now: number;
  gameId: string;
  you: Side;
  status: "open" | "starting" | "playing" | "finished";
  time: TimeControl;
  players: Record<Side, { name: string | null; avatar: string | null } | null>;
  fromPly: number;
  moves: string[];
  clock: { white: number; black: number; running: Side | null };
  away: Record<Side, number | null>;
  drawOffer: Side | null;
  canClaimDraw: boolean;
  rematch: { offer: Side | null; gameId: string | null };
  result: GameResult | null;
  expiresAt: number | null;
}

const PLAIN_COMMANDS = [
  "resign",
  "offerDraw",
  "acceptDraw",
  "declineDraw",
  "claimDraw",
  "claimAbandoned",
  "offerRematch",
  "declineRematch",
] as const;

export type Command = { id: string } & (
  | { c: "move"; ply: number; uci: string }
  | { c: "sync"; ply: number }
  | { c: (typeof PLAIN_COMMANDS)[number] }
);

type Json = Record<string, unknown>;

const isObject = (value: unknown): value is Json =>
  typeof value === "object" && value !== null && !Array.isArray(value);
const isWhole = (value: unknown, min: number, max: number): value is number =>
  Number.isInteger(value) && (value as number) >= min && (value as number) <= max;
export const isRequestId = (value: unknown): value is string =>
  typeof value === "string" && /^[A-Za-z0-9_-]{8,40}$/.test(value);

/** Reads one live message, or returns null if it is not exactly what the protocol allows. */
export function readCommand(text: string): Command | null {
  let json: unknown;
  try {
    json = JSON.parse(text);
  } catch {
    return null;
  }
  if (!isObject(json) || json.t !== "cmd" || !isRequestId(json.id)) return null;
  const { id, c, ply, uci } = json;
  if (c === "move") {
    const valid = isWhole(ply, 0, 10_000) && typeof uci === "string" && /^[a-h][1-8][a-h][1-8][nbrq]?$/.test(uci);
    return valid ? { id, c, ply, uci } : null;
  }
  if (c === "sync") return isWhole(ply, 0, 10_000) ? { id, c, ply } : null;
  const plain = PLAIN_COMMANDS.find((name) => name === c);
  return plain ? { id, c: plain } : null;
}

export function readProfile(json: unknown): Profile | null {
  if (!isObject(json)) return null;
  const { name, avatar } = json;
  if (typeof name !== "string" || !presets.names.includes(name)) return null;
  if (typeof avatar !== "string" || !presets.avatars.includes(avatar)) return null;
  return { name, avatar };
}

export interface NewGame {
  id: string;
  time: TimeControl;
  side: SideChoice;
}

export function readNewGame(json: unknown): NewGame | null {
  if (!isObject(json) || !isRequestId(json.id) || !isObject(json.time)) return null;
  const { initialMs, incrementMs } = json.time;
  if (!isWhole(initialMs, MINUTE, 3 * HOUR) || initialMs % SECOND !== 0) return null;
  if (!isWhole(incrementMs, 0, MINUTE) || incrementMs % SECOND !== 0) return null;
  const side = json.side;
  if (side !== "white" && side !== "black" && side !== "random") return null;
  return { id: json.id, time: { initialMs, incrementMs }, side };
}

export function readDeletion(json: unknown): string | null {
  return isObject(json) && typeof json.deletionCode === "string" ? json.deletionCode : null;
}
