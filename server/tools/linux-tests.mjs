// Packs the tests of the finished program into one file that needs nothing but Node, to run them on a Linux machine:
// node tools/linux-tests.mjs FOLDER. There: CHESS_PROGRAM=chess-server.mjs CHESS_WRANGLER=wrangler.jsonc node tests.mjs
import { copyFileSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { build } from "esbuild";
import { buildServer } from "../node/build.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const folder = process.argv[2];
mkdirSync(folder, { recursive: true });
copyFileSync(await buildServer(), join(folder, "chess-server.mjs"));
copyFileSync(join(root, "wrangler.jsonc"), join(folder, "wrangler.jsonc"));
const vitest = `
  import assert from "node:assert/strict";
  import { afterEach, before, describe, it as test } from "node:test";
  export { afterEach, before as beforeAll, describe };
  export const it = (name, work) => test(name, () => work());
  it.each = (all) => (name, work) => all.forEach((one) => test(name.replace("%s", one), () => work(one)));
  const same = (a, b) => { try { assert.deepEqual(a, b); return true; } catch { return false; } };
  const has = (a, b) => typeof b === "string" ? String(a).includes(b) : a.some((one) => same(one, b));
  const throwsWith = (call, text) => { try { call(); return false; } catch (e) { return !text || e.message.includes(text); } };
  const checks = {
    toBe: Object.is,
    toEqual: (a, b) => same(JSON.parse(JSON.stringify(a)), JSON.parse(JSON.stringify(b))),
    toBeGreaterThan: (a, b) => a > b,
    toBeGreaterThanOrEqual: (a, b) => a >= b,
    toBeLessThanOrEqual: (a, b) => a <= b,
    toContain: has,
    toMatch: (a, b) => b.test(a),
    toBeNull: (a) => a === null,
    toBeInstanceOf: (a, b) => a instanceof b,
    toThrow: throwsWith,
  };
  const show = (a) => (typeof a === "function" ? "the call" : JSON.stringify(a)?.slice(0, 300));
  export function expect(a) {
    const made = (wanted) => Object.fromEntries(Object.entries(checks).map(([name, check]) => [name, (b) => {
      if (check(a, b) !== wanted) throw new Error(show(a) + (wanted ? " " : " not ") + name + " " + show(b));
    }]));
    const toThrow = async (text) => {
      const error = await a.then(() => null, (e) => e);
      if (!error || !error.message.includes(text)) throw new Error("rejected with " + error);
    };
    return { ...made(true), not: made(false), rejects: { toThrow } };
  }
`;
await build({
  entryPoints: [join(root, "node/server.test.ts")],
  outfile: join(folder, "tests.mjs"),
  bundle: true,
  platform: "node",
  format: "esm",
  target: "node22",
  external: ["./build.mjs"],
  banner: { js: 'import { createRequire } from "node:module"; const require = createRequire(import.meta.url);' },
  plugins: [
    {
      name: "vitest-in-small",
      setup({ onResolve, onLoad }) {
        onResolve({ filter: /^vitest$/ }, () => ({ path: "vitest", namespace: "small" }));
        onLoad({ filter: /.*/, namespace: "small" }, () => ({ contents: vitest, resolveDir: root }));
      },
    },
  ],
});
