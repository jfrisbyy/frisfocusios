// Per-user quota for the paid-model functions.
//
// Every AI function verifies the caller's JWT but, before this, none of
// them limited how OFTEN one account could call. The only guardrails were
// per-request size caps, which bound the cost of a single call and say
// nothing about ten thousand of them. season-setup runs Claude Opus on
// every onboarding, so an unattended retry loop is a real bill.
//
// Two rolling windows, because they catch different failures: the hourly
// one catches a client stuck in a loop, the daily one catches sustained
// abuse that stays under the hourly bar.
//
// Fails closed by decision (VISION.md, AI quota). If the ledger cannot be
// read or written the call is refused as `unavailable` and the function
// answers a friendly 503 instead of making an unmetered model call. An
// outage of the meter must never turn into an unbounded bill.

import { createAdminClient } from "./auth.ts";

export interface QuotaLimits {
  /** Calls allowed in any rolling 60 minutes. */
  hourly: number;
  /** Calls allowed in any rolling 24 hours. */
  daily: number;
}

/** Where calls are counted. Injected so the quota logic is testable. */
export interface UsageLedger {
  /** created_at ISO strings for `userId`/`fn` since `sinceIso`, newest first, at most `limit`. */
  recent(userId: string, fn: string, sinceIso: string, limit: number): Promise<string[]>;
  /** Record one call. */
  record(userId: string, fn: string): Promise<void>;
}

/** The production ledger: the `ai_usage` table via the service role. */
export function supabaseLedger(): UsageLedger {
  const admin = createAdminClient();
  return {
    async recent(userId, fn, sinceIso, limit) {
      const { data, error } = await admin
        .from("ai_usage")
        .select("created_at")
        .eq("user_id", userId)
        .eq("fn", fn)
        .gte("created_at", sinceIso)
        .order("created_at", { ascending: false })
        .limit(limit);
      if (error) throw error;
      return (data ?? []).map((r: { created_at: string }) => r.created_at);
    },
    async record(userId, fn) {
      const { error } = await admin.from("ai_usage").insert({ user_id: userId, fn });
      if (error) throw error;
    },
  };
}

export interface QuotaResult {
  allowed: boolean;
  /** True when the ledger failed; the call is refused (fails closed). */
  unavailable?: boolean;
  /** Which window was exceeded, for the error message. */
  window?: "hour" | "day";
  /** Seconds the caller should wait before retrying. */
  retryAfter?: number;
}

const HOUR_MS = 60 * 60 * 1000;
const DAY_MS = 24 * HOUR_MS;

/**
 * Record one call and report whether it was within quota.
 *
 * Counts first, then records, so a caller already over the line is not
 * charged for the request it was refused. Under heavy concurrency this can
 * admit a couple of extra calls past the limit, which is the right trade:
 * the alternative is a lock on the hot path of every AI request, to save a
 * rounding error on a bill this exists to bound rather than to meter
 * exactly.
 */
export async function consumeQuota(
  userId: string,
  fn: string,
  limits: QuotaLimits,
  ledger?: UsageLedger,
  now: () => number = Date.now,
): Promise<QuotaResult> {
  try {
    const book = ledger ?? supabaseLedger();
    const t = now();
    const since = new Date(t - DAY_MS).toISOString();

    const rows = await book.recent(
      userId,
      fn,
      since,
      Math.max(limits.daily, limits.hourly) + 1,
    );

    const stamps = rows
      .map((r) => new Date(r).getTime())
      .filter((s) => Number.isFinite(s) && t - s < DAY_MS)
      .sort((a, b) => b - a);
    const inHour = stamps.filter((s) => t - s < HOUR_MS);

    if (stamps.length >= limits.daily) {
      // The call that frees a slot is the (daily)-th newest leaving the window.
      const freeing = stamps[limits.daily - 1];
      return {
        allowed: false,
        window: "day",
        retryAfter: Math.max(1, Math.ceil((freeing + DAY_MS - t) / 1000)),
      };
    }
    if (inHour.length >= limits.hourly) {
      const freeing = inHour[limits.hourly - 1];
      return {
        allowed: false,
        window: "hour",
        retryAfter: Math.max(1, Math.ceil((freeing + HOUR_MS - t) / 1000)),
      };
    }

    await book.record(userId, fn);
    return { allowed: true };
  } catch (err) {
    console.error(`[rateLimit] ${fn}: metering unavailable, refusing`, err);
    return { allowed: false, unavailable: true };
  }
}

/**
 * The response to return when {@link consumeQuota} refuses: 429 with
 * Retry-After for a spent window, 503 when the meter is unavailable.
 */
export function quotaResponse(
  result: QuotaResult,
  corsHeaders: Record<string, string>,
): Response {
  if (result.unavailable) {
    return new Response(
      JSON.stringify({
        error: "This is taking a breather right now. Please try again in a minute.",
        retryAfter: 60,
      }),
      {
        status: 503,
        headers: { ...corsHeaders, "Content-Type": "application/json", "Retry-After": "60" },
      },
    );
  }
  const wait = result.retryAfter ?? 60;
  const message = result.window === "day"
    ? "You've reached today's limit for this. It resets over the next day."
    : "That's a lot at once — give it a few minutes and try again.";
  return new Response(
    JSON.stringify({ error: message, retryAfter: wait }),
    {
      status: 429,
      headers: {
        ...corsHeaders,
        "Content-Type": "application/json",
        "Retry-After": String(wait),
      },
    },
  );
}
