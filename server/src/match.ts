import { CLAIM_AFTER, FINISHED_KEPT, INVITE_VALID } from "./protocol";
import type { Command, Nack, Profile, StateMessage, TimeControl } from "./protocol";
import { Board } from "./rules";
import type { GameResult, Side } from "./rules";

const REMEMBERED_COMMANDS = 64;

export interface Seat {
  /** Null once the player has deleted their data, like the name and avatar. */
  playerId: string | null;
  name: string | null;
  avatar: string | null;
  awaySince: number | null;
  /** How many moves this side had made when it last offered a draw. */
  offeredAtMove: number;
  /** The last commands and their outcome, so that a repeated one changes nothing. */
  answered: [id: string, outcome: Nack | null][];
}

/** Everything the server keeps about one game. Changed only by the functions here, which never read the time. */
export interface Match {
  gameId: string;
  requestId: string;
  version: number;
  status: StateMessage["status"];
  time: TimeControl;
  seats: Record<Side, Seat | null>;
  moves: string[];
  left: Record<Side, number>;
  turnStartedAt: number | null;
  /** After a restart of our own server: `turnStartedAt` lies ahead, and the clock stands still until then. */
  waiting?: true;
  drawOffer: Side | null;
  result: GameResult | null;
  expiresAt: number | null;
  finishedAt: number | null;
  /** Being erased: no longer there for anybody. */
  gone: boolean;
  rematch: { offer: Side | null; gameId: string | null; ready: boolean };
}

export type Player = Profile & { playerId: string };

export const SIDES = ["white", "black"] as const;
export const other = (side: Side): Side => (side === "white" ? "black" : "white");

const newSeat = (player: Player, now: number): Seat => ({
  playerId: player.playerId,
  name: player.name,
  avatar: player.avatar,
  awaySince: now,
  offeredAtMove: -1,
  answered: [],
});

export function openMatch(
  gameId: string,
  requestId: string,
  time: TimeControl,
  side: Side,
  player: Player,
  now: number,
): Match {
  return {
    gameId,
    requestId,
    version: 1,
    status: "open",
    time,
    seats: { white: null, black: null, [side]: newSeat(player, now) },
    moves: [],
    left: { white: time.initialMs, black: time.initialMs },
    turnStartedAt: null,
    drawOffer: null,
    result: null,
    expiresAt: now + INVITE_VALID,
    finishedAt: null,
    gone: false,
    rematch: { offer: null, gameId: null, ready: false },
  };
}

export function takeSeat(match: Match, side: Side, player: Player, now: number): void {
  match.seats[side] = newSeat(player, now);
  match.status = "starting";
}

export const sideOf = (match: Match, playerId: string): Side | null =>
  SIDES.find((side) => match.seats[side]?.playerId === playerId) ?? null;

/** Whose turn it is. Every online game starts from the normal position. */
export const turnOf = (match: Match): Side => (match.moves.length % 2 === 0 ? "white" : "black");

/** When the running clock reaches zero, or null when none is running. */
export const flagTime = (match: Match): number | null =>
  match.turnStartedAt === null ? null : match.turnStartedAt + match.left[turnOf(match)];

/** When everything about this game has to be erased, or null while it is being played. */
export function eraseTime(match: Match): number | null {
  if (match.gone) return 0;
  return match.finishedAt === null ? match.expiresAt : match.finishedAt + FINISHED_KEPT;
}

export function finish(match: Match, result: GameResult, at: number): void {
  if (match.turnStartedAt !== null) {
    const side = turnOf(match);
    match.left[side] = Math.max(0, match.left[side] - Math.max(0, at - match.turnStartedAt));
  }
  match.status = "finished";
  match.result = result;
  match.turnStartedAt = null;
  match.drawOffer = null;
  match.expiresAt = null;
  match.finishedAt = at;
}

/** Ends the game if a side's time ran out, at the moment it ran out. Time is up when nothing is left. */
export function settleClock(match: Match, board: Board, now: number): boolean {
  const flag = flagTime(match);
  if (flag === null || now < flag) return false;
  finish(match, board.flagged(turnOf(match)), flag);
  return true;
}

export function startIfBothHere(match: Match, now: number): void {
  if (match.status !== "starting" || SIDES.some((side) => match.seats[side]?.awaySince !== null)) return;
  match.status = "playing";
  match.expiresAt = null;
  match.turnStartedAt = now;
}

/** Takes a player's identity out of the game. A running game is lost. */
export function forgetPlayer(match: Match, side: Side, now: number): void {
  if (match.status === "playing") finish(match, { winner: other(side), end: "abandoned" }, now);
  match.seats[side] = { ...match.seats[side]!, playerId: null, name: null, avatar: null, answered: [] };
  match.seats[side].awaySince ??= now;
  if (!match.rematch.ready) match.rematch = { offer: null, gameId: null, ready: false };
}

