import { assert, assertEquals, assertExists } from "jsr:@std/assert@1";
import { AuthError } from "../_shared/auth.ts";
import { type Deps, handle, supabaseDb, USER_FOLDER_BUCKETS } from "./index.ts";
import { FakeDb, FakeStorage, loadBuckets, loadSchema, type Schema, userColumns } from "./fakes_test.ts";

const ME = "user_me";
const OTHER = "user_other";
const THIRD = "user_third";

/** Columns that may still hold the deleted id afterwards, with the reason. */
const KEPT: Record<string, string> = {
  "moderation_actions.moderator_id": "staff audit trail (NOT NULL); the actor is a moderator, not a member",
};
/** Columns that must survive but be cleared to null. */
const NULLED = new Set([
  "reports.reported_user_id",
  "reports.reviewer_id",
  "moderation_actions.subject_user_id",
  "moderation_actions.target_id",
  "golden_hour_settings.updated_by",
]);

/** Parent rows the user owns; child rows pointing at them must go too. */
const OWNED_PARENTS: Record<string, { table: string; id: string }> = {
  circle_id: { table: "circles", id: "00000000-0000-0000-0000-00000000c111" },
  post_id: { table: "story_posts", id: "00000000-0000-0000-0000-00000000a111" },
  event_id: { table: "circle_events", id: "00000000-0000-0000-0000-00000000e111" },
  pact_id: { table: "pacts", id: "00000000-0000-0000-0000-00000000b111" },
  block_id: { table: "focus_blocks", id: "00000000-0000-0000-0000-00000000f111" },
};
/** The column on each parent table that makes the user its owner. */
const OWNER_COL: Record<string, string> = {
  circles: "owner_id",
  story_posts: "author_id",
  circle_events: "creator_id",
  pacts: "proposer_id",
  focus_blocks: "host_id",
};

let schemaP: Promise<Schema> | undefined;
const schema = () => (schemaP ??= loadSchema());

function deps(db: FakeDb, storage: FakeStorage): Deps {
  return {
    auth: (req) => {
      const m = /^Bearer (\S+)$/.exec(req.headers.get("Authorization") ?? "");
      if (!m) return Promise.reject(new AuthError("Missing token"));
      return Promise.resolve({ userId: m[1] });
    },
    db,
    storage,
  };
}

const post = (uid = ME) =>
  new Request("http://localhost/delete-account", { method: "POST", headers: { Authorization: `Bearer ${uid}` } });

interface World {
  db: FakeDb;
  storage: FakeStorage;
  userCols: Map<string, string[]>;
  /** Row keys (`table#n`) that belong only to other people and must survive. */
  bystanders: Array<{ table: string; row: Record<string, unknown> }>;
  /** Child rows of the user's owned parents: gone, or (where the schema
   *  declares ON DELETE SET NULL, e.g. other people's reports about the
   *  user's circle) kept with the link cleared. */
  children: Array<{ table: string; tag: string; fk: string; keptNulled: boolean }>;
}

