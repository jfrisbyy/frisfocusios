import { assert, assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { AuthError } from "../_shared/auth.ts";
import { handle, type ModerationDeps } from "./index.ts";

// ---- In-memory stand-in for the Supabase admin client --------------------
// Implements only the query-builder surface the handler uses, over plain
// arrays, so the test exercises the handler's real queries and writes.

type Row = Record<string, unknown>;
type Result = { data: unknown; error: null };

class FakeQuery implements PromiseLike<Result> {
  private filters: ((r: Row) => boolean)[] = [];
  private sortBy: { col: string; asc: boolean } | null = null;
  private max = Infinity;
  private cols: string[] | null = null;
  private patch: Row | null = null;
  private single = false;
  constructor(private rows: Row[]) {}
  select(cols: string) {
    this.cols = cols.split(",").map((c) => c.trim());
    return this;
  }
  update(patch: Row) {
    this.patch = patch;
    return this;
  }
  insert(row: Row) {
    this.rows.push({ id: crypto.randomUUID(), ...row });
    return Promise.resolve({ data: null, error: null });
  }
  eq(col: string, val: unknown) {
    this.filters.push((r) => r[col] === val);
    return this;
  }
  order(col: string, opts: { ascending: boolean }) {
    this.sortBy = { col, asc: opts.ascending };
    return this;
  }
  limit(n: number) {
    this.max = n;
    return this;
  }
  maybeSingle() {
    this.single = true;
    return this;
  }
  private run(): Result {
    let hits = this.rows.filter((r) => this.filters.every((f) => f(r)));
    if (this.patch) {
      for (const r of hits) Object.assign(r, this.patch);
      return { data: null, error: null };
    }
    if (this.sortBy) {
      const { col, asc } = this.sortBy;
      hits = [...hits].sort((a, b) => (String(a[col]) < String(b[col]) ? -1 : 1) * (asc ? 1 : -1));
    }
    const cols = this.cols;
    const data = hits.slice(0, this.max).map((r) =>
      cols ? Object.fromEntries(cols.map((c) => [c, r[c] ?? null])) : { ...r }
    );
    return { data: this.single ? (data[0] ?? null) : data, error: null };
  }
  then<T1, T2>(
    ok?: ((v: Result) => T1 | PromiseLike<T1>) | null,
    bad?: ((e: unknown) => T2 | PromiseLike<T2>) | null,
  ): PromiseLike<T1 | T2> {
    return Promise.resolve(this.run()).then(ok, bad);
  }
}

const NOW = Date.parse("2026-12-21T12:00:00Z");
const MOD = "mod-1";

function report(id: string, createdAt: string, extra: Row = {}): Row {
  return {
    id,
    reporter_id: "r1",
    reported_user_id: `bad-${id}`,
    message_id: null,
    story_post_id: null,
    story_comment_id: null,
    reason: "spam",
    details: null,
    status: "open",
    created_at: createdAt,
    reviewed_at: null,
    reviewer_id: null,
    reviewer_note: null,
    ...extra,
  };
}

function world({ moderators = MOD, caller = MOD }: { moderators?: string; caller?: string } = {}) {
  const tables: Record<string, Row[]> = {
    reports: [
      report("b", "2026-12-20T10:00:00Z"),
      report("a", "2026-12-19T08:00:00Z"),
      report("done", "2026-12-18T08:00:00Z", { status: "dismissed" }),
      report("c", "2026-12-21T09:00:00Z"),
    ],
    moderation_actions: [],
  };
  let adminOpened = 0;
  let authCalls = 0;
  const admin = { from: (t: string) => new FakeQuery(tables[t] ??= []) };
  const deps: ModerationDeps = {
    authenticate: () => {
      authCalls++;
      return Promise.resolve({ userId: caller });
    },
    admin: () => {
      adminOpened++;
      return admin as unknown as ReturnType<ModerationDeps["admin"]>;
    },
    now: () => NOW,
    env: (name) => (name === "MODERATOR_USER_IDS" ? moderators : undefined),
  };
  return { deps, tables, adminOpened: () => adminOpened, authCalls: () => authCalls };
}

const get = (q = "") =>
  new Request(`https://x.test/moderation${q}`, { headers: { Authorization: "Bearer t" } });
const postJson = (body: unknown) =>
  new Request("https://x.test/moderation", {
    method: "POST",
    headers: { Authorization: "Bearer t", "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });

// ---- G-013 ---------------------------------------------------------------

Deno.test("moderation: empty MODERATOR_USER_IDS refuses with 503", async () => {
  for (const ids of ["", " , ,"]) {
    const w = world({ moderators: ids });
    const res = await handle(get(), w.deps);
    assertEquals(res.status, 503);
    assertEquals(w.adminOpened(), 0);
  }
});

Deno.test("moderation: a non-moderator gets 404 and no data", async () => {
  const w = world({ moderators: `${MOD}, other`, caller: "someone" });
  const res = await handle(get(), w.deps);
  assertEquals(res.status, 404);
  const body = await res.json();
  assertEquals(body.reports, undefined);
  assertEquals(w.adminOpened(), 0);
  const post = await handle(postJson({ reportId: "a", decision: "dismissed" }), w.deps);
  assertEquals(post.status, 404);
  assertEquals(w.tables.reports.find((r) => r.id === "a")!.status, "open");
});

Deno.test("moderation: unauthenticated caller gets 401", async () => {
  const w = world();
  w.deps.authenticate = () => Promise.reject(new AuthError("Missing token"));
  const res = await handle(new Request("https://x.test/moderation"), w.deps);
  assertEquals(res.status, 401);
});

Deno.test("moderation: moderator GET lists open reports oldest first", async () => {
  const w = world({ moderators: `other , ${MOD}` });
  const res = await handle(get(), w.deps);
  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.ok, true);
  assertEquals(body.count, 3);
  assertEquals(body.reports.map((r: Row) => r.id), ["a", "b", "c"]);
  assert(body.reports.every((r: Row) => r.status === "open"));

  const limited = await (await handle(get("?limit=2"), w.deps)).json();
  assertEquals(limited.reports.map((r: Row) => r.id), ["a", "b"]);
});

Deno.test("moderation: POST decision updates the report and writes a moderation_actions row", async () => {
  const w = world();
  const res = await handle(postJson({ reportId: "b", decision: "actioned", note: "removed" }), w.deps);
  assertEquals(res.status, 200);
  const reviewedAt = new Date(NOW).toISOString();
  assertEquals(await res.json(), { ok: true, reportId: "b", status: "actioned", reviewedAt });

  const updated = w.tables.reports.find((r) => r.id === "b")!;
  assertEquals(updated.status, "actioned");
  assertEquals(updated.reviewed_at, reviewedAt);
  assertEquals(updated.reviewer_id, MOD);
  assertEquals(updated.reviewer_note, "removed");
  // Other reports untouched.
  assertEquals(w.tables.reports.find((r) => r.id === "a")!.status, "open");

  assertEquals(w.tables.moderation_actions.length, 1);
  const action = w.tables.moderation_actions[0];
  assertEquals(action.report_id, "b");
  assertEquals(action.moderator_id, MOD);
  assertEquals(action.action, "actioned");
  assertEquals(action.subject_user_id, "bad-b");
  assertEquals(action.note, "removed");

  // The decided report no longer appears in the open queue.
  const open = await (await handle(get(), w.deps)).json();
  assertEquals(open.reports.map((r: Row) => r.id), ["a", "c"]);
});

Deno.test("moderation: POST rejects bad decisions and unknown reports without writing", async () => {
  const w = world();
  const bad = await handle(postJson({ reportId: "a", decision: "banned" }), w.deps);
  assertEquals(bad.status, 400);
  const missing = await handle(postJson({ reportId: "nope", decision: "dismissed" }), w.deps);
  assertEquals(missing.status, 404);
  assertEquals(w.tables.moderation_actions.length, 0);
  assertEquals(w.tables.reports.find((r) => r.id === "a")!.status, "open");
});

// ---- G-021 ---------------------------------------------------------------

Deno.test("cors: OPTIONS preflight with no JWT answers 2xx with CORS headers", async () => {
  const w = world({ moderators: "" });
  const res = await handle(new Request("https://x.test/moderation", { method: "OPTIONS" }), w.deps);
  assert(res.status >= 200 && res.status < 300, `status ${res.status}`);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  assert(res.headers.get("Access-Control-Allow-Headers")?.includes("authorization"));
  const methods = res.headers.get("Access-Control-Allow-Methods") ?? "";
  assert(methods.includes("GET") && methods.includes("POST"), methods);
  assertEquals(w.authCalls(), 0, "preflight must not require auth");
});
