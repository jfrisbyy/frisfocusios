// Tests for todays-read. They drive the real handler with injected deps:
// a fake auth (the JWT check has its own tests in _shared), an in-memory
// usage ledger run through the real consumeQuota, and a recording model
// call so a test can prove the model was or was not reached.

import { assert, assertEquals } from "jsr:@std/assert@1";
import type { UsageLedger } from "../_shared/rateLimit.ts";
import { AuthError } from "../_shared/auth.ts";
import { handle, parseRead, TODAYS_READ_LIMITS, type TodaysReadDeps } from "./index.ts";

/** In-memory ledger with the same contract as the ai_usage table. */
function memoryLedger(): UsageLedger & { rows: { userId: string; fn: string; at: string }[] } {
  const rows: { userId: string; fn: string; at: string }[] = [];
  return {
    rows,
    recent(userId, fn, sinceIso, limit) {
      return Promise.resolve(
        rows
          .filter((r) => r.userId === userId && r.fn === fn && r.at >= sinceIso)
          .map((r) => r.at)
          .sort()
          .reverse()
          .slice(0, limit),
      );
    },
    record(userId, fn) {
      rows.push({ userId, fn, at: new Date(clock.t).toISOString() });
      return Promise.resolve();
    },
  };
}

const clock = { t: Date.parse("2026-12-21T12:00:00Z") };

const GOOD_CONTENT = JSON.stringify({
  read: "The EP has waited nine days. Fifteen minutes breaks the seal.",
  cta_label: "Start 15 min on the EP",
  cta_type: "start_focus",
  cta_target_id: "task-ep",
  tone: "focus",
});

function makeDeps(opts: { content?: string; ledger?: UsageLedger; authed?: boolean } = {}) {
  const calls = { model: 0 };
  const deps: TodaysReadDeps = {
    auth: (_req) =>
      opts.authed === false
        ? Promise.reject(new AuthError("no token"))
        : Promise.resolve({ userId: "user-1" }),
    ledger: opts.ledger ?? memoryLedger(),
    callModel: (_apiKey, _payload) => {
      calls.model++;
      return Promise.resolve(
        new Response(
          JSON.stringify({ choices: [{ message: { content: opts.content ?? GOOD_CONTENT } }] }),
          { status: 200, headers: { "Content-Type": "application/json" } },
        ),
      );
    },
    env: (name) => (name === "OPENROUTER_API_KEY" ? "test-key" : undefined),
    now: () => clock.t,
  };
  return { deps, calls };
}

function post(): Request {
  return new Request("http://localhost/todays-read", {
    method: "POST",
    headers: { Authorization: "Bearer x", "Content-Type": "application/json" },
    body: JSON.stringify({ season: "Build", open: [] }),
  });
}

// ---- G-027: parseRead ----

Deno.test("parseRead coerces unknown cta_type to none and unknown tone to calm", () => {
  const out = parseRead(JSON.stringify({
    read: "  Something true.  ",
    cta_label: "Do it",
    cta_type: "launch_rocket",
    cta_target_id: "t1",
    tone: "ecstatic",
  }));
  assert(out);
  assertEquals(out.cta_type, "none");
  assertEquals(out.tone, "calm");
  assertEquals(out.read, "Something true.");
});

Deno.test("parseRead keeps valid values and strips markdown fences", () => {
  const out = parseRead("```json\n" + GOOD_CONTENT + "\n```");
  assert(out);
  assertEquals(out.cta_type, "start_focus");
  assertEquals(out.tone, "focus");
  assertEquals(out.cta_target_id, "task-ep");
});

Deno.test("parseRead returns null for malformed JSON or a missing read", () => {
  assertEquals(parseRead("{not json"), null);
  assertEquals(parseRead("no braces at all"), null);
  assertEquals(parseRead(JSON.stringify({ read: "  ", tone: "calm" })), null);
});

Deno.test("parseRead: malformed model JSON makes the handler return 502", async () => {
  const { deps, calls } = makeDeps({ content: "Here is your read: {oops" });
  const res = await handle(post(), deps);
  assertEquals(res.status, 502);
  assertEquals(calls.model, 1);
  const body = await res.json();
  assert(typeof body.error === "string");
});

