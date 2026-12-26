/** The real server plus a way to move its clock, for the Dart client's tests. Never deployed: see tools/local.mjs. */
import worker, { GameDO as RealGameDO } from "../src/index";
import type { Env } from "../src/env";

export { PlayerDO } from "../src/index";

const realNow = Date.now.bind(Date);
let ahead = 0;
let aheadBefore = 0;
let movedAt = 0;
Date.now = () => realNow() + ahead;

export class GameDO extends RealGameDO {
  protected override lastPing(socket: WebSocket): number {
    const pinged = super.lastPing(socket);
    return pinged && pinged + (pinged >= movedAt ? ahead : aheadBefore);
  }

  async ring(): Promise<void> {
    await this.alarm();
  }

  /** Forgets everything in memory and cuts all connections, like a server restart. */
  restart(): void {
    this.ctx.abort("restart");
  }
}

export default {
  async fetch(request, env): Promise<Response> {
    const { pathname, searchParams } = new URL(request.url);
    const game = env.GAMES.getByName(searchParams.get("game") ?? "") as DurableObjectStub<GameDO>;
    switch (pathname) {
      case "/test/pass":
        [aheadBefore, movedAt] = [ahead, realNow()];
        ahead += Number(searchParams.get("ms"));
        return new Response(String(Date.now()));
      case "/test/alarm":
        await game.ring();
        return new Response("ok");
      case "/test/restart":
        await game.restart().catch(() => {});
        return new Response("ok");
      default:
        return worker.fetch(request as Parameters<typeof worker.fetch>[0], env);
    }
  },
} satisfies ExportedHandler<Env>;
