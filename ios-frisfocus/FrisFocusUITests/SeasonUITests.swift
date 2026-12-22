//
//  SeasonUITests.swift
//  FrisFocusUITests
//
//  The season view under the sun (VISION §12): the Tasks and Stats tabs,
//  ending a season, the end-of-season moments, Scoring settings, past
//  seasons and the Home invitation card.
//
//  Scenarios live in FrisFocus/Harness/Scenarios+Season.swift: the
//  "Harvest Season" board (day 14 of 60, daily goal 20) with Lift
//  (Strength, 10, logged every day, today's with a proof photo), Stretch
//  (Strength, 3), Write a verse (Creative, 8, logged every other day),
//  the to-do "Restring the guitar" and one Cadence sleep outcome.
//

import XCTest

final class SeasonUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    private func launch(_ scenario: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication.harness(scenario, extra: ["-FFNoAnimations"] + extra)
        app.launch()
        return app
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func label(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch
    }

    /// Scrolls until `element` can be tapped.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        // Either way: the element may sit below the fold or above it.
        for _ in 0..<15 where !(element.waitForExistence(timeout: 1) && element.isHittable
                                && element.frame.maxY < app.frame.height * 0.8
                                && element.frame.minY > app.frame.height * 0.05) {
            let above = element.exists && element.frame.minY <= app.frame.height * 0.05
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: above ? 0.35 : 0.65))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: above ? 220 : -220)))
        }
        XCTAssertTrue(element.isHittable, "\(element) can be reached", file: file, line: line)
    }

    private func openSeasonDetail(_ app: XCUIApplication) {
        let band = app.buttons["sun.scoreBand"].firstMatch
        band.waitToAppear(20)
        band.tap()
        app.otherElements["season.inlineDetail"].waitToAppear()
    }

    private func openStats(_ app: XCUIApplication) {
        openSeasonDetail(app)
        let tab = app.buttons["Season stats"].firstMatch
        tab.waitToAppear().tap()
        app.buttons["Week stats"].waitToAppear()
    }

    /// The Season scope inside Stats. Its label matches the detail's
    /// Stats tab, so pick the one on the same row as "Week stats".
    private func tapSeasonScope(_ app: XCUIApplication) {
        let week = app.buttons["Week stats"]
        reveal(week, in: app)
        let matches = app.buttons.matching(NSPredicate(format: "label == 'Season stats'")).allElementsBoundByIndex
        let scope = matches.first { abs($0.frame.midY - week.frame.midY) < 12 }
        XCTAssertNotNil(scope, "the Season scope beside Week and Month")
        scope?.tap()
    }

    /// Opens one tile of the season options grid.
    private func openOption(_ app: XCUIApplication, _ title: String) {
        let tile = app.buttons[title].firstMatch
        if !tile.waitForExistence(timeout: 2) {
            let options = app.buttons["Season options"].firstMatch
            reveal(options, in: app)
            options.tap()
        }
        reveal(tile, in: app)
        tile.tap()
    }

    private func dayLabel(_ day: Date, points: Int) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEEE MMMM d"
        return "\(f.string(from: day)), \(points) points"
    }

    private func probe(_ app: XCUIApplication) -> [String: Any] {
        (app.probe()["seasonView"] as? [String: Any]) ?? [:]
    }

    private func beginScreen(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts["about 10–15 minutes · it's worth it"]
    }

    // MARK: REQ-146

    @MainActor
    func testStats() throws {
        let app = launch("seasonBoard")
        openStats(app)

        // Week: the 7-day chart with its goal line, today's breakdown,
        // the week's total and the comparison with last week.
        XCTAssertTrue(app.buttons[dayLabel(Date(), points: 10)].waitForExistence(timeout: 5), "today's bar in the week chart")
        XCTAssertTrue(app.staticTexts["goal 20"].firstMatch.exists, "the daily goal line")
        XCTAssertTrue(app.buttons["Lift, with proof"].waitForExistence(timeout: 5), "today's breakdown")
        XCTAssertTrue(app.staticTexts[" / 120"].firstMatch.exists, "the week against its goal")
        let versus = app.anyElement(containing: "the week before")
        reveal(versus, in: app)
        XCTAssertTrue(versus.exists, "this week against last week")

        // Month.
        let month = app.buttons["Month stats"]
        reveal(month, in: app)
        month.tap()
        XCTAssertTrue(app.buttons[dayLabel(Date(), points: 10)].waitForExistence(timeout: 5), "today in the month chart")
        XCTAssertTrue(app.staticTexts["goal 20"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts[" points"].firstMatch.exists, "the month's total")

        // Season: week-by-week chart, totals, days left, hit rate.
        tapSeasonScope(app)
        app.staticTexts["WEEK BY WEEK"].waitToAppear()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Week 1, starting'")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["goal 120"].firstMatch.exists, "the weekly goal line")
        XCTAssertTrue(app.staticTexts["day 14 of 60 · 47 left"].firstMatch.exists, "days elapsed and left")
        XCTAssertTrue(app.staticTexts["188"].exists, "the season's total (14 lifts and 6 verses)")
        XCTAssertTrue(app.staticTexts["avg 13 / day"].exists)
        let days = element(app, "stats.season.Days")
        reveal(days, in: app)
        XCTAssertTrue(days.label.contains("14 of 60"), "days: \(days.label)")
        let hitRate = element(app, "stats.season.Weeks at goal")
        XCTAssertTrue(hitRate.exists, "the weekly hit rate")
        XCTAssertTrue(hitRate.label.range(of: #"\d+ of \d+"#, options: .regularExpression) != nil, "hit rate: \(hitRate.label)")
        XCTAssertTrue(element(app, "stats.season.Milestones").label.contains("0 of 3"))
        app.terminate()

        // Nothing logged: the calm empty state.
        let quiet = launch("seasonQuiet")
        openStats(quiet)
        quiet.staticTexts["A quiet week."].waitToAppear()
        tapSeasonScope(quiet)
        quiet.staticTexts["A quiet season — so far."].waitToAppear()
        XCTAssertTrue(quiet.staticTexts["Nothing has been logged this season yet."].exists)
    }

    // MARK: REQ-345

    @MainActor
    func testTasksTab() throws {
        let app = launch("seasonBoard")
        openSeasonDetail(app)
        let detail = app.otherElements["season.inlineDetail"]

        let lift = detail.buttons["Mark Lift incomplete"].firstMatch
        let stretch = detail.buttons["Complete Stretch"].firstMatch
        let verse = detail.buttons["Complete Write a verse"].firstMatch

        // Grouped by area: both areas, each with its own tasks.
        XCTAssertTrue(app.staticTexts["Season tasks"].waitForExistence(timeout: 5))
        reveal(lift, in: app)
        XCTAssertTrue(stretch.exists)
        XCTAssertTrue(verse.exists)
        XCTAssertTrue(detail.staticTexts["Strength"].firstMatch.exists, "the Strength section")
        XCTAssertTrue(detail.staticTexts["Creative"].firstMatch.exists, "the Creative section")
        XCTAssertLessThan(lift.frame.minY, verse.frame.minY, "Strength's tasks sit above Creative's")

        // Area pill narrows to one area.
        let all = detail.buttons["All"].firstMatch
        reveal(all, in: app)
        // A pill reads its area and today's points ("Strength, ·10").
        let pill = detail.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Strength'")).allElementsBoundByIndex
            .first { abs($0.frame.midY - all.frame.midY) < 12 }
        XCTAssertNotNil(pill, "the Strength pill beside All")
        pill?.tap()
        verse.waitToVanish(5)
        XCTAssertTrue(stretch.exists)
        detail.buttons["All"].firstMatch.tap()
        XCTAssertTrue(verse.waitForExistence(timeout: 5))

        // Mode filters: open only hides what's done today; high-value
        // hides what's below the reminder threshold (8).
        let openOnly = detail.buttons["Open only"].firstMatch
        reveal(openOnly, in: app)
        openOnly.tap()
        lift.waitToVanish(5)
        XCTAssertTrue(stretch.exists)
        openOnly.tap()
        XCTAssertTrue(lift.waitForExistence(timeout: 5))
        let highValue = detail.buttons["High-value"].firstMatch
        highValue.tap()
        stretch.waitToVanish(5)
        XCTAssertTrue(lift.exists)
        XCTAssertTrue(verse.exists)
        highValue.tap()
        XCTAssertTrue(stretch.waitForExistence(timeout: 5))

        // To-dos due today.
        let todos = detail.staticTexts["To-dos"].firstMatch
        reveal(todos, in: app)
        XCTAssertTrue(app.anyElement(containing: "Restring the guitar").exists)

        // Cadence credits.
        let cadence = detail.staticTexts["EARNED FROM CADENCE"].firstMatch
        reveal(cadence, in: app)
        XCTAssertTrue(app.anyElement(containing: "7").exists)
        XCTAssertTrue(app.anyElement(containing: "These fill themselves from what Cadence actually records").exists)
    }

    // MARK: REQ-346

    @MainActor
    func testWeekDayBreakdownAndShare() throws {
        let app = launch("seasonBoard", ["-FFStubCamera"])
        openStats(app)

        // Tapping a day opens its breakdown; today's lift carries its proof.
        let today = app.buttons[dayLabel(Date(), points: 10)]
        today.waitToAppear()
        let entry = app.buttons["Lift, with proof"]
        if entry.waitForExistence(timeout: 3) {
            today.tap()   // today starts selected: fold it, then tap it open
            entry.waitToVanish(5)
        }
        today.tap()
        entry.waitToAppear(5)
        XCTAssertTrue(app.buttons["Write a verse"].exists == false, "only that day's entries (no verse today)")
        reveal(entry, in: app)
        entry.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Pinned proof"].waitForExistence(timeout: 5),
                      "the entry's proof unfolds beneath it")

        // Share week suns: the share camera opens on the 7-sun week subject.
        let share = app.buttons["Share your week"]
        reveal(share, in: app)
        share.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Seven suns showing this week's days"].waitForExistence(timeout: 10),
                      "the week's seven suns")
        XCTAssertTrue(app.staticTexts["Your week"].exists, "the week overlay is the subject")
    }

    // MARK: REQ-147

    @MainActor
    func testEndSeasonOptions() throws {
        let app = launch("seasonBoard")
        openSeasonDetail(app)
        openOption(app, "End season")
        let sheet = app.sheets.firstMatch.exists ? app.sheets.firstMatch : app
        XCTAssertTrue(sheet.buttons["End season & start setup"].waitForExistence(timeout: 5))
        sheet.buttons["End season, keep what I choose"].tap()

        // The carry-forward picker: leave Stretch behind, keep the rest.
        app.buttons["Start this season"].waitToAppear()
        let name = app.textFields["Season name"]
        name.tap()
        name.typeText("Winter Record")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tasks'")).firstMatch.tap()
        app.navigationBars["Tasks"].waitToAppear()
        let stretchRow = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Stretch' AND label CONTAINS '3 pts'")).firstMatch
        stretchRow.waitToAppear()
        XCTAssertTrue(stretchRow.isSelected, "everything starts chosen")
        stretchRow.tap()
        XCTAssertFalse(stretchRow.isSelected, "Stretch is left behind")
        app.navigationBars.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["2 of 3"].waitForExistence(timeout: 5))
        let start = app.buttons["Start this season"]
        start.tap()
        start.waitToVanish()

        let minimize = app.buttons["minimize"].firstMatch
        if minimize.exists { reveal(minimize, in: app); minimize.tap() }
        let p = app.probe()
        let season = (p["seasonView"] as? [String: Any]) ?? [:]
        let tasks = ((p["tasks"] as? [[String: Any]]) ?? []).compactMap { $0["title"] as? String }
        XCTAssertEqual(season["name"] as? String, "Winter Record")
        XCTAssertEqual(Set(tasks), ["Lift", "Write a verse"], "exactly the chosen tasks carried")
        XCTAssertEqual(season["todos"] as? [String], ["Restring the guitar"])
        XCTAssertEqual(season["archivedSeasons"] as? [String], ["Harvest Season"], "the ended season is kept")
        XCTAssertEqual((season["categories"] as? [[String: Any]])?.compactMap { $0["name"] as? String }, ["Strength", "Creative"])
    }

    // MARK: REQ-148

    @MainActor
    func testMilestoneEnding() throws {
        let app = launch("seasonSetupLastMilestone", ["-FFPushTap", "route=milestone&milestoneId=00000000-0000-4000-8000-0000000000f1"])
        let before = (app.probe()["tasks"] as? [[String: Any]])?.count ?? -1
        let complete = app.buttons["Mark milestone complete"]
        complete.waitToAppear(20)
        for _ in 0..<6 where !complete.isHittable { app.swipeUp() }
        complete.tap()
        let alert = app.alerts["Every milestone landed"]
        if !alert.waitForExistence(timeout: 5) {
            let done = app.buttons["Done"].firstMatch
            if done.exists { done.tap() }
        }
        alert.waitToAppear(10)
        XCTAssertTrue(alert.buttons["Start the next season"].exists)
        XCTAssertTrue(alert.buttons["Keep going"].exists)
        alert.buttons["Keep going"].tap()
        alert.waitToVanish()
        let done = app.buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 2) { done.tap() }

        // Nothing is wiped: the same season, every milestone landed.
        let p = app.probe()
        let season = (p["seasonView"] as? [String: Any]) ?? [:]
        let milestones = (season["milestones"] as? [[String: Any]]) ?? []
        XCTAssertEqual(milestones.count, 2)
        XCTAssertTrue(milestones.allSatisfy { $0["done"] as? Bool == true })
        XCTAssertEqual((p["tasks"] as? [[String: Any]])?.count, before, "the board is untouched")
        XCTAssertEqual(season["archivedSeasons"] as? [String], [], "no season was archived")
        XCTAssertEqual(season["showSeasonComplete"] as? Bool, false)
    }

    // MARK: REQ-149

    @MainActor
    func testDateEnding() throws {
        let app = launch("seasonDateEnding")
        let alert = app.alerts["Your season reached its last day"]
        alert.waitToAppear(20)
        XCTAssertTrue(alert.buttons["Start the next season"].exists)
        alert.buttons["Keep going"].tap()
        alert.waitToVanish()
        let season = probe(app)
        XCTAssertEqual(season["name"] as? String, "Harvest Season", "nothing changes on Keep going")
        XCTAssertEqual(season["archivedSeasons"] as? [String], [])

        // Once: a relaunch on the same day doesn't ask again.
        app.relaunchKeepingState()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(20)
        XCTAssertFalse(alert.waitForExistence(timeout: 4), "the moment showed a second time")
        app.terminate()

        // "Start the next season" opens season setup.
        let fresh = launch("seasonDateEnding")
        let again = fresh.alerts["Your season reached its last day"]
        again.waitToAppear(20)
        again.buttons["Start the next season"].tap()
        beginScreen(fresh).waitToAppear(10)
    }

    // MARK: REQ-154

    @MainActor
    func testScoringSettings() throws {
        let app = launch("seasonBoard")
        openSeasonDetail(app)
        openOption(app, "Scoring")
        app.navigationBars["Scoring & reminders"].waitToAppear()
        app.buttons["Edit categories"].tap()
        app.navigationBars["Categories"].waitToAppear()

        // Rename and recolor Strength, then reset its colour.
        app.collectionViews.buttons["Strength"].firstMatch.tap()
        let field = app.textFields["category.nameField"]
        field.waitToAppear().tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 12) + "Iron")
        app.buttons["Color #185FA5"].tap()
        XCTAssertTrue(app.buttons["Color #185FA5"].isSelected)
        app.navigationBars.buttons["BackButton"].firstMatch.tap()
        app.collectionViews.buttons["Iron"].firstMatch.waitToAppear().tap()
        XCTAssertTrue(app.buttons["Color #185FA5"].waitForExistence(timeout: 3) && app.buttons["Color #185FA5"].isSelected)
        app.buttons["Reset color"].tap()
        XCTAssertFalse(app.buttons["Color #185FA5"].isSelected)
        app.navigationBars.buttons["BackButton"].firstMatch.tap()

        // Recolor Creative and keep it.
        app.collectionViews.buttons["Creative"].firstMatch.waitToAppear().tap()
        app.buttons["Color #7F77DD"].waitToAppear().tap()
        app.navigationBars.buttons["BackButton"].firstMatch.tap()

        // Add an area.
        let learning = app.collectionViews.buttons["Learning"].firstMatch
        for _ in 0..<4 where !learning.isHittable { app.swipeUp() }
        learning.tap()
        XCTAssertTrue(app.collectionViews.buttons["Learning"].firstMatch.waitForExistence(timeout: 3), "Learning joins the list")
        app.navigationBars.buttons["BackButton"].firstMatch.tap()
        app.buttons["Done"].firstMatch.tap()

        // The season reflects it everywhere.
        let detail = app.otherElements["season.inlineDetail"]
        // Back up to the area pills (the options grid sits far below them).
        for _ in 0..<8 where !detail.buttons["All"].firstMatch.isHittable {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 260)))
        }
        XCTAssertTrue(detail.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Iron'")).firstMatch.waitForExistence(timeout: 5),
                      "the renamed area on the season")
        let categories = (probe(app)["categories"] as? [[String: Any]]) ?? []
        let byKey = Dictionary(uniqueKeysWithValues: categories.map { ($0["category"] as? String ?? "", $0) })
        XCTAssertEqual(byKey["fitness"]?["name"] as? String, "Iron")
        XCTAssertTrue(byKey["fitness"]?["colorHex"] is NSNull, "Strength's colour was reset")
        XCTAssertEqual(byKey["creative"]?["colorHex"] as? String, "#7F77DD")
        XCTAssertNotNil(byKey["learning"], "the added area joins the season")
    }

    // MARK: REQ-347

    @MainActor
    func testPastSeasonRecap() throws {
        let app = launch("seasonPast")
        openSeasonDetail(app)
        openOption(app, "Archived Seasons")
        app.navigationBars["Archived seasons"].waitToAppear()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Spring Strength")).firstMatch.tap()

        // Cover, intention, length and each milestone's result.
        let cover = element(app, "recap.cover")
        cover.waitToAppear(10)
        XCTAssertEqual(cover.label, "First light cover")
        XCTAssertTrue(app.staticTexts["Spring Strength"].exists)
        XCTAssertTrue(app.staticTexts["“Get strong again”"].exists, "the intention")
        XCTAssertTrue(app.staticTexts["Ran for 8 weeks"].exists, "the length")
        let landed = label(app, "Squat bodyweight, landed")
        reveal(landed, in: app)
        XCTAssertTrue(label(app, "Run a 10k, not landed").exists)
        XCTAssertTrue(app.staticTexts["1/2"].exists, "milestones landed")
        XCTAssertTrue(app.buttons["Make this my season again"].exists)
    }

    // MARK: REQ-349

    @MainActor
    func testInvitationCardCTA() throws {
        // Two of the person's own tasks: the card opens the season conversation.
        let invited = launch("seasonSetupInvitation")
        let card = invited.buttons.matching(NSPredicate(format: "label CONTAINS %@", "price it properly")).firstMatch
        card.waitToAppear(20)
        for _ in 0..<6 where !card.isHittable { invited.swipeUp() }
        XCTAssertTrue(card.label.contains("about 15 min"))
        card.tap()
        beginScreen(invited).waitToAppear()
        invited.terminate()

        // A three-day run of one task: the card opens a Task Tune about it.
        let app = launch("seasonInvitationTask")
        let run = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Evening walk 3 days running")).firstMatch
        run.waitToAppear(20)
        for _ in 0..<6 where !run.isHittable { app.swipeUp() }
        XCTAssertTrue(run.label.contains("a couple of minutes"))
        run.tap()
        app.navigationBars["Talk it through"].waitToAppear()
        XCTAssertTrue(app.staticTexts["Evening walk"].waitForExistence(timeout: 5), "scoped to the observed task")
        XCTAssertFalse(beginScreen(app).exists, "not the full season conversation")
    }
}
