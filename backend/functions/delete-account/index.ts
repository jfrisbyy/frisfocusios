// delete-account
//
// Complete, irreversible account deletion. Removes every row and every
// stored file that belongs to (or personally identifies) the caller:
//
//   • circles they own, and everything inside those circles
//   • their activity in other people's circles (check-offs, events,
//     RSVPs, golden-hour posts, join requests)
//   • the social graph: messages + proof media, friendships, requests,
//     blocks, mutes, cheers, pacts, focus sessions, stories with likes /
//     comments / views
//   • personal data: journal notes + folders, season history and cards,
//     cadence routines, contact-matching keys, device push tokens,
//     notification and walkthrough preferences, AI usage ledger
//   • the proof library: their permanent capture archive, rows + media
//   • storage: avatars, story media, journal media, proof media,
//     golden-hour media, proof-library media
//
// A few user-keyed tables are not touched here because the schema
// cascades them from profiles (ON DELETE CASCADE), so they go with the
// profile row: season_cards, share_tiers, focus_shared_tasks and
// suspensions. backend/tests/sql/account_delete_coverage.sql checks, on the
// migrated schema, that every user-id column either cascades / nulls from
// profiles or is in its list of columns this function handles; keep that
// list in sync when a step is added or removed here.
//
// Reports the user filed are removed; reports OTHERS filed about them
// are kept (anonymised — reported_user_id cleared) so moderation
// history survives without pointing at a deleted person.
//
// Every step is wrapped so one failed table never strands the rest, and
// every failure is reported: if any step fails the response is a 500
// listing the failed steps, and the profile row is kept so the caller
// can simply run it again (every step is idempotent). The profile row is
// deleted last, only after every reference to it is gone.
//
// The handler takes its dependencies (auth, database, storage) as
// arguments so it can be exercised against in-memory fakes; the
// production wiring to Supabase lives at the bottom of the file.

import { AuthError, createAdminClient, requireAuth } from "../_shared/auth.ts";

export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// ── Dependency surface ───────────────────────────────────────────────

/** Row filter. Exactly one shape per call. */
export type Where =
  | { col: string; eq: string }
  /** Any of `cols` equals `eq` (an OR across columns). */
  | { cols: string[]; eq: string }
  | { col: string; in: string[] }
  /** SQL LIKE pattern (`%` wildcards). */
  | { col: string; like: string };

export type Row = Record<string, unknown>;

/** Database operations the function needs. Every method throws on error. */
export interface Db {
  select(table: string, column: string, where: Where, opts?: { notNull?: string }): Promise<Row[]>;
  delete(table: string, where: Where): Promise<void>;
  update(table: string, patch: Row, where: Where): Promise<void>;
}

/** Storage operations the function needs. Every method throws on error. */
export interface Storage {
  /** Names of the objects directly inside `bucket/folder/`, at most `limit`. */
  list(bucket: string, folder: string, limit: number): Promise<string[]>;
  remove(bucket: string, paths: string[]): Promise<void>;
}

export interface Deps {
  /** Resolves the caller, or throws (an AuthError gives 401). */
  auth(req: Request): Promise<{ userId: string }>;
  db: Db;
  storage: Storage;
}

/** Buckets whose objects live under `<userId>/<file>`. */
export const USER_FOLDER_BUCKETS = ["avatars", "stories", "note-media", "proof-library"] as const;

// ── The deletion ─────────────────────────────────────────────────────

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

const ids = (rows: Row[], key = "id") => rows.map((r) => String(r[key]));

