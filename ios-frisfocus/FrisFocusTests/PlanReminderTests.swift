//
//  PlanReminderTests.swift
//  FrisFocusTests
//
//  REQ-260: in real mode, with permission, saving today's plan schedules
//  the morning preview, timed windows (at most 8 a day), part-of-day
//  nudges and the evening check-in (only when something is open), each
//  behind its own switch. Demo mode and a denied permission schedule
//  nothing (and clear anything pending).
//

import XCTest
import UserNotifications
@testable import FrisFocus

@MainActor
final class PlanReminderTests: XCTestCase {

    private var cal: Calendar { Calendar.current }
    private let center = PendingNotifications()
    private var status: UNAuthorizationStatus = .authorized

    override func setUp() {
        super.setUp()
        PlanReminders.center = center
        PlanReminders.authorization = { [unowned self] in self.status }
        PlanReminderPrefs().save()
        UserDefaults.standard.removeObject(forKey: "reminderValueThreshold")
    }

    override func tearDown() {
        PlanReminders.center = UNUserNotificationCenter.current()
        PlanReminders.authorization = {
            await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        }
        center.removeAll()
        PlanReminderPrefs().save()
        super.tearDown()
    }

    /// A real install whose plan holds two timed tasks (14:00 and 15:00)
    /// and one floating task in each part of the day, all worth reminding.
    private func realStore() -> Store {
        let store = Store()
        store.appMode = .clean
        store.viewingDay = nil
        store.today = cal.startOfDay(for: Date())
        store.currentSeason = Store.seedSeason()
        store.logEntries = []
        store.todos = []
        store.buckets = []
        store.cadenceLinks = []
        store.reminderValueThreshold = 8
        store.planReminderPrefs = PlanReminderPrefs()
        store.tasks = [
            FFTask(title: "Studio", category: .creative, pointValue: 10, pinSchedule: .daily,
                   timeWindow: TimeWindow(startMinutes: 14 * 60, endMinutes: 15 * 60)),
            FFTask(title: "Run", category: .fitness, pointValue: 10, pinSchedule: .daily,
                   timeWindow: TimeWindow(startMinutes: 15 * 60, endMinutes: 16 * 60)),
            FFTask(title: "Write", category: .creative, pointValue: 10, pinSchedule: .daily, partOfDay: .morning),
            FFTask(title: "Read", category: .learning, pointValue: 10, pinSchedule: .daily, partOfDay: .afternoon),
            FFTask(title: "Stretch", category: .fitness, pointValue: 10, pinSchedule: .daily, partOfDay: .evening),
        ]
        return store
    }

    private var justAfterMidnight: Date {
        cal.date(bySettingHour: 0, minute: 5, second: 0, of: Date())!
    }

