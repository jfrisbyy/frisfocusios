// task-tune
//
// The scoped "talk it through" for ONE neglected task or milestone.
//
// The home used to answer neglect with an invitation into the full
// season conversation — a fifteen-minute rebuild pitched at someone who
// just needs to renegotiate one commitment. This is the right-sized
// version: the app sends the item, its real numbers (days idle, value,
// schedule, the season's shape) and the running chat; the model answers
// like a coach who can see the ledger, and every concrete move it
// proposes comes back as a TYPED change the app applies on tap. The
// model never mutates anything — it only proposes; the person applies.
//
// Same security envelope as season-setup: Rork-Auth JWT, server-held
// OpenRouter key, per-user quota before any paid work.

import { AuthError, type AuthUser, requireAuth } from "../_shared/auth.ts";
import {
  consumeQuota,
  type QuotaLimits,
  quotaResponse,
  type UsageLedger,
} from "../_shared/rateLimit.ts";

export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// The proven route in this project — the same alias season-setup runs on.
const MODEL = "~anthropic/claude-opus-latest";
const MAX_OUTPUT_TOKENS = 700;
const MAX_TURNS = 24;
const MAX_MESSAGE_CHARS = 2_000;

/** Per-user quota for this function (VISION.md, AI quota): 60/hour, 150/day. */
export const TASK_TUNE_LIMITS: QuotaLimits = { hourly: 60, daily: 150 };

// Value ranges match the in-app editors (NewTaskFormView 1...100,
// MilestoneComposerSheet 5...500). One proposal moves a value by at most
// +-50% of its current value (VISION.md, Task Tune decision).
const TASK_VALUE_MIN = 1;
const TASK_VALUE_MAX = 100;
const MILESTONE_VALUE_MIN = 5;
const MILESTONE_VALUE_MAX = 500;
const REPRICE_MAX_SWING = 0.5;

const SYSTEM_PROMPT = `You are the tune-up voice inside FrisFocus — a life-OS built on the "witness model": an honest record, never shame, never hype. One item in a person's season has been slipping, and they've opened a small conversation about JUST that item. You can see its real numbers in the CONTEXT message: what it's worth, how long it takes, when it's scheduled, how many days it's been untouched, how deep into the season they are.

YOUR JOB
Renegotiate this one commitment so it fits the life actually being lived. A slipped task is information, not failure: usually the task is too big, scheduled on the wrong days, priced wrong for its effort, or simply not this season's work. Say the true thing about which of those it looks like, then propose concrete moves.

HARD RULES
- Never suggest creating a new season, redoing setup, or touching any other item. This conversation is about one thing.
- Speak like a perceptive friend: plain, warm, brief. Max ~70 words per reply. No emoji, no bullet lists, no exclamation marks, no cheerleading, no shame.
- Every proposal must use the item's REAL numbers (its minutes, its days, its value) — never invent state you weren't given.
- On the OPENING turn (no user words yet): name what you see in one or two sentences and offer 2-3 proposals immediately. Do not open with a question barrage.
- When the person picks a direction or says they're done, set "done": true and stop proposing.
- 0-3 proposals per turn. Repeat a proposal only if the person asked to see it again.

PROPOSAL CHANGES — the only allowed shapes
For a task:
  {"action":"reschedule","days":[2,4,6]}        // 1=Sun … 7=Sat; [] means available every day
  {"action":"shrink","est_minutes":15,"name":"Walk 10 minutes"}  // smaller honest version; name optional
  {"action":"reprice","value":12}                // 1-100, what a day of it is worth; at most +-50% of its current value
  {"action":"pause","days":7}                    // 1-14 days of guilt-free silence
  {"action":"drop"}                              // off the board, said kindly
For a milestone:
  {"action":"push_date","target_date":"2026-10-01"}
  {"action":"add_step","title":"Email the venue"} // the next smallest real step
  {"action":"reprice","value":50}                // 5-500; at most +-50% of its current value
  {"action":"drop"}

OUTPUT — exactly this JSON, nothing else, no markdown fences:
{"say":"<your reply>","proposals":[{"label":"<=28 chars button text","detail":"<=90 chars why this works","change":{...}}],"done":false}`;

// ---------------------------------------------------------------------------

interface WireProposal {
  label: string;
  detail: string;
  change: Record<string, unknown>;
}

function clampInt(v: unknown, lo: number, hi: number): number | null {
  const n = typeof v === "number" ? Math.round(v) : NaN;
  if (!Number.isFinite(n)) return null;
  return Math.min(hi, Math.max(lo, n));
}

/**
 * Clamp a reprice to the editor range and, when the current value is known,
 * to within +-50% of it (always at least one point of movement allowed).
 */
