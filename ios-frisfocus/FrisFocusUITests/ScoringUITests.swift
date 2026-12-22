//
//  ScoringUITests.swift
//  FrisFocusUITests
//
//  REQ-328: when a booster threshold is met or a habit train completes,
//  its award toast shows once on Home, naming the bonus.
//  REQ-329: boosters, behaviors to reduce and habit trains are created,
//  edited and deleted in their managers; each change persists across a
//  relaunch and scores by its rule.
//
//  `scoring` (Scenarios+Agenda.swift): daily fitness tasks "Lift", "Run",
//  "Swim"; daily "Glass of water" and "Stretch"; area booster "Strong
//  week" (2 fitness completions a week, +12); habit train "Morning train"
//  (Glass of water → note → Stretch, +9).
//

import XCTest

final class ScoringUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Helpers

    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@",
                                         "Complete \(title)", "Mark \(title) incomplete")).firstMatch
    }

    /// Scrolls until `element` is hittable and clear of the bottom pill.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        element.waitToAppear(15)
        let top: CGFloat = 110, bottom = app.frame.height * 0.7
        for _ in 0..<14 {
            let f = element.frame
            if element.isHittable && f.minY > top && f.maxY < bottom { break }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            let dy: CGFloat = f.minY <= top ? 160 : -160
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: dy)))
        }
        XCTAssertTrue(element.isHittable, "\(element) can be reached")
    }

    /// Complete a plan row: a real swipe right, or, for a row the list
    /// can't lift clear of the bottom pill (where a drag belongs to the
    /// system), the row's own tap.
    private func complete(_ app: XCUIApplication, _ title: String) {
        let r = row(app, title)
        reveal(r, in: app)
        Thread.sleep(forTimeInterval: 0.5)
        let done = { () -> Bool in
            let e = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH 'Mark '"), object: r)
            return XCTWaiter().wait(for: [e], timeout: 5) == .completed
        }
        if r.frame.maxY < app.frame.height * 0.7 {
            let start = r.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 170, dy: 0)),
                        withVelocity: .default, thenHoldForDuration: 0.05)
        } else {
            r.tap()
        }
        XCTAssertTrue(done(), "\(title) completed")
    }

    private func toast(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    /// The toast, matched together with the words it must carry: one
    /// query, so a toast that leaves between two reads can't fail it.
    private func toast(_ app: XCUIApplication, _ id: String, saying parts: [String]) -> XCUIElement {
        let words = parts.map { NSPredicate(format: "label CONTAINS %@", $0) }
        return app.descendants(matching: .any).matching(identifier: id)
            .matching(NSCompoundPredicate(andPredicateWithSubpredicates: words)).firstMatch
    }

    private func probe(_ app: XCUIApplication) -> [String: Any] {
        let el = app.descendants(matching: .any)["harnessProbe"].firstMatch.waitToAppear(15)
        guard let text = el.value as? String, let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            XCTFail("unreadable probe")
            return [:]
        }
        return obj
    }

    private func list(_ app: XCUIApplication, _ key: String) -> [[String: Any]] {
        probe(app)[key] as? [[String: Any]] ?? []
    }

    private func entry(_ app: XCUIApplication, _ key: String, _ name: String) -> [String: Any]? {
        list(app, key).first { $0["name"] as? String == name }
    }

    private func todayScore(_ app: XCUIApplication) -> Int {
        probe(app)["todayScore"] as? Int ?? Int.min
    }

    /// Season detail → Season options → the named manager tile.
    private func openManager(_ app: XCUIApplication, tile: String, title: String) {
        let band = app.buttons["sun.scoreBand"].firstMatch
        band.waitToAppear(15)
        for _ in 0..<8 where !band.isHittable { app.swipeDown() }
        band.tap()
        app.otherElements["season.inlineDetail"].waitToAppear()
        let options = app.buttons["Season options"].firstMatch
        reveal(options, in: app)
        if app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", tile)).count == 0 {
            options.tap()
        }
        let tileButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", tile)).firstMatch
        reveal(tileButton, in: app)
        tileButton.tap()
        app.navigationBars[title].waitToAppear()
    }

    private func closeManager(_ app: XCUIApplication, title: String) {
        app.navigationBars[title].buttons["Done"].tap()
        app.navigationBars[title].waitToVanish()
        // Back to the home: fold the season detail away.
        let minimize = app.descendants(matching: .any)["season.minimize"].firstMatch
        if minimize.exists {
            reveal(minimize, in: app)
            minimize.tap()
            app.otherElements["season.inlineDetail"].waitToVanish()
        }
    }

    private func menuAction(_ app: XCUIApplication, for name: String, _ action: String) {
        let menu = app.buttons["Options for \(name)"].firstMatch
        reveal(menu, in: app)
        menu.tap()
        app.buttons[action].firstMatch.waitToAppear().tap()
    }

    private func stepper(_ app: XCUIApplication, containing label: String, _ direction: String, times: Int = 1) {
        let s = app.steppers.matching(NSPredicate(format: "label CONTAINS[c] %@", label)).firstMatch
        // A form builds its rows lazily: scroll down until the stepper exists.
        for _ in 0..<6 where !s.waitForExistence(timeout: 1) {
            app.swipeUp(velocity: .slow)
        }
        reveal(s, in: app)
        for _ in 0..<times { s.buttons[direction].tap() }
    }

    // MARK: REQ-328

    func testAwardToasts() {
        let app = XCUIApplication.harness("scoring")
        app.launch()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        let booster = toast(app, "award.booster"), train = toast(app, "award.train")

        // One fitness completion: the booster isn't met, no toast.
        complete(app, "Lift")
        XCTAssertFalse(booster.waitForExistence(timeout: 2), "1 of 2 pays nothing")

        // The second meets the threshold: the toast names the booster and its bonus.
        complete(app, "Run")
        XCTAssertTrue(toast(app, "award.booster", saying: ["Strong week", "+12"]).waitForExistence(timeout: 3),
                      "the booster award shows, naming the booster and its bonus")
        booster.waitToVanish(8)

        // A third completion in the same week pays nothing more and shows nothing.
        complete(app, "Swim")
        XCTAssertFalse(booster.waitForExistence(timeout: 3), "once per period")

        // A habit train: the first step alone pays nothing…
        complete(app, "Glass of water")
        XCTAssertFalse(train.waitForExistence(timeout: 2))
        // …the last task step does, and the toast names the train.
        complete(app, "Stretch")
        XCTAssertTrue(toast(app, "award.train", saying: ["Morning train", "+9"]).waitForExistence(timeout: 3),
                      "the train award shows, naming the train and its bonus")
        train.waitToVanish(8)

        // 5 + 5 + 5 + 2 + 3, + 12 + 9.
        XCTAssertEqual(todayScore(app), 41)

        // Shown once: a relaunch doesn't replay either award.
        app.relaunchKeepingState()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        XCTAssertFalse(toast(app, "award.booster").waitForExistence(timeout: 3))
        XCTAssertFalse(toast(app, "award.train").exists)
        XCTAssertEqual(todayScore(app), 41)
    }

    // MARK: REQ-329

    func testManagers() {
        let app = XCUIApplication.harness("scoring")
        app.launch()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)

        // Booster: create a task booster on Swim, once a week.
        openManager(app, tile: "Boosters", title: "Boosters")
        app.buttons["Add a booster"].firstMatch.tap()
        app.navigationBars["Add booster"].waitToAppear()
        let name = app.textViews.matching(NSPredicate(format: "placeholderValue == %@", "e.g. Gym habit")).firstMatch
        let nameField = name.exists ? name : app.textFields["e.g. Gym habit"].firstMatch
        nameField.tap()
        nameField.typeText("Swim club")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Task")).firstMatch.tap()
        app.buttons["Swim"].firstMatch.waitToAppear().tap()
        stepper(app, containing: "Times required", "Decrement", times: 2)
        app.navigationBars["Add booster"].buttons["Save"].tap()
        app.navigationBars["Add booster"].waitToVanish()
        XCTAssertTrue(app.staticTexts["Swim club"].waitForExistence(timeout: 5))
        // Edit: raise its bonus from 10 to 11.
        menuAction(app, for: "Swim club", "Edit")
        app.navigationBars["Edit booster"].waitToAppear()
        stepper(app, containing: "Bonus points", "Increment")
        app.navigationBars["Edit booster"].buttons["Save"].tap()
        app.navigationBars["Edit booster"].waitToVanish()
        XCTAssertTrue(app.staticTexts["+11 pts"].waitForExistence(timeout: 5))
        closeManager(app, title: "Boosters")

        // Behavior to reduce: every time, then edited to cost 6.
        openManager(app, tile: "Reduce", title: "Behaviors to reduce")
        app.buttons["Add a behavior"].firstMatch.tap()
        app.navigationBars["Add behavior"].waitToAppear()
        let bName = app.textViews.matching(NSPredicate(format: "placeholderValue == %@", "e.g. doomscroll past midnight")).firstMatch
        let bField = bName.exists ? bName : app.textFields["e.g. doomscroll past midnight"].firstMatch
        bField.tap()
        bField.typeText("Late snacks")
        app.navigationBars["Add behavior"].buttons["Save"].tap()
        app.navigationBars["Add behavior"].waitToVanish()
        XCTAssertTrue(app.staticTexts["Late snacks"].waitForExistence(timeout: 5))
        menuAction(app, for: "Late snacks", "Edit")
        app.navigationBars["Edit behavior"].waitToAppear()
        stepper(app, containing: "pts", "Increment")
        app.navigationBars["Edit behavior"].buttons["Save"].tap()
        app.navigationBars["Edit behavior"].waitToVanish()
        closeManager(app, title: "Behaviors to reduce")

        // Habit train: one task step (Lift), then edited to a 7 bonus.
        openManager(app, tile: "Trains", title: "Habit trains")
        app.buttons["New train"].firstMatch.tap()
        app.navigationBars["New train"].waitToAppear()
        let tName = app.textViews.matching(NSPredicate(format: "placeholderValue == %@", "e.g. Morning train")).firstMatch
        let tField = tName.exists ? tName : app.textFields["e.g. Morning train"].firstMatch
        tField.tap()
        tField.typeText("Gym train")
        let addStep = app.buttons["Add task step"].firstMatch
        reveal(addStep, in: app)
        addStep.tap()
        app.navigationBars["Add a task"].waitToAppear()
        let liftChoices = app.staticTexts.matching(NSPredicate(format: "label == %@", "Lift"))
        let liftChoice = (0..<liftChoices.count).map { liftChoices.element(boundBy: $0) }.last { $0.isHittable }
        XCTAssertNotNil(liftChoice, "Lift is offered as a step")
        liftChoice?.tap()
        if !app.navigationBars["Add a task"].waitForNonExistence(timeout: 4) {
            let lines = app.debugDescription.split(separator: "\n").filter { $0.contains("Button") || $0.contains("Cell") }
                .map { String($0.trimmingCharacters(in: .whitespaces).prefix(120)) }
            XCTFail("DIAG " + lines.suffix(30).joined(separator: " || "))
        }
        app.navigationBars["Add a task"].waitToVanish()
        app.navigationBars["New train"].buttons["Save"].tap()
        app.navigationBars["New train"].waitToVanish()
        XCTAssertTrue(app.staticTexts["Gym train"].waitForExistence(timeout: 5))
        menuAction(app, for: "Gym train", "Edit")
        app.navigationBars["Edit train"].waitToAppear()
        stepper(app, containing: "Bonus points", "Decrement", times: 3)
        app.navigationBars["Edit train"].buttons["Save"].tap()
        app.navigationBars["Edit train"].waitToVanish()
        closeManager(app, title: "Habit trains")

        // Every change survived a relaunch.
        app.relaunchKeepingState()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        let swimClub = entry(app, "boosters", "Swim club")
        XCTAssertEqual(swimClub?["threshold"] as? Int, 1)
        XCTAssertEqual(swimClub?["bonus"] as? Int, 11)
        XCTAssertEqual(entry(app, "avoidance", "Late snacks")?["points"] as? Int, 6)
        XCTAssertEqual(entry(app, "trains", "Gym train")?["bonus"] as? Int, 7)
        XCTAssertEqual(entry(app, "trains", "Gym train")?["steps"] as? Int, 1)

        // …and each scores by its rule.
        let start = todayScore(app)
        complete(app, "Swim")
        XCTAssertTrue(toast(app, "award.booster", saying: ["Swim club"]).waitForExistence(timeout: 3))
        XCTAssertEqual(todayScore(app), start + 5 + 11, "Swim plus the once-a-week booster")
        complete(app, "Lift")
        XCTAssertTrue(toast(app, "award.train", saying: ["Gym train"]).waitForExistence(timeout: 3))
        // Lift + the train's 7 + "Strong week" (Swim and Lift are two fitness completions).
        XCTAssertEqual(todayScore(app), start + 5 + 11 + 5 + 7 + 12)
        let afterTasks = todayScore(app)

        openManager(app, tile: "Reduce", title: "Behaviors to reduce")
        app.buttons["Log occurrence"].firstMatch.tap()
        closeManager(app, title: "Behaviors to reduce")
        XCTAssertEqual(todayScore(app), afterTasks - 6, "every time costs its value")

        // Delete each one; the deletions persist too.
        openManager(app, tile: "Boosters", title: "Boosters")
        menuAction(app, for: "Swim club", "Delete")
        XCTAssertTrue(app.staticTexts["Swim club"].waitForNonExistence(timeout: 5))
        closeManager(app, title: "Boosters")
        openManager(app, tile: "Reduce", title: "Behaviors to reduce")
        menuAction(app, for: "Late snacks", "Delete")
        XCTAssertTrue(app.staticTexts["Late snacks"].waitForNonExistence(timeout: 5))
        closeManager(app, title: "Behaviors to reduce")
        openManager(app, tile: "Trains", title: "Habit trains")
        menuAction(app, for: "Gym train", "Delete")
        XCTAssertTrue(app.staticTexts["Gym train"].waitForNonExistence(timeout: 5))
        closeManager(app, title: "Habit trains")

        app.relaunchKeepingState()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        XCTAssertNil(entry(app, "boosters", "Swim club"))
        XCTAssertNil(entry(app, "avoidance", "Late snacks"))
        XCTAssertNil(entry(app, "trains", "Gym train"))
        XCTAssertNotNil(entry(app, "boosters", "Strong week"), "the others are untouched")
        // Deleting takes each one's points with it: only the tasks and "Strong week" remain.
        XCTAssertEqual(todayScore(app), start + 5 + 5 + 12)
    }
}