/** Seed a row in every user-owned column of every table, plus bystanders. */
async function world(): Promise<World> {
  const s = await schema();
  const db = new FakeDb(s);
  const storage = new FakeStorage();
  const userCols = new Map<string, string[]>();
  for (const { table, column } of userColumns(s)) {
    if (!userCols.has(table)) userCols.set(table, []);
    userCols.get(table)!.push(column);
  }
  const has = (t: string, c: string) => s.get(t)?.has(c) ?? false;
  let n = 0;
  const tag = (t: string) => `${t}#${n++}`;
  const row = (t: string, fill: string, extra: Record<string, unknown> = {}) => {
    const r: Record<string, unknown> = {};
    for (const c of userCols.get(t) ?? []) r[c] = fill;
    if (has(t, "id") && s.get(t)!.get("id")!.type !== "text") r.id = tag(t);
    for (const [k, v] of Object.entries(extra)) if (has(t, k)) r[k] = v;
    return r;
  };

  db.insert("profiles", { id: ME, name: "Me" });
  db.insert("profiles", { id: OTHER, name: "Other" });
  db.insert("profiles", { id: THIRD, name: "Third" });

  // Owned parents, with fixed ids so children can point at them.
  for (const { table, id } of Object.values(OWNED_PARENTS)) {
    if (!s.has(table)) continue;
    db.insert(table, row(table, OTHER, { id, [OWNER_COL[table]]: ME }));
  }

  for (const [table, cols] of userCols) {
    if (table === "profiles") continue;
    // One row per user column, with only that column pointing at me.
    for (const c of cols) {
      const media = { media_path: `${table}/${c}/${ME}.jpg` };
      db.insert(table, row(table, OTHER, { [c]: ME, ...media }));
      if (table === "direct_messages") storage.put("proofs", media.media_path);
      if (table === "golden_hour_posts" && c === "user_id") storage.put("golden-hour", media.media_path);
    }
  }

  const bystanders: World["bystanders"] = [];
  const children: World["children"] = [];
  for (const table of s.keys()) {
    if (table === "profiles") continue;
    const cols = s.get(table)!;
    if ((userCols.get(table) ?? []).length > 0) {
      // Nobody here is me: must survive untouched.
      const r = row(table, THIRD, { media_path: `${table}/${THIRD}.jpg` });
      if ((userCols.get(table) ?? []).length > 1) r[userCols.get(table)![0]] = OTHER;
      db.insert(table, r);
      bystanders.push({ table, row: { ...r } });
    }
    // Other people's rows inside things I own go with the parent.
    for (const [fk, parent] of Object.entries(OWNED_PARENTS)) {
      if (!cols.has(fk) || table === parent.table || !s.has(parent.table)) continue;
      const r = row(table, OTHER, { [fk]: parent.id });
      db.insert(table, r);
      const keptNulled = cols.get(fk)!.fk?.table === parent.table && cols.get(fk)!.fk?.onDelete === "set null";
      children.push({ table, tag: String(r.id ?? JSON.stringify(r)), fk, keptNulled });
    }
  }

  // Storage: my folder in every per-user bucket (more than one listing
  // page in one of them), plus someone else's files that must stay.
  for (const b of USER_FOLDER_BUCKETS) {
    storage.put(b, `${ME}/a.jpg`);
    storage.put(b, `${OTHER}/b.jpg`);
  }
  for (let i = 0; i < 1500; i++) storage.put("avatars", `${ME}/old-${i}.jpg`);
  storage.put("proofs", `${OTHER}/kept.jpg`);
  storage.put("golden-hour", `${OTHER}/kept.jpg`);

  return { db, storage, userCols, bystanders, children };
}

/** Every place my id still appears, excluding the documented exceptions. */
function leftovers(w: World): string[] {
  const out: string[] = [];
  for (const [table, cols] of w.userCols) {
    for (const c of cols) {
      if (KEPT[`${table}.${c}`]) continue;
      const n = w.db.rows(table).filter((r) => r[c] === ME).length;
      if (n > 0) out.push(`${table}.${c} (${n})`);
    }
  }
  for (const [bucket, objs] of w.storage.buckets) {
    for (const p of objs) if (p.startsWith(`${ME}/`) || p.includes(`/${ME}.jpg`)) out.push(`${bucket}/${p}`);
  }
  return out;
}

