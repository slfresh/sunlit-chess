import { fileURLToPath } from "node:url";
import { defineConfig } from "vitest/config";

const at = (path: string) => fileURLToPath(new URL(path, import.meta.url));

/** The same tests as on Cloudflare's runtime, and more, against our own server in Node. */
export default defineConfig({
  resolve: {
    alias: {
      "cloudflare:workers": at("./node/testing/workers.ts"),
      "cloudflare:test": at("./node/testing/test.ts"),
      "#worker": at("./src/index.ts"),
    },
  },
  test: { include: ["test/**/*.test.ts", "node/**/*.test.ts"], testTimeout: 15_000 },
});