export function rememberedOutcome(match: Match, side: Side, id: string): Nack | null | undefined {
  return match.seats[side]!.answered.find(([known]) => known === id)?.[1];
}

/** Carries out a command and remembers the outcome. The clock and presence must have been settled for `now`. */
export function runCommand(match: Match, board: Board, side: Side, command: Command, now: number): Nack | null {
  const outcome = carryOut(match, board, side, command, now);
  const { answered } = match.seats[side]!;
  answered.push([command.id, outcome]);
  answered.splice(0, answered.length - REMEMBERED_COMMANDS);
  return outcome;
}

function carryOut(match: Match, board: Board, side: Side, command: Command, now: number): Nack | null {
  const rival = other(side);
  switch (command.c) {
    case "sync":
      return null;
    case "offerRematch":
      if (match.status !== "finished") return "not_finished";
      if (match.seats[rival]!.playerId === null) return "opponent_gone";
      match.rematch.offer ??= side;
      return null;
    case "declineRematch":
      if (match.status !== "finished") return "not_finished";
      if (match.rematch.offer === null || match.rematch.gameId !== null) return "no_offer";
      match.rematch.offer = null;
      return null;
    case "move":
      return move(match, board, side, command, now);
  }

  if (match.status === "finished") return "game_over";
  if (match.status !== "playing") return "not_started";
  switch (command.c) {
    case "resign":
      finish(match, { winner: rival, end: "resignation" }, now);
      return null;
    case "offerDraw": {
      if (match.drawOffer === rival) return agree(match, now);
      const seat = match.seats[side]!;
      const ownMoves = Math.floor((match.moves.length + (side === "white" ? 1 : 0)) / 2);
      if (match.drawOffer === side || seat.offeredAtMove >= ownMoves) return "offer_too_soon";
      seat.offeredAtMove = ownMoves;
      match.drawOffer = side;
      return null;
    }
    case "acceptDraw":
      return match.drawOffer === rival ? agree(match, now) : "no_offer";
    case "declineDraw":
      if (match.drawOffer !== rival) return "no_offer";
      match.drawOffer = null;
      return null;
    case "claimDraw": {
      const draw = board.claimableDraw();
      if (draw === null) return "no_claim";
      finish(match, draw, now);
      return null;
    }
    case "claimAbandoned": {
      const { awaySince } = match.seats[rival]!;
      if (awaySince === null || now - awaySince < CLAIM_AFTER) return "no_claim";
      finish(match, { winner: board.canMate(side) ? side : null, end: "abandoned" }, now);
      return null;
    }
  }
}

function agree(match: Match, now: number): null {
  finish(match, { winner: null, end: "agreement" }, now);
  return null;
}

function move(match: Match, board: Board, side: Side, command: Command & { c: "move" }, now: number): Nack | null {
  const { ply, uci } = command;
  const own = ply % 2 === (side === "white" ? 0 : 1);
  // Compared as moves, because castling can be written in two ways.
  const known = match.moves[ply];
  if (own && known !== undefined && Board.replay(match.moves.slice(0, ply)).play(uci) === known) return null;
  if (match.status === "finished") return "game_over";
  if (match.status !== "playing") return "not_started";
  if (ply < match.moves.length) return "stale";
  if (ply > match.moves.length) return "out_of_order";
  if (!own) return "not_your_turn";
  const played = board.play(uci);
  if (played === null) return "illegal_move";

  match.left[side] += match.time.incrementMs - Math.max(0, now - match.turnStartedAt!);
  match.moves.push(played);
  match.turnStartedAt = now;
  if (match.drawOffer === other(side)) match.drawOffer = null;
  const end = board.automaticEnd();
  if (end) finish(match, end, now);
  return null;
}

/** What one player is told. Never contains an id of the other player. */
export function describe(match: Match, board: Board, you: Side, fromPly: number, now: number): StateMessage {
  const running = match.turnStartedAt === null || match.waiting ? null : turnOf(match);
  const left = (side: Side) =>
    side === running ? Math.max(0, match.left[side] - Math.max(0, now - match.turnStartedAt!)) : match.left[side];
  const player = (side: Side) => {
    const seat = match.seats[side];
    return seat && { name: seat.name, avatar: seat.avatar };
  };
  const from = Math.min(fromPly, match.moves.length);
  return {
    t: "state",
    version: match.version,
    now,
    gameId: match.gameId,
    you,
    status: match.status,
    time: match.time,
    players: { white: player("white"), black: player("black") },
    fromPly: from,
    moves: match.moves.slice(from),
    clock: { white: left("white"), black: left("black"), running },
    away: { white: match.seats.white?.awaySince ?? null, black: match.seats.black?.awaySince ?? null },
    drawOffer: match.drawOffer,
    canClaimDraw: match.status === "playing" && board.claimableDraw() !== null,
    rematch: { offer: match.rematch.offer, gameId: match.rematch.ready ? match.rematch.gameId : null },
    result: match.result,
    expiresAt: match.expiresAt,
  };
}
