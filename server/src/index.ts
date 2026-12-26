import {
  newDeletionCode,
  newSecret,
  playerIdFor,
  readDeletionCode,
  readInviteCode,
  sha256,
  showDeletionCode,
} from "./codes";
import type { Env } from "./env";
import {
  appLinks,
  deleteFailedPage,
  deletePage,
  deletedPage,
  invitePage,
  invitePicture,
  noInvitePage,
  privacyPage,
  sourcePage,
} from "./pages";
import { MAX_BODY_BYTES, readDeletion, readNewGame, readProfile } from "./protocol";
import type { HttpError } from "./protocol";

export { GameDO } from "./game";
export { PlayerDO } from "./player";

const STATUS: Record<HttpError, number> = {
  bad_request: 400,
  unauthorized: 401,
  not_found: 404,
  own_invite: 409,
  invite_used: 409,
  already_started: 409,
  game_over: 409,
  too_large: 413,
  rate_limited: 429,
  unavailable: 503,
};

class Refusal extends Error {
  constructor(readonly code: HttpError) {
    super(code);
  }
}

export default {
  async fetch(request, env): Promise<Response> {
    const { pathname } = new URL(request.url);
    try {
      return pathname.startsWith("/v1/") ? await api(request, env, pathname) : await pages(request, env, pathname);
    } catch (error) {
      if (error instanceof Refusal) return Response.json({ error: error.code }, { status: STATUS[error.code] });
      console.error("request failed", error);
      return Response.json({ error: "unavailable" satisfies HttpError }, { status: STATUS.unavailable });
    }
  },
} satisfies ExportedHandler<Env>;

async function api(request: Request, env: Env, pathname: string): Promise<Response> {
  const [, , kind, code, action] = pathname.split("/");
  const parts = pathname.split("/").length - 2;
  const route = `${request.method} ${kind}${parts > 1 ? "/:code" : ""}${parts > 2 ? `/${action}` : ""}`;
  if (parts > 3) throw new Refusal("not_found");

  switch (route) {
    case "POST guests": {
      await limit(request, env.LIMIT_GUESTS);
      const profile = readProfile(await readJson(request)) ?? refuse("bad_request");
      const deletionCode = newDeletionCode();
      const playerId = await playerIdFor(deletionCode);
      const secret = newSecret();
      await env.PLAYERS.getByName(playerId).register(playerId, await sha256(secret), profile);
      return Response.json({ playerId, secret, deletionCode: showDeletionCode(deletionCode) }, { status: 201 });
    }
    case "PUT me": {
      await limit(request, env.LIMIT_GAMES);
      const { player, secretHash } = await signedIn(request, env);
      const profile = readProfile(await readJson(request)) ?? refuse("bad_request");
      return done(await player.update(secretHash, profile));
    }
    case "DELETE me": {
      await limit(request, env.LIMIT_GAMES);
      const { player, secretHash } = await signedIn(request, env);
      return done(await player.erase(secretHash));
    }
    case "POST delete": {
      await limit(request, env.LIMIT_DELETION);
      return done(await deleteByCode(env, readDeletion(await readJson(request))));
    }
    case "POST games": {
      await limit(request, env.LIMIT_GAMES);
      const { player, secretHash } = await signedIn(request, env);
      const made = await player.createGame(secretHash, readNewGame(await readJson(request)) ?? refuse("bad_request"));
      if (typeof made === "string") throw new Refusal(made);
      const link = `${new URL(request.url).origin}/i/${made.gameId}`;
      return Response.json({ gameId: made.gameId, link, expiresAt: made.expiresAt }, { status: 201 });
    }
    case "GET invites/:code": {
      await limit(request, env.LIMIT_GAMES);
      await checkSignedIn(request, env);
      const preview = await env.GAMES.getByName(inviteCode(code)).preview();
      return typeof preview === "string" ? done(preview) : Response.json(preview);
    }
    case "POST invites/:code/join": {
      await limit(request, env.LIMIT_GAMES);
      const { player, secretHash } = await signedIn(request, env);
      const joined = await player.join(secretHash, inviteCode(code));
      return typeof joined === "string" ? done(joined) : Response.json(joined);
    }
    case "DELETE games/:code": {
      await limit(request, env.LIMIT_GAMES);
      const playerId = await checkSignedIn(request, env);
      const onlyOpen = new URL(request.url).searchParams.get("only") === "open";
      return done(await env.GAMES.getByName(inviteCode(code)).cancel(playerId, onlyOpen));
    }
    case "GET games/:code/socket": {
      await limit(request, env.LIMIT_GAMES);
      if (request.headers.get("upgrade")?.toLowerCase() !== "websocket") throw new Refusal("bad_request");
      const playerId = await checkSignedIn(request, env);
      // A fresh request: nothing the caller sent may pass as something the Worker has checked.
      const headers = { upgrade: "websocket", "x-player-id": playerId };
      const ply = new URL(request.url).searchParams.get("ply") ?? "0";
      const url = `https://game/?ply=${encodeURIComponent(ply)}`;
      return env.GAMES.getByName(inviteCode(code)).fetch(url, { headers });
    }
    default:
      throw new Refusal("not_found");
  }
}

