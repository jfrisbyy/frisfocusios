//
//  HarnessClock.swift
//  FrisFocus
//
//  DEBUG ONLY. A fixed wall clock for the rules that read the time of day
//  (Needs You's 10 AM–10 PM window, Today's Read's day key and buckets),
//  so tests don't depend on when they happen to run.
//
//   • Unit tests set `HarnessClock.override` directly (and clear it).
//   • UI tests launch with `-FFNow HH:mm` (today at that time) or
//     `-FFNow <ISO8601>`.
//
//  Nil means the real clock.
//

#if DEBUG
import Foundation

nonisolated enum HarnessClock {
    nonisolated(unsafe) static var override: Date?

    static var now: Date? {
        if let override { return override }
        guard TestHarness.isUITest, let raw = TestHarness.argument(after: "-FFNow") else { return nil }
        return parse(raw)
    }

    static func parse(_ raw: String, on day: Date = Date()) -> Date? {
        let parts = raw.split(separator: ":")
        if parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) {
            return Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: day)
        }
        return ISO8601DateFormatter().date(from: raw)
    }
}
#endif