function assertErased(w: World) {
  assertEquals(leftovers(w), [], "rows or objects still carry the deleted user's id");
  for (const { table, tag, fk, keptNulled } of w.children) {
    const still = w.db.rows(table).filter((r) => String(r.id ?? JSON.stringify(r)) === tag);
    if (keptNulled) {
      assertEquals(still.length, 1, `${table} row about something the user owned must be kept (ON DELETE SET NULL)`);
      assertEquals(still[0][fk], null, `${table}.${fk} must be cleared`);
    } else assert(still.length === 0, `${table} row inside something the user owned survived`);
  }
  for (const { table, row } of w.bystanders) {
    const alive = w.db.rows(table).some((r) => JSON.stringify(r) === JSON.stringify(row));
    assert(alive, `${table} row belonging only to other people was deleted`);
  }
  for (const b of USER_FOLDER_BUCKETS) assertEquals(w.storage.objects(b), [`${OTHER}/b.jpg`], b);
  assertEquals(w.storage.objects("proofs"), [`${OTHER}/kept.jpg`]);
  assertEquals(w.storage.objects("golden-hour"), [`${OTHER}/kept.jpg`]);
  assertEquals(w.db.rows("profiles").map((r) => r.id).sort(), [OTHER, THIRD]);
}

// ── G-007 ─────────────────────────────────────────────────────────────

Deno.test("delete-account erases everything: every user-owned table and bucket, profile last", async () => {
  const w = await world();
  // The tables the vision names explicitly are part of the real schema.
  for (const t of ["mutes", "notification_preferences", "walkthrough_progress", "ai_usage", "proof_library"]) {
    assert(w.userCols.has(t), `${t} missing from the parsed schema`);
  }
  for (const k of NULLED) {
    const [t, c] = k.split(".");
    if (!w.userCols.has(t)) continue;
    assert(w.userCols.get(t)!.includes(c), `${k} is listed as nulled but is not a user column`);
  }

  const res = await handle(post(), deps(w.db, w.storage));
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { ok: true });
  assertErased(w);

  // Columns kept for other people's history survive with my id cleared.
  for (const k of NULLED) {
    const [t, c] = k.split(".");
    if (!w.userCols.get(t)?.includes(c)) continue;
    const others = w.userCols.get(t)!.filter((x) => x !== c);
    const kept = w.db.rows(t).filter((r) => r[c] === null && others.every((o) => r[o] !== ME));
    assert(kept.length > 0, `${k}: the row should be kept with the user nulled`);
  }

  // The profile goes exactly once, and only after everything else.
  const profileDeletes = w.db.log.filter((o) => o.op === "delete" && o.table === "profiles");
  assertEquals(profileDeletes.length, 1);
  assertEquals(w.db.log.at(-1), { op: "delete", table: "profiles" });
});

Deno.test("delete-account erases everything: every bucket in the migrations is covered", async () => {
  const handled = new Set<string>([...USER_FOLDER_BUCKETS, "proofs", "golden-hour"]);
  const buckets = await loadBuckets();
  assert(buckets.length > 0, "no buckets parsed from migrations");
  for (const b of buckets) assert(handled.has(b), `bucket ${b} is never cleared by delete-account`);
});

// ── G-008 ─────────────────────────────────────────────────────────────

Deno.test("delete-account partial failure: lists the failed steps, keeps the profile, re-run finishes", async () => {
  const w = await world();
  w.db.faults.add("delete:mutes");
  w.db.faults.add("select:circles");
  w.storage.faults.add("stories");

  const res = await handle(post(), deps(w.db, w.storage));
  assert(res.status >= 400, `expected non-2xx, got ${res.status}`);
  const body = await res.json();
  assertEquals(body.ok, false);
  assertEquals([...body.failed].sort(), ["mutes", "owned circles", "storage stories"]);

  // Everything else still ran; the profile was kept for the retry.
  assert(w.db.rows("mutes").some((r) => r.muter_id === ME));
  assert(w.db.rows("profiles").some((r) => r.id === ME), "profile must survive a partial failure");
  assertEquals(w.db.rows("blocks").filter((r) => r.blocker_id === ME || r.blocked_id === ME), []);
  assertEquals(w.db.rows("proof_library").filter((r) => r.user_id === ME), []);
  assertEquals(w.storage.objects("avatars"), [`${OTHER}/b.jpg`]);
  assert(w.storage.objects("stories").includes(`${ME}/a.jpg`));

  // The fault clears; running again completes the job.
  w.db.faults.clear();
  w.storage.faults.clear();
  const again = await handle(post(), deps(w.db, w.storage));
  assertEquals(again.status, 200);
  assertEquals(await again.json(), { ok: true });
  assertErased(w);
  assertEquals(w.db.log.at(-1), { op: "delete", table: "profiles" });

  // And a third run on an already-deleted account is still clean.
  const third = await handle(post(), deps(w.db, w.storage));
  assertEquals(third.status, 200);
});

