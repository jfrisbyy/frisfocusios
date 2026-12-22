//
//  Store+Grove.swift
//  FrisFocus
//
//  Derived state for the shared focus grove (F2): co-focus streaks
//  (focusing with the same friend on consecutive days), recent grove
//  history, and combined recap stats. All computed from the persisted
//  `sharedFocusBlocks` ledger — no extra storage.
//

import Foundation
import UserNotifications

/// Where local reminders are scheduled: the system's notification center
/// in the app. A unit-test host can't hold pending notifications without
/// the person's permission, so tests swap in a stand-in for the center.
protocol NotificationScheduling: AnyObject {
    func add(_ request: UNNotificationRequest) async throws
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
    func pendingNotificationRequests() async -> [UNNotificationRequest]
}

extension UNUserNotificationCenter: NotificationScheduling {}

@MainActor
enum GroveReminders {
    static var center: NotificationScheduling = UNUserNotificationCenter.current()
}

extension Store {
    /// The trees in the running grove: me first (front, centered, my exact
    /// leaves), then up to three friends fanned out behind. A friend's
    /// tree is built only from their coarse presence (full / thinning /
    /// sparse, in / away / waiting) — never from a leaf count.
    func groveRoster(myFallenLeafIDs: Set<Int>, friendIds: [UUID]) -> [GroveParticipant] {
        func thinning(_ tier: LeafTier) -> FocusTreeView.ThinningTier {
            switch tier {
            case .full: return .full
            case .thinning: return .thinning
            case .sparse: return .sparse
            }
        }
        var out: [GroveParticipant] = [
            GroveParticipant(
                id: currentUserId,
                name: "You",
                isYou: true,
                tier: thinning(LeafTier.bucket(leavesFallen: myFallenLeafIDs.count)),
                isSteppedAway: false,
                depth: 0,
                xUnit: 0.50,
                leafSeed: treeSeed(for: currentUserId),
                fallenLeafIDs: myFallenLeafIDs
            )
        ]
        // Friend slots — a grove is at most four trees.
        let slots: [(depth: Int, x: CGFloat)] = [(1, 0.18), (1, 0.82), (2, 0.50)]
        let friendsOnly = friendIds.filter { $0 != currentUserId }
        for (i, fid) in friendsOnly.prefix(slots.count).enumerated() {
            guard let friend = friends.first(where: { $0.id == fid }) else { continue }
            let presence = focusPresences.first(where: { $0.userId == fid })
            out.append(
                GroveParticipant(
                    id: fid,
                    name: friend.displayName,
                    isYou: false,
                    tier: thinning(presence?.leafTier ?? .full),
                    isSteppedAway: presence?.state == .steppedAway,
                    // No row yet, or `.invited`, means they haven't joined.
                    isWaiting: presence == nil || presence?.state == .invited,
                    depth: slots[i].depth,
                    xUnit: slots[i].x,
                    leafSeed: treeSeed(for: fid),
                    fallenLeafIDs: []
                )
            )
        }
        return out
    }

    /// Completed grove sessions that included me, newest first.
    var recentGroves: [SharedFocusBlock] {
        sharedFocusBlocks
            .filter { $0.participantIds.contains(currentUserId) }
            .sorted { $0.startedAt > $1.startedAt }
    }

    /// All distinct local days (start-of-day) on which I shared a grove
    /// with `friendId`, newest first.
    private func coFocusDays(with friendId: UUID) -> [Date] {
        let cal = Calendar.current
        let days = sharedFocusBlocks
            .filter { $0.participantIds.contains(currentUserId) && $0.participantIds.contains(friendId) }
            .map { cal.startOfDay(for: $0.startedAt) }
        return Array(Set(days)).sorted(by: >)
    }

    /// Consecutive-day streak of focusing with `friendId`. Counts back
    /// from today (or yesterday, so a streak doesn't break until a full
    /// day is missed). Returns 0 when there's no recent co-focus.
    func coFocusStreak(with friendId: UUID) -> Int {
        let cal = Calendar.current
        let days = coFocusDays(with: friendId)
        guard let latest = days.first else { return 0 }
        let today = cal.startOfDay(for: Date())
        let gap = cal.dateComponents([.day], from: latest, to: today).day ?? 99
        // The most recent co-focus must be today or yesterday to keep
        // the streak alive.
        guard gap <= 1 else { return 0 }

        var streak = 1
        var cursor = latest
        let daySet = Set(days)
        while let prev = cal.date(byAdding: .day, value: -1, to: cursor),
              daySet.contains(prev) {
            streak += 1
            cursor = prev
        }
        return streak
    }

    /// The friend I've focused with most recently in a grove, if any.
    func mostRecentGroveFriendId() -> UUID? {
        for block in recentGroves {
            if let fid = block.participantIds.first(where: { $0 != currentUserId }) {
                return fid
            }
        }
        return nil
    }

    /// Combined minutes I've focused across every grove (planned length
    /// summed) — a warm lifetime tally for the recap footer.
    var totalGroveMinutes: Int {
        recentGroves.reduce(0) { $0 + max(0, Int($1.plannedDuration / 60)) }
    }

