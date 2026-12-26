// Plays many games at once against our own server: node tools/load.mjs [games] [seconds]. Prints how long answers take.
import { spawn } from "node:child_process";
import { mkdtempSync, statSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { WebSocket } from "ws";
import { buildServer } from "../node/build.mjs";

const [games, seconds] = [Number(process.argv[2] ?? 500), Number(process.argv[3] ?? 30)];
const file = join(mkdtempSync(join(tmpdir(), "chess-load-")), "chess.db");
const child = spawn(process.execPath, ["--no-warnings", await buildServer({ test: true })], {
  env: { ...process.env, CHESS_DB: file, CHESS_PORT: "0" },
  stdio: ["pipe", "pipe", "inherit"],
});
const address = await new Promise((ready) => {
  child.stdout.on("data", (text) => /READY (\S+)/.test(text) && ready(/READY (\S+)/.exec(text)[1]));
});
const call = async (method, path, authorization, json) => {
  const headers = { ...(authorization ? { authorization } : {}) };
  const response = await fetch(address + path, { method, headers, body: json && JSON.stringify(json) });
  if (!response.ok) throw new Error(`${path}: ${response.status}`);
  return response.json();
};
const guest = async () => {
  const { playerId, secret } = await call("POST", "/v1/guests", null, { name: "Quiet Rook", avatar: "fox" });
  return `Bearer ${playerId}.${secret}`;
};
const took = [];
let end = Infinity;
const connect = async (authorization, gameId) => {
  const line = new WebSocket(`${address.replace("http", "ws")}/v1/games/${gameId}/socket`, { headers: { authorization } });
  const waiting = new Map();
  const pings = setInterval(() => line.send("ping"), 15_000).unref();
  line.on("close", (code) => {
    clearInterval(pings);
    if (performance.now() < end) console.log(`cut with ${code}`);
  });
  line.on("message", (data) => {
    if (String(data) === "pong") return;
    const message = JSON.parse(data);
    if (message.t === "error") throw new Error(`refused: ${message.error}`);
    waiting.get(message.id)?.(message);
  });
  await new Promise((resolve, reject) => line.on("open", resolve).on("error", reject));
  return (ply, uci) =>
    new Promise((resolve) => {
      const [id, at] = [`load-ply-${ply}`, performance.now()];
      waiting.set(id, (answer) => {
        took.push(performance.now() - at);
        if (answer.t !== "ack") console.log("refused", answer);
        waiting.delete(id);
        resolve();
      });
      line.send(JSON.stringify({ t: "cmd", id, c: "move", ply, uci }));
    });
};
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const started = performance.now();
const boards = [];
for (let i = 0; i < games; i += 50) {
  boards.push(
    ...(await Promise.all(
      Array.from({ length: Math.min(50, games - i) }, async () => {
        const [white, black] = [await guest(), await guest()];
        const time = { initialMs: 1_800_000, incrementMs: 0 };
        const { gameId } = await call("POST", "/v1/games", white, { id: "request-1", time, side: "white" });
        await call("POST", `/v1/invites/${gameId}/join`, black);
        return [await connect(white, gameId), await connect(black, gameId)];
      }),
    )),
  );
}
console.log(`${games} games made in ${((performance.now() - started) / 1000).toFixed(1)} s`);
// No pawn or capture comes back, so nobody can claim or end a game by itself for a while.
const cycle = ["g1f3", "g8f6", "b1c3", "b8c6", "f3g1", "f6g8", "c3b1", "c6b8"];
end = performance.now() + seconds * 1000;
await Promise.all(
  boards.map(async (sides) => {
    await sleep(Math.random() * 3000);
    for (let ply = 0; performance.now() < end && ply < 30; ply++) {
      await sides[ply % 2](ply, ply < 2 ? ["e2e4", "e7e5"][ply] : cycle[(ply - 2) % 8]);
      // A quick game: a move every one to three seconds in each game.
      await sleep(1000 + Math.random() * 2000);
    }
  }),
);

took.sort((a, b) => a - b);
const at = (part) => `${took[Math.floor(took.length * part)].toFixed(1)} ms`;
console.log(`${took.length} moves; half within ${at(0.5)}, 95% within ${at(0.95)}, 99% within ${at(0.99)}, all ${at(0.9999)}`);
const healthy = await fetch(`${address}/health`).then((r) => r.ok);
if (!healthy) console.log("not healthy");
console.log(`database ${(statSync(file).size / 1024 / games).toFixed(1)} KB a game, process ${child.pid}`);
if (process.argv.includes("--wait")) await sleep(8000);
child.stdin.end();
child.on("exit", () => process.exit(0));
