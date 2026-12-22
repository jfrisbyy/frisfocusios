//
//  SunWidgetModel.swift
//  FrisFocus
//
//  The pure half of the "Today's sun" widget (VISION §26): the snapshot
//  the app writes into the App Group, what each state of it says, and the
//  timeline WidgetKit is handed. This ONE file is compiled into both the
//  app (so the unit tests drive the real code) and the widget extension
//  (via the symlink in FrisFocusWidget/), so the two can never drift.
//  Keep it free of SwiftUI and of anything that only one target has.
//

import Foundation
import WidgetKit

/// The wire payload the app writes and the widget reads.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
    /// Local calendar day this snapshot describes ("yyyy-MM-dd") — the
    /// widget treats a stale key as "a new day is waiting".
    var dayKey: String
    var doneCount: Int
    var totalCount: Int
    /// Today's sun ratio (points ÷ daily goal), clamped 0...1 — the
    /// same number that drives the home sun.
    var sunRatio: Double
    var seasonName: String
    var nextTitle: String?
    var nextDetail: String?
    var updatedAt: Date
}

nonisolated enum SunWidgetShared {
    static let appGroupId = "group.com.frisfocus.app"
    static let snapshotKey = "widgetSnapshot.v1"
    static let widgetKind = "FrisFocusSunWidget"
    /// Tapping the widget opens Home on today.
    static let tapURL = URL(string: "frisfocus://today")!
    /// Between pushes from the app the widget asks to be redrawn this often.
    static let refreshInterval: TimeInterval = 30 * 60

    /// "yyyy-MM-dd" in the given calendar's time zone, always Gregorian digits.
    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = calendar.timeZone
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func load(from defaults: UserDefaults? = UserDefaults(suiteName: appGroupId)) -> WidgetSnapshot? {
        guard let data = defaults?.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}

/// What the widget says for one snapshot at one moment.
nonisolated struct SunWidgetContent: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        /// Demo, before setup, or nothing planned: the calm empty state.
        case placeholder
        /// The snapshot is from an earlier day.
        case newDay
        case inProgress
        case allDone
    }

    var phase: Phase
    var eyebrow: String
    var headline: String
    var subline: String
    /// Where the sun sits on its arc, 0...1.
    var ratio: Double
    var nextTitle: String?
    var nextDetail: String?

    init(snapshot: WidgetSnapshot?, at date: Date, calendar: Calendar = .current) {
        let season = snapshot?.seasonName ?? ""
        eyebrow = season.isEmpty ? "FRISFOCUS" : season.uppercased()
        nextTitle = nil
        nextDetail = nil
        ratio = 0

        guard let snapshot, snapshot.totalCount > 0 else {
            phase = .placeholder
            headline = "No plan yet"
            subline = "Open FrisFocus to shape today"
            return
        }
        if snapshot.dayKey != SunWidgetShared.dayKey(for: date, calendar: calendar) {
            phase = .newDay
            headline = "A new day is waiting"
            subline = "Open the app to light it"
            return
        }
        ratio = min(1, max(0, snapshot.sunRatio))
        let remaining = snapshot.totalCount - snapshot.doneCount
        if remaining <= 0 {
            phase = .allDone
            headline = "All \(snapshot.totalCount) done"
            subline = "Golden hour"
            return
        }
        phase = .inProgress
        headline = snapshot.doneCount == 0
            ? (remaining == 1 ? "1 thing today" : "\(remaining) things today")
            : "\(snapshot.doneCount) done · \(remaining) to go"
        subline = "The sun is waiting"
        nextTitle = snapshot.nextTitle
        nextDetail = snapshot.nextDetail
    }
}

nonisolated struct SunEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// The timeline WidgetKit is given: an entry for now, one at the coming
/// midnight when it falls before the next refresh (so "A new day is
/// waiting" appears on the dot), and a request to be asked again in 30
/// minutes. Changes in between arrive as an immediate reload from the app.
nonisolated enum SunTimeline {
    static func entries(snapshot: WidgetSnapshot?, now: Date, calendar: Calendar = .current) -> [SunEntry] {
        var entries = [SunEntry(date: now, snapshot: snapshot)]
        let refresh = now.addingTimeInterval(SunWidgetShared.refreshInterval)
        if let midnight = calendar.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 0),
                                            matchingPolicy: .nextTime),
           midnight < refresh {
            entries.append(SunEntry(date: midnight, snapshot: snapshot))
        }
        return entries
    }

    static func timeline(snapshot: WidgetSnapshot?, now: Date, calendar: Calendar = .current) -> Timeline<SunEntry> {
        Timeline(
            entries: entries(snapshot: snapshot, now: now, calendar: calendar),
            policy: .after(now.addingTimeInterval(SunWidgetShared.refreshInterval))
        )
    }
}
