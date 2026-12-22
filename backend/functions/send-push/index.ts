// send-push
//
// Delivers an Apple Push Notification to one recipient's registered devices.
//
// Fired by the *acting* user's app (the sender / inviter / partner) right
// after a social action lands — at that moment their app is foreground and
// reliably online, so this is a dependable place to trigger a push without
// any database webhooks or background workers.
//
// The notification copy is built entirely server-side from the action
// `type` plus a little context, so the client never decides wording and a
// malicious client can't forge arbitrary alert text. The recipient's device
// tokens are looked up with the admin client (a user can't read another
// user's tokens under RLS).
//
// Graceful no-op: until the Apple push credentials are configured as
// Supabase secrets (APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY), the
// function returns `{ ok: true, skipped: "apns_not_configured" }` and
// nothing breaks — every caller treats push as fire-and-forget.

import { requireAuth, createAdminClient, AuthError } from "../_shared/auth.ts";
import { SignJWT, importPKCS8 } from "https://deno.land/x/jose@v5.2.0/index.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// The app's bundle id doubles as the APNs topic. Overridable via env so a
// renamed/white-labelled build can point pushes at the right topic.
const DEFAULT_BUNDLE_ID = "com.frisfocus.app";
const APNS_PROD_HOST = "api.push.apple.com";
const APNS_SANDBOX_HOST = "api.sandbox.push.apple.com";

type PushType =
  | "proof"
  | "note"
  | "friend_request"
  | "friend_accept"
  | "circle_invite"
  | "circle_task"
  | "circle_progress"
  | "circle_mode"
  | "circle_event"
  | "golden_post"
  | "cheer"
  | "cheer_reaction"
  | "story_like"
  | "story_comment"
  | "pact_invite"
  | "pact_accept"
  | "focus_invite";

interface PushRequest {
  recipientId: string;
  type: PushType;
  circleId?: string;
  // Optional caption / note preview / task title — clipped before use.
  preview?: string;
  // The direct-message row a proof/note push refers to, so the tapped
  // notification can land directly inside the full-screen player.
  messageId?: string;
  // The circle event a circle_event push is about, so the tap opens it.
  eventId?: string;
  // The pact a pact_invite / pact_accept push is about, so the tap opens it.
  pactId?: string;
}

interface PushCopy {
  title: string;
  body: string;
  // Custom payload keys the app reads to deep-link the tap.
  data: Record<string, string>;
}

/** Normalise the Apple .p8 private key from an env var into PEM text that
 *  `importPKCS8` accepts. Tolerates escaped "\n" newlines and a bare
 *  base64 body with no PEM header. */
function normalizePrivateKey(raw: string): string {
  let key = raw.trim().replace(/\\n/g, "\n");
  if (!key.includes("BEGIN")) {
    key = `-----BEGIN PRIVATE KEY-----\n${key}\n-----END PRIVATE KEY-----`;
  }
  return key;
}

/** Mint a short-lived APNs provider token (ES256 JWT) for token-based auth. */
async function makeProviderToken(keyId: string, teamId: string, privateKeyPem: string): Promise<string> {
  const key = await importPKCS8(normalizePrivateKey(privateKeyPem), "ES256");
  return await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid: keyId })
    .setIssuer(teamId)
    .setIssuedAt()
    .sign(key);
}

function clip(text: string | undefined, max = 120): string {
  const t = (text ?? "").trim();
  return t.length > max ? `${t.slice(0, max - 1)}…` : t;
}

