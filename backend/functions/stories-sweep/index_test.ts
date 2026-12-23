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

// ---- REQ-234 -------------------------------------------------------------
// General stories leave the UI at 24 h; the sweep destroys their bytes
// after 25 h (an hour of grace), keeps the rows, and never touches circle
// clips, which do not expire.

const NOW = Date.parse("2026-12-21T12:00:00Z");
const hoursAgo = (h: number) => new Date(NOW - h * 3_600_000).toISOString();

function world(posts: Row[]) {
  const objects = new Map([["stories", new Set(posts.map((p) => p.media_path as string).filter(Boolean))]]);
  const admin = fakeAdmin({ story_posts: posts }, objects);
  const deps: SweepDeps = {
    authenticate: () => Promise.resolve({ userId: "u1" }),
    admin: () => admin as unknown as ReturnType<SweepDeps["admin"]>,
    now: () => NOW,
  };
  return { deps, objects, posts };
}

const sweepRequest = () => new Request("https://x.test/stories-sweep", {
  method: "POST",
  headers: { Authorization: "Bearer t" },
});

Deno.test("sweep: a general story older than 25 h loses its media and keeps its row", async () => {
  const w = world([
    { id: "old", media_path: "u/old.jpg", media_url: "https://cdn/old.jpg", circle_id: null, created_at: hoursAgo(26) },
    { id: "grace", media_path: "u/grace.jpg", media_url: null, circle_id: null, created_at: hoursAgo(24.5) },
    { id: "fresh", media_path: "u/fresh.jpg", media_url: null, circle_id: null, created_at: hoursAgo(2) },
  ]);
  const res = await handle(sweepRequest(), w.deps);
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { ok: true, swept: 1 });
  assertEquals(w.posts.length, 3, "rows survive as residue");
  const old = w.posts.find((p) => p.id === "old")!;
  assertEquals(old.media_path, null);
  assertEquals(old.media_url, null);
  assertEquals(w.posts.find((p) => p.id === "grace")!.media_path, "u/grace.jpg");
  assertEquals(w.posts.find((p) => p.id === "fresh")!.media_path, "u/fresh.jpg");
  const left = w.objects.get("stories")!;
  assert(!left.has("u/old.jpg"), "the expired object is deleted from the bucket");
  assert(left.has("u/grace.jpg") && left.has("u/fresh.jpg"));
});

Deno.test("sweep: circle clips are never swept, however old", async () => {
  const w = world([
    { id: "clip", media_path: "u/clip.mp4", media_url: null, circle_id: "c1", created_at: hoursAgo(24 * 400) },
    { id: "story", media_path: "u/story.jpg", media_url: null, circle_id: null, created_at: hoursAgo(48) },
  ]);
  const res = await handle(sweepRequest(), w.deps);
  assertEquals(await res.json(), { ok: true, swept: 1 });
  assertEquals(w.posts.find((p) => p.id === "clip")!.media_path, "u/clip.mp4");
  assert(w.objects.get("stories")!.has("u/clip.mp4"));
  assertEquals(w.posts.find((p) => p.id === "story")!.media_path, null);
});

Deno.test("sweep: a second run changes nothing, and a stranger gets 401", async () => {
  const w = world([{ id: "old", media_path: "u/old.jpg", media_url: null, circle_id: null, created_at: hoursAgo(30) }]);
  await handle(sweepRequest(), w.deps);
  const again = await handle(sweepRequest(), w.deps);
  assertEquals(await again.json(), { ok: true, swept: 0 });

  const v = world([{ id: "old", media_path: "u/old.jpg", media_url: null, circle_id: null, created_at: hoursAgo(30) }]);
  v.deps.authenticate = () => Promise.reject(new AuthError("Missing token"));
  const res = await handle(new Request("https://x.test/", { method: "POST" }), v.deps);
  assertEquals(res.status, 401);
  assertEquals(v.posts[0].media_path, "u/old.jpg");
});