async function pages(request: Request, env: Env, pathname: string): Promise<Response> {
  if (request.method === "POST" && pathname === "/delete") {
    let error: HttpError | null;
    try {
      await limit(request, env.LIMIT_DELETION);
      error = await deleteByCode(env, new URLSearchParams(await readText(request)).get("code"));
    } catch (failure) {
      if (!(failure instanceof Refusal)) console.error("deletion failed", failure);
      error = failure instanceof Refusal ? failure.code : "unavailable";
    }
    return error ? deleteFailedPage(error, STATUS[error]) : deletedPage();
  }
  if (request.method !== "GET" && request.method !== "HEAD") throw new Refusal("not_found");
  if (pathname === "/delete") return deletePage();
  if (pathname === "/privacy" && env.OWNER && env.CONTACT) return privacyPage(env.OWNER, env.CONTACT);
  if (pathname === "/source" && env.SOURCE) return sourcePage(env.SOURCE);
  if (pathname.startsWith("/i/")) {
    const code = readInviteCode(pathname.slice(3));
    const android = /android/i.test(request.headers.get("user-agent") ?? "");
    return code ? invitePage(code, new URL(request.url), { app: env.APP, inStore: env.APP_IN_STORE === "yes", android }) : noInvitePage();
  }
  if (pathname === "/invite.jpg") return invitePicture();
  if (pathname === "/.well-known/assetlinks.json" && env.APP && env.APP_CERTS) return appLinks(env.APP, env.APP_CERTS);
  throw new Refusal("not_found");
}

function refuse(code: HttpError): never {
  throw new Refusal(code);
}

function done(error: HttpError | null): Response {
  if (error) throw new Refusal(error);
  return Response.json({});
}

const inviteCode = (text: string | undefined) => readInviteCode(text) ?? refuse("not_found");

async function deleteByCode(env: Env, text: string | null): Promise<HttpError | null> {
  const code = readDeletionCode(text);
  return code ? env.PLAYERS.getByName(await playerIdFor(code)).eraseByCode() : "bad_request";
}

/** Reads who is asking. The player object itself compares the secret. */
async function signedIn(request: Request, env: Env) {
  const [, playerId, secret] =
    /^Bearer ([0-9a-f]{32})\.([A-Za-z0-9_-]{43})$/.exec(request.headers.get("authorization") ?? "") ?? [];
  if (!playerId || !secret) throw new Refusal("unauthorized");
  return { playerId, secretHash: await sha256(secret), player: env.PLAYERS.getByName(playerId) };
}

async function checkSignedIn(request: Request, env: Env): Promise<string> {
  const { playerId, secretHash, player } = await signedIn(request, env);
  if (!(await player.check(secretHash))) throw new Refusal("unauthorized");
  return playerId;
}

/** The address is only counted, by Cloudflare's limiter or our own, and never stored. */
async function limit(request: Request, limiter: RateLimit): Promise<void> {
  const { success } = await limiter.limit({ key: request.headers.get("cf-connecting-ip") ?? "local" });
  if (!success) throw new Refusal("rate_limited");
}

/** Reads at most the allowed number of bytes, whatever the length header says. */
async function readText(request: Request): Promise<string> {
  const chunks: Uint8Array[] = [];
  let size = 0;
  for await (const chunk of request.body ?? []) {
    size += chunk.byteLength;
    if (size > MAX_BODY_BYTES) throw new Refusal("too_large");
    chunks.push(chunk);
  }
  return new TextDecoder().decode(await new Blob(chunks).arrayBuffer());
}

async function readJson(request: Request): Promise<unknown> {
  try {
    return JSON.parse(await readText(request));
  } catch (error) {
    throw error instanceof Refusal ? error : new Refusal("bad_request");
  }
}