/** Erase everything `uid` owns. Returns the labels of the steps that failed. */
export async function deleteAccount(uid: string, db: Db, storage: Storage): Promise<string[]> {
  const failed: string[] = [];
  const step = async (label: string, fn: () => Promise<unknown>) => {
    try {
      await fn();
    } catch (err) {
      console.error(`delete-account step failed [${label}]:`, err);
      failed.push(label);
    }
  };
  const byUser = (col: string): Where => ({ col, eq: uid });
  const eitherSide = (...cols: string[]): Where => ({ cols, eq: uid });

  // ── 0. Collect storage paths BEFORE their rows disappear ─────────
  let proofPaths: string[] = [];
  await step("collect proof media", async () => {
    const rows = await db.select("direct_messages", "media_path", eitherSide("sender_id", "recipient_id"), {
      notNull: "media_path",
    });
    proofPaths = ids(rows, "media_path");
  });
  let goldenPaths: string[] = [];
  await step("collect golden media", async () => {
    const rows = await db.select("golden_hour_posts", "media_path", byUser("user_id"), { notNull: "media_path" });
    goldenPaths = ids(rows, "media_path");
  });
  let myPostIds: string[] = [];
  await step("collect story posts", async () => {
    myPostIds = ids(await db.select("story_posts", "id", byUser("author_id")));
  });

  // ── 1. Tear down circles this user owns (and everything inside) ──
  await step("owned circles", async () => {
    const ownedIds = ids(await db.select("circles", "id", byUser("owner_id")));
    if (ownedIds.length === 0) return;
    const inOwned: Where = { col: "circle_id", in: ownedIds };
    const eventIds = ids(await db.select("circle_events", "id", inOwned));
    if (eventIds.length > 0) {
      await db.delete("circle_event_checkins", { col: "event_id", in: eventIds });
      await db.delete("circle_event_rsvps", { col: "event_id", in: eventIds });
    }
    await db.delete("circle_events", inOwned);
    await db.delete("golden_hour_posts", inOwned);
    await db.delete("golden_hour_picks", inOwned);
    await db.delete("golden_hour_settings", inOwned);
    await db.delete("circle_join_requests", inOwned);
    await db.delete("circle_task_completions", inOwned);
    await db.delete("circle_contributions", inOwned);
    await db.delete("circle_tasks", inOwned);
    await db.delete("circle_invitations", inOwned);
    await db.delete("circle_members", inOwned);
    await db.delete("circles", { col: "id", in: ownedIds });
  });

  // ── 2. Their own activity inside circles owned by others ─────────
  await step("my circle activity", async () => {
    await db.delete("circle_task_completions", byUser("user_id"));
    await db.delete("circle_contributions", byUser("user_id"));
    await db.delete("circle_event_checkins", byUser("user_id"));
    await db.delete("circle_event_rsvps", byUser("user_id"));
  });
  await step("my created events", async () => {
    const mine = ids(await db.select("circle_events", "id", byUser("creator_id")));
    if (mine.length === 0) return;
    await db.delete("circle_event_checkins", { col: "event_id", in: mine });
    await db.delete("circle_event_rsvps", { col: "event_id", in: mine });
    await db.delete("circle_events", { col: "id", in: mine });
  });
  await step("my golden hour", async () => {
    await db.delete("golden_hour_posts", byUser("user_id"));
    await db.delete("golden_hour_picks", byUser("picker_id"));
    // Settings rows someone else's circle keeps: just unlink the name.
    await db.update("golden_hour_settings", { updated_by: null }, byUser("updated_by"));
  });
  await step("my membership rows", async () => {
    await db.delete("circle_join_requests", byUser("requester_id"));
    await db.delete("circle_members", byUser("user_id"));
    await db.delete("circle_invitations", eitherSide("inviter_id", "invitee_id"));
  });

  // ── 3. Messages, friend graph, cheers, moderation rows ───────────
  await step("messages", async () => {
    await db.delete("direct_messages", eitherSide("sender_id", "recipient_id"));
  });
  await step("friend graph", async () => {
    await db.delete("friend_requests", eitherSide("requester_id", "addressee_id"));
    await db.delete("friendships", eitherSide("user_a", "user_b"));
  });
  await step("blocks", async () => {
    await db.delete("blocks", eitherSide("blocker_id", "blocked_id"));
  });
  await step("mutes", async () => {
    await db.delete("mutes", eitherSide("muter_id", "muted_id"));
  });
  await step("cheers", async () => {
    await db.delete("cheers", eitherSide("sender_id", "recipient_id"));
  });
  await step("reports", async () => {
    // Their filed reports go; reports about them stay, anonymised.
    await db.delete("reports", byUser("reporter_id"));
    await db.update("reports", { reported_user_id: null }, byUser("reported_user_id"));
    await db.update("reports", { reviewer_id: null }, byUser("reviewer_id"));
    // The moderation audit trail keeps its rows; actions about them lose
    // the name. (`moderator_id` is staff and NOT NULL: it stays.)
    await db.update("moderation_actions", { subject_user_id: null }, byUser("subject_user_id"));
    // `target_id` is polymorphic (`target_kind`); when it names this user
    // it is cleared the same way. Ids of other kinds are uuids and never
    // equal a user id.
    await db.update("moderation_actions", { target_id: null }, byUser("target_id"));
  });
  await step("device tokens", async () => {
    await db.delete("device_tokens", byUser("user_id"));
  });

  // ── 4. Pacts (theirs entirely; their marks on any other) ─────────
  await step("pacts", async () => {
    const pactIds = ids(await db.select("pacts", "id", eitherSide("proposer_id", "partner_id")));
    if (pactIds.length > 0) {
      await db.delete("pact_completions", { col: "pact_id", in: pactIds });
      await db.delete("pact_tasks", { col: "pact_id", in: pactIds });
      await db.delete("pacts", { col: "id", in: pactIds });
    }
    await db.delete("pact_completions", byUser("user_id"));
  });

  // ── 5. Focus groves ───────────────────────────────────────────────
  await step("focus", async () => {
    const blockIds = ids(await db.select("focus_blocks", "id", byUser("host_id")));
    if (blockIds.length > 0) {
      await db.delete("focus_participants", { col: "block_id", in: blockIds });
    }
    await db.delete("focus_participants", byUser("user_id"));
    await db.delete("focus_blocks", byUser("host_id"));
  });

  // ── 6. Stories: their posts (with all engagement) + their marks ──
  await step("stories", async () => {
    if (myPostIds.length > 0) {
      await db.delete("story_views", { col: "post_id", in: myPostIds });
      await db.delete("story_comments", { col: "post_id", in: myPostIds });
      await db.delete("story_likes", { col: "post_id", in: myPostIds });
    }
    await db.delete("story_views", byUser("viewer_id"));
    await db.delete("story_comments", byUser("user_id"));
    await db.delete("story_likes", byUser("user_id"));
    await db.delete("story_posts", byUser("author_id"));
  });

  // ── 7. Personal data ──────────────────────────────────────────────
  await step("journal", async () => {
    await db.delete("notes", byUser("user_id"));
    await db.delete("note_folders", byUser("user_id"));
  });
  await step("season history", async () => {
    await db.delete("season_sync", byUser("user_id"));
  });
  await step("cadence", async () => {
    await db.delete("cadence_outcome_events", byUser("account_id"));
    await db.delete("cadence_routines", byUser("account_id"));
  });
  await step("entitlements", async () => {
    await db.delete("esengo_entitlements", byUser("account_id"));
  });
  await step("contact keys", async () => {
    await db.delete("contact_keys", byUser("user_id"));
  });
  await step("notification preferences", async () => {
    await db.delete("notification_preferences", byUser("user_id"));
  });
  await step("walkthrough progress", async () => {
    await db.delete("walkthrough_progress", byUser("user_id"));
  });
  await step("ai usage", async () => {
    await db.delete("ai_usage", byUser("user_id"));
  });
  await step("proof library", async () => {
    await db.delete("proof_library", byUser("user_id"));
  });

  // ── 8. Storage: every bucket that can hold their bytes ───────────
  for (const bucket of USER_FOLDER_BUCKETS) {
    await step(`storage ${bucket}`, () => clearFolder(storage, bucket, uid));
  }
  if (proofPaths.length > 0) await step("storage proofs", () => removePaths(storage, "proofs", proofPaths));
  if (goldenPaths.length > 0) {
    await step("storage golden-hour", () => removePaths(storage, "golden-hour", goldenPaths));
  }

  // ── 9. Finally, the profile row itself ───────────────────────────
  // Only once everything else is gone: a failed step keeps the profile
  // (and with it the account) so a re-run can finish the job.
  if (failed.length === 0) {
    await step("profile", () => db.delete("profiles", { col: "id", eq: uid }));
  }
  return failed;
}

