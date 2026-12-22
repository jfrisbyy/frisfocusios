//
//  PenaltyTests.swift
//  FrisFocusTests
//
//  REQ-085: a pinned task with a skip penalty left undone is charged
//  once at the next rollover, never on the first rollover after install.
//  REQ-086: weekly floors and limits (more-than / less-than, by days or
//  by sum) charge once each at the first rollover of the new week.
//

import XCTest
@testable import FrisFocus

@MainActor
final class PenaltyTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    private struct NoEffects {
        static var effects: DayRolloverEffects {
            DayRolloverEffects(refreshReminders: { _ in }, publishWidget: { _ in },
                               refreshMilestoneNudges: { _ in }, liftLeftoverShield: { _ in })
        }
    }

    /// The first day of a locale week, 09:00, well inside a season.
    private var firstDayOfWeek: Date {
        let ref = cal.date(from: DateComponents(year: 2026, month: 3, day: 11, hour: 12))!
        return cal.date(byAdding: .hour, value: 9, to: cal.dateInterval(of: .weekOfYear, for: ref)!.start)!
    }

    private func makeStore(lastRollover: Date?) -> Store {
        let d = UserDefaults.standard
        if let lastRollover { d.set(cal.startOfDay(for: lastRollover), forKey: "lastRolloverDate") }
        else { d.removeObject(forKey: "lastRolloverDate") }
        d.removeObject(forKey: "lastWeeklyPenaltySweep")
        let store = Store()
        var season = Store.seedSeason()
        season.startDate = cal.date(from: DateComponents(year: 2026, month: 1, day: 5))!
        season.startedAt = cal.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 8))!
        store.currentSeason = season
        store.logEntries = []
        store.tasks = []
        store.buckets = []
        store.todos = []
        store.pacts = []
        store.cadenceLinks = []
        store.dayTemplates = []
        store.weekTemplateAssignments = []
        store.daySwaps = []
        return store
    }

    private func charges(_ s: Store, _ id: UUID) -> [LogEntry] {
        s.logEntries.filter { $0.taskId == id && $0.entryType == .penalty }
    }

    func testSkipPenalty() throws {
        let day = cal.date(byAdding: .day, value: 2, to: firstDayOfWeek)!
        let yesterday = cal.date(byAdding: .day, value: -1, to: day)!
        let store = makeStore(lastRollover: yesterday)

        let missed = FFTask(title: "Stretch", category: .fitness, pointValue: 5, skipPenalty: -4, pinSchedule: .daily)
        let done = FFTask(title: "Pages", category: .creative, pointValue: 5, skipPenalty: -4, pinSchedule: .daily)
        let pinnedYesterdayOnly = FFTask(title: "Dentist call", category: .health, pointValue: 3, skipPenalty: -2,
                                         pinSchedule: .today)
        var oneOff = FFTask(title: "Send invoice", category: .work, pointValue: 3, skipPenalty: -6)
        oneOff.oneOffPinDate = cal.date(bySettingHour: 10, minute: 0, second: 0, of: yesterday)
        let notPinned = FFTask(title: "Library", category: .learning, pointValue: 3, skipPenalty: -5)
        let otherDay = FFTask(title: "Long run", category: .fitness, pointValue: 6, skipPenalty: -5,
                              pinSchedule: .daysOfWeek([cal.component(.weekday, from: day)]))
        var skipped = FFTask(title: "Meditate", category: .spiritual, pointValue: 4, skipPenalty: -3, pinSchedule: .daily)
        skipped.skipDate = yesterday
        let steep = FFTask(title: "Practice", category: .creative, pointValue: 9, skipPenalty: -50, pinSchedule: .daily)
        store.tasks = [missed, done, pinnedYesterdayOnly, oneOff, notPinned, otherDay, skipped, steep]
        store.logEntries = [LogEntry(date: cal.date(bySettingHour: 8, minute: 0, second: 0, of: yesterday)!,
                                     taskId: done.id, todoId: nil, pointsEarned: 5)]

        let report = try XCTUnwrap(store.runDayRollover(now: day, effects: NoEffects.effects))
        XCTAssertTrue(report.steps.contains(.skipPenalties))

        XCTAssertEqual(charges(store, missed.id).map(\.pointsEarned), [-4], "pinned and left undone")
        XCTAssertTrue(cal.isDate(charges(store, missed.id)[0].date, inSameDayAs: yesterday),
                      "the charge sits on the day that was missed")
        XCTAssertEqual(charges(store, pinnedYesterdayOnly.id).map(\.pointsEarned), [-2], "a today-pin from yesterday counts")
        XCTAssertEqual(charges(store, oneOff.id).map(\.pointsEarned), [-6], "a one-off pin from yesterday counts")
        XCTAssertTrue(charges(store, done.id).isEmpty, "done yesterday")
        XCTAssertTrue(charges(store, notPinned.id).isEmpty, "never pinned, never charged")
        XCTAssertTrue(charges(store, otherDay.id).isEmpty, "not pinned yesterday")
        XCTAssertTrue(charges(store, skipped.id).isEmpty, "set aside for that day, free")
        XCTAssertEqual(charges(store, steep.id).map(\.pointsEarned), [-20], "a skip penalty never exceeds -20")

        // Charged once: later the same day, and a relaunch, add nothing.
        XCTAssertNil(store.runDayRollover(now: day.addingTimeInterval(4 * 3600), effects: NoEffects.effects))
        store.flushPendingSaves()
        XCTAssertNil(Store().runDayRollover(now: day.addingTimeInterval(6 * 3600), effects: NoEffects.effects))
        XCTAssertEqual(charges(store, missed.id).count, 1)
        // Even if the day's marker were lost, the same missed day is not charged twice.
        UserDefaults.standard.set(yesterday, forKey: "lastRolloverDate")
        XCTAssertNotNil(store.runDayRollover(now: day.addingTimeInterval(7 * 3600), effects: NoEffects.effects))
        XCTAssertEqual(charges(store, missed.id).count, 1)
    }

    func testNoPenaltyOnFirstRollover() throws {
        let day = cal.date(byAdding: .day, value: 2, to: firstDayOfWeek)!
        let store = makeStore(lastRollover: nil)
        let missed = FFTask(title: "Stretch", category: .fitness, pointValue: 5, skipPenalty: -4, pinSchedule: .daily)
        store.tasks = [missed]

        let report = try XCTUnwrap(store.runDayRollover(now: day, effects: NoEffects.effects))
        XCTAssertTrue(report.isFirstRollover)
        XCTAssertFalse(report.steps.contains(.skipPenalties))
        XCTAssertTrue(charges(store, missed.id).isEmpty, "a fresh install is never charged for a day it didn't exist")

        // The next day, left undone, it is charged as normal.
        let next = cal.date(byAdding: .day, value: 1, to: day)!
        let report2 = try XCTUnwrap(store.runDayRollover(now: next, effects: NoEffects.effects))
        XCTAssertFalse(report2.isFirstRollover)
        XCTAssertEqual(charges(store, missed.id).map(\.pointsEarned), [-4])
        XCTAssertTrue(cal.isDate(charges(store, missed.id)[0].date, inSameDayAs: day))
    }

    func testWeeklyFloors() throws {
        let newWeek = firstDayOfWeek
        let lastWeek = cal.dateInterval(of: .weekOfYear, for: cal.date(byAdding: .day, value: -1, to: newWeek)!)!
        let store = makeStore(lastRollover: cal.date(byAdding: .day, value: -1, to: newWeek))
        func at(_ dayOffset: Int, hour: Int = 10) -> Date {
            cal.date(byAdding: .hour, value: dayOffset * 24 + hour, to: lastWeek.start)!
        }

        // Less than 3 days (did 1): broken.
        let floorDays = PenaltyRule(enabled: true, timesThreshold: 3, condition: .lessThan, penaltyPoints: 7)
        // More than 2 days (did 4): broken.
        let limitDays = PenaltyRule(enabled: true, timesThreshold: 2, condition: .moreThan, penaltyPoints: 5)
        // Less than 100 by sum (did 60): broken; more than 500 by sum: kept.
        let floorSum = PenaltyRule(enabled: true, timesThreshold: 100, condition: .lessThan, penaltyPoints: 9, metric: .sum)
        let limitSum = PenaltyRule(enabled: true, timesThreshold: 500, condition: .moreThan, penaltyPoints: 4, metric: .sum)
        // Less than 1 day (did 2): kept.
        let keptFloor = PenaltyRule(enabled: true, timesThreshold: 1, condition: .lessThan, penaltyPoints: 8)

        let call = FFTask(title: "Call a friend", category: .people, pointValue: 6, penalty: floorDays)
        let snacks = FFTask(title: "Takeaway", category: .health, pointValue: 1, penalty: limitDays)
        var pushups = FFTask(title: "Pushups", category: .fitness, pointValue: 5, penalty: floorSum)
        pushups.extraPenalties = [limitSum]
        let walk = FFTask(title: "Walk", category: .health, pointValue: 3, penalty: keptFloor)
        let neglected = FFTask(title: "Journal", category: .creative, pointValue: 4,
                               penalty: PenaltyRule(enabled: true, timesThreshold: 1, condition: .lessThan, penaltyPoints: 3))
        store.tasks = [call, snacks, pushups, walk, neglected]

        var log: [LogEntry] = [LogEntry(date: at(1), taskId: call.id, todoId: nil, pointsEarned: 6)]
        for d in 0..<4 { log.append(LogEntry(date: at(d), taskId: snacks.id, todoId: nil, pointsEarned: 1)) }
        log.append(LogEntry(date: at(2), taskId: pushups.id, todoId: nil, quantity: 25, pointsEarned: 5))
        log.append(LogEntry(date: at(4), taskId: pushups.id, todoId: nil, quantity: 35, pointsEarned: 5))
        log.append(LogEntry(date: at(3), taskId: walk.id, todoId: nil, pointsEarned: 3))
        log.append(LogEntry(date: at(5), taskId: walk.id, todoId: nil, pointsEarned: 3))
        store.logEntries = log

        let report = try XCTUnwrap(store.runDayRollover(now: newWeek, effects: NoEffects.effects))
        XCTAssertTrue(report.steps.contains(.weekFloors))

        XCTAssertEqual(charges(store, call.id).map(\.pointsEarned), [-7], "less-than by days")
        XCTAssertEqual(charges(store, snacks.id).map(\.pointsEarned), [-5], "more-than by days")
        XCTAssertEqual(charges(store, pushups.id).map(\.pointsEarned), [-9], "less-than by sum; the kept sum limit charges nothing")
        XCTAssertEqual(charges(store, pushups.id).first?.penaltyRuleId, floorSum.id)
        XCTAssertTrue(charges(store, walk.id).isEmpty, "a kept floor charges nothing")
        XCTAssertEqual(charges(store, neglected.id).map(\.pointsEarned), [-3], "a week with none at all is judged too")
        for entry in store.logEntries where entry.entryType == .penalty {
            XCTAssertTrue(lastWeek.contains(entry.date), "each charge sits in the week it judges")
        }

        // Once: the rest of the week's rollovers judge nothing again.
        for offset in 1...3 {
            let later = cal.date(byAdding: .day, value: offset, to: newWeek)!
            let r = try XCTUnwrap(store.runDayRollover(now: later, effects: NoEffects.effects))
            XCTAssertFalse(r.steps.contains(.weekFloors))
        }
        XCTAssertEqual(store.logEntries.filter { $0.entryType == .penalty }.count, 4, "call, takeaway, pushups, journal")

        // An over-limit already charged live inside the week is not charged again at close.
        let store2 = makeStore(lastRollover: cal.date(byAdding: .day, value: -1, to: newWeek))
        store2.tasks = [snacks]
        var log2: [LogEntry] = []
        for d in 0..<4 { log2.append(LogEntry(date: at(d), taskId: snacks.id, todoId: nil, pointsEarned: 1)) }
        log2.append(LogEntry(date: at(2, hour: 11), taskId: snacks.id, todoId: nil, penaltyRuleId: limitDays.id,
                             pointsEarned: -5, entryType: .penalty))
        store2.logEntries = log2
        XCTAssertNotNil(store2.runDayRollover(now: newWeek, effects: NoEffects.effects))
        XCTAssertEqual(charges(store2, snacks.id).count, 1)
    }
}