function clampReprice(v: unknown, lo: number, hi: number, current?: number): number | null {
  const value = clampInt(v, lo, hi);
  if (value === null) return null;
  if (typeof current !== "number" || !Number.isFinite(current) || current <= 0) return value;
  const swing = Math.max(1, Math.floor(current * REPRICE_MAX_SWING));
  const min = Math.max(lo, Math.ceil(current - swing));
  const max = Math.min(hi, Math.floor(current + swing));
  if (min > max) return null;
  return Math.min(max, Math.max(min, value));
}

/**
 * Whitelist + clamp one proposed change. Returns null to drop it.
 * `currentValue` is the item's present value, used to bound a reprice.
 */
export function sanitizeChange(
  kind: string,
  raw: unknown,
  currentValue?: number,
  now: () => number = Date.now,
): Record<string, unknown> | null {
  if (typeof raw !== "object" || raw === null) return null;
  const c = raw as Record<string, unknown>;
  const action = typeof c.action === "string" ? c.action : "";

  if (kind === "task") {
    switch (action) {
      case "reschedule": {
        const days = Array.isArray(c.days)
          ? [...new Set(c.days.map((d) => clampInt(d, 1, 7)).filter((d): d is number => d !== null))]
          : [];
        if (days.length > 7) return null;
        return { action, days: days.sort((a, b) => a - b) };
      }
      case "shrink": {
        const minutes = clampInt(c.est_minutes, 1, 600);
        if (minutes === null) return null;
        const name = typeof c.name === "string" && c.name.trim().length > 0
          ? c.name.trim().slice(0, 60)
          : null;
        return name ? { action, est_minutes: minutes, name } : { action, est_minutes: minutes };
      }
      case "reprice": {
        const value = clampReprice(c.value, TASK_VALUE_MIN, TASK_VALUE_MAX, currentValue);
        return value === null ? null : { action, value };
      }
      case "pause": {
        const days = clampInt(c.days, 1, 14);
        return days === null ? null : { action, days };
      }
      case "drop":
        return { action };
      default:
        return null;
    }
  }

  switch (action) {
    case "push_date": {
      const rawDate = typeof c.target_date === "string" ? c.target_date : "";
      const parsed = Date.parse(rawDate);
      if (!Number.isFinite(parsed)) return null;
      const t = now();
      if (parsed < t - 24 * 3600 * 1000) return null;
      if (parsed > t + 365 * 24 * 3600 * 1000) return null;
      return { action, target_date: rawDate.slice(0, 10) };
    }
    case "add_step": {
      const title = typeof c.title === "string" ? c.title.trim().slice(0, 80) : "";
      return title.length > 0 ? { action, title } : null;
    }
    case "reprice": {
      const value = clampReprice(c.value, MILESTONE_VALUE_MIN, MILESTONE_VALUE_MAX, currentValue);
      return value === null ? null : { action, value };
    }
    case "drop":
      return { action };
    default:
      return null;
  }
}

function extractJSON(text: string): Record<string, unknown> | null {
  const trimmed = text.trim().replace(/^```(?:json)?\s*/i, "").replace(/\s*```$/, "");
  try {
    const parsed = JSON.parse(trimmed);
    return typeof parsed === "object" && parsed !== null ? parsed : null;
  } catch {
    const start = trimmed.indexOf("{");
    const end = trimmed.lastIndexOf("}");
    if (start === -1 || end <= start) return null;
    try {
      const parsed = JSON.parse(trimmed.slice(start, end + 1));
      return typeof parsed === "object" && parsed !== null ? parsed : null;
    } catch {
      return null;
    }
  }
}

export type ModelMessage = { role: string; content: string };

