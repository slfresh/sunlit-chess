// Makes the one file that runs on a server: node node/build.mjs [--test]. The result is dist/chess-server.mjs.
// --test adds /test/... addresses that move the server's clock, and lifts the limits per address: dist/test-server.mjs.
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { build } from "esbuild";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");

export async function buildServer({ test = false } = {}) {
  const outfile = join(root, "dist", test ? "test-server.mjs" : "chess-server.mjs");
  await build({
    entryPoints: [join(root, "node/main.ts")],
    outfile,
    bundle: true,
    platform: "node",
    format: "esm",
    target: "node22",
    alias: {
      "#worker": join(root, test ? "test/harness.ts" : "src/index.ts"),
      "cloudflare:workers": join(root, "node/workers.ts"),
    },
    define: { TEST: String(test) },
    // `ws` is written in the older style and asks for Node's own parts with require.
    banner: { js: 'import { createRequire } from "node:module"; const require = createRequire(import.meta.url);' },
  });
  return outfile;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  console.log(await buildServer({ test: process.argv.includes("--test") }));
}
