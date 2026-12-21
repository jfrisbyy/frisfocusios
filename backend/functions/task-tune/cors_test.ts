import { assert, assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { requireAuth } from "../_shared/auth.ts";
import { handle, type TaskTuneDeps } from "./index.ts";

function deps(): { deps: TaskTuneDeps; touched: string[] } {
  const touched: string[] = [];
  return {
    touched,
    deps: {
      // Real auth: no JWT means AuthError before any key is fetched.
      auth: (req) => {
        touched.push("auth");
        return requireAuth(req);
      },
      ledger: {
        recent: () => {
          touched.push("ledger");
          return Promise.resolve([]);
        },
        record: () => Promise.resolve(),
      },
      callModel: () => {
        touched.push("model");
        return Promise.resolve("{}");
      },
      env: { get: () => "test-key" },
    },
  };
}

Deno.test("cors: OPTIONS preflight with no JWT returns 2xx with the CORS headers", async () => {
  const { deps: d, touched } = deps();
  const res = await handle(new Request("http://localhost/task-tune", { method: "OPTIONS" }), d);
  await res.body?.cancel();
  assert(res.status >= 200 && res.status < 300, `status ${res.status}`);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  const allowHeaders = res.headers.get("Access-Control-Allow-Headers") ?? "";
  for (const h of ["authorization", "apikey", "content-type", "x-client-info"]) {
    assert(allowHeaders.includes(h), `Allow-Headers missing ${h}`);
  }
  const methods = res.headers.get("Access-Control-Allow-Methods") ?? "";
  assert(methods.includes("POST") && methods.includes("OPTIONS"), methods);
  assertEquals(touched, []);
});

Deno.test("cors: POST with no JWT is 401 Unauthorized and still carries CORS headers", async () => {
  const { deps: d, touched } = deps();
  const res = await handle(
    new Request("http://localhost/task-tune", { method: "POST", body: "{}" }),
    d,
  );
  assertEquals(res.status, 401);
  assertEquals(await res.json(), { error: "Unauthorized" });
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  assertEquals(touched, ["auth"]);
});