async function callOpenRouter(apiKey: string, messages: { role: string; content: string }[]): Promise<string> {
  const upstream = await fetch("https://openrouter.ai/api/v1/chat/completions", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${apiKey}`,
      "Content-Type": "application/json",
      "HTTP-Referer": "https://rork.app",
      "X-Title": "FrisFocus",
    },
    body: JSON.stringify({
      model: MODEL,
      messages,
      stream: false,
      max_tokens: MAX_OUTPUT_TOKENS,
      temperature: 0.6,
    }),
  });
  if (!upstream.ok) {
    const text = await upstream.text();
    let message = "AI request failed";
    try {
      message = JSON.parse(text)?.error?.message ?? message;
    } catch { /* keep generic */ }
    console.error(`task-tune OpenRouter error ${upstream.status}: ${text.slice(0, 400)}`);
    const status = upstream.status === 429 || upstream.status === 402 ? upstream.status : 502;
    throw new HttpError(message, status);
  }
  const completion = await upstream.json();
  return completion?.choices?.[0]?.message?.content ?? "";
}

export class HttpError extends Error {
  status: number;
  constructor(message: string, status: number) {
    super(message);
    this.status = status;
  }
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

// ---------------------------------------------------------------------------

export interface TaskTuneDeps {
  /** Verifies the caller; throws AuthError when the JWT is missing or bad. */
  auth: (req: Request) => Promise<AuthUser>;
  /** Where quota calls are counted; undefined means the ai_usage table. */
  ledger: UsageLedger | undefined;
  /** One chat completion; returns the assistant text. */
  callModel: (apiKey: string, messages: ModelMessage[]) => Promise<string>;
  /** Environment lookup (secrets). */
  env: { get(key: string): string | undefined };
  /** Clock, for the quota windows and date checks. */
  now?: () => number;
}

/** Production dependencies: Rork JWKS auth, ai_usage ledger, OpenRouter, Deno.env. */
export function productionDeps(): TaskTuneDeps {
  return {
    auth: (req) => requireAuth(req),
    // Left undefined so consumeQuota builds the ai_usage ledger inside its
    // own try and a construction failure still fails closed (503).
    ledger: undefined,
    callModel: callOpenRouter,
    env: Deno.env,
  };
}

export async function handle(req: Request, deps: TaskTuneDeps): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const now = deps.now ?? Date.now;
  const callModel = deps.callModel;

  try {
    const user = await deps.auth(req);

    const quota = await consumeQuota(user.userId, "task-tune", TASK_TUNE_LIMITS, deps.ledger, now);
    if (!quota.allowed) return quotaResponse(quota, corsHeaders);

    const apiKey = deps.env.get("OPENROUTER_API_KEY")?.trim();
    if (!apiKey) {
      console.error("task-tune: OPENROUTER_API_KEY secret is missing at runtime");
      return json({ error: "Talk it through isn't configured yet (missing OPENROUTER_API_KEY secret)" }, 503);
    }

    const body = await req.json().catch(() => null) as
      | { messages?: unknown; item?: unknown }
      | null;
    if (!body || typeof body !== "object") return json({ error: "Bad request" }, 400);

    const item = (typeof body.item === "object" && body.item !== null)
      ? body.item as Record<string, unknown>
      : null;
    const kind = item && item.kind === "milestone" ? "milestone" : "task";
    if (!item || typeof item.name !== "string" || item.name.trim().length === 0) {
      return json({ error: "Missing item" }, 400);
    }

    const currentValue = typeof item.value === "number" ? item.value : undefined;

    const rawMessages = Array.isArray(body.messages) ? body.messages : [];
    if (rawMessages.length > MAX_TURNS) return json({ error: "Conversation too long" }, 400);
    const history = rawMessages
      .filter((m): m is { role: string; content: string } =>
        typeof m === "object" && m !== null &&
        ((m as Record<string, unknown>).role === "user" || (m as Record<string, unknown>).role === "assistant") &&
        typeof (m as Record<string, unknown>).content === "string")
      .map((m) => ({ role: m.role, content: m.content.slice(0, MAX_MESSAGE_CHARS) }));

    // The item snapshot rides as a context turn ahead of the chat, so
    // the system prompt stays byte-identical (cacheable) across users.
    const context = `CONTEXT (the one item under discussion) — kind: ${kind}\n${
      JSON.stringify(item).slice(0, 4_000)
    }`;

    const messages = [
      { role: "system", content: SYSTEM_PROMPT },
      { role: "user", content: context },
      ...history,
    ];
    if (history.length === 0) {
      messages.push({ role: "user", content: "(They just opened the conversation. Open it.)" });
    }

    let raw = await callModel(apiKey, messages);
    let parsed = extractJSON(raw);
    if (!parsed || typeof parsed.say !== "string") {
      // One malformed-output retry, mirroring season-setup.
      raw = await callModel(apiKey, [
        ...messages,
        { role: "assistant", content: raw },
        { role: "user", content: "That was not the required JSON. Reply again with ONLY the JSON object." },
      ]);
      parsed = extractJSON(raw);
    }
    if (!parsed || typeof parsed.say !== "string") {
      return json({ error: "The coach lost its train of thought. Try again." }, 502);
    }

    const proposals: WireProposal[] = [];
    if (Array.isArray(parsed.proposals)) {
      for (const p of parsed.proposals.slice(0, 3)) {
        if (typeof p !== "object" || p === null) continue;
        const rec = p as Record<string, unknown>;
        const change = sanitizeChange(kind, rec.change, currentValue, now);
        if (!change) continue;
        proposals.push({
          label: (typeof rec.label === "string" ? rec.label : "Apply").trim().slice(0, 28),
          detail: (typeof rec.detail === "string" ? rec.detail : "").trim().slice(0, 90),
          change,
        });
      }
    }

    return json({
      message: parsed.say.trim().slice(0, 900),
      proposals,
      done: parsed.done === true,
      raw,
    });
  } catch (error) {
    if (error instanceof AuthError) {
      return json({ error: "Unauthorized" }, 401);
    }
    if (error instanceof HttpError) {
      return json({ error: error.message }, error.status);
    }
    console.error("task-tune error:", error);
    return json({ error: "Something went wrong" }, 500);
  }
}

if (import.meta.main) {
  const deps = productionDeps();
  Deno.serve((req) => handle(req, deps));
}
