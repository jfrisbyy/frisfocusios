//
//  CarryForwardTests.swift
//  FrisFocusTests
//
//  REQ-074: the first open of a new day offers yesterday's open items
//  once; reopening that day does not offer them again.
//

import XCTest
@testable import FrisFocus

@MainActor
final class CarryForwardTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    /// Thursday 12 March 2026 at `h`:00 local, offset by `days`.
    private func day(_ days: Int, _ h: Int) -> Date {
        let thu = cal.date(from: DateComponents(year: 2026, month: 3, day: 12, hour: h))!
        return cal.date(byAdding: .day, value: days, to: thu)!
    }

    private let noop = DayRolloverEffects(refreshReminders: { _ in }, publishWidget: { _ in },
                                          refreshMilestoneNudges: { _ in }, liftLeftoverShield: { _ in })

    /// A Store as the app builds it on launch, reading what's on disk.
    private func launch() -> Store {
        let store = Store()
        store.showCarryForwardPrompt = false
        store.carryForwardCandidates = []
        return store
    }

    func testOncePerMorning() {
        let d = UserDefaults.standard
        d.removeObject(forKey: "lastCarryForwardPromptDay")
        d.set(cal.startOfDay(for: day(-1, 0)), forKey: "lastRolloverDate")

        let leftover = Todo(title: "Return the library book", dueDate: day(-1, 17), pointValue: 3)
        let doneYesterday = Todo(title: "Post the letter", dueDate: day(-1, 9), pointValue: 2,
                                 isCompleted: true, completedAt: day(-1, 10))
        let unpointed = Todo(title: "Think about paint colours", dueDate: day(-1, 9), pointValue: nil)
        let seed = launch()
        seed.tasks = []
        seed.logEntries = []
        seed.todos = [leftover, doneYesterday, unpointed]
        seed.flushPendingSaves()

        // First open of Thursday: the rollover offers yesterday's open item, once.
        let first = launch()
        XCTAssertNotNil(first.runDayRollover(now: day(0, 7), effects: noop))
        XCTAssertTrue(first.showCarryForwardPrompt)
        XCTAssertEqual(first.carryForwardCandidates.map(\.id), [leftover.id],
                       "only the open, pointed one from yesterday")

        // The sheet is swiped away without choosing anything.
        first.showCarryForwardPrompt = false
        first.evaluateCarryForwardPrompt(now: day(0, 9))
        XCTAssertFalse(first.showCarryForwardPrompt, "coming back to the foreground: not again")

        // Killed and reopened later that morning.
        let reopened = launch()
        XCTAssertNil(reopened.runDayRollover(now: day(0, 11), effects: noop), "the day already rolled")
        reopened.evaluateCarryForwardPrompt(now: day(0, 11))
        XCTAssertFalse(reopened.showCarryForwardPrompt, "reopening that day does not show it again")

        // Friday's first open offers Thursday's leftovers.
        reopened.todos.append(Todo(title: "Book the dentist", dueDate: day(0, 15), pointValue: 2))
        reopened.flushPendingSaves()
        let friday = launch()
        XCTAssertNotNil(friday.runDayRollover(now: day(1, 7), effects: noop))
        XCTAssertTrue(friday.showCarryForwardPrompt)
        XCTAssertEqual(friday.carryForwardCandidates.map(\.title), ["Book the dentist"])
        friday.dismissCarryForwardPrompt()
        friday.evaluateCarryForwardPrompt(now: day(1, 20))
        XCTAssertFalse(friday.showCarryForwardPrompt)
    }
}
