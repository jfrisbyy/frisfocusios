//
//  AvoidanceTests.swift
//  FrisFocusTests
//
//  REQ-087: behaviors to reduce charge by their shape: every time, in
//  excess (free up to N per week or month), and gets-worse tiers whose
//  day total replaces the previous charge rather than stacking on it.
//

import XCTest
@testable import FrisFocus

@MainActor
final class AvoidanceTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    private func freshStore() -> Store {
        let store = Store()
        store.viewingDay = nil
        store.today = cal.startOfDay(for: Date())
        store.currentSeason = Store.seedSeason()
        store.logEntries = []
        store.avoidanceItems = []
        store.avoidanceOccurrences = []
        return store
    }

    func testEveryTime() {
        let store = freshStore()
        let before = store.todayScore
        let item = store.addAvoidanceItem(name: "  Doomscrolling ", pointsPerOccurrence: 4, negativeType: .perInstance)
        XCTAssertEqual(item.name, "Doomscrolling")

        store.logAvoidanceOccurrence(item)
        store.logAvoidanceOccurrence(item)
        store.logAvoidanceOccurrence(item)
        XCTAssertEqual(store.todayScore, before - 12, "each one costs its value")
        XCTAssertEqual(store.occurrencesThisWeek(for: item).map(\.pointsDeducted), [4, 4, 4])
        XCTAssertEqual(store.avoidancePointsThisWeek(for: item), 12)
        XCTAssertEqual(store.avoidanceFreeRemaining(for: item), 0)

        store.undoLatestAvoidanceOccurrence(item)
        XCTAssertEqual(store.todayScore, before - 8, "undo restores exactly one")

        // Deleting the behavior takes its charges with it.
        store.deleteAvoidanceItem(item)
        XCTAssertEqual(store.todayScore, before)
        XCTAssertTrue(store.avoidanceOccurrences.isEmpty)
    }

    func testInExcess() throws {
        let store = freshStore()
        let before = store.todayScore
        let weekly = store.addAvoidanceItem(name: "Takeaway", pointsPerOccurrence: 6,
                                            negativeType: .frequencyThreshold, window: .weekly, freeCount: 2)
        store.logAvoidanceOccurrence(weekly)
        store.logAvoidanceOccurrence(weekly)
        XCTAssertEqual(store.todayScore, before, "two a week are free")
        XCTAssertEqual(store.avoidanceFreeRemaining(for: weekly), 0)
        store.logAvoidanceOccurrence(weekly)
        store.logAvoidanceOccurrence(weekly)
        XCTAssertEqual(store.todayScore, before - 12, "each beyond the allowance costs the value")
        XCTAssertEqual(store.avoidanceChargedCount(for: weekly), 2)

        // Weekly vs monthly windows: two earlier this month, in another week.
        let monthly = AvoidanceItem(name: "Late nights", pointsPerOccurrence: 5,
                                    negativeType: .frequencyThreshold, window: .monthly, freeCount: 2)
        let weeklyTwin = AvoidanceItem(name: "Late nights (weekly)", pointsPerOccurrence: 5,
                                       negativeType: .frequencyThreshold, window: .weekly, freeCount: 2)
        store.avoidanceItems += [monthly, weeklyTwin]
        let march2 = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 22)))
        let march3 = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 3, hour: 22)))
        let march20 = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 3, day: 20, hour: 22)))
        let april1 = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 4, day: 1, hour: 22)))
        for item in [monthly, weeklyTwin] {
            for date in [march2, march3] {
                store.avoidanceOccurrences.append(
                    AvoidanceOccurrence(itemId: item.id, date: date, pointsDeducted: 0, logEntryId: UUID()))
            }
        }
        XCTAssertEqual(store.avoidanceDeduction(for: monthly, at: march20), 5, "the month's allowance is spent")
        XCTAssertEqual(store.avoidanceDeduction(for: weeklyTwin, at: march20), 0, "a new week, a new allowance")
        XCTAssertEqual(store.avoidanceDeduction(for: monthly, at: april1), 0, "a new month, a new allowance")
        XCTAssertEqual(store.avoidanceFreeRemaining(for: monthly, reference: march20), 0)
        XCTAssertEqual(store.avoidanceFreeRemaining(for: monthly, reference: april1), 2)
    }

    func testGetsWorse() {
        let store = freshStore()
        let before = store.todayScore
        // One drink is -3; two or more is -15 altogether; four or more is -25.
        let item = store.addAvoidanceItem(name: "Drinks", pointsPerOccurrence: 3, negativeType: .tiered,
                                          tiers: [NegativeTier(threshold: 2, points: 15),
                                                  NegativeTier(threshold: 1, points: 3),
                                                  NegativeTier(threshold: 4, points: 25)])
        XCTAssertEqual(item.tiers.map(\.threshold), [1, 2, 4])

        store.logAvoidanceOccurrence(item)
        XCTAssertEqual(store.todayScore, before - 3)
        store.logAvoidanceOccurrence(item)
        XCTAssertEqual(store.todayScore, before - 15, "the tier total replaces the earlier charge, never 3 + 15")
        store.logAvoidanceOccurrence(item)
        XCTAssertEqual(store.todayScore, before - 15, "a third inside the same tier costs nothing more")
        store.logAvoidanceOccurrence(item)
        XCTAssertEqual(store.todayScore, before - 25)
        XCTAssertEqual(store.avoidancePointsInWindow(for: item), 25)

        // Undo steps back down through the tiers exactly.
        store.undoLatestAvoidanceOccurrence(item)
        XCTAssertEqual(store.todayScore, before - 15)
        store.undoLatestAvoidanceOccurrence(item)
        store.undoLatestAvoidanceOccurrence(item)
        XCTAssertEqual(store.todayScore, before - 3)

        // Tomorrow starts a fresh tally.
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date())!
        XCTAssertEqual(store.avoidanceDeduction(for: item, at: tomorrow), 3)
    }
}
