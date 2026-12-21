import { assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts";
import { sanitizeChange } from "./index.ts";

const NOW = Date.parse("2026-06-01T12:00:00Z");
const clock = () => NOW;

Deno.test("sanitizeChange: task keeps only the whitelisted kinds", () => {
  for (const action of ["reschedule", "shrink", "reprice", "pause", "drop"]) {
    const raw = { action, days: action === "pause" ? 3 : [2], est_minutes: 10, value: 10 };
    assertEquals(sanitizeChange("task", raw, 10, clock)?.action, action);
  }
  for (const action of ["push_date", "add_step", "delete_season", "rename", "", 42]) {
    assertEquals(sanitizeChange("task", { action, title: "x", target_date: "2026-07-01" }, 10, clock), null);
  }
  assertEquals(sanitizeChange("task", null), null);
  assertEquals(sanitizeChange("task", "drop"), null);
});

Deno.test("sanitizeChange: milestone keeps only the whitelisted kinds", () => {
  assertEquals(sanitizeChange("milestone", { action: "push_date", target_date: "2026-07-01" }, 50, clock), {
    action: "push_date",
    target_date: "2026-07-01",
  });
  assertEquals(sanitizeChange("milestone", { action: "add_step", title: "  Email the venue " }, 50, clock), {
    action: "add_step",
    title: "Email the venue",
  });
  assertEquals(sanitizeChange("milestone", { action: "reprice", value: 60 }, 50, clock), { action: "reprice", value: 60 });
  assertEquals(sanitizeChange("milestone", { action: "drop" }, 50, clock), { action: "drop" });
  for (const action of ["reschedule", "shrink", "pause", "explode"]) {
    assertEquals(sanitizeChange("milestone", { action, days: 3, est_minutes: 5 }, 50, clock), null);
  }
});

Deno.test("sanitizeChange: reschedule days clamp to 1-7, dedupe and sort", () => {
  assertEquals(sanitizeChange("task", { action: "reschedule", days: [9, 0, 3, 3, -4, 6.6, "x"] }), {
    action: "reschedule",
    days: [1, 3, 7],
  });
  assertEquals(sanitizeChange("task", { action: "reschedule", days: [] }), { action: "reschedule", days: [] });
});

Deno.test("sanitizeChange: pause clamps to 1-14 days", () => {
  assertEquals(sanitizeChange("task", { action: "pause", days: 40 }), { action: "pause", days: 14 });
  assertEquals(sanitizeChange("task", { action: "pause", days: 0 }), { action: "pause", days: 1 });
  assertEquals(sanitizeChange("task", { action: "pause", days: "a week" }), null);
});

Deno.test("sanitizeChange: shrink clamps minutes and trims name", () => {
  assertEquals(sanitizeChange("task", { action: "shrink", est_minutes: 0 }), { action: "shrink", est_minutes: 1 });
  assertEquals(sanitizeChange("task", { action: "shrink", est_minutes: 15, name: " Walk 10 " }), {
    action: "shrink",
    est_minutes: 15,
    name: "Walk 10",
  });
  assertEquals(sanitizeChange("task", { action: "shrink" }), null);
});

Deno.test("sanitizeChange: task reprice is 1-100 and within +-50% of the current value", () => {
  // Within the band passes through.
  assertEquals(sanitizeChange("task", { action: "reprice", value: 14 }, 10), { action: "reprice", value: 14 });
  // Above +50% clamps to 15, below -50% clamps to 5.
  assertEquals(sanitizeChange("task", { action: "reprice", value: 90 }, 10), { action: "reprice", value: 15 });
  assertEquals(sanitizeChange("task", { action: "reprice", value: 1 }, 10), { action: "reprice", value: 5 });
  // The editor ceiling of 100 still holds when +50% would pass it.
  assertEquals(sanitizeChange("task", { action: "reprice", value: 140 }, 80), { action: "reprice", value: 100 });
  // Values above the old 1-10 cap are allowed (old code clamped to 10).
  assertEquals(sanitizeChange("task", { action: "reprice", value: 40 }, 30), { action: "reprice", value: 40 });
  // Unknown current value: only the 1-100 range applies.
  assertEquals(sanitizeChange("task", { action: "reprice", value: 500 }), { action: "reprice", value: 100 });
  assertEquals(sanitizeChange("task", { action: "reprice", value: -3 }), { action: "reprice", value: 1 });
  assertEquals(sanitizeChange("task", { action: "reprice", value: "more" }, 10), null);
});

Deno.test("sanitizeChange: milestone reprice clamps to +-50% within 5-500", () => {
  assertEquals(sanitizeChange("milestone", { action: "reprice", value: 400 }, 100), { action: "reprice", value: 150 });
  assertEquals(sanitizeChange("milestone", { action: "reprice", value: 5 }, 100), { action: "reprice", value: 50 });
  assertEquals(sanitizeChange("milestone", { action: "reprice", value: 9000 }), { action: "reprice", value: 500 });
});

Deno.test("sanitizeChange: push_date must be a real date within a year", () => {
  assertEquals(sanitizeChange("milestone", { action: "push_date", target_date: "not a date" }, 50, clock), null);
  assertEquals(sanitizeChange("milestone", { action: "push_date", target_date: "2026-05-01" }, 50, clock), null);
  assertEquals(sanitizeChange("milestone", { action: "push_date", target_date: "2028-01-01" }, 50, clock), null);
});
