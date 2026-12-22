//
//  QuickPathUITests.swift
//  FrisFocusUITests
//
//  The quick path, "Build it in about a minute" (VISION §2.7): directions,
//  a board page per direction, capstone, calibrate, naming, and the
//  provisional season it commits. The data is read back from the home's
//  DEBUG harness probe after onboarding ends.
//

import XCTest

final class QuickPathUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication.harness("signedInNoSeason", extra: ["-FFNoAnimations"] + extra)
        app.launch()
        return app
    }

    /// No alert, and no "couldn't"/"failed"/"error" copy on screen.
    private func assertNoErrorShown(_ app: XCUIApplication, _ moment: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(app.alerts.count, 0, "an alert showed \(moment): \(app.alerts.firstMatch.label)", file: file, line: line)
        for word in ["couldn't", "could not", "failed", "error", "offline", "try again"] {
            let hit = app.anyElement(containing: word)
            XCTAssertFalse(hit.exists, "\"\(word)\" shown \(moment): \(hit.exists ? hit.debugDescription.prefix(600) : "")", file: file, line: line)
        }
    }

    // MARK: REQ-027

    @MainActor
    func testQuickPathEndToEnd() throws {
        let app = launch()
        app.openQuickPath()

        // Directions.
        app.pickDirection("Health & Fitness")
        app.pickDirection("Work & Building")
        app.continueFromPick()

        // Page 1: one card in each of the three bands.
        XCTAssertTrue(app.anyElement(containing: "DIRECTION 1 OF 2").exists)
        app.place("Water", in: "floor")
        app.place("Hit your steps", in: "normal")
        app.place("Strength session", in: "ideal")
        XCTAssertTrue(app.trayCard("Real meals").exists, "untouched cards stay in the tray")
        app.nextBoardPage()

        // Page 2.
        app.anyElement(containing: "DIRECTION 2 OF 2").waitToAppear()
        app.place("Deep work block", in: "ideal")
        app.nextBoardPage()

        // Capstone, calibrate, name.
        app.addMilestone("Run the 10K")
        app.leaveCapstone()
        let suggested = app.calibratedTarget
        XCTAssertGreaterThan(suggested, 0, "a suggested daily target is offered")
        app.acceptTarget()
        app.nameSeason("Spring Build")
        XCTAssertTrue(app.element("seasonEnd.openEnded").isSelected, "open-ended is the default ending")
        app.beginSeason()
        app.notNowToHome()

        let probe = ProbeSnapshot(app.probe())
        XCTAssertEqual(probe.seasonName, "Spring Build")
        XCTAssertTrue(probe.isProvisional, "the quick path builds a provisional season")
        XCTAssertEqual(probe.endMode, "openEnded")
        XCTAssertEqual(probe.milestones, ["Run the 10K"])
        XCTAssertEqual(probe.dailyGoal, suggested, "the accepted target is the season's daily goal")
        XCTAssertEqual(Set(probe.taskTitles), ["Water", "Hit your steps", "Strength session", "Deep work block"],
                       "exactly the placed cards become tasks")
        for task in probe.tasks {
            XCTAssertEqual(task["pinned"] as? Bool, false, "\(task["title"] ?? "") was pinned to a day")
        }
        XCTAssertEqual(probe.todaysPlanCount, 0, "Today's Plan starts empty")
        XCTAssertTrue(app.anyElement(containing: "Spring Build").exists, "the home shows the new season")
    }

    // MARK: REQ-028

    @MainActor
    func testQuickPathOffline() throws {
        let app = launch(["-FFOffline"])
        app.openQuickPath()
        app.pickDirection("Mental Health & Calm")
        app.continueFromPick()
        app.place("Get outside", in: "normal")
        assertNoErrorShown(app, "on the board")
        app.nextBoardPage()
        app.leaveCapstone()
        app.acceptTarget()
        app.nameSeason("Quiet Season")
        app.beginSeason()
        assertNoErrorShown(app, "after committing")
        app.notNowToHome()
        assertNoErrorShown(app, "on the home")

        let probe = ProbeSnapshot(app.probe())
        XCTAssertEqual(probe.seasonName, "Quiet Season", "the season committed with no network")
        XCTAssertEqual(probe.taskTitles, ["Get outside"])
        XCTAssertTrue(probe.isProvisional)

        // Still there after a relaunch, still offline.
        app.relaunchKeepingState()
        XCTAssertEqual(ProbeSnapshot(app.probe()).seasonName, "Quiet Season")
        assertNoErrorShown(app, "after a relaunch")
    }
}