    private func at(_ hour: Int, _ minute: Int, dayOffset: Int = 0) -> Date {
        let day = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: Date()))!
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    private func pendingIds() async -> Set<String> {
        Set(await center.pendingNotificationRequests().map(\.identifier))
    }

    func testSchedule() async throws {
        let store = realStore()
        let planned = store.plannedPlanReminders(now: justAfterMidnight)
        let byId = Dictionary(uniqueKeysWithValues: planned.map { ($0.id, $0) })

        // The five kinds, at their times.
        XCTAssertEqual(byId["plan-d0-digest"]?.fireDate, at(8, 15), "morning preview ~8:15")
        XCTAssertEqual(byId["plan-d0-band-morning"]?.fireDate, at(9, 0))
        XCTAssertEqual(byId["plan-d0-band-afternoon"]?.fireDate, at(12, 30))
        XCTAssertEqual(byId["plan-d0-band-evening"]?.fireDate, at(17, 30))
        XCTAssertEqual(byId["plan-d0-evening"]?.fireDate, at(19, 30), "evening check-in ~19:30")
        let windows = planned.filter { $0.id.hasPrefix("plan-d0-task-") }
        XCTAssertEqual(Set(windows.map(\.title)), ["Studio", "Run"])
        XCTAssertEqual(Set(windows.map(\.fireDate)), [at(14, 0), at(15, 0)], "a window's own start")
        XCTAssertTrue(byId["plan-d0-band-morning"]?.body.contains("Write") == true, "nudges name floating tasks")
        XCTAssertNil(byId["plan-d1-evening"], "the evening check-in is for today only")
        XCTAssertNotNil(byId["plan-d1-digest"], "tomorrow's preview is planned too")

        // Saving the plan hands exactly those to the system.
        await store.reschedulePlanReminders(now: justAfterMidnight)
        let pending = await pendingIds()
        XCTAssertEqual(pending, Set(planned.map(\.id)))
        let all = await center.pendingNotificationRequests()
        let request = try XCTUnwrap(all.first { $0.identifier == "plan-d0-digest" })
        XCTAssertEqual(request.content.userInfo["route"] as? String, "home")

        // Finishing a task cancels its reminder on the next rebuild.
        let run = try XCTUnwrap(store.tasks.first { $0.title == "Run" })
        store.completeTask(run)
        await store.reschedulePlanReminders(now: justAfterMidnight)
        let after = await pendingIds()
        XCTAssertFalse(after.contains("plan-d0-task-\(run.id.uuidString)"), "a finished task stops reminding")
        XCTAssertTrue(after.contains("plan-d0-evening"), "others are still open")
    }

    func testTimedWindowsCapAtEight() async {
        let store = realStore()
        store.tasks = (0..<12).map { i in
            FFTask(title: "Slot \(i)", category: .work, pointValue: 10, pinSchedule: .daily,
                   timeWindow: TimeWindow(startMinutes: (9 + i % 10) * 60 + i, endMinutes: (10 + i % 10) * 60))
        }
        let planned = store.plannedPlanReminders(now: justAfterMidnight)
        XCTAssertEqual(planned.filter { $0.id.hasPrefix("plan-d0-task-") }.count, 8)
        XCTAssertEqual(planned.filter { $0.id.hasPrefix("plan-d1-task-") }.count, 8)
    }

    func testEveningCheckInOnlyWhenOpen() async {
        let store = realStore()
        for task in store.tasks { store.completeTask(task) }
        let planned = store.plannedPlanReminders(now: justAfterMidnight)
        XCTAssertNil(planned.first { $0.id == "plan-d0-evening" }, "nothing open, no check-in")
        XCTAssertNil(planned.first { $0.id == "plan-d0-digest" }, "nothing open, no preview")
    }

    func testSwitches() async {
        let store = realStore()
        func ids(_ edit: (inout PlanReminderPrefs) -> Void) -> [String] {
            var prefs = PlanReminderPrefs()
            edit(&prefs)
            store.planReminderPrefs = prefs
            return store.plannedPlanReminders(now: justAfterMidnight).map(\.id)
        }
        func has(_ ids: [String], _ fragment: String) -> Bool { ids.contains { $0.contains(fragment) } }

        let noDigest = ids { $0.morningDigest = false }
        XCTAssertFalse(has(noDigest, "-digest"))
        XCTAssertTrue(has(noDigest, "-task-") && has(noDigest, "-band-") && has(noDigest, "d0-evening"))

        let noWindows = ids { $0.timedWindows = false }
        XCTAssertFalse(has(noWindows, "-task-"))
        XCTAssertTrue(has(noWindows, "-digest") && has(noWindows, "-band-") && has(noWindows, "d0-evening"))

        let noBands = ids { $0.partOfDayNudge = false }
        XCTAssertFalse(has(noBands, "-band-"))
        XCTAssertTrue(has(noBands, "-digest") && has(noBands, "-task-") && has(noBands, "d0-evening"))

        let noEvening = ids { $0.eveningCheckIn = false }
        XCTAssertFalse(has(noEvening, "d0-evening"))
        XCTAssertTrue(has(noEvening, "-digest") && has(noEvening, "-task-") && has(noEvening, "-band-"))

        let none = ids { $0 = PlanReminderPrefs(morningDigest: false, timedWindows: false,
                                                partOfDayNudge: false, eveningCheckIn: false) }
        XCTAssertEqual(none, [], "every switch off, nothing planned")

        // The switches reach the system queue too, not just the plan.
        store.planReminderPrefs = PlanReminderPrefs(morningDigest: false)
        await store.reschedulePlanReminders(now: justAfterMidnight)
        let pending = await pendingIds()
        XCTAssertFalse(pending.contains { $0.hasSuffix("-digest") })
        XCTAssertTrue(pending.contains { $0.contains("-task-") })
    }

    func testNoneInDemoOrDenied() async {
        // A stale reminder from an earlier plan must not survive either.
        let stale = UNNotificationRequest(identifier: "plan-d0-digest", content: UNMutableNotificationContent(),
                                          trigger: UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false))
        try? await center.add(stale)

        // Demo: the sample plan reminds no one.
        let demo = realStore()
        demo.appMode = .demo
        XCTAssertEqual(demo.plannedPlanReminders(now: justAfterMidnight), [])
        await demo.reschedulePlanReminders(now: justAfterMidnight)
        var pending = await pendingIds()
        XCTAssertEqual(pending, [], "demo: nothing scheduled, stale reminders swept")

        // Denied: a real plan, but iOS would never deliver.
        status = .denied
        try? await center.add(stale)
        let real = realStore()
        XCTAssertFalse(real.plannedPlanReminders(now: justAfterMidnight).isEmpty, "control: the plan itself calls for reminders")
        await real.reschedulePlanReminders(now: justAfterMidnight)
        pending = await pendingIds()
        XCTAssertEqual(pending, [], "denied: nothing scheduled")

        // Permission back: the same plan now schedules (so the empties above were the rules).
        status = .authorized
        await real.reschedulePlanReminders(now: justAfterMidnight)
        pending = await pendingIds()
        XCTAssertFalse(pending.isEmpty)
    }
}