Deno.test("delete-account partial failure: Supabase errors returned in the result are failures", async () => {
  // supabase-js resolves `{ data, error }` instead of throwing; the
  // production adapter must turn that into a failed step.
  const failing = { data: null, error: { message: "permission denied for table mutes" } };
  const builder = (result: unknown) => {
    const b: Record<string, unknown> = {};
    for (const m of ["select", "delete", "update", "eq", "or", "in", "like", "not"]) b[m] = () => b;
    b.then = (ok: (v: unknown) => unknown) => Promise.resolve(result).then(ok);
    return b;
  };
  const admin = { from: (t: string) => builder(t === "mutes" ? failing : { data: [], error: null }) };
  const db = supabaseDb(admin);
  let threw = false;
  try {
    await db.delete("mutes", { col: "muter_id", eq: ME });
  } catch {
    threw = true;
  }
  assert(threw, "an error result must throw");
  await db.delete("blocks", { col: "blocker_id", eq: ME });
});

// ── G-009 ─────────────────────────────────────────────────────────────

Deno.test("delete-account reports: filed by the user are deleted, about the user are kept anonymised", async () => {
  const db = new FakeDb(await schema());
  const storage = new FakeStorage();
  for (const id of [ME, OTHER, THIRD]) db.insert("profiles", { id });
  db.insert("reports", { id: "r-filed", reporter_id: ME, reported_user_id: OTHER, reason: "spam" });
  db.insert("reports", { id: "r-about", reporter_id: OTHER, reported_user_id: ME, reason: "harassment" });
  db.insert("reports", { id: "r-unrelated", reporter_id: OTHER, reported_user_id: THIRD, reason: "spam" });

  const res = await handle(post(), deps(db, storage));
  assertEquals(res.status, 200);
  const byId = new Map(db.rows("reports").map((r) => [r.id, r]));
  assertEquals(byId.has("r-filed"), false, "reports the user filed are deleted");
  const about = byId.get("r-about");
  assertExists(about, "reports about the user are kept");
  assertEquals(about.reported_user_id, null);
  assertEquals(about.reporter_id, OTHER);
  assertEquals(about.reason, "harassment");
  assertEquals(byId.get("r-unrelated")?.reported_user_id, THIRD);
});

// ── G-017 ─────────────────────────────────────────────────────────────

Deno.test("delete-account cors: OPTIONS without a JWT answers the preflight", async () => {
  const db = new FakeDb(await schema());
  const storage = new FakeStorage();
  let authCalls = 0;
  const d = deps(db, storage);
  const res = await handle(new Request("http://localhost/delete-account", { method: "OPTIONS" }), {
    ...d,
    auth: (req) => (authCalls++, d.auth(req)),
  });
  assert(res.status >= 200 && res.status < 300, `status ${res.status}`);
  assertExists(res.headers.get("Access-Control-Allow-Origin"));
  assert(/authorization/i.test(res.headers.get("Access-Control-Allow-Headers") ?? ""));
  assert(/POST/.test(res.headers.get("Access-Control-Allow-Methods") ?? ""));
  assertEquals(authCalls, 0);
  assertEquals(db.log, [], "a preflight touches no data");
});

Deno.test("delete-account cors: a POST without a JWT is 401 and still carries CORS headers", async () => {
  const db = new FakeDb(await schema());
  const res = await handle(new Request("http://localhost/delete-account", { method: "POST" }), deps(db, new FakeStorage()));
  assertEquals(res.status, 401);
  assertExists(res.headers.get("Access-Control-Allow-Origin"));
  assertEquals(db.log, []);
});
