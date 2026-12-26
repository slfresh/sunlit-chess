import { mkdirSync, readdirSync, renameSync, rmSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { networkOf } from "./limits";
import { serve } from "./server";
import { backUp } from "./store";

declare const TEST: boolean;

const [command, argument] = process.argv.slice(2);
const COPIES = 3;
const file = resolve(process.env.CHESS_DB ?? "chess.db");

if (command === "backup" && argument) {
  keepCopy(resolve(argument));
} else if (command === undefined) {
  await run();
} else {
  console.error("Usage: chess-server.mjs [backup FOLDER]\nSettings: CHESS_DB, CHESS_ORIGIN, CHESS_HOST, CHESS_PORT, CHESS_PROXY, CHESS_OWNER, CHESS_CONTACT, CHESS_SOURCE, CHESS_APP, CHESS_APP_CERTS, CHESS_APP_IN_STORE");
  process.exit(2);
}

/** One copy a day, the last three days. Longer would keep what players have deleted. */
function keepCopy(folder: string): void {
  mkdirSync(folder, { recursive: true });
  const unfinished = join(folder, "unfinished.db");
  rmSync(unfinished, { force: true });
  backUp(file, unfinished);
  const name = `chess-${new Date().toISOString().slice(0, 10)}.db`;
  renameSync(unfinished, join(folder, name));
  const copies = readdirSync(folder).filter((known) => /^chess-\d{4}-\d\d-\d\d\.db$/.test(known));
  for (const old of copies.sort().slice(0, -COPIES)) rmSync(join(folder, old));
  console.log(`saved ${join(folder, name)}`);
}

async function run(): Promise<void> {
  const origin = process.env.CHESS_ORIGIN?.replace(/\/+$/, "");
  if (origin && !/^https?:\/\/[a-z0-9.-]+(:\d+)?$/i.test(origin)) {
    throw new Error(`CHESS_ORIGIN has to look like https://chess.example.com, not ${origin}`);
  }
  const app = process.env.CHESS_APP, appCerts = process.env.CHESS_APP_CERTS;
  if (app && !/^[A-Za-z]\w*(\.[A-Za-z]\w*)+$/.test(app)) throw new Error(`CHESS_APP has to look like com.example.chess, not ${app}`);
  if (appCerts && !/^([0-9A-F]{2}(:[0-9A-F]{2}){31})(,[0-9A-F]{2}(:[0-9A-F]{2}){31})*$/.test(appCerts)) {
    throw new Error("CHESS_APP_CERTS has to be SHA-256 fingerprints like AB:CD:..., with commas between them");
  }
  // Memory and disk may differ now. The service manager starts the server again with what is on the disk.
  const giveUp = (why: string) => (error: unknown) => {
    console.error(why, error);
    process.exit(1);
  };
  process.on("uncaughtException", giveUp("unexpected error"));
  mkdirSync(dirname(file), { recursive: true });
  const server = await serve({
    file,
    host: process.env.CHESS_HOST ?? "127.0.0.1",
    port: Number(process.env.CHESS_PORT ?? 8787),
    ...(origin ? { origin } : {}),
    ...(process.env.CHESS_PROXY ? { proxies: networkOf(process.env.CHESS_PROXY) } : {}),
    ...(process.env.CHESS_OWNER ? { owner: process.env.CHESS_OWNER } : {}),
    ...(process.env.CHESS_CONTACT ? { contact: process.env.CHESS_CONTACT } : {}),
    ...(process.env.CHESS_SOURCE ? { source: process.env.CHESS_SOURCE } : {}),
    ...(app ? { app } : {}),
    ...(appCerts ? { appCerts } : {}),
    ...(process.env.CHESS_APP_IN_STORE ? { appInStore: process.env.CHESS_APP_IN_STORE } : {}),
    unlimited: TEST,
    onBroken: giveUp("the database refused a write"),
  });
  if (origin) console.log(`public address ${origin}`);
  console.log(`READY ${server.address}`);
  let stopping = false;
  const stop = async () => {
    if (stopping) return;
    stopping = true;
    await server.stop();
    process.exit(0);
  };
  process.on("SIGINT", stop).on("SIGTERM", stop);
  // The Dart tests end the server by closing its input, which also works when they crash.
  if (TEST) process.stdin.on("end", stop).resume();
}