    /// Fire a quick, wordless cheer to a friend mid-grove — a gentle
    /// "I see you" that lands in their cheer feed and pushes a nudge.
    func sendQuickCheer(to friendId: UUID) {
        let cheer = Cheer(
            fromFriendId: currentUserId,
            fromName: "You",
            fromInitials: "Y",
            fromColorHex: "2C2C2A",
            toUserId: friendId,
            message: "cheering you on in the grove"
        )
        cheers.append(cheer)
        persistAll()
        social?.cheerSent(cheer)
    }

    // MARK: - Scheduling

    /// Upcoming scheduled groves with a live next-occurrence, soonest
    /// first. One-offs already in the past are dropped.
    var upcomingGroves: [ScheduledGrove] {
        scheduledGroves
            .compactMap { grove -> (ScheduledGrove, Date)? in
                guard let next = grove.nextOccurrence() else { return nil }
                return (grove, next)
            }
            .sorted { $0.1 < $1.1 }
            .map { $0.0 }
    }

    /// The very next scheduled grove, if any.
    var nextScheduledGrove: ScheduledGrove? { upcomingGroves.first }

    /// Add a scheduled grove: arm its reminders, store it on the server
    /// and send each invitee an invite push.
    @discardableResult
    func addScheduledGrove(
        friendIds: [UUID],
        plannedDuration: TimeInterval,
        startAt: Date,
        recurrence: GroveRecurrence,
        weekdays: [Int] = [],
        label: String?
    ) -> ScheduledGrove {
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        var grove = ScheduledGrove(
            label: (trimmed?.isEmpty ?? true) ? nil : trimmed,
            friendIds: Array(friendIds.prefix(3)),
            plannedDuration: plannedDuration,
            startAt: startAt,
            recurrence: recurrence
        )
        if recurrence == .weekly {
            grove.weekdays = weekdays
            grove.weekdays = grove.repeatWeekdays
        }
        scheduledGroves.append(grove)
        persistAll()
        let armed = grove
        Task { await armGroveReminders(for: armed) }
        social?.scheduledGroveSaved(grove)
        return grove
    }

    /// Remove a scheduled grove and cancel its reminders (and, when I host
    /// it, the server copy).
    func removeScheduledGrove(_ id: UUID) {
        let grove = scheduledGroves.first { $0.id == id }
        scheduledGroves.removeAll { $0.id == id }
        persistAll()
        GroveReminders.center
            .removePendingNotificationRequests(withIdentifiers: Self.groveReminderIds(id))
        if let grove, grove.hostId == nil || grove.hostId == currentUserId {
            social?.scheduledGroveRemoved(id)
        }
    }

    /// Every identifier a grove's reminders can use.
    static func groveReminderIds(_ id: UUID) -> [String] {
        ["grove-\(id.uuidString)"] + (1...7).map { "grove-\(id.uuidString)-\($0)" }
    }

    /// The local reminders a grove calls for: 5 minutes before each
    /// start. A one-off gets one dated reminder; a recurring grove gets
    /// one repeating reminder per chosen weekday, so it fires only on
    /// those days.
    func groveReminderRequests(for grove: ScheduledGrove, now: Date = Date()) -> [UNNotificationRequest] {
        let lead: TimeInterval = 5 * 60
        let content = UNMutableNotificationContent()
        content.title = "Grove starting soon"
        let labelPart = grove.label.map { "\($0) · " } ?? ""
        content.body = "\(labelPart)Your shared focus starts in 5 minutes. Plant your tree."
        content.sound = .default
        content.userInfo = ["route": "grove"]
        let cal = Calendar.current

        guard let days = grove.repeatWeekdays else {
            let fireAt = grove.startAt.addingTimeInterval(-lead)
            guard fireAt > now else { return [] }
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireAt)
            return [UNNotificationRequest(
                identifier: "grove-\(grove.id.uuidString)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            )]
        }

        // 5 minutes before the start's time of day; just after midnight
        // that falls on the previous weekday.
        var minuteOfDay = cal.component(.hour, from: grove.startAt) * 60
            + cal.component(.minute, from: grove.startAt) - Int(lead / 60)
        var dayShift = 0
        if minuteOfDay < 0 {
            minuteOfDay += 24 * 60
            dayShift = -1
        }
        return days.map { day in
            var weekday = day + dayShift
            if weekday < 1 { weekday += 7 }
            let comps = DateComponents(hour: minuteOfDay / 60, minute: minuteOfDay % 60, weekday: weekday)
            return UNNotificationRequest(
                identifier: "grove-\(grove.id.uuidString)-\(day)",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            )
        }
    }

    /// Replace a grove's pending reminders with the ones it calls for.
    func armGroveReminders(for grove: ScheduledGrove) async {
        let center = GroveReminders.center
        center.removePendingNotificationRequests(withIdentifiers: Self.groveReminderIds(grove.id))
        for request in groveReminderRequests(for: grove) {
            do {
                try await center.add(request)
            } catch {
                Log.socialSync.error("grove reminder not armed: \(error)")
            }
        }
        await NotificationBudget.trim(center)
    }
}