Deno.test("parseRead: well-formed model output is returned coerced by the handler", async () => {
  const { deps } = makeDeps({
    content: JSON.stringify({ read: "Rest.", cta_type: "bogus", tone: "bogus" }),
  });
  const res = await handle(post(), deps);
  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.cta_type, "none");
  assertEquals(body.tone, "calm");
  assertEquals(body.cta_label, null);
});

// ---- G-032: quota limits ----

Deno.test("quota limits are 10 per hour and 30 per day", () => {
  assertEquals(TODAYS_READ_LIMITS.hourly, 10);
  assertEquals(TODAYS_READ_LIMITS.daily, 30);
});

Deno.test("quota limits: the 11th call within an hour gets 429 without calling the model", async () => {
  clock.t = Date.parse("2026-12-21T12:00:00Z");
  const ledger = memoryLedger();
  const { deps, calls } = makeDeps({ ledger });
  for (let i = 0; i < 10; i++) {
    clock.t += 1000;
    const res = await handle(post(), deps);
    assertEquals(res.status, 200, `call ${i + 1}`);
    await res.body?.cancel();
  }
  assertEquals(calls.model, 10);
  clock.t += 1000;
  const res = await handle(post(), deps);
  assertEquals(res.status, 429);
  assert(res.headers.get("Retry-After"));
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  await res.body?.cancel();
  assertEquals(calls.model, 10, "model must not be called past the limit");
});

Deno.test("quota limits: the 31st call within a day gets 429 without calling the model", async () => {
  clock.t = Date.parse("2026-12-21T00:00:00Z");
  const ledger = memoryLedger();
  const { deps, calls } = makeDeps({ ledger });
  // Spread 30 calls over the day, 10 per hour block, so the hourly window
  // never trips and only the daily one can.
  for (let i = 0; i < 30; i++) {
    clock.t = Date.parse("2026-12-21T00:00:00Z") + Math.floor(i / 10) * 2 * 3600_000 + (i % 10) * 1000;
    const res = await handle(post(), deps);
    assertEquals(res.status, 200, `call ${i + 1}`);
    await res.body?.cancel();
  }
  assertEquals(calls.model, 30);
  clock.t = Date.parse("2026-12-21T10:00:00Z");
  const res = await handle(post(), deps);
  assertEquals(res.status, 429);
  const body = await res.json();
  assert(String(body.error).includes("today"));
  assertEquals(calls.model, 30, "model must not be called past the daily limit");
});

Deno.test("quota limits: a failing ledger refuses with 503 and never calls the model", async () => {
  const broken: UsageLedger = {
    recent: () => Promise.reject(new Error("db down")),
    record: () => Promise.reject(new Error("db down")),
  };
  const { deps, calls } = makeDeps({ ledger: broken });
  const res = await handle(post(), deps);
  assertEquals(res.status, 503);
  await res.body?.cancel();
  assertEquals(calls.model, 0);
});

// ---- G-024: CORS preflight ----

Deno.test("cors: OPTIONS with no JWT returns 2xx with allow-origin, -headers and -methods", async () => {
  const { deps, calls } = makeDeps({ authed: false });
  const res = await handle(
    new Request("http://localhost/todays-read", {
      method: "OPTIONS",
      headers: {
        Origin: "https://example.com",
        "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "authorization, content-type",
      },
    }),
    deps,
  );
  assert(res.status >= 200 && res.status < 300, `status ${res.status}`);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  const allowHeaders = res.headers.get("Access-Control-Allow-Headers") ?? "";
  assert(allowHeaders.includes("authorization"));
  assert(allowHeaders.includes("content-type"));
  const allowMethods = res.headers.get("Access-Control-Allow-Methods") ?? "";
  assert(allowMethods.includes("POST"));
  assert(allowMethods.includes("OPTIONS"));
  await res.body?.cancel();
  assertEquals(calls.model, 0);
});

Deno.test("cors: a POST without a valid JWT gets 401 with CORS headers", async () => {
  const { deps, calls } = makeDeps({ authed: false });
  const res = await handle(post(), deps);
  assertEquals(res.status, 401);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  await res.body?.cancel();
  assertEquals(calls.model, 0);
});
