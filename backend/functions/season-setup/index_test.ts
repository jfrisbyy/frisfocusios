import { assert, assertEquals } from "jsr:@std/assert@1";
import { AuthError } from "../_shared/auth.ts";
import type { UsageLedger } from "../_shared/rateLimit.ts";
import { type Deps, handle, SEASON_SETUP_LIMITS, validateRubric } from "./index.ts";

// ── Helpers ──────────────────────────────────────────────────────────

/** A real in-memory ledger: stores timestamps, answers `recent` like the table. */
class MemoryLedger implements UsageLedger {
  rows: { userId: string; fn: string; at: number }[] = [];
  constructor(private clock: () => number) {}
  recent(userId: string, fn: string, sinceIso: string, limit: number): Promise<string[]> {
    const since = new Date(sinceIso).getTime();
    return Promise.resolve(
      this.rows
        .filter((r) => r.userId === userId && r.fn === fn && r.at >= since)
        .sort((a, b) => b.at - a.at)
        .slice(0, limit)
        .map((r) => new Date(r.at).toISOString()),
    );
  }
  record(userId: string, fn: string): Promise<void> {
    this.rows.push({ userId, fn, at: this.clock() });
    return Promise.resolve();
  }
}

interface Harness {
  deps: Deps;
  ledger: MemoryLedger;
  modelCalls: { role: string; content: string }[][];
}

function harness(replies: string[] | ((n: number) => string), clock: () => number = Date.now): Harness {
  const ledger = new MemoryLedger(clock);
  const modelCalls: { role: string; content: string }[][] = [];
  const deps: Deps = {
    auth: (req) => {
      if (!req.headers.get("Authorization")) return Promise.reject(new AuthError("Missing token"));
      return Promise.resolve({ userId: "user-1" });
    },
    ledger,
    callModel: (_apiKey, messages) => {
      modelCalls.push(messages);
      const n = modelCalls.length - 1;
      return Promise.resolve(typeof replies === "function" ? replies(n) : replies[Math.min(n, replies.length - 1)]);
    },
    env: (name) => (name === "OPENROUTER_API_KEY" ? "test-key" : undefined),
    now: clock,
  };
  return { deps, ledger, modelCalls };
}

