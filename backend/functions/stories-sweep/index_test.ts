import { assert, assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { handle, type SweepDeps } from "./index.ts";

// ---- G-019 ---------------------------------------------------------------
// The preflight must be answered before any auth or database work, so the
// deps here fail loudly if they are touched at all.

Deno.test("cors: OPTIONS preflight with no JWT answers 2xx with CORS headers", async () => {
  const touched: string[] = [];
  const deps: SweepDeps = {
    authenticate: () => {
      touched.push("auth");
      return Promise.reject(new Error("preflight must not authenticate"));
    },
    admin: () => {
      touched.push("admin");
      throw new Error("preflight must not open a client");
    },
    now: () => Date.parse("2026-12-21T12:00:00Z"),
  };
  const res = await handle(new Request("https://x.test/stories-sweep", { method: "OPTIONS" }), deps);
  assert(res.status >= 200 && res.status < 300, `status ${res.status}`);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  assert(res.headers.get("Access-Control-Allow-Headers")?.includes("authorization"));
  assert(res.headers.get("Access-Control-Allow-Methods")?.includes("POST"));
  assert(res.headers.get("Access-Control-Allow-Methods")?.includes("OPTIONS"));
  assertEquals(touched, []);
});
