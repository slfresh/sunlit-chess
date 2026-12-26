// Runs the server on this PC only, with nothing kept after it stops: node tools/local.mjs [--port 8787] [--test]
// --test adds /test/... addresses that move the server's clock, and lifts the limits per address.
import { readFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";
import { build } from "esbuild";
import { Miniflare, convertV4MiniflareOptions } from "miniflare";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const { values: options } = parseArgs({
  options: { port: { type: "string", default: "8787" }, test: { type: "boolean", default: false } },
});
const config = JSON.parse(await readFile(join(root, "wrangler.jsonc"), "utf8"));

const bundle = await build({
  entryPoints: [join(root, options.test ? "test/harness.ts" : config.main)],
  bundle: true,
  write: false,
  format: "esm",
  target: "es2024",
  external: ["cloudflare:*"],
});

const settings = {
  host: "127.0.0.1",
  port: Number(options.port),
  modules: true,
  script: bundle.outputFiles[0].text,
  compatibilityDate: config.compatibility_date,
  durableObjects: Object.fromEntries(
    config.durable_objects.bindings.map(({ name, class_name }) => [name, { className: class_name, useSQLite: true }]),
  ),
  ratelimits: Object.fromEntries(
    config.ratelimits.map(({ name, namespace_id, simple }) => [
      name,
      { namespace_id, simple: options.test ? { ...simple, limit: 1e6 } : simple },
    ]),
  ),
};
const server = new Miniflare(convertV4MiniflareOptions(settings));
console.log(`READY ${(await server.ready).origin}`);

const stop = async () => {
  await server.dispose();
  process.exit(0);
};
process.on("SIGINT", stop);
process.on("SIGTERM", stop);
// The Dart tests end the server by closing its input, which also works when they crash.
if (options.test) process.stdin.on("end", stop).resume();
