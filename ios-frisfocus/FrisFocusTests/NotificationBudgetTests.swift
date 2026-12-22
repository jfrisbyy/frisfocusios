//
//  NotificationBudgetTests.swift
//  FrisFocusTests
//
//  REQ-261: iOS keeps 64 pending local notifications and drops the rest
//  silently. Every local source (plan, Golden Hour, milestones, events,
//  groves) shares one budget: total pending never exceeds 64 and the
//  soonest-firing requests are the ones kept.
//

import XCTest
import UserNotifications
@testable import FrisFocus

/// The system's pending queue, plus a log of every request ever handed
/// to it (including ones the budget later removed).
final class RecordingCenter: NotificationScheduling {
    private var pending: [String: UNNotificationRequest] = [:]
    private(set) var everAdded: [String: UNNotificationRequest] = [:]
    func add(_ request: UNNotificationRequest) async throws {
        pending[request.identifier] = request
        everAdded[request.identifier] = request
    }
    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        for id in identifiers { pending[id] = nil }
    }
    func pendingNotificationRequests() async -> [UNNotificationRequest] { Array(pending.values) }
}

@MainActor
final class NotificationBudgetTests: XCTestCase {

    private let center = RecordingCenter()
    private let cal = Calendar.current
    private let me = UUID()

    override func setUp() {
        super.setUp()
        PlanReminders.center = center
        PlanReminders.authorization = { .authorized }
        GoldenHourService.center = center
        MilestoneNudgeService.center = center
        EventReminders.center = center
        GroveReminders.center = center
        HarnessClock.override = GoldenFixture.instant(2027, 4, 5, 6, tz: "UTC")
        PlanReminderPrefs().save()
        UserDefaults.standard.removeObject(forKey: "reminderValueThreshold")
    }

    override func tearDown() {
        let real = UNUserNotificationCenter.current()
        PlanReminders.center = real
        PlanReminders.authorization = { await real.notificationSettings().authorizationStatus }
        GoldenHourService.center = real
        MilestoneNudgeService.center = real
        EventReminders.center = real
        GroveReminders.center = real
        HarnessClock.override = nil
        super.tearDown()
    }

