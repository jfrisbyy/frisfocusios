//
//  RolloverTests.swift
//  FrisFocusTests
//
//  REQ-068: the day rollover does its work exactly once per local day,
//  whether midnight, a launch or a foreground gets there first.
//

import XCTest
@testable import FrisFocus

@MainActor
final class RolloverTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    /// Counts every side effect that leaves the Store.
    private final class EffectCounter {
        var reminders = 0, widget = 0, nudges = 0, shield = 0
        var effects: DayRolloverEffects {
            DayRolloverEffects(
                refreshReminders: { _ in self.reminders += 1 },
                publishWidget: { _ in self.widget += 1 },
                refreshMilestoneNudges: { _ in self.nudges += 1 },
                liftLeftoverShield: { _ in self.shield += 1 }
            )
        }
        var all: [Int] { [reminders, widget, nudges, shield] }
    }

    /// The first day of a locale week, 09:00.
    private var firstDayOfWeek: Date {
        let ref = cal.date(from: DateComponents(year: 2026, month: 2, day: 11, hour: 12))!
        return cal.date(byAdding: .hour, value: 9, to: cal.dateInterval(of: .weekOfYear, for: ref)!.start)!
    }

    private func noon(_ d: Date) -> Date { cal.date(bySettingHour: 12, minute: 0, second: 0, of: d)! }

    private let skipTaskId = UUID()
    private let floorTaskId = UUID()
    private let pactId = UUID()

    /// A season with one of everything the rollover acts on, last rolled
    /// over `lastRollover`.
    private func makeStore(today: Date, lastRollover: Date?) -> Store {
        let d = UserDefaults.standard
        if let lastRollover { d.set(cal.startOfDay(for: lastRollover), forKey: "lastRolloverDate") }
        else { d.removeObject(forKey: "lastRolloverDate") }
        d.removeObject(forKey: "lastWeeklyPenaltySweep")
        d.removeObject(forKey: "lastCarryForwardPromptDay")

        let store = Store()
        var season = Store.seedSeason()
        season.startDate = cal.date(from: DateComponents(year: 2026, month: 1, day: 5))!
        season.startedAt = cal.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 8))!
        store.currentSeason = season
        store.logEntries = []
        store.tasks = [
            FFTask(id: skipTaskId, title: "Morning stretch", category: .fitness, pointValue: 5,
                   skipPenalty: -3, pinSchedule: .daily),
            FFTask(id: floorTaskId, title: "Call a friend", category: .people, pointValue: 6,
                   penalty: PenaltyRule(enabled: true, timesThreshold: 1, condition: .lessThan, penaltyPoints: 7)),
        ]
        let template = DayTemplate(name: "Long day", elements: [
            DayTemplateElement(kind: .task, title: "Long walk", category: .health, pointValue: 4),
        ])
        store.dayTemplates = [template]
        store.weekTemplateAssignments = [
            WeekTemplateAssignment(weekday: cal.component(.weekday, from: today), templateId: template.id),
        ]
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        store.pacts = [Pact(id: pactId, title: "Pages", proposerId: UUID(), partnerId: UUID(), tasks: [],
                            durationDays: 7, startDate: cal.date(byAdding: .day, value: -7, to: yesterday),
                            endDate: noon(yesterday), status: .active)]
        store.todos = [Todo(title: "Return the library book", dueDate: noon(yesterday), pointValue: 2)]
        store.showCarryForwardPrompt = false
        return store
    }

    private func skipCharges(_ s: Store) -> [LogEntry] {
        s.logEntries.filter { $0.taskId == skipTaskId && $0.entryType == .penalty }
    }
    private func floorCharges(_ s: Store) -> [LogEntry] {
        s.logEntries.filter { $0.taskId == floorTaskId && $0.entryType == .penalty }
    }
    private func stamped(_ s: Store) -> [FFTask] { s.tasks.filter { $0.templateStamp != nil } }

    func testRolloverRunsOncePerDay() throws {
        let day1 = firstDayOfWeek
        let store = makeStore(today: day1, lastRollover: cal.date(byAdding: .day, value: -1, to: day1))
        let counter = EffectCounter()

        // First trigger of the day (say, the launch): everything runs.
        let report = try XCTUnwrap(store.runDayRollover(now: day1, effects: counter.effects))
        XCTAssertFalse(report.isFirstRollover)
        XCTAssertEqual(Set(report.steps), Set(DayRolloverReport.Step.allCases),
                       "first rollover of a week runs every step")
        XCTAssertEqual(skipCharges(store).count, 1, "yesterday's skipped stretch charged once")
        XCTAssertEqual(skipCharges(store).first?.pointsEarned, -3)
        XCTAssertTrue(cal.isDate(skipCharges(store)[0].date, inSameDayAs: cal.date(byAdding: .day, value: -1, to: day1)!))
        XCTAssertEqual(floorCharges(store).count, 1, "the closed week's floor judged once")
        XCTAssertEqual(stamped(store).map(\.title), ["Long walk"], "today's assigned template stamped")
        XCTAssertEqual(report.settledPacts.map(\.id), [pactId])
        XCTAssertEqual(store.pacts.first?.status, .completed)
        XCTAssertTrue(store.showCarryForwardPrompt, "yesterday's leftover offered")
        XCTAssertEqual(store.carryForwardCandidates.map(\.title), ["Return the library book"])
        XCTAssertEqual(counter.all, [1, 1, 1, 1], "reminders, widget, nudges, shield once each")
        XCTAssertTrue(cal.isDate(store.today, inSameDayAs: day1))

        // Dismissing the carry-forward sheet, then foregrounding again
        // later the same day: nothing runs a second time.
        store.dismissCarryForwardPrompt()
        for later in [day1.addingTimeInterval(60), day1.addingTimeInterval(5 * 3600), day1.addingTimeInterval(14 * 3600)] {
            XCTAssertNil(store.runDayRollover(now: later, effects: counter.effects))
        }
        XCTAssertEqual(skipCharges(store).count, 1)
        XCTAssertEqual(floorCharges(store).count, 1)
        XCTAssertEqual(stamped(store).count, 1)
        XCTAssertEqual(counter.all, [1, 1, 1, 1])
        XCTAssertFalse(store.showCarryForwardPrompt)

        // A relaunch the same day (a fresh Store reading the same disk) is still a no-op.
        store.flushPendingSaves()
        let relaunched = Store()
        XCTAssertNil(relaunched.runDayRollover(now: day1.addingTimeInterval(6 * 3600), effects: counter.effects))
        XCTAssertEqual(counter.all, [1, 1, 1, 1])

        // The next day rolls once more: a new skip charge, but the week is
        // already judged, so no second floor charge.
        let day2 = cal.date(byAdding: .day, value: 1, to: day1)!
        let report2 = try XCTUnwrap(store.runDayRollover(now: day2, effects: counter.effects))
        XCTAssertFalse(report2.steps.contains(.weekFloors), "floors are judged on the first rollover of a week only")
        XCTAssertTrue(report2.steps.contains(.skipPenalties))
        XCTAssertEqual(skipCharges(store).count, 2)
        XCTAssertEqual(floorCharges(store).count, 1)
        XCTAssertEqual(counter.all, [2, 2, 2, 2])
        XCTAssertNil(store.runDayRollover(now: day2.addingTimeInterval(3600), effects: counter.effects))
        XCTAssertEqual(counter.all, [2, 2, 2, 2])
    }

    func testFirstRolloverChargesNoSkipPenalty() throws {
        let day1 = firstDayOfWeek
        let store = makeStore(today: day1, lastRollover: nil)
        let report = try XCTUnwrap(store.runDayRollover(now: day1, effects: EffectCounter().effects))
        XCTAssertTrue(report.isFirstRollover)
        XCTAssertFalse(report.steps.contains(.skipPenalties))
        XCTAssertTrue(skipCharges(store).isEmpty, "a fresh install is never charged for a day it didn't exist")
    }

    func testMidnightTriggersRollover() async throws {
        let day1 = firstDayOfWeek.addingTimeInterval(14 * 3600)   // 23:00, the app sitting open
        let store = makeStore(today: day1, lastRollover: day1)
        store.performDayRolloverIfNeeded(now: day1)              // already rolled today
        let counter = EffectCounter()
        var now = day1
        let center = NotificationCenter()
        let watcher = DayRolloverWatcher(center: center, clock: { now }, effects: counter.effects)

        var reports: [DayRolloverReport] = []
        var expectation = XCTestExpectation(description: "rollover at midnight")
        watcher.start(store: store) { report in
            reports.append(report)
            expectation.fulfill()
        }

        // Midnight passes: iOS posts NSCalendarDayChanged.
        now = cal.date(byAdding: .minute, value: 61, to: day1)!  // 00:01 the next day
        center.post(name: .NSCalendarDayChanged, object: nil)
        await fulfillment(of: [expectation], timeout: 2)

        XCTAssertEqual(reports.count, 1)
        XCTAssertTrue(cal.isDate(reports[0].day, inSameDayAs: now))
        XCTAssertTrue(cal.isDate(store.today, inSameDayAs: now), "every 'today' accessor follows the clock")
        XCTAssertEqual(skipCharges(store).count, 1, "the day that just ended is charged")
        XCTAssertTrue(cal.isDate(skipCharges(store)[0].date, inSameDayAs: day1))
        XCTAssertEqual(counter.all, [1, 1, 1, 1])

        // A second day-change notice for the same day (time zone, DST) does nothing.
        expectation = XCTestExpectation(description: "no second rollover")
        expectation.isInverted = true
        center.post(name: .NSCalendarDayChanged, object: nil)
        await fulfillment(of: [expectation], timeout: 0.5)
        XCTAssertEqual(reports.count, 1)
        XCTAssertEqual(counter.all, [1, 1, 1, 1])

        // The next launch / foreground of that day is a no-op too.
        XCTAssertNil(store.runDayRollover(now: now.addingTimeInterval(8 * 3600), effects: counter.effects))
        watcher.stop()
    }
}
