import { assert, assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { consumeQuota, quotaResponse, type UsageLedger } from "./rateLimit.ts";

const HOUR = 60 * 60 * 1000;
const DAY = 24 * HOUR;
const NOW = Date.parse("2026-06-01T12:00:00Z");
const clock = () => NOW;
const cors = { "Access-Control-Allow-Origin": "*" };

class MemoryLedger implements UsageLedger {
  rows: { userId: string; fn: string; at: number }[] = [];
  constructor(private now: () => number = clock) {}
  seed(userId: string, fn: string, agoMs: number[]) {
    for (const a of agoMs) this.rows.push({ userId, fn, at: this.now() - a });
  }
  count(userId: string, fn: string) {
    return this.rows.filter((r) => r.userId === userId && r.fn === fn).length;
  }
  recent(userId: string, fn: string, sinceIso: string, limit: number): Promise<string[]> {
    const since = Date.parse(sinceIso);
    return Promise.resolve(
      this.rows
        .filter((r) => r.userId === userId && r.fn === fn && r.at >= since)
        .sort((a, b) => b.at - a.at)
        .slice(0, limit)
        .map((r) => new Date(r.at).toISOString()),
    );
  }
  record(userId: string, fn: string): Promise<void> {
    this.rows.push({ userId, fn, at: this.now() });
    return Promise.resolve();
  }
}

const limits = { hourly: 3, daily: 5 };

Deno.test("quota: under both limits is allowed and recorded", async () => {
  const ledger = new MemoryLedger();
  ledger.seed("u1", "fn", [10 * 60_000]);
  const res = await consumeQuota("u1", "fn", limits, ledger, clock);
  assertEquals(res, { allowed: true });
  assertEquals(ledger.count("u1", "fn"), 2);
});

Deno.test("quota: at the hourly limit refuses with window hour and Retry-After, not recorded", async () => {
  const ledger = new MemoryLedger();
  // Three calls in the last hour; the oldest of them was 50 minutes ago.
  ledger.seed("u1", "fn", [5 * 60_000, 20 * 60_000, 50 * 60_000]);
  const res = await consumeQuota("u1", "fn", limits, ledger, clock);
  assertEquals(res.allowed, false);
  assertEquals(res.window, "hour");
  assertEquals(res.retryAfter, 10 * 60); // 50-minute-old call leaves the hour in 10 minutes
  assertEquals(ledger.count("u1", "fn"), 3);
});

Deno.test("quota: at the daily limit refuses with window day and Retry-After, not recorded", async () => {
  const ledger = new MemoryLedger();
  // Five calls today, spread out so the hourly window is clear.
  ledger.seed("u1", "fn", [2 * HOUR, 4 * HOUR, 6 * HOUR, 8 * HOUR, 20 * HOUR]);
  const res = await consumeQuota("u1", "fn", limits, ledger, clock);
  assertEquals(res.allowed, false);
  assertEquals(res.window, "day");
  assertEquals(res.retryAfter, 4 * 60 * 60); // 20h-old call leaves the day in 4h
  assertEquals(ledger.count("u1", "fn"), 5);
});

Deno.test("quota: calls older than the windows do not count", async () => {
  const ledger = new MemoryLedger();
  ledger.seed("u1", "fn", [61 * 60_000, 62 * 60_000, 63 * 60_000, DAY + 1, DAY + 2, DAY + 3]);
  const res = await consumeQuota("u1", "fn", limits, ledger, clock);
  assertEquals(res.allowed, true);
});

Deno.test("quota: windows are per user and per function", async () => {
  const ledger = new MemoryLedger();
  ledger.seed("u1", "fn", [1, 2, 3]);
  assertEquals((await consumeQuota("u2", "fn", limits, ledger, clock)).allowed, true);
  assertEquals((await consumeQuota("u1", "other", limits, ledger, clock)).allowed, true);
  assertEquals((await consumeQuota("u1", "fn", limits, ledger, clock)).allowed, false);
});

Deno.test("quota: repeated calls stop exactly at the hourly limit", async () => {
  const ledger = new MemoryLedger();
  const results = [];
  for (let i = 0; i < 5; i++) results.push((await consumeQuota("u1", "fn", limits, ledger, clock)).allowed);
  assertEquals(results, [true, true, true, false, false]);
  assertEquals(ledger.count("u1", "fn"), 3);
});

Deno.test("quota: quotaResponse returns 429 with Retry-After and a friendly message", async () => {
  const hour = quotaResponse({ allowed: false, window: "hour", retryAfter: 600 }, cors);
  assertEquals(hour.status, 429);
  assertEquals(hour.headers.get("Retry-After"), "600");
  assertEquals(hour.headers.get("Access-Control-Allow-Origin"), "*");
  const hb = await hour.json();
  assertEquals(hb.retryAfter, 600);
  assert(typeof hb.error === "string" && hb.error.length > 0);

  const day = quotaResponse({ allowed: false, window: "day", retryAfter: 3600 }, cors);
  assertEquals(day.status, 429);
  assertEquals(day.headers.get("Retry-After"), "3600");
  assert((await day.json()).error.includes("today"));
});

// ---- G-005: fails closed ------------------------------------------------

function failing(on: "read" | "write"): UsageLedger & { writes: number } {
  const l = {
    writes: 0,
    recent(): Promise<string[]> {
      if (on === "read") return Promise.reject(new Error("ledger read down"));
      return Promise.resolve([]);
    },
    record(): Promise<void> {
      l.writes++;
      if (on === "write") return Promise.reject(new Error("ledger write down"));
      return Promise.resolve();
    },
  };
  return l;
}

Deno.test("quota fails closed when the ledger read errors", async () => {
  const ledger = failing("read");
  const res = await consumeQuota("u1", "fn", limits, ledger, clock);
  assertEquals(res.allowed, false);
  assertEquals(res.unavailable, true);
  assertEquals(ledger.writes, 0);
});

Deno.test("quota fails closed when the ledger write errors", async () => {
  const res = await consumeQuota("u1", "fn", limits, failing("write"), clock);
  assertEquals(res.allowed, false);
  assertEquals(res.unavailable, true);
});

Deno.test("quota fails closed when the ledger cannot even be built", async () => {
  // No injected ledger and no Supabase env: the production ledger cannot be
  // created, which must still be a refusal, never an unmetered call.
  const url = Deno.env.get("SUPABASE_URL");
  Deno.env.delete("SUPABASE_URL");
  try {
    const res = await consumeQuota("u1", "fn", limits, undefined, clock);
    assertEquals(res.allowed, false);
    assertEquals(res.unavailable, true);
  } finally {
    if (url !== undefined) Deno.env.set("SUPABASE_URL", url);
  }
});

Deno.test("quota fails closed: quotaResponse gives a friendly 503, and the gated model call never runs", async () => {
  // Mirrors the metered functions: `if (!quota.allowed) return quotaResponse(...)`
  // sits ahead of the model call.
  let modelCalls = 0;
  const callModel = () => { modelCalls++; return new Response("{}"); };
  const quota = await consumeQuota("u1", "fn", limits, failing("read"), clock);
  const res = !quota.allowed ? quotaResponse(quota, cors) : callModel();

  assertEquals(modelCalls, 0);
  assertEquals(res.status, 503);
  assertEquals(res.headers.get("Content-Type"), "application/json");
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  assert(res.headers.get("Retry-After"));
  const body = await res.json();
  assert(typeof body.error === "string" && body.error.length > 0);
  assert(!/internal|exception|supabase|ledger/i.test(body.error), "message should be friendly");
});
