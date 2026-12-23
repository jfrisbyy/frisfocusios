//
//  SeasonReadoutTests.swift
//  FrisFocusTests
//
//  REQ-330: the season's day readout adapts to how the season ends.
//

import XCTest
@testable import FrisFocus

@MainActor
final class SeasonReadoutTests: XCTestCase {

    private let cal = Calendar.current

    /// A store whose season began 11 days ago, so today is day 12.
    private func store(endMode: SeasonEndMode, milestonesDone: Int = 0) -> Store {
        let store = Store()
        let today = cal.startOfDay(for: Date())
        var season = Store.seedSeason()
        season.startDate = cal.date(byAdding: .day, value: -11, to: today)!
        season.startedAt = season.startDate
        season.endMode = endMode
        switch endMode {
        case .openEnded:
            season.milestones = []
        case .date:
            season.lengthDays = 90
            season.endDate = cal.date(byAdding: .day, value: 89, to: season.startDate)
        case .milestones:
            season.milestones = (0..<5).map { index in
                var m = Milestone(seasonId: season.id, weekNumber: index + 1, title: "Step \(index + 1)",
                                  status: index < milestonesDone ? .cleared : .upcoming, pointValue: 10)
                if index < milestonesDone { m.completedDate = today }
                return m
            }
        }
        store.currentSeason = season
        return store
    }

    func testThreeForms() {
        XCTAssertEqual(store(endMode: .openEnded).seasonDayText, "day 12")
        XCTAssertEqual(store(endMode: .date).seasonDayText, "day 12 of 90 · 79 left")
        XCTAssertEqual(store(endMode: .milestones, milestonesDone: 2).seasonDayText, "day 12 · 2 of 5 milestones")
    }
}
