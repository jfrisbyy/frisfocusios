import { assert, assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { AuthError } from "../_shared/auth.ts";
import { type ApnsResult, handle, type PushStore, type SendPushDeps } from "./index.ts";

const SENDER = "sender-1";
const RECIPIENT = "recipient-1";

interface Sent {
  host: string;
  token: string;
  // deno-lint-ignore no-explicit-any
  payload: any;
}

/** In-memory tables standing in for the Supabase rows send-push reads. */
class MemoryStore implements PushStore {
  blocks: { blocker_id: string; blocked_id: string }[] = [];
  mutes: { muter_id: string; muted_id: string }[] = [];
  prefs = new Map<string, string[]>();
  devices: { user_id: string; token: string }[] = [];
  profiles = new Map<string, { name?: string; username?: string; email?: string }>();
  circles = new Map<string, string>();
  messages: { recipient_id: string; read_at: string | null }[] = [];
  requests: { addressee_id: string; status: string }[] = [];
  deleted: string[] = [];

  isBlocked(a: string, b: string) {
    return Promise.resolve(this.blocks.some((r) =>
      (r.blocker_id === a && r.blocked_id === b) || (r.blocker_id === b && r.blocked_id === a)
    ));
  }
  isMuted(muterId: string, mutedId: string) {
    return Promise.resolve(this.mutes.some((r) => r.muter_id === muterId && r.muted_id === mutedId));
  }
  disabledKinds(userId: string) {
    return Promise.resolve(this.prefs.get(userId) ?? []);
  }
  deviceTokens(userId: string) {
    return Promise.resolve(this.devices.filter((d) => d.user_id === userId).map((d) => d.token));
  }
  senderProfile(id: string) {
    return Promise.resolve(this.profiles.get(id) ?? null);
  }
  circleName(id: string) {
    return Promise.resolve(this.circles.get(id) ?? null);
  }
  unreadDirectMessages(userId: string) {
    return Promise.resolve(this.messages.filter((m) => m.recipient_id === userId && m.read_at === null).length);
  }
  pendingFriendRequests(userId: string) {
    return Promise.resolve(this.requests.filter((r) => r.addressee_id === userId && r.status === "pending").length);
  }
  deleteDeviceTokens(tokens: string[]) {
    this.deleted.push(...tokens);
    this.devices = this.devices.filter((d) => !tokens.includes(d.token));
    return Promise.resolve();
  }
}

const CONFIGURED_ENV: Record<string, string> = {
  APNS_KEY_ID: "KEY123",
  APNS_TEAM_ID: "TEAM123",
  APNS_PRIVATE_KEY: "pem",
};

function setup(opts: {
  env?: Record<string, string>;
  apns?: (host: string, token: string) => ApnsResult;
} = {}) {
  const store = new MemoryStore();
  store.profiles.set(SENDER, { name: "Ava" });
  const sent: Sent[] = [];
  const env = opts.env ?? CONFIGURED_ENV;
  const deps: SendPushDeps = {
    authenticate: (req) => {
      const h = req.headers.get("Authorization");
      if (!h) return Promise.reject(new AuthError("Missing token"));
      return Promise.resolve({ userId: h.replace(/^Bearer\s+/i, "") });
    },
    db: store,
    apns: () =>
      Promise.resolve((host, token, payload) => {
        sent.push({ host, token, payload });
        return Promise.resolve(opts.apns ? opts.apns(host, token) : { status: 200 });
      }),
    env: (name) => env[name],
  };
  return { store, sent, deps };
}

function post(body: unknown, sender = SENDER): Request {
  return new Request("https://example.test/send-push", {
    method: "POST",
    headers: { Authorization: `Bearer ${sender}`, "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
}

// ---- G-014: skip order and server-side copy -------------------------------

Deno.test("send-push skips with each reason, checked in order self, blocked, muted, disabled, unconfigured, no device", async () => {
  // Every skip condition holds at once; peel them off one by one and the
  // reported reason must move down the list in exactly this order.
  const { store, sent, deps } = setup({ env: {} });
  store.blocks.push({ blocker_id: RECIPIENT, blocked_id: SENDER });
  store.mutes.push({ muter_id: RECIPIENT, muted_id: SENDER });
  store.prefs.set(RECIPIENT, ["note"]);
  const env: Record<string, string> = {};
  deps.env = (n) => env[n];

  const reason = async (recipientId = RECIPIENT) => {
    const res = await handle(post({ recipientId, type: "note", preview: "hi" }), deps);
    assertEquals(res.status, 200);
    const body = await res.json();
    assertEquals(body.sent, 0);
    return body.skipped;
  };

  assertEquals(await reason(SENDER), "self");
  assertEquals(await reason(), "blocked");
  store.blocks = [];
  assertEquals(await reason(), "muted");
  store.mutes = [];
  assertEquals(await reason(), "kind_disabled");
  store.prefs.clear();
  assertEquals(await reason(), "apns_not_configured");
  Object.assign(env, CONFIGURED_ENV);
  assertEquals(await reason(), "no_devices");
  assertEquals(sent.length, 0);
});

Deno.test("send-push kind_disabled: a switched-off group is skipped kind by kind, other groups still go", async () => {
  // The app's "Proofs and notes" switch saves both kinds as disabled.
  const { store, deps } = setup({ env: {} });
  store.prefs.set(RECIPIENT, ["proof", "note"]);
  const skipped = async (type: string) => {
    const res = await handle(post({ recipientId: RECIPIENT, type, preview: "hi" }), deps);
    assertEquals(res.status, 200);
    return (await res.json()).skipped;
  };
  assertEquals(await skipped("proof"), "kind_disabled");
  assertEquals(await skipped("note"), "kind_disabled");
  // A kind from a group that is still on is not skipped for that reason.
  assertEquals(await skipped("friend_request"), "apns_not_configured");
  // Switching the group back on lets it through to the next check.
  store.prefs.clear();
  assertEquals(await skipped("proof"), "apns_not_configured");
});

Deno.test("send-push skips when the sender is the one who blocked the recipient", async () => {
  const { store, sent, deps } = setup();
  store.blocks.push({ blocker_id: SENDER, blocked_id: RECIPIENT });
  store.devices.push({ user_id: RECIPIENT, token: "tok-a" });
  const body = await (await handle(post({ recipientId: RECIPIENT, type: "cheer" }), deps)).json();
  assertEquals(body.skipped, "blocked");
  assertEquals(sent.length, 0);
});

Deno.test("send-push skips nothing otherwise and builds the alert text server-side, clipping the preview to 120 characters", async () => {
  const { store, sent, deps } = setup();
  store.devices.push({ user_id: RECIPIENT, token: "tok-a" });
  const long = "x".repeat(300);
  const res = await handle(
    post({ recipientId: RECIPIENT, type: "story_comment", preview: long, title: "FORGED", body: "FORGED" }),
    deps,
  );
  assertEquals((await res.json()).sent, 1);
  const alert = sent[0].payload.aps.alert;
  assertEquals(alert.title, "FrisFocus");
  const prefix = "Ava commented: ";
  assert(alert.body.startsWith(prefix), alert.body);
  const clipped = alert.body.slice(prefix.length);
  assertEquals(clipped.length, 120);
  assertEquals(clipped, "x".repeat(119) + "…");
  assert(!JSON.stringify(sent[0].payload).includes("FORGED"));

  // Copy comes from the type: a friend request ignores the preview entirely.
  sent.length = 0;
  await handle(post({ recipientId: RECIPIENT, type: "friend_request", preview: "send money" }), deps);
  assertEquals(sent[0].payload.aps.alert.body, "Ava sent you a friend request");

  // A short preview is used as-is.
  sent.length = 0;
  await handle(post({ recipientId: RECIPIENT, type: "note", preview: "  see you at 6  " }), deps);
  assertEquals(sent[0].payload.aps.alert, { title: "Ava", body: "see you at 6" });
});

Deno.test("send-push skips an unknown type with 400 instead of trusting client text", async () => {
  const { store, sent, deps } = setup();
  store.devices.push({ user_id: RECIPIENT, token: "tok-a" });
  const res = await handle(post({ recipientId: RECIPIENT, type: "custom", preview: "anything" }), deps);
  assertEquals(res.status, 400);
  await res.body?.cancel();
  assertEquals(sent.length, 0);
});

// ---- G-015: badge, route, dead tokens -------------------------------------

Deno.test("send-push delivery: badge is unread DMs plus pending friend requests", async () => {
  const { store, sent, deps } = setup();
  store.devices.push({ user_id: RECIPIENT, token: "tok-a" });
  store.messages.push(
    { recipient_id: RECIPIENT, read_at: null },
    { recipient_id: RECIPIENT, read_at: null },
    { recipient_id: RECIPIENT, read_at: "2026-01-01" },
    { recipient_id: "someone-else", read_at: null },
  );
  store.requests.push(
    { addressee_id: RECIPIENT, status: "pending" },
    { addressee_id: RECIPIENT, status: "accepted" },
  );
  await handle(post({ recipientId: RECIPIENT, type: "cheer" }), deps);
  assertEquals(sent[0].payload.aps.badge, 3);
});

Deno.test("send-push delivery: badge is at least 1 when nothing is waiting", async () => {
  const { store, sent, deps } = setup();
  store.devices.push({ user_id: RECIPIENT, token: "tok-a" });
  await handle(post({ recipientId: RECIPIENT, type: "cheer" }), deps);
  assertEquals(sent[0].payload.aps.badge, 1);

  // A failing count query still yields 1, never 0 or a crash.
  sent.length = 0;
  store.unreadDirectMessages = () => Promise.reject(new Error("db down"));
  const res = await handle(post({ recipientId: RECIPIENT, type: "cheer" }), deps);
  assertEquals((await res.json()).sent, 1);
  assertEquals(sent[0].payload.aps.badge, 1);
});

Deno.test("send-push delivery: payload carries the route for the tap", async () => {
  const { store, sent, deps } = setup();
  store.devices.push({ user_id: RECIPIENT, token: "tok-a" });
  store.circles.set("c-1", "Morning Crew");

  await handle(post({ recipientId: RECIPIENT, type: "proof", messageId: "m-9" }), deps);
  assertEquals(sent[0].payload.route, "thread");
  assertEquals(sent[0].payload.peerId, SENDER);
  assertEquals(sent[0].payload.messageId, "m-9");

  sent.length = 0;
  await handle(post({ recipientId: RECIPIENT, type: "golden_post", circleId: "c-1" }), deps);
  assertEquals(sent[0].payload.route, "golden");
  assertEquals(sent[0].payload.circleId, "c-1");
  assertEquals(sent[0].payload.aps.alert.title, "Golden Hour · Morning Crew");

  sent.length = 0;
  await handle(post({ recipientId: RECIPIENT, type: "circle_event", circleId: "c-1", eventId: "e-7", preview: "Run" }), deps);
  assertEquals(sent[0].payload.route, "event");
  assertEquals(sent[0].payload.eventId, "e-7");
  assertEquals(sent[0].payload.circleId, "c-1");

  sent.length = 0;
  await handle(post({ recipientId: RECIPIENT, type: "friend_accept" }), deps);
  assertEquals(sent[0].payload.route, "friends");
});

Deno.test("send-push delivery: tokens answered 410 or BadDeviceToken are deleted, live ones kept", async () => {
  const { store, sent, deps } = setup({
    apns: (_host, token) => {
      if (token === "tok-gone") return { status: 410, reason: "Unregistered" };
      if (token === "tok-bad") return { status: 400, reason: "BadDeviceToken" };
      if (token === "tok-flaky") return { status: 500, reason: "InternalServerError" };
      return { status: 200 };
    },
  });
  for (const token of ["tok-live", "tok-gone", "tok-bad", "tok-flaky"]) {
    store.devices.push({ user_id: RECIPIENT, token });
  }
  const res = await handle(post({ recipientId: RECIPIENT, type: "cheer" }), deps);
  assertEquals((await res.json()).sent, 1);
  assertEquals(store.deleted.sort(), ["tok-bad", "tok-gone"]);
  assertEquals(store.devices.map((d) => d.token).sort(), ["tok-flaky", "tok-live"]);
  // BadDeviceToken is retried once on the other APNs environment before it is dropped.
  const badHosts = sent.filter((s) => s.token === "tok-bad").map((s) => s.host);
  assertEquals(badHosts, ["api.push.apple.com", "api.sandbox.push.apple.com"]);
});

Deno.test("send-push delivery: a BadDeviceToken that the other environment accepts is kept", async () => {
  const { store, deps } = setup({
    env: { ...CONFIGURED_ENV, APNS_ENVIRONMENT: "sandbox" },
    apns: (host) => host === "api.push.apple.com" ? { status: 200 } : { status: 400, reason: "BadDeviceToken" },
  });
  store.devices.push({ user_id: RECIPIENT, token: "tok-prod" });
  const res = await handle(post({ recipientId: RECIPIENT, type: "cheer" }), deps);
  assertEquals((await res.json()).sent, 1);
  assertEquals(store.deleted, []);
});

// ---- G-016: muted senders --------------------------------------------------

Deno.test("send-push muted: a sender the recipient muted gets no push and reason muted", async () => {
  const { store, sent, deps } = setup();
  store.devices.push({ user_id: RECIPIENT, token: "tok-a" });
  store.mutes.push({ muter_id: RECIPIENT, muted_id: SENDER });
  const res = await handle(post({ recipientId: RECIPIENT, type: "note", preview: "hey" }), deps);
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { ok: true, sent: 0, skipped: "muted" });
  assertEquals(sent.length, 0);
});

Deno.test("send-push muted: a mute is one-way, so the muter still reaches the muted person", async () => {
  const { store, sent, deps } = setup();
  store.devices.push({ user_id: RECIPIENT, token: "tok-a" });
  // The SENDER muted the recipient; the recipient did not mute the sender.
  store.mutes.push({ muter_id: SENDER, muted_id: RECIPIENT });
  const res = await handle(post({ recipientId: RECIPIENT, type: "note", preview: "hey" }), deps);
  assertEquals((await res.json()).sent, 1);
  assertEquals(sent.length, 1);
});

// ---- G-025: CORS preflight -------------------------------------------------

Deno.test("send-push cors: OPTIONS with no JWT answers 2xx with allow headers", async () => {
  const { deps } = setup();
  let authCalled = false;
  deps.authenticate = () => {
    authCalled = true;
    return Promise.reject(new AuthError("Missing token"));
  };
  const res = await handle(new Request("https://example.test/send-push", { method: "OPTIONS" }), deps);
  await res.body?.cancel();
  assert(res.status >= 200 && res.status < 300, `status ${res.status}`);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
  assert(res.headers.get("Access-Control-Allow-Headers")?.includes("authorization"));
  assert(res.headers.get("Access-Control-Allow-Methods")?.includes("POST"));
  assertEquals(authCalled, false);
});

Deno.test("send-push cors: a POST with no JWT is 401 and still carries CORS headers", async () => {
  const { deps } = setup();
  const res = await handle(
    new Request("https://example.test/send-push", { method: "POST", body: "{}" }),
    deps,
  );
  await res.body?.cancel();
  assertEquals(res.status, 401);
  assertEquals(res.headers.get("Access-Control-Allow-Origin"), "*");
});