/** Build the alert wording + deep-link payload from the action type. */
function buildCopy(
  type: PushType,
  senderName: string,
  circleName: string,
  preview: string | undefined,
  senderId: string,
  circleId: string | undefined,
  messageId: string | undefined,
  eventId?: string,
  pactId?: string,
): PushCopy {
  const p = clip(preview);
  const pactData = (): Record<string, string> => (pactId ? { route: "pacts", pactId } : { route: "pacts" });
  const threadData = (): Record<string, string> =>
    messageId ? { route: "thread", peerId: senderId, messageId } : { route: "thread", peerId: senderId };
  switch (type) {
    case "proof":
      return {
        title: senderName,
        body: p ? `📷 ${p}` : "Sent you a proof",
        data: threadData(),
      };
    case "note":
      return {
        title: senderName,
        body: p || "Sent you a message",
        data: threadData(),
      };
    case "friend_request":
      return {
        title: "FrisFocus",
        body: `${senderName} sent you a friend request`,
        data: { route: "friends" },
      };
    case "friend_accept":
      return {
        title: "FrisFocus",
        body: `${senderName} accepted your friend request`,
        data: { route: "friends" },
      };
    case "circle_invite":
      return {
        title: circleName,
        body: `${senderName} invited you to ${circleName}`,
        data: { route: "circles" },
      };
    case "circle_task":
      return {
        title: circleName,
        body: p ? `${senderName} checked off "${p}"` : `${senderName} checked off a task`,
        data: { route: "circle", circleId: circleId ?? "" },
      };
    case "circle_progress":
      return {
        title: circleName,
        body: `${senderName} logged progress in ${circleName}`,
        data: { route: "circle", circleId: circleId ?? "" },
      };
    case "circle_mode":
      return {
        title: circleName,
        body: p
          ? `${senderName} switched ${circleName} to ${p}`
          : `${senderName} changed what ${circleName} is doing together`,
        data: { route: "circle", circleId: circleId ?? "" },
      };
    case "circle_event":
      return {
        title: circleName,
        body: p ? `${senderName} planned "${p}"` : `${senderName} planned something in ${circleName}`,
        data: eventId
          ? { route: "event", circleId: circleId ?? "", eventId }
          : { route: "circle", circleId: circleId ?? "" },
      };
    case "golden_post":
      // Golden Hour is its own ephemeral module — the push routes to the
      // golden surface (camera while live, wall during the hour), never
      // to stories or threads. `preview` carries the time remaining
      // (e.g. "3:12 left"), built by the poster's device.
      return {
        title: `Golden Hour · ${circleName}`,
        body: p ? `${senderName} made Golden Hour — ${p}` : `${senderName} made Golden Hour`,
        data: { route: "golden", circleId: circleId ?? "" },
      };
    case "cheer":
      return {
        title: senderName,
        body: p ? `🌞 ${p}` : "sent you a cheer",
        data: { route: "home" },
      };
    case "cheer_reaction":
      // `preview` carries the single emoji the recipient picked.
      return {
        title: senderName,
        body: p ? `reacted ${p} to your cheer` : "reacted to your cheer",
        data: { route: "home" },
      };
    case "story_like":
      return {
        title: "FrisFocus",
        body: `${senderName} liked your story`,
        data: { route: "stories" },
      };
    case "story_comment":
      return {
        title: "FrisFocus",
        body: p ? `${senderName} commented: ${p}` : `${senderName} commented on your story`,
        data: { route: "stories" },
      };
    case "pact_invite":
      return {
        title: "FrisFocus",
        body: p ? `${senderName} proposed a pact: ${p}` : `${senderName} proposed a pact`,
        data: pactData(),
      };
    case "pact_accept":
      return {
        title: "FrisFocus",
        body: p ? `${senderName} accepted your pact: ${p}` : `${senderName} accepted your pact`,
        data: pactData(),
      };
    case "focus_invite":
      return {
        title: "FrisFocus",
        body: p ? `${senderName} invited you to focus — ${p}` : `${senderName} invited you to focus together`,
        data: { route: "grove" },
      };
  }
}

export interface ApnsResult {
  status: number;
  reason?: string;
}

async function postToApns(
  host: string,
  token: string,
  providerToken: string,
  bundleId: string,
  payload: unknown,
): Promise<ApnsResult> {
  const res = await fetch(`https://${host}/3/device/${token}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${providerToken}`,
      "apns-topic": bundleId,
      "apns-push-type": "alert",
      "apns-priority": "10",
    },
    body: JSON.stringify(payload),
  });
  if (res.status === 200) {
    await res.body?.cancel();
    return { status: 200 };
  }
  let reason: string | undefined;
  try {
    const parsed = JSON.parse(await res.text());
    reason = parsed?.reason;
  } catch {
    // Non-JSON error body — leave reason undefined.
  }
  return { status: res.status, reason };
}

/** A configured APNs sender: POSTs one payload to one device on one host. */
export type ApnsSender = (host: string, token: string, payload: unknown) => Promise<ApnsResult>;

export interface ApnsCredentials {
  keyId: string;
  teamId: string;
  privateKey: string;
  bundleId: string;
}

/** The reads and writes send-push needs, so tests can supply in-memory rows. */
export interface PushStore {
  /** A block in either direction between the two users. */
  isBlocked(a: string, b: string): Promise<boolean>;
  /** `muterId` muted `mutedId` (one direction only). */
  isMuted(muterId: string, mutedId: string): Promise<boolean>;
  disabledKinds(userId: string): Promise<string[]>;
  deviceTokens(userId: string): Promise<string[]>;
  senderProfile(id: string): Promise<{ name?: string | null; username?: string | null; email?: string | null } | null>;
  circleName(id: string): Promise<string | null>;
  unreadDirectMessages(userId: string): Promise<number>;
  pendingFriendRequests(userId: string): Promise<number>;
  deleteDeviceTokens(tokens: string[]): Promise<void>;
}

