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
            // Real app UI only: the DEBUG harness probes (identifier
            // "harness…", e.g. label "harness offline") are not user-visible.
            let hit = app.descendants(matching: .any).matching(NSPredicate(
                format: "label CONTAINS[c] %@ AND NOT (identifier BEGINSWITH 'harness')", word)).firstMatch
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

    // MARK: REQ-029

    @MainActor
    func testBoardEditing() throws {
        let app = launch()
        app.openQuickPath()
        app.pickDirection("Health & Fitness")
        app.continueFromPick()

        // Add their own task: it lands in the tray, then on the board.
        app.element("coldStartAddOwnChip").waitToAppear().tap()
        let field = app.element("coldStartAddOwnField").waitToAppear()
        field.tap()
        field.typeText("Climb the stairs")
        app.element("coldStartAddOwnButton").tap()
        app.trayCard("Climb the stairs").waitToAppear()
        app.place("Climb the stairs", in: "floor")

        // Edit a card's name and area.
        app.place("Real meals", in: "normal")
        app.boardCard("Real meals", in: "normal").tap()
        let name = app.element("editTaskName").waitToAppear()
        // Put the caret after the text, then clear it.
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12))
        XCTAssertFalse(((name.value as? String) ?? "").contains("Real meals"), "the old name should be cleared")
        name.typeText("Cook dinner")
        app.button(containing: "Mind & Rest").tap()
        app.buttons["Save"].firstMatch.tap()
        app.boardCard("Cook dinner", in: "normal").waitToAppear()
        XCTAssertFalse(app.boardCard("Real meals", in: "normal").exists, "the old name is gone from the board")

        // Remove a card.
        app.place("Water", in: "normal")
        app.boardCard("Water", in: "normal").tap()
        app.button(containing: "Remove").waitToAppear().tap()
        app.boardCard("Water", in: "normal").waitToVanish()
        XCTAssertFalse(app.trayCard("Water").exists, "a removed card leaves the page entirely")

        // Browse more: a bench card joins the tray.
        app.button(containing: "Browse more").tap()
        app.button(containing: "Protein with every meal").waitToAppear().tap()
        app.buttons["Done"].firstMatch.tap()
        app.trayCard("Protein with every meal").waitToAppear()
        app.place("Protein with every meal", in: "ideal")

        app.nextBoardPage()
        app.leaveCapstone()
        app.acceptTarget()
        app.beginSeason()
        app.notNowToHome()

        let probe = ProbeSnapshot(app.probe())
        XCTAssertEqual(Set(probe.taskTitles), ["Climb the stairs", "Cook dinner", "Protein with every meal"])
        XCTAssertEqual(probe.task("Cook dinner")?["category"] as? String, "health", "the edited area committed")
        XCTAssertNil(probe.task("Real meals"))
        XCTAssertNil(probe.task("Water"))
    }

    // MARK: REQ-030

    @MainActor
    func testSkipNameGivesSeasonOne() throws {
        let app = launch()
        app.openQuickPath()
        app.pickDirection("Home & Order")
        app.continueFromPick()
        app.place("Make the bed", in: "floor")
        app.nextBoardPage()
        app.addMilestone("Clear the garage")
        app.leaveCapstone()
        app.acceptTarget()

        // Something typed and a different ending chosen, then Skip.
        app.nameSeason("Half a name")
        app.element("seasonEnd.milestones").waitToAppear().tap()
        app.buttons["Skip"].firstMatch.tap()
        app.anyElement(containing: "Bring your people").waitToAppear(10)
        app.notNowToHome()

        let probe = ProbeSnapshot(app.probe())
        XCTAssertEqual(probe.seasonName, "Season One")
        XCTAssertEqual(probe.endMode, "openEnded", "a skipped name is an open-ended season")
        XCTAssertTrue(probe.endDate == nil, "an open-ended season has no end date")
        XCTAssertEqual(probe.taskTitles, ["Make the bed"])
    }

    // MARK: REQ-317

    @MainActor
    func testSomethingElseDirection() throws {
        let app = launch()
        app.openQuickPath()
        app.pickDirection("Health & Fitness")
        app.pickSomethingElse("Beekeeping")
        XCTAssertTrue(app.anyElement(containing: "1 added").exists, "the tile counts the person's own direction")
        app.continueFromPick()

        app.place("Strength session", in: "normal")
        app.nextBoardPage()

        // Its own board page, titled in their words, with starter cards
        // and room for their own.
        app.anyElement(containing: "DIRECTION 2 OF 2").waitToAppear()
        XCTAssertTrue(app.staticTexts["Beekeeping"].exists, "a board page for the free-text direction")
        app.place("Get outside", in: "floor")
        app.element("coldStartAddOwnChip").waitToAppear().tap()
        let field = app.element("coldStartAddOwnField").waitToAppear()
        field.tap()
        field.typeText("Check the hives")
        app.element("coldStartAddOwnButton").tap()
        app.place("Check the hives", in: "ideal")
        app.nextBoardPage()

        app.leaveCapstone()
        app.acceptTarget()
        app.beginSeason()
        app.notNowToHome()

        let probe = ProbeSnapshot(app.probe())
        let area = try XCTUnwrap(probe.categories.first { $0["name"] as? String == "Beekeeping" },
                                 "the direction became a season area: \(probe.categories)")
        let areaCategory = try XCTUnwrap(area["category"] as? String)
        XCTAssertEqual(probe.task("Get outside")?["category"] as? String, areaCategory)
        XCTAssertEqual(probe.task("Check the hives")?["category"] as? String, areaCategory)
        XCTAssertNotEqual(probe.task("Strength session")?["category"] as? String, areaCategory,
                          "the library direction keeps its own area")
    }

    // MARK: REQ-318

    @MainActor
    func testCapstoneCalibrateEnding() throws {
        // Skip the capstone, lower the target, end on a set date.
        let app = launch()
        app.openQuickPath()
        app.pickDirection("Health & Fitness")
        app.continueFromPick()
        app.place("Water", in: "floor")
        app.place("Hit your steps", in: "normal")
        app.place("Strength session", in: "ideal")
        app.nextBoardPage()

        app.capstoneTitle.waitToAppear()
        app.buttons["Skip"].firstMatch.tap()
        let suggested = app.calibratedTarget
        app.buttons["Raise the target"].tap()
        app.buttons["Raise the target"].tap()
        app.buttons["Lower the target"].tap()
        XCTAssertEqual(app.calibratedTarget, suggested + 1)
        app.acceptTarget()

        XCTAssertFalse(app.element("seasonEnd.milestones").exists, "no milestones, so no milestone ending")
        app.nameSeason("Dated")
        app.element("seasonEnd.date").tap()
        let picker = app.datePickers.firstMatch.waitToAppear()
        // Choose a specific day in the graphical calendar: the 15th of the
        // month after the one it opens on (90 days out by default).
        picker.buttons["Next Month"].tap()
        let fifteenth = picker.buttons.matching(NSPredicate(format: "label CONTAINS[c] ' 15'")).firstMatch
        fifteenth.waitToAppear().tap()
        app.beginSeason()
        app.notNowToHome()

        var probe = ProbeSnapshot(app.probe())
        XCTAssertEqual(probe.milestones, [], "a skipped capstone commits no milestones")
        XCTAssertEqual(probe.dailyGoal, suggested + 1, "the adjusted target is the daily goal")
        XCTAssertEqual(probe.endMode, "date")
        let cal = Calendar.current
        let opensOn = cal.date(byAdding: .day, value: 90, to: Date())!
        let next = cal.date(byAdding: .month, value: 1, to: opensOn)!
        var parts = cal.dateComponents([.year, .month], from: next)
        parts.day = 15
        let expected = cal.date(from: parts)!
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withFullDate]
        fmt.timeZone = .current
        XCTAssertEqual(probe.endDate, fmt.string(from: expected), "the season ends on the chosen day")

        // "When my milestones land" with a capstone milestone.
        let second = launch()
        second.openQuickPath()
        second.pickDirection("Health & Fitness")
        second.continueFromPick()
        second.place("Water", in: "normal")
        second.nextBoardPage()
        second.addMilestone("Run the 10K")
        second.leaveCapstone()
        second.acceptTarget()
        second.element("seasonEnd.milestones").waitToAppear().tap()
        second.beginSeason()
        second.notNowToHome()
        probe = ProbeSnapshot(second.probe())
        XCTAssertEqual(probe.endMode, "milestones")
        XCTAssertEqual(probe.milestones, ["Run the 10K"])
        XCTAssertTrue(probe.endDate == nil)
    }
}