function post(body: unknown = { messages: [] }): Request {
  return new Request("http://localhost/season-setup", {
    method: "POST",
    headers: { Authorization: "Bearer token", "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

const okReply = (extra: Record<string, unknown> = {}) => JSON.stringify({ message: "Hi there.", ...extra });

// ── G-029: validateRubric ────────────────────────────────────────────

function oversizedRubric() {
  const categories = Array.from({ length: 10 }, (_, c) => ({
    name: `Area ${c}`,
    tasks: Array.from({ length: 35 }, (_, t) => ({
      name: `Task ${c}-${t}`,
      scoring_type: "binary",
      value: 999,
    })),
  }));
  categories[0].tasks[0] = {
    name: "Pushups",
    scoring_type: "tiered",
    // deno-lint-ignore no-explicit-any
    tiers: [{ threshold: 50, points: 999 }, { threshold: 10, points: -4 }],
  } as any;
  categories[0].tasks[1] = { name: "Zero", scoring_type: "binary", value: -10 };
  return {
    daily_target: 50,
    weekly_target: 300,
    categories,
    negatives: [{ name: "Doomscrolling", negative_type: "per_instance", value: 500 }],
    weekly_boosters: [
      { name: "Real booster", references: "Task 0-2", metric: "days" as const, threshold: 99, value: 999 },
      { name: "Ghost booster", references: "No such task", metric: "days" as const, threshold: 3, value: 10 },
      { name: "Unnamed booster", metric: "days" as const, threshold: 3, value: 10 },
      { name: "Clean room", metric: "manual" as const, value: 10 },
    ],
    weekly_penalties: [
      { name: "Real floor", references: "Task 0-2", metric: "days" as const, threshold: 1, value: 10 },
      { name: "Ghost floor", references: "Nowhere", metric: "days" as const, threshold: 1, value: 10 },
    ],
    milestones: [{ name: "Big goal", value: 99999, steps: [{ name: "Step", value: 500 }] }],
  };
}

Deno.test("validateRubric caps categories at 8 and tasks at 30", () => {
  const out = validateRubric(oversizedRubric());
  assertEquals(out.categories.length, 8);
  for (const c of out.categories) assert(c.tasks.length <= 30, `${c.name} has ${c.tasks.length} tasks`);
  assertEquals(out.categories[1].tasks.length, 30);
});

Deno.test("validateRubric clamps task values, tiers, negatives and milestones", () => {
  const out = validateRubric(oversizedRubric());
  const tasks = out.categories[0].tasks;
  const pushups = tasks.find((t) => t.name === "Pushups")!;
  assertEquals(pushups.tiers, [{ threshold: 10, points: 1 }, { threshold: 50, points: 30 }]);
  assertEquals(pushups.value, 30);
  assertEquals(tasks.find((t) => t.name === "Zero")!.value, 1);
  assertEquals(tasks.find((t) => t.name === "Task 0-2")!.value, 30);
  assertEquals(out.negatives![0].value, 25);
  assertEquals(out.milestones![0].value, 250);
  assertEquals(out.milestones![0].steps![0].value, 100);
  const real = out.weekly_boosters!.find((b) => b.name === "Real booster")!;
  assertEquals(real.threshold, 7);
  assertEquals(real.value, 40);
});

Deno.test("validateRubric drops rules that reference unknown tasks", () => {
  const out = validateRubric(oversizedRubric());
  const boosters = out.weekly_boosters!.map((b) => b.name);
  assertEquals(boosters.sort(), ["Clean room", "Real booster"]);
  assertEquals(out.weekly_penalties!.map((p) => p.name), ["Real floor"]);
  for (const b of out.weekly_boosters!) {
    if (b.metric !== "manual") assertEquals(b.references, "Task 0-2");
  }
});

Deno.test("validateRubric: handler clamps season length to 14-365", async () => {
  for (const [asked, expected] of [[3, 14], [9999, 365], [90, 90]]) {
    const h = harness([okReply({ suggested_length_days: asked })]);
    const res = await handle(post(), h.deps);
    assertEquals(res.status, 200);
    const body = await res.json();
    assertEquals(body.reply.suggested_length_days, expected);
  }
});

Deno.test("validateRubric: handler runs the validator on a finished rubric", async () => {
  const h = harness([okReply({ done: true, rubric: oversizedRubric() })]);
  const res = await handle(post(), h.deps);
  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.reply.rubric.categories.length, 8);
  assertEquals(body.reply.rubric.weekly_penalties.map((p: { name: string }) => p.name), ["Real floor"]);
});

Deno.test("validateRubric: malformed model JSON retries once then returns 502", async () => {
  const h = harness(["not json at all", "```json\n{ broken"]);
  const res = await handle(post(), h.deps);
  assertEquals(res.status, 502);
  assertEquals(h.modelCalls.length, 2);
  const retry = h.modelCalls[1];
  assertEquals(retry[retry.length - 2], { role: "assistant", content: "not json at all" });
  assert((await res.json()).error);
});

Deno.test("validateRubric: malformed then valid JSON succeeds on the retry", async () => {
  const h = harness(["oops", okReply()]);
  const res = await handle(post(), h.deps);
  assertEquals(res.status, 200);
  assertEquals(h.modelCalls.length, 2);
  assertEquals((await res.json()).reply.message, "Hi there.");
});

// ── G-030: quota limits ──────────────────────────────────────────────

Deno.test("quota limits are 80 per hour and 200 per day", () => {
  assertEquals(SEASON_SETUP_LIMITS, { hourly: 80, daily: 200 });
});

Deno.test("quota limits: call 81 in an hour gets 429 without calling the model", async () => {
  const t0 = Date.parse("2026-12-21T12:00:00Z");
  let t = t0;
  const h = harness([okReply()], () => t);
  for (let i = 0; i < 80; i++) {
    t = t0 + i * 1000;
    const res = await handle(post(), h.deps);
    assertEquals(res.status, 200, `call ${i + 1}`);
    await res.body?.cancel();
  }
  assertEquals(h.modelCalls.length, 80);
  t = t0 + 81 * 1000;
  const refused = await handle(post(), h.deps);
  assertEquals(refused.status, 429);
  assert(refused.headers.get("Retry-After"));
  assertEquals(refused.headers.get("Access-Control-Allow-Origin"), "*");
  await refused.body?.cancel();
  assertEquals(h.modelCalls.length, 80);
});

Deno.test("quota limits: call 201 in a day gets 429 without calling the model", async () => {
  const now = Date.parse("2026-12-21T12:00:00Z");
  const h = harness([okReply()], () => now);
  // 199 calls spread over the last day, all older than an hour.
  for (let i = 0; i < 199; i++) {
    h.ledger.rows.push({ userId: "user-1", fn: "season-setup", at: now - 2 * 3600_000 - i * 60_000 });
  }
  const ok = await handle(post(), h.deps);
  assertEquals(ok.status, 200);
  await ok.body?.cancel();
  assertEquals(h.modelCalls.length, 1);
  const refused = await handle(post(), h.deps);
  assertEquals(refused.status, 429);
  assert(/today/i.test((await refused.json()).error));
  assertEquals(h.modelCalls.length, 1);
});

Deno.test("quota limits: an unreadable ledger fails closed with 503 and no model call", async () => {
  const h = harness([okReply()]);
  h.deps.ledger = {
    recent: () => Promise.reject(new Error("db down")),
    record: () => Promise.reject(new Error("db down")),
  };
  const res = await handle(post(), h.deps);
  assertEquals(res.status, 503);
  await res.body?.cancel();
  assertEquals(h.modelCalls.length, 0);
});

// ── G-022: CORS preflight ────────────────────────────────────────────

Deno.test("cors: OPTIONS with no JWT returns 2xx with the CORS headers", async () => {
  const h = harness([okReply()]);
  let authCalled = false;
  h.deps.auth = () => {
    authCalled = true;
    return Promise.reject(new AuthError("Missing token"));
  };
  const res = await handle(new Request("http://localhost/season-setup", { method: "OPTIONS" }), h.deps);
  await res.body?.cancel();
  assert(res.status >= 200 && res.status < 300, `status ${res.status}`);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  const allowHeaders = res.headers.get("Access-Control-Allow-Headers") ?? "";
  for (const h of ["authorization", "content-type", "apikey", "x-client-info"]) {
    assert(allowHeaders.toLowerCase().includes(h), `missing ${h} in ${allowHeaders}`);
  }
  const methods = res.headers.get("Access-Control-Allow-Methods") ?? "";
  assert(methods.includes("POST") && methods.includes("OPTIONS"), methods);
  assertEquals(authCalled, false);
  assertEquals(h.modelCalls.length, 0);
});

Deno.test("cors: a POST with no JWT is 401 and still carries CORS headers", async () => {
  const h = harness([okReply()]);
  const res = await handle(
    new Request("http://localhost/season-setup", { method: "POST", body: "{}" }),
    h.deps,
  );
  assertEquals(res.status, 401);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  await res.body?.cancel();
  assertEquals(h.modelCalls.length, 0);
});