export interface SendPushDeps {
  authenticate(req: Request): Promise<{ userId: string }>;
  db: PushStore;
  /** Builds a sender for the given credentials (mints the provider token once). */
  apns(creds: ApnsCredentials): Promise<ApnsSender>;
  env(name: string): string | undefined;
}

const PUSH_TYPES: ReadonlySet<string> = new Set<PushType>([
  "proof",
  "note",
  "friend_request",
  "friend_accept",
  "circle_invite",
  "circle_task",
  "circle_progress",
  "circle_mode",
  "circle_event",
  "golden_post",
  "cheer",
  "cheer_reaction",
  "story_like",
  "story_comment",
  "pact_invite",
  "pact_accept",
  "focus_invite",
]);

export async function handle(req: Request, deps: SendPushDeps): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const sender = await deps.authenticate(req);
    const senderId = sender.userId;
    const payload = (await req.json()) as PushRequest;

    if (!payload?.recipientId || !payload?.type) {
      return json({ error: "Missing recipientId or type" }, 400);
    }
    // Only known kinds: the copy is built from the type, never from client text.
    if (!PUSH_TYPES.has(payload.type)) {
      return json({ error: "Unknown type" }, 400);
    }
    // A user never needs to notify themselves.
    if (payload.recipientId === senderId) {
      return json({ ok: true, sent: 0, skipped: "self" });
    }

    const db = deps.db;

    // Respect blocks in either direction — never notify someone who blocked
    // the sender (or whom the sender blocked).
    if (await db.isBlocked(payload.recipientId, senderId)) {
      return json({ ok: true, sent: 0, skipped: "blocked" });
    }

    // Respect a mute, one direction only. Unlike a block, a mute is the
    // recipient's private preference about the sender — the sender is
    // never told, and muting someone does not stop THEM hearing from you.
    if (await db.isMuted(payload.recipientId, senderId)) {
      return json({ ok: true, sent: 0, skipped: "muted" });
    }

    // Respect the recipient's per-kind preferences. Stored as the DISABLED
    // set, so no row means everything is on and a newly added kind is on
    // for existing accounts without a backfill.
    const disabled = await db.disabledKinds(payload.recipientId);
    if (disabled.includes(payload.type)) {
      return json({ ok: true, sent: 0, skipped: "kind_disabled" });
    }

    // Credentials gate — graceful no-op until the publisher adds the key.
    const keyId = deps.env("APNS_KEY_ID");
    const teamId = deps.env("APNS_TEAM_ID");
    const privateKey = deps.env("APNS_PRIVATE_KEY");
    if (!keyId || !teamId || !privateKey) {
      return json({ ok: true, sent: 0, skipped: "apns_not_configured" });
    }

    // Recipient's devices (admin read — RLS would hide another user's rows).
    const tokens = await db.deviceTokens(payload.recipientId);
    if (tokens.length === 0) {
      return json({ ok: true, sent: 0, skipped: "no_devices" });
    }

    // Resolve display context for the copy.
    const senderProfile = await db.senderProfile(senderId);
    const senderName =
      senderProfile?.name?.trim() ||
      (senderProfile?.username ? `@${senderProfile.username}` : "") ||
      senderProfile?.email ||
      "Someone";

    let circleName = "your circle";
    if (payload.circleId) {
      const name = await db.circleName(payload.circleId);
      if (name) circleName = name;
    }

    const copy = buildCopy(payload.type, senderName, circleName, payload.preview, senderId, payload.circleId, payload.messageId, payload.eventId, payload.pactId);

    // Truthful badge: the real number of things waiting for the recipient
    // (unread direct messages + pending friend requests), never a
    // hardcoded constant.
    const badge = await countBadge(db, payload.recipientId);

    const apsPayload = {
      aps: {
        alert: { title: copy.title, body: copy.body },
        sound: "default",
        badge,
      },
      ...copy.data,
    };

    const bundleId = deps.env("APNS_BUNDLE_ID") ?? DEFAULT_BUNDLE_ID;
    const send = await deps.apns({ keyId, teamId, privateKey, bundleId });
    const primaryHost =
      (deps.env("APNS_ENVIRONMENT") ?? "production") === "sandbox" ? APNS_SANDBOX_HOST : APNS_PROD_HOST;
    const fallbackHost = primaryHost === APNS_PROD_HOST ? APNS_SANDBOX_HOST : APNS_PROD_HOST;

    let sent = 0;
    const staleTokens: string[] = [];
    for (const token of tokens) {
      let result = await send(primaryHost, token, apsPayload);
      // A token minted for the other environment fails with BadDeviceToken —
      // retry the opposite host so dev and production builds both deliver.
      if (result.status === 400 && result.reason === "BadDeviceToken") {
        result = await send(fallbackHost, token, apsPayload);
      }
      if (result.status === 200) {
        sent += 1;
      } else if (result.status === 410 || result.reason === "Unregistered" || result.reason === "BadDeviceToken") {
        // Device unregistered or invalid — drop it so we stop trying.
        staleTokens.push(token);
      } else {
        console.error(`APNs send failed (${result.status} ${result.reason ?? ""}) for token ${token.slice(0, 8)}…`);
      }
    }

    if (staleTokens.length > 0) {
      await db.deleteDeviceTokens(staleTokens);
    }

    return json({ ok: true, sent });
  } catch (err) {
    if (err instanceof AuthError) {
      return json({ error: "Unauthorized" }, 401);
    }
    console.error(err);
    return json({ error: "Internal server error" }, 500);
  }
}

