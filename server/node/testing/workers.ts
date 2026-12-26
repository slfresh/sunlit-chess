/** Stands in for "cloudflare:workers" in the tests, so that they check our own server with the same words. */
import { tmpdir } from "node:os";
import { join } from "node:path";
import { mkdtempSync } from "node:fs";
import "../globals";
import { Host } from "../host";
import { LIMITS, Limiter } from "../limits";

export { DurableObject } from "../workers";

const { default: worker, GameDO, PlayerDO } = await import("../../src/index");

export const file = join(mkdtempSync(join(tmpdir(), "chess-test-")), "chess.db");
export const host = new Host({
  file,
  objects: { GAMES: GameDO, PLAYERS: PlayerDO },
  env: Object.fromEntries(Object.entries(LIMITS).map(([name, l]) => [name, new Limiter(l.limit, l.period)])),
  onBroken: (error) => {
    throw error;
  },
  rings: false,
});

for (const space of ["GAMES", "PLAYERS"]) {
  const { getByName } = host.env[space];
  const named = (name: string) => {
    const stub = getByName(name);
    return new Proxy(stub, {
      get: (_, key) => (key === "space" ? space : key === "objectName" ? name : stub[key as string]),
    });
  };
  Object.assign(host.env[space], { getByName: named, get: named, space });
}

export const env = host.env;
export const exports = {
  default: {
    fetch: (url: string, init: RequestInit) => worker.fetch(new Request(url, { ...init, duplex: "half" } as RequestInit) as any, env as any),
  },
};
