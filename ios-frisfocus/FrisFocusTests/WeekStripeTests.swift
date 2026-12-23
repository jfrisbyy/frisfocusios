//
//  WeekStripeTests.swift
//  FrisFocusTests
//
//  REQ-332: each segment of the week stripe reflects how close that day
//  came to the daily goal; days still to come stay neutral.
//

import XCTest
@testable import FrisFocus

@MainActor
final class WeekStripeTests: XCTestCase {

    func testOpacityTracksGoal() {
        // Real store, real log: past days at 0 %, 50 %, 100 % and 200 % of a goal of 10.
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let store = Store()
        var season = Store.seedSeason()
        season.startDate = cal.date(byAdding: .day, value: -20, to: today)!
        season.startedAt = season.startDate
        season.dailyGoal = 10
        store.currentSeason = season
        let noon = { (back: Int) in cal.date(byAdding: .hour, value: 12, to: cal.date(byAdding: .day, value: -back, to: today)!)! }
        store.logEntries = [
            LogEntry(date: noon(4), pointsEarned: 20, entryType: .completed, title: "double"),
            LogEntry(date: noon(3), pointsEarned: 10, entryType: .completed, title: "full"),
            LogEntry(date: noon(2), pointsEarned: 5, entryType: .completed, title: "half"),
            // Yesterday and 5 and 6 days ago: nothing logged.
        ]
        let o = store.weekStripeOpacities
        XCTAssertEqual(o.count, 7)
        // Index 6 is today; "back N days" is index 6 - N.
        let zero = o[5], half = o[4], full = o[3], over = o[2]
        XCTAssertEqual(o[0], zero, "empty days read alike")
        XCTAssertLessThan(zero, half, "50 % is brighter than nothing")
        XCTAssertLessThan(half, full, "100 % is brighter than 50 %")
        XCTAssertEqual(full, over, accuracy: 0.0001, "past the goal reads full, no brighter")
        XCTAssertEqual(half, (zero + full) / 2, accuracy: 0.0001, "opacity rises in step with attainment")
        XCTAssertGreaterThan(zero, 0, "even an empty day stays visible")
        XCTAssertEqual(o[6], WeekStripe.today, "today reads as in progress")
    }

    func testFutureDaysAreNeutral() {
        // Mid-week: three days behind us (0 %, 50 %, 100 %), today, three to come.
        let o = WeekStripe.opacities(scores: [0, 5, 10, 3, 0, 0, 0], goal: 10, todayIndex: 3)
        XCTAssertLessThan(o[0], o[1])
        XCTAssertLessThan(o[1], o[2])
        XCTAssertEqual(o[3], WeekStripe.today)
        XCTAssertEqual(Set(o[4...]), [WeekStripe.neutral], "days to come are all one neutral value")
        XCTAssertLessThan(WeekStripe.neutral, o[0], "and quieter than any day that has passed")
    }
}