/** Remove storage objects in chunks (the API caps batch size). */
async function removePaths(storage: Storage, bucket: string, paths: string[]): Promise<void> {
  for (let i = 0; i < paths.length; i += 100) {
    await storage.remove(bucket, paths.slice(i, i + 100));
  }
}

/** Delete every file directly inside `bucket/{folder}/`.
 *
 *  Loops rather than taking a single page: a one-shot `list` capped at
 *  1000 would quietly leave everything past the first thousand objects.
 *  Every path this app writes is flat (`<userId>/<file>`), so listing the
 *  folder reaches every file. Each pass re-lists from the start because
 *  the previous pass deleted what it saw. The pass counter guards against
 *  a delete that silently does nothing; hitting it is a failure.
 */
async function clearFolder(storage: Storage, bucket: string, folder: string): Promise<void> {
  const pageSize = 1000;
  const maxPasses = 50; // 50k objects — far past any real account.
  for (let pass = 0; pass < maxPasses; pass++) {
    const names = await storage.list(bucket, folder, pageSize);
    if (names.length === 0) return;
    await removePaths(storage, bucket, names.map((n) => `${folder}/${n}`));
    if (names.length < pageSize) return;
  }
  throw new Error(`storage folder clear hit the pass limit [${bucket}/${folder}]`);
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  let uid: string;
  try {
    uid = (await deps.auth(req)).userId;
  } catch (err) {
    if (err instanceof AuthError) return json({ error: "Unauthorized" }, 401);
    console.error(err);
    return json({ error: "Internal server error" }, 500);
  }
  try {
    const failed = await deleteAccount(uid, deps.db, deps.storage);
    if (failed.length > 0) {
      return json({ ok: false, error: "Some data couldn't be removed", failed }, 500);
    }
    return json({ ok: true });
  } catch (err) {
    console.error(err);
    return json({ error: "Internal server error" }, 500);
  }
}

