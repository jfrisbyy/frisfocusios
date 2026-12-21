import { assert, assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { AuthError } from "../_shared/auth.ts";
import { handle, type SweepDeps } from "./index.ts";

// ---- In-memory stand-in for the Supabase admin client --------------------
// Implements only the query-builder surface the sweep uses, over plain
// arrays, so the test exercises the handler's real filtering and updates.

type Row = Record<string, unknown>;

class FakeQuery implements PromiseLike<{ data: unknown; error: null }> {
  private filters: ((r: Row) => boolean)[] = [];
  private max = Infinity;
  private patch: Row | null = null;
  constructor(private rows: Row[], private cols: string[] | null) {}
  select(cols: string) {
    this.cols = cols.split(",").map((c) => c.trim());
    return this;
  }
  update(patch: Row) {
    this.patch = patch;
    return this;
  }
  not(col: string, op: string, val: unknown) {
    if (op !== "is" || val !== null) throw new Error(`unsupported not ${op}`);
    this.filters.push((r) => r[col] !== null && r[col] !== undefined);
    return this;
  }
  is(col: string, val: null) {
    this.filters.push((r) => (r[col] ?? null) === val);
    return this;
  }
  lt(col: string, val: string) {
    this.filters.push((r) => String(r[col]) < val);
    return this;
  }
  in(col: string, vals: unknown[]) {
    this.filters.push((r) => vals.includes(r[col]));
    return this;
  }
  limit(n: number) {
    this.max = n;
    return this;
  }
  private run() {
    const hits = this.rows.filter((r) => this.filters.every((f) => f(r)));
    if (this.patch) {
      for (const r of hits) Object.assign(r, this.patch);
      return { data: null, error: null };
    }
    const cols = this.cols;
    const data = hits.slice(0, this.max).map((r) =>
      cols ? Object.fromEntries(cols.map((c) => [c, r[c] ?? null])) : { ...r }
    );
    return { data, error: null };
  }
  then<T1, T2>(
    ok?: ((v: { data: unknown; error: null }) => T1 | PromiseLike<T1>) | null,
    bad?: ((e: unknown) => T2 | PromiseLike<T2>) | null,
  ): PromiseLike<T1 | T2> {
    return Promise.resolve(this.run()).then(ok, bad);
  }
}

function fakeAdmin(tables: Record<string, Row[]>, objects: Map<string, Set<string>>) {
  return {
    from: (t: string) => new FakeQuery(tables[t] ??= [], null),
    storage: {
      from: (bucket: string) => ({
        remove: (paths: string[]) => {
          const set = objects.get(bucket) ?? new Set();
          for (const p of paths) set.delete(p);
          return Promise.resolve({ data: paths, error: null });
        },
      }),
    },
  };
}

const NOW = Date.parse("2026-12-21T12:00:00Z");
const minutesAgo = (m: number) => new Date(NOW - m * 60_000).toISOString();

function world(posts: Row[]) {
  const objects = new Map([["golden-hour", new Set(posts.map((p) => p.media_path as string).filter(Boolean))]]);
  const tables = { golden_hour_posts: posts };
  const admin = fakeAdmin(tables, objects);
  let authCalls = 0;
  const deps: SweepDeps = {
    authenticate: () => {
      authCalls++;
      return Promise.resolve({ userId: "u1" });
    },
    admin: () => admin as unknown as ReturnType<SweepDeps["admin"]>,
    now: () => NOW,
  };
  return { deps, objects, posts, authCalls: () => authCalls };
}

const post = () => new Request("https://x.test/golden-hour-sweep", {
  method: "POST",
  headers: { Authorization: "Bearer t" },
});

// ---- G-012 ---------------------------------------------------------------

Deno.test("sweep: removes media for posts older than 65 minutes, keeps rows", async () => {
  const w = world([
    { id: "old", media_path: "c/old.jpg", fired_at: minutesAgo(66) },
    { id: "edge", media_path: "c/edge.jpg", fired_at: minutesAgo(64) },
    { id: "fresh", media_path: "c/fresh.jpg", fired_at: minutesAgo(5) },
  ]);
  const res = await handle(post(), w.deps);
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { ok: true, deleted: 1 });
  assertEquals(w.posts.length, 3, "rows survive as residue");
  assertEquals(w.posts.find((p) => p.id === "old")!.media_path, null);
  assertEquals(w.posts.find((p) => p.id === "edge")!.media_path, "c/edge.jpg");
  assertEquals(w.posts.find((p) => p.id === "fresh")!.media_path, "c/fresh.jpg");
  const left = w.objects.get("golden-hour")!;
  assert(!left.has("c/old.jpg"));
  assert(left.has("c/edge.jpg") && left.has("c/fresh.jpg"));
});

Deno.test("sweep: caps at 200 per run and a later run takes the rest", async () => {
  const rows = Array.from({ length: 250 }, (_, i) => ({
    id: `p${i}`,
    media_path: `c/${i}.jpg`,
    fired_at: minutesAgo(120),
  }));
  const w = world(rows);
  const first = await (await handle(post(), w.deps)).json();
  assertEquals(first.deleted, 200);
  assertEquals(w.posts.filter((p) => p.media_path === null).length, 200);
  assertEquals(w.objects.get("golden-hour")!.size, 50);
  const second = await (await handle(post(), w.deps)).json();
  assertEquals(second.deleted, 50);
  assertEquals(w.objects.get("golden-hour")!.size, 0);
});

Deno.test("sweep: a second run changes nothing", async () => {
  const w = world([
    { id: "old", media_path: "c/old.jpg", fired_at: minutesAgo(90) },
    { id: "fresh", media_path: "c/fresh.jpg", fired_at: minutesAgo(10) },
  ]);
  await handle(post(), w.deps);
  const snapshot = JSON.stringify(w.posts);
  const objs = [...w.objects.get("golden-hour")!];
  const res = await handle(post(), w.deps);
  assertEquals(await res.json(), { ok: true, deleted: 0 });
  assertEquals(JSON.stringify(w.posts), snapshot);
  assertEquals([...w.objects.get("golden-hour")!], objs);
});

Deno.test("sweep: unauthenticated caller gets 401 and nothing is touched", async () => {
  const w = world([{ id: "old", media_path: "c/old.jpg", fired_at: minutesAgo(90) }]);
  w.deps.authenticate = () => Promise.reject(new AuthError("Missing token"));
  const res = await handle(new Request("https://x.test/", { method: "POST" }), w.deps);
  assertEquals(res.status, 401);
  assertEquals(w.posts[0].media_path, "c/old.jpg");
});

// ---- G-018 ---------------------------------------------------------------

Deno.test("cors: OPTIONS preflight with no JWT answers 2xx with CORS headers", async () => {
  const w = world([]);
  const res = await handle(new Request("https://x.test/golden-hour-sweep", { method: "OPTIONS" }), w.deps);
  assert(res.status >= 200 && res.status < 300, `status ${res.status}`);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  assert(res.headers.get("Access-Control-Allow-Headers")?.includes("authorization"));
  assert(res.headers.get("Access-Control-Allow-Methods")?.includes("POST"));
  assertEquals(w.authCalls(), 0, "preflight must not require auth");
});