/** The recipient's real badge number: unread direct messages plus
 *  pending friend requests. Falls back to 1 (something *did* just
 *  happen) if either count query fails. */
async function countBadge(db: PushStore, recipientId: string): Promise<number> {
  try {
    const [unread, requests] = await Promise.all([
      db.unreadDirectMessages(recipientId),
      db.pendingFriendRequests(recipientId),
    ]);
    return Math.max(1, (unread ?? 0) + (requests ?? 0));
  } catch {
    return 1;
  }
}

/** Production store backed by the Supabase admin client. */
// deno-lint-ignore no-explicit-any
export function supabaseStore(admin: any): PushStore {
  const count = async (query: PromiseLike<{ count: number | null; error: unknown }>): Promise<number> => {
    const { count, error } = await query;
    if (error) throw error;
    return count ?? 0;
  };
  return {
    async isBlocked(a, b) {
      const { data } = await admin
        .from("blocks")
        .select("id")
        .or(`and(blocker_id.eq.${a},blocked_id.eq.${b}),and(blocker_id.eq.${b},blocked_id.eq.${a})`)
        .limit(1);
      return !!data && data.length > 0;
    },
    async isMuted(muterId, mutedId) {
      const { data } = await admin
        .from("mutes")
        .select("muted_id")
        .eq("muter_id", muterId)
        .eq("muted_id", mutedId)
        .limit(1);
      return !!data && data.length > 0;
    },
    async disabledKinds(userId) {
      const { data } = await admin
        .from("notification_preferences")
        .select("disabled_kinds")
        .eq("user_id", userId)
        .maybeSingle();
      return data?.disabled_kinds ?? [];
    },
    async deviceTokens(userId) {
      const { data } = await admin.from("device_tokens").select("token").eq("user_id", userId);
      return (data ?? []).map((r: { token: string }) => r.token);
    },
    async senderProfile(id) {
      const { data } = await admin.from("profiles").select("name, username, email").eq("id", id).maybeSingle();
      return data ?? null;
    },
    async circleName(id) {
      const { data } = await admin.from("circles").select("name").eq("id", id).maybeSingle();
      return data?.name ?? null;
    },
    unreadDirectMessages(userId) {
      return count(
        admin
          .from("direct_messages")
          .select("id", { count: "exact", head: true })
          .eq("recipient_id", userId)
          .is("read_at", null),
      );
    },
    pendingFriendRequests(userId) {
      return count(
        admin
          .from("friend_requests")
          .select("id", { count: "exact", head: true })
          .eq("addressee_id", userId)
          .eq("status", "pending"),
      );
    },
    async deleteDeviceTokens(tokens) {
      await admin.from("device_tokens").delete().in("token", tokens);
    },
  };
}

/** Production dependencies: Rork JWT auth, Supabase admin client, real APNs. */
export function productionDeps(): SendPushDeps {
  return {
    authenticate: (req) => requireAuth(req),
    db: supabaseStore(createAdminClient()),
    apns: async ({ keyId, teamId, privateKey, bundleId }) => {
      const providerToken = await makeProviderToken(keyId, teamId, privateKey);
      return (host, token, payload) => postToApns(host, token, providerToken, bundleId, payload);
    },
    env: (name) => Deno.env.get(name),
  };
}

if (import.meta.main) {
  Deno.serve((req) => handle(req, productionDeps()));
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
