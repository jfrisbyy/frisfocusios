//
//  ScheduleTests.swift
//  FrisFocusTests
//
//  REQ-071: a date's plan holds exactly the tasks whose schedule
//  (unpinned, today only, one date, weekdays, daily) and overrides
//  (pin to today, skip one day, pause until a date) put them there.
//

import XCTest
@testable import FrisFocus

@MainActor
final class ScheduleTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    /// Wednesday 11 March 2026 at `h`:00 local, offset by `days`.
    private func day(_ days: Int, _ h: Int = 0) -> Date {
        let wed = cal.date(from: DateComponents(year: 2026, month: 3, day: 11, hour: h))!
        return cal.date(byAdding: .day, value: days, to: wed)!
    }

    private func task(_ title: String, _ schedule: PinSchedule) -> FFTask {
        FFTask(title: title, category: .work, pointValue: 5, pinSchedule: schedule)
    }

    private func makeStore(_ tasks: [FFTask]) -> Store {
        let store = Store()
        store.tasks = tasks
        store.logEntries = []
        return store
    }

    /// Titles on the plan of `date`, built as of `now`.
    private func plan(_ store: Store, _ date: Date, now: Date) -> Set<String> {
        Set(store.planTasks(on: date, now: now).map(\.title))
    }

    func testSchedules() {
        XCTAssertEqual(cal.component(.weekday, from: day(0)), 4, "fixture day is a Wednesday")
        let store = makeStore([
            task("Unpinned", .none),
            task("Today only", .today),
            task("One date (Wed)", .singleDate(day(0, 15))),
            task("One date (Thu)", .singleDate(day(1, 9))),
            task("Mon Wed Fri", .daysOfWeek([2, 4, 6])),
            task("Tue Thu", .daysOfWeek([3, 5])),
            task("Daily", .daily),
        ])

        XCTAssertEqual(plan(store, day(0), now: day(0, 8)),
                       ["Today only", "One date (Wed)", "Mon Wed Fri", "Daily"], "Wednesday, today")
        XCTAssertEqual(plan(store, day(1), now: day(0, 8)),
                       ["One date (Thu)", "Tue Thu", "Daily"], "Thursday seen from Wednesday: today-only stays on Wednesday")
        XCTAssertEqual(plan(store, day(-3), now: day(0, 8)), ["Daily"], "Sunday")
        XCTAssertEqual(plan(store, day(2), now: day(0, 8)), ["Mon Wed Fri", "Daily"], "Friday")

        // The live plan reads the same rule through the Store's day.
        store.today = day(0)
        XCTAssertEqual(Set(store.planTasksToday.map(\.title)),
                       ["Today only", "One date (Wed)", "Mon Wed Fri", "Daily"])
        XCTAssertEqual(Set(store.todaysPlan.compactMap { item -> String? in
            if case .task(let t) = item { return t.title } else { return nil }
        }), ["Today only", "One date (Wed)", "Mon Wed Fri", "Daily"])
    }

    func testOverrides() {
        var pinnedToday = task("Pinned to Wednesday", .none)
        pinnedToday.oneOffPinDate = day(0, 14)
        var pinnedOverWeekly = task("Tue Thu plus Wednesday", .daysOfWeek([3, 5]))
        pinnedOverWeekly.oneOffPinDate = day(0, 9)
        var skipped = task("Daily, skipped Wednesday", .daily)
        skipped.skipDate = day(0, 7)
        var paused = task("Daily, paused until Saturday", .daily)
        paused.pausedUntil = day(3, 10)
        var skipBeatsPin = task("Pinned and skipped", .none)
        skipBeatsPin.oneOffPinDate = day(0, 9)
        skipBeatsPin.skipDate = day(0, 9)
        var pauseBeatsPin = task("Pinned while paused", .daily)
        pauseBeatsPin.oneOffPinDate = day(1, 9)
        pauseBeatsPin.pausedUntil = day(2)

        let store = makeStore([pinnedToday, pinnedOverWeekly, skipped, paused, skipBeatsPin, pauseBeatsPin])
        let now = day(0, 8)

        XCTAssertEqual(plan(store, day(0), now: now),
                       ["Pinned to Wednesday", "Tue Thu plus Wednesday"], "Wednesday")
        XCTAssertEqual(plan(store, day(1), now: now),
                       ["Tue Thu plus Wednesday", "Daily, skipped Wednesday"],
                       "Thursday: the pin was one day only, the weekly pattern and the skipped daily are back")
        XCTAssertEqual(plan(store, day(2), now: now),
                       ["Daily, skipped Wednesday", "Pinned while paused"], "Friday: the shorter pause has ended")
        XCTAssertEqual(plan(store, day(3), now: now),
                       ["Daily, skipped Wednesday", "Daily, paused until Saturday", "Pinned while paused"],
                       "Saturday: back on the day the pause runs out")

        // Overrides leave the repeat pattern alone.
        XCTAssertEqual(store.tasks[1].pinSchedule, .daysOfWeek([3, 5]))
        XCTAssertEqual(store.tasks[2].pinSchedule, .daily)
        XCTAssertEqual(store.tasks[3].pinSchedule, .daily)
    }
}
