import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import type { UsageLedger } from "../_shared/rateLimit.ts";
import { handle, TASK_TUNE_LIMITS, type TaskTuneDeps } from "./index.ts";

const HOUR = 60 * 60 * 1000;
const NOW = Date.parse("2026-06-01T12:00:00Z");
const clock = () => NOW;

class MemoryLedger implements UsageLedger {
  rows: { userId: string; fn: string; at: number }[] = [];
  seed(userId: string, fn: string, agoMs: number[]) {
    for (const a of agoMs) this.rows.push({ userId, fn, at: NOW - a });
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
    this.rows.push({ userId, fn, at: NOW });
    return Promise.resolve();
  }
}

function setup(ledger: UsageLedger) {
  let modelCalls = 0;
  const deps: TaskTuneDeps = {
    auth: () => Promise.resolve({ userId: "u1" }),
    ledger,
    callModel: () => {
      modelCalls++;
      return Promise.resolve(
        JSON.stringify({ say: "Looks heavy.", proposals: [{ label: "Pause", detail: "", change: { action: "pause", days: 3 } }] }),
      );
    },
    env: { get: (k) => (k === "OPENROUTER_API_KEY" ? "test-key" : undefined) },
    now: clock,
  };
  return { deps, calls: () => modelCalls };
}

const post = () =>
  new Request("http://localhost/task-tune", {
    method: "POST",
    headers: { Authorization: "Bearer x", "Content-Type": "application/json" },
    body: JSON.stringify({ item: { kind: "task", name: "Run", value: 10 }, messages: [] }),
  });

Deno.test("quota limits: task-tune allows 60 per hour and 150 per day", () => {
  assertEquals(TASK_TUNE_LIMITS, { hourly: 60, daily: 150 });
});

Deno.test("quota limits: the 61st call in an hour gets 429 and the model is not called", async () => {
  const ledger = new MemoryLedger();
  // 59 calls in the last hour: call 60 is allowed, call 61 is refused.
  ledger.seed("u1", "task-tune", Array.from({ length: 59 }, (_, i) => (i + 1) * 30_000));
  const { deps, calls } = setup(ledger);

  const ok = await handle(post(), deps);
  assertEquals(ok.status, 200);
  assertEquals(calls(), 1);
  assertEquals((await ok.json()).proposals.length, 1);

  const refused = await handle(post(), deps);
  assertEquals(refused.status, 429);
  assertEquals(refused.headers.get("Access-Control-Allow-Origin"), "*");
  await refused.body?.cancel();
  assertEquals(calls(), 1);
});

Deno.test("quota limits: the 151st call in a day gets 429 and the model is not called", async () => {
  const ledger = new MemoryLedger();
  // 149 calls spread over 2-23 hours ago, clear of the hourly window.
  ledger.seed("u1", "task-tune", Array.from({ length: 149 }, (_, i) => 2 * HOUR + i * 8 * 60_000));
  const { deps, calls } = setup(ledger);

  const ok = await handle(post(), deps);
  assertEquals(ok.status, 200);
  await ok.body?.cancel();
  assertEquals(calls(), 1);

  const refused = await handle(post(), deps);
  assertEquals(refused.status, 429);
  await refused.body?.cancel();
  assertEquals(calls(), 1);
});

Deno.test("quota limits: a failing ledger refuses with 503 and the model is not called", async () => {
  const broken: UsageLedger = {
    recent: () => Promise.reject(new Error("db down")),
    record: () => Promise.reject(new Error("db down")),
  };
  const { deps, calls } = setup(broken);
  const res = await handle(post(), deps);
  assertEquals(res.status, 503);
  await res.body?.cancel();
  assertEquals(calls(), 0);
});
