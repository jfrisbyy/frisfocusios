//
//  ScheduledGroveTests.swift
//  FrisFocusTests
//
//  Scheduled groves (VISION §9): a local reminder 5 minutes before, only
//  on the chosen days, and a push plus a server copy for each invitee.
//

import XCTest
import UserNotifications
@testable import FrisFocus

@MainActor
final class ScheduledGroveTests: StubTestCase {

    private var maya: UUID { RemoteIDMapper.localUUID(forRemoteId: HarnessFixtures.maya.id) }
    private var jun: UUID { RemoteIDMapper.localUUID(forRemoteId: HarnessFixtures.jun.id) }

    /// The pending-notification store, as the system keeps it.
    private let center = PendingNotifications()

    /// Route grove reminders to the stand-in for this test.
    private func useStandInCenter() {
        GroveReminders.center = center
        addTeardownBlock { @MainActor in GroveReminders.center = UNUserNotificationCenter.current() }
    }

    /// The pending reminders for one grove, read back from the system.
    private func pendingReminders(for grove: ScheduledGrove, expect count: Int) async -> [UNNotificationRequest] {
        let deadline = Date().addingTimeInterval(5)
        var ours: [UNNotificationRequest] = []
        repeat {
            ours = await center.pendingNotificationRequests()
                .filter { $0.identifier.hasPrefix("grove-\(grove.id.uuidString)") }
            if ours.count == count { break }
            try? await Task.sleep(for: .milliseconds(100))
        } while Date() < deadline
        return ours
    }

    /// The next local date on `weekday` (1 = Sunday) at h:m.
    private func next(_ weekday: Int, _ h: Int, _ m: Int) -> Date {
        Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: h, minute: m, weekday: weekday),
                                  matchingPolicy: .nextTime)!
    }

    /// REQ-112: a grove scheduled weekly on Monday and Wednesday arms
    /// reminders for Mondays and Wednesdays only, 5 minutes before.
    func testRemindersOnChosenDaysOnly() async throws {
        useStandInCenter()
        let store = FocusFixture.store()
        store.scheduledGroves = []

        // Weekly, Mon (2) and Wed (4) at 19:00 → reminders at 18:55.
        let grove = store.addScheduledGrove(
            friendIds: [], plannedDuration: 45 * 60, startAt: next(2, 19, 0),
            recurrence: .weekly, weekdays: [2, 4], label: "Study hall")
        let pending = await pendingReminders(for: grove, expect: 2)
        XCTAssertEqual(pending.count, 2, "one repeating reminder per chosen day")
        var days: Set<Int> = []
        for request in pending {
            let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
            XCTAssertTrue(trigger.repeats)
            XCTAssertEqual(trigger.dateComponents.hour, 18)
            XCTAssertEqual(trigger.dateComponents.minute, 55, "5 minutes before")
            days.insert(try XCTUnwrap(trigger.dateComponents.weekday))
            // Where the system will fire it next: a Monday or Wednesday, 18:55.
            let fire = try XCTUnwrap(trigger.nextTriggerDate())
            XCTAssertTrue([2, 4].contains(Calendar.current.component(.weekday, from: fire)))
            XCTAssertEqual(Calendar.current.component(.hour, from: fire), 18)
            XCTAssertTrue(request.content.body.contains("5 minutes"))
        }
        XCTAssertEqual(days, [2, 4], "Mondays and Wednesdays only — not every day")

        // The grove's own next occurrence honors the same days.
        let fromTuesday = next(3, 8, 0)
        let upcoming = try XCTUnwrap(grove.nextOccurrence(after: fromTuesday))
        XCTAssertEqual(Calendar.current.component(.weekday, from: upcoming), 4, "after Tuesday comes Wednesday")
        let fromThursday = next(5, 8, 0)
        XCTAssertEqual(Calendar.current.component(.weekday, from: try XCTUnwrap(grove.nextOccurrence(after: fromThursday))), 2,
                       "after Wednesday comes Monday")

        // Just after midnight: 5 minutes before lands on the day before.
        let early = store.addScheduledGrove(
            friendIds: [], plannedDuration: 25 * 60, startAt: next(2, 0, 3),
            recurrence: .weekly, weekdays: [2, 4], label: nil)
        let earlyPending = await pendingReminders(for: early, expect: 2)
        let earlyDays = Set(earlyPending.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.dateComponents.weekday })
        XCTAssertEqual(earlyDays, [1, 3], "Sunday and Tuesday at 23:58")
        XCTAssertEqual(Set(earlyPending.compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.dateComponents.minute }), [58])

        // Weekdays means Monday to Friday; a one-off is a single reminder.
        let weekdays = store.addScheduledGrove(
            friendIds: [], plannedDuration: 25 * 60, startAt: next(2, 7, 30), recurrence: .weekdays, label: nil)
        let weekdayDays = Set(await pendingReminders(for: weekdays, expect: 5)
            .compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.dateComponents.weekday })
        XCTAssertEqual(weekdayDays, [2, 3, 4, 5, 6])
        let once = store.addScheduledGrove(
            friendIds: [], plannedDuration: 25 * 60, startAt: Date().addingTimeInterval(3 * 3600), recurrence: .once, label: nil)
        let oncePending = await pendingReminders(for: once, expect: 1)
        XCTAssertEqual(oncePending.count, 1)
        XCTAssertEqual((oncePending.first?.trigger as? UNCalendarNotificationTrigger)?.repeats, false)

        // Removing a grove takes its reminders with it.
        store.removeScheduledGrove(grove.id)
        let gone = await pendingReminders(for: grove, expect: 0)
        XCTAssertEqual(gone.count, 0)
        center.removeAll()
    }
}

/// Holds pending requests the way the system's center does (same
/// identifier replaces), for a test host that has no notification
/// permission.
final class PendingNotifications: NotificationScheduling {
    private var requests: [String: UNNotificationRequest] = [:]
    func add(_ request: UNNotificationRequest) async throws { requests[request.identifier] = request }
    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        for id in identifiers { requests[id] = nil }
    }
    func pendingNotificationRequests() async -> [UNNotificationRequest] { Array(requests.values) }
    func removeAll() { requests = [:] }
}
