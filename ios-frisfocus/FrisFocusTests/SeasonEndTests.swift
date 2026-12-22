//
//  SeasonEndTests.swift
//  FrisFocusTests
//
//  A date-ending season (VISION §12, Decision): on its end date, the same
//  Start the next season / Keep going moment as a milestone-ending
//  season, shown once. Nothing is wiped.
//

import XCTest
@testable import FrisFocus

@MainActor
final class SeasonEndTests: XCTestCase {

    func testDateEndingMoment() {
        let store = Store()
        store.wipeForAccountChange()
        store.appMode = .clean
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())

        var season = Store.seedSeason()
        season.name = "Thirty Days"
        season.endMode = .date
        season.lengthDays = 30
        season.startDate = cal.date(byAdding: .day, value: -27, to: today)!   // day 28 of 30
        season.endDate = cal.date(byAdding: .day, value: 2, to: today)!
        store.currentSeason = season
        store.tasks = Store.seedTasks()
        store.flushPendingSaves()
        let key = "seasonEnd.dateMomentShown.\(season.id.uuidString)"
        UserDefaults.standard.removeObject(forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        XCTAssertEqual(store.seasonLastDay, cal.date(byAdding: .day, value: 2, to: today))

        // Before the end date: nothing.
        XCTAssertFalse(store.checkSeasonEndDate(now: Date()))
        XCTAssertFalse(store.checkSeasonEndDate(now: cal.date(byAdding: .day, value: 1, to: Date())!))
        XCTAssertFalse(store.showSeasonCompletePrompt)

        // On the end date: the moment, with the same two choices' copy.
        let endDay = cal.date(byAdding: .hour, value: 9, to: cal.date(byAdding: .day, value: 2, to: today)!)!
        XCTAssertTrue(store.checkSeasonEndDate(now: endDay))
        XCTAssertTrue(store.showSeasonCompletePrompt)
        XCTAssertEqual(store.seasonCompleteReason, .endDate)
        XCTAssertEqual(store.seasonCompleteReason.title, "Your season reached its last day")
        XCTAssertTrue(store.seasonCompleteReason.message(seasonName: season.name).contains("nothing changes until you do"))

        // "Keep going": it never asks again, not later that day, not the
        // next day, not after a relaunch.
        store.showSeasonCompletePrompt = false
        XCTAssertFalse(store.checkSeasonEndDate(now: endDay.addingTimeInterval(3600)))
        XCTAssertFalse(store.checkSeasonEndDate(now: cal.date(byAdding: .day, value: 1, to: endDay)!))
        let relaunched = Store()
        XCTAssertFalse(relaunched.checkSeasonEndDate(now: endDay))
        XCTAssertFalse(relaunched.showSeasonCompletePrompt)

        // Nothing was wiped.
        XCTAssertEqual(store.currentSeason.id, season.id)
        XCTAssertEqual(store.tasks.count, Store.seedTasks().count)
        XCTAssertTrue(store.archivedSeasons.isEmpty)

        // A season set by length alone ends on day N of N.
        var byLength = season
        byLength.id = UUID()
        byLength.endDate = nil
        byLength.lengthDays = 10
        byLength.startDate = cal.date(byAdding: .day, value: -9, to: today)!
        store.currentSeason = byLength
        XCTAssertEqual(store.seasonLastDay, today)
        XCTAssertTrue(store.checkSeasonEndDate(now: Date()))
        UserDefaults.standard.removeObject(forKey: "seasonEnd.dateMomentShown.\(byLength.id.uuidString)")

        // Open-ended and milestone-ending seasons never get the date moment.
        var open = season
        open.id = UUID()
        open.endMode = .openEnded
        open.startDate = cal.date(byAdding: .day, value: -400, to: today)!
        store.currentSeason = open
        store.showSeasonCompletePrompt = false
        XCTAssertFalse(store.checkSeasonEndDate(now: Date()))
        open.endMode = .milestones
        store.currentSeason = open
        XCTAssertFalse(store.checkSeasonEndDate(now: Date()))
        XCTAssertFalse(store.showSeasonCompletePrompt)
    }
}