    private func day(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let base = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: Date()))!
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: base)!
    }

    /// A store whose plan alone calls for far more than its 24 slots.
    private func busyStore() -> Store {
        let store = Store()
        store.appMode = .clean
        store.viewingDay = nil
        store.today = cal.startOfDay(for: Date())
        var season = Store.seedSeason()
        season.milestones = []
        store.currentSeason = season
        store.logEntries = []
        store.todos = []
        store.buckets = []
        store.cadenceLinks = []
        store.reminderValueThreshold = 1
        store.planReminderPrefs = PlanReminderPrefs()
        store.currentUserId = me
        var tasks: [FFTask] = (0..<10).map { i in
            FFTask(title: "Timed \(i)", category: .work, pointValue: 10, pinSchedule: .daily,
                   timeWindow: TimeWindow(startMinutes: (9 + i) * 60, endMinutes: (10 + i) * 60))
        }
        for band in [PartOfDay.morning, .afternoon, .evening] {
            tasks.append(FFTask(title: "Float \(band.rawValue)", category: .work, pointValue: 10,
                                pinSchedule: .daily, partOfDay: band))
        }
        store.tasks = tasks
        return store
    }

    /// Every source at (or beyond) its worst case, scheduled one after another.
    private func scheduleEverything(_ store: Store) async {
        let midnight = cal.date(bySettingHour: 0, minute: 5, second: 0, of: Date())!

        // Plan: 25 wanted, 24 kept.
        await store.reschedulePlanReminders(now: midnight)

        // Golden Hour: 14 circles × 3 days of moments, fixed mode (a heads-up each); 24 kept.
        let circles = (0..<14).map { i -> (id: UUID, name: String, settings: GoldenHourSettings, members: [String]) in
            let id = UUID()
            return (id, "Circle \(i)", GoldenFixture.settings(id, .fixed, minute: 9 * 60 + i * 20, tz: "UTC"), ["me"])
        }
        await GoldenFixture.service(circles).rescheduleFireNotifications().value

        // Milestones: one each, thirty of them over the coming weeks.
        for i in 0..<30 {
            _ = store.addMilestone(title: "Milestone \(i)", targetDate: day(3 + i, 15), pointValue: 10)
        }
        await MilestoneNudgeService.settled()

        // Events: one reminder each, thirty of them.
        let circle = UUID()
        for i in 0..<30 {
            let event = CircleEvent(circleId: circle, creatorId: UUID(), title: "Event \(i)",
                                    startAt: Date().addingTimeInterval(TimeInterval(2 + i) * 3600 * 5))
            store.circleEvents.append(event)
            store.scheduleReminder(for: event, now: Date())
        }
        await EventReminders.settled()

        // Groves: eight daily ones, seven reminders each.
        for i in 0..<8 {
            let grove = ScheduledGrove(label: "Grove \(i)", friendIds: [], plannedDuration: 1500,
                                       startAt: day(1, 6 + i), recurrence: .daily)
            await store.armGroveReminders(for: grove)
        }
    }

    func testNeverExceeds64() async {
        let store = busyStore()
        await scheduleEverything(store)

        let pending = await center.pendingNotificationRequests()
        XCTAssertLessThanOrEqual(pending.count, NotificationBudget.limit, "iOS would silently drop the rest")
        XCTAssertEqual(pending.count, NotificationBudget.limit, "the budget is used in full when sources want more")

        // Control: the sources really did ask for more than 64, so the
        // limit above is the budget speaking, not a shortage of requests.
        XCTAssertGreaterThan(center.everAdded.count, 150)
        let prefixes = ["plan-", "golden-fire-", "milestone-nudge-", "event-reminder-", "grove-"]
        for prefix in prefixes {
            XCTAssertTrue(center.everAdded.keys.contains { $0.hasPrefix(prefix) }, "\(prefix) source ran")
        }

        // Each source stays inside its own share.
        XCTAssertLessThanOrEqual(pending.filter { $0.identifier.hasPrefix("plan-") }.count, 24)
        XCTAssertLessThanOrEqual(pending.filter { $0.identifier.hasPrefix("golden-") }.count, 24)
    }

    func testSoonestWin() async throws {
        let store = busyStore()
        await scheduleEverything(store)

        let kept = await center.pendingNotificationRequests()
        let keptIds = Set(kept.map(\.identifier))
        let dropped = center.everAdded.values.filter { !keptIds.contains($0.identifier) }
        XCTAssertFalse(dropped.isEmpty)

        // Everything kept fires no later than anything dropped.
        let latestKept = try XCTUnwrap(kept.map(NotificationBudget.fireDate(of:)).max())
        let earliestDropped = try XCTUnwrap(dropped.map(NotificationBudget.fireDate(of:)).min())
        XCTAssertLessThanOrEqual(latestKept, earliestDropped, "the soonest 64 are kept")

        // A reminder that arrives later but fires sooner than all of them
        // takes a slot from the one that fires last.
        let lastKept = try XCTUnwrap(kept.max { NotificationBudget.fireDate(of: $0) < NotificationBudget.fireDate(of: $1) })
        let soon = CircleEvent(circleId: UUID(), creatorId: UUID(), title: "Starting soon",
                               startAt: Date().addingTimeInterval(45 * 60), reminderMinutes: 30)
        store.circleEvents.append(soon)
        store.scheduleReminder(for: soon, now: Date())
        await EventReminders.settled()

        let after = await center.pendingNotificationRequests()
        XCTAssertEqual(after.count, NotificationBudget.limit)
        XCTAssertTrue(after.contains { $0.identifier == "event-reminder-\(soon.id.uuidString)" }, "the sooner one is kept")
        XCTAssertFalse(after.contains { $0.identifier == lastKept.identifier }, "the latest one made room")
    }
}