// ── Production wiring (Supabase) ─────────────────────────────────────

// deno-lint-ignore no-explicit-any
type Admin = any;

// deno-lint-ignore no-explicit-any
function applyWhere(q: any, where: Where): any {
  if ("cols" in where) return q.or(where.cols.map((c) => `${c}.eq.${where.eq}`).join(","));
  if ("in" in where) return q.in(where.col, where.in);
  if ("like" in where) return q.like(where.col, where.like);
  return q.eq(where.col, where.eq);
}

async function run<T>(q: PromiseLike<{ data: T; error: unknown }>): Promise<T> {
  const { data, error } = await q;
  if (error) throw error;
  return data;
}

export function supabaseDb(admin: Admin): Db {
  return {
    async select(table, column, where, opts) {
      let q = applyWhere(admin.from(table).select(column), where);
      if (opts?.notNull) q = q.not(opts.notNull, "is", null);
      return (await run<Row[] | null>(q)) ?? [];
    },
    async delete(table, where) {
      await run(applyWhere(admin.from(table).delete(), where));
    },
    async update(table, patch, where) {
      await run(applyWhere(admin.from(table).update(patch), where));
    },
  };
}

export function supabaseStorage(admin: Admin): Storage {
  return {
    async list(bucket, folder, limit) {
      const data = await run<{ name: string }[] | null>(admin.storage.from(bucket).list(folder, { limit }));
      return (data ?? []).map((f) => f.name);
    },
    async remove(bucket, paths) {
      await run(admin.storage.from(bucket).remove(paths));
    },
  };
}

if (import.meta.main) {
  Deno.serve((req) => {
    const admin = createAdminClient();
    return handle(req, {
      auth: (req) => requireAuth(req),
      db: supabaseDb(admin),
      storage: supabaseStorage(admin),
    });
  });
}
