// Makes the archive that is copied to a server: node tools/pack.mjs. The result is dist/chess-server.tar.gz.
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { copyFileSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { buildServer } from "../node/build.mjs";

/** From https://nodejs.org/dist/v26.15.1/SHASUMS256.txt; change them together with NODE in deploy/install.sh. */
const NODE_SUMS = {
  x64: "382e7f8a496c242fcfa2063d23d7904cb5b0629a6cb059e26548f047511e41ae",
  arm64: "47740c479c839dec174bfffccda8207540211c4d33031759fa168472f2fa6420",
};

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const dist = join(root, "dist");
const folder = join(dist, "chess-server");
const program = await buildServer();
rmSync(folder, { recursive: true, force: true });
mkdirSync(folder, { recursive: true });
for (const name of readdirSync(join(root, "deploy"))) {
  // Linux does not run scripts with Windows line ends.
  let text = readFileSync(join(root, "deploy", name), "utf8").replaceAll("\r\n", "\n");
  for (const [kind, sum] of Object.entries(NODE_SUMS)) text = text.replace(`@SHA_${kind}@`, sum);
  if (text.includes("@SHA_")) throw new Error(`A checksum is missing in ${name}`);
  writeFileSync(join(folder, name), text);
}
copyFileSync(program, join(folder, "chess-server.mjs"));
copyFileSync(join(root, "../LICENSE"), join(folder, "LICENSE"));
execFileSync("tar", ["-czf", "chess-server.tar.gz", "chess-server"], { cwd: dist });
const archive = readFileSync(join(dist, "chess-server.tar.gz"));
const sum = createHash("sha256").update(archive).digest("hex");
console.log(`dist/chess-server.tar.gz, ${Math.round(archive.length / 1024)} KB, sha256 ${sum}`);
