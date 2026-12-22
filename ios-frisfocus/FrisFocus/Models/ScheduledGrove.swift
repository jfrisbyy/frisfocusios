//
//  ScheduledGrove.swift
//  FrisFocus
//
//  A grove session planned for later — optionally recurring (e.g. a
//  weekday study hall at 7pm). Stored on the server for the host and
//  invitees; saving sends each invitee an invite push, and a local
//  reminder fires 5 minutes before each start, on the chosen days only.
//

import Foundation

/// How a scheduled grove repeats.
enum GroveRecurrence: String, Codable, Hashable, CaseIterable {
    case once
    case daily
    case weekdays
    case weekly

    var label: String {
        switch self {
        case .once: return "Once"
        case .daily: return "Every day"
        case .weekdays: return "Weekdays"
        case .weekly: return "Weekly"
        }
    }
}

struct ScheduledGrove: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var label: String?
    /// Invited friends (local ids).
    var friendIds: [UUID]
    /// Planned length in seconds.
    var plannedDuration: TimeInterval
    /// The next fire moment (for `.once`) or the anchor time-of-day used
    /// to compute the next occurrence (for recurring schedules).
    var startAt: Date
    var recurrence: GroveRecurrence
    /// For `.weekly`: the days it repeats on (Calendar weekdays, 1 =
    /// Sunday). Empty or nil means the weekday of `startAt`.
    var weekdays: [Int]? = nil
    /// Who hosts it (a friend, for a grove I was invited to). Nil: me.
    var hostId: UUID? = nil

    /// The weekdays a recurring grove happens on; nil for a one-off.
    var repeatWeekdays: [Int]? {
        switch recurrence {
        case .once: return nil
        case .daily: return Array(1...7)
        case .weekdays: return [2, 3, 4, 5, 6]
        case .weekly:
            let chosen = Set((weekdays ?? []).filter { (1...7).contains($0) })
            if chosen.isEmpty { return [Calendar.current.component(.weekday, from: startAt)] }
            return chosen.sorted()
        }
    }

    /// The next concrete start time at or after `from`, honoring the
    /// recurrence rule. Returns nil for a one-off that's already past.
    func nextOccurrence(after from: Date = Date()) -> Date? {
        let cal = Calendar.current
        guard let days = repeatWeekdays else {
            return startAt > from ? startAt : nil
        }
        let comps = cal.dateComponents([.hour, .minute], from: startAt)
        var candidate = cal.nextDate(after: from, matching: comps, matchingPolicy: .nextTime) ?? startAt
        var steps = 0
        while !days.contains(cal.component(.weekday, from: candidate)) && steps < 7 {
            candidate = cal.date(byAdding: .day, value: 1, to: candidate) ?? candidate
            steps += 1
        }
        return candidate
    }
}
