//
//  TaskUITests.swift
//  FrisFocusUITests
//
//  REQ-069: the task sheet creates a task with title, area, value,
//  scoring shape, minutes, schedule and window; it lands in the season
//  library with those values, and edits survive a relaunch.
//
//  The sheet is reached from the season's "New task" tile (the same
//  NewTaskFormView the capture flow uses).
//

import XCTest

final class TaskUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private let title = "Evening walk"

    private func openSeason(_ app: XCUIApplication) -> XCUIElement {
        let band = app.buttons["sun.scoreBand"].firstMatch
        band.waitToAppear(15)
        band.tap()
        return app.otherElements["season.inlineDetail"].waitToAppear()
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        // The season detail builds as it scrolls: look, then scroll.
        for _ in 0..<15 where !(element.waitForExistence(timeout: 1) && element.isHittable
                                && element.frame.maxY < app.frame.height * 0.75) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -220)))
        }
        XCTAssertTrue(element.isHittable, "\(element) can be reached")
    }

    /// The task's card in the season library.
    private func libraryCard(_ detail: XCUIElement) -> XCUIElement {
        detail.buttons.matching(NSPredicate(format: "label == %@ OR label == %@",
                                            "Complete \(title)", "Mark \(title) incomplete")).firstMatch
    }

    private func openEditor(_ app: XCUIApplication) {
        let detail = openSeason(app)
        let card = libraryCard(detail)
        reveal(card, in: app)
        card.press(forDuration: 1.0)
        app.buttons["Edit task"].waitToAppear().tap()
        app.navigationBars["Edit Task"].waitToAppear()
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func formReveal(_ el: XCUIElement, in app: XCUIApplication) {
        el.waitToAppear()
        for _ in 0..<8 where !el.isHittable { app.swipeUp() }
    }

    private func increment(_ app: XCUIApplication, _ id: String, times: Int) {
        let stepper = element(app, id)
        formReveal(stepper, in: app)
        let plus = stepper.buttons["Increment"].exists ? stepper.buttons["Increment"] : stepper.buttons.element(boundBy: 1)
        for _ in 0..<times { plus.tap() }
    }

    func testCreateEditTask() {
        let app = XCUIApplication.harness("plan")
        app.launch()

        // Create.
        _ = openSeason(app)
        let options = app.buttons["Season options"].firstMatch
        reveal(options, in: app)
        options.tap()
        let newTask = app.buttons["New task"].firstMatch
        reveal(newTask, in: app)
        newTask.tap()
        app.navigationBars["New Task"].waitToAppear()

        let field = element(app, "taskForm.title")
        field.tap()
        field.typeText(title)
        element(app, "taskForm.area.health").tap()
        XCTAssertTrue(element(app, "taskForm.shape.flat").isSelected, "flat by default")
        increment(app, "taskForm.value", times: 3)
        XCTAssertEqual(element(app, "taskForm.value").value as? String, "8 pts")
        increment(app, "taskForm.minutes", times: 6)
        XCTAssertEqual(element(app, "taskForm.minutes").value as? String, "30 min")
        let everyDay = element(app, "schedule.mode.everyDay")
        formReveal(everyDay, in: app)
        everyDay.tap()
        let window = app.switches["schedule.timeWindow"].firstMatch
        formReveal(window, in: app)
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(window.value as? String, "1", "time window on")
        app.buttons["taskForm.save"].tap()
        app.navigationBars["New Task"].waitToVanish()

        // In the season library, and (daily) on today's plan.
        let detail = app.otherElements["season.inlineDetail"]
        let card = libraryCard(detail)
        reveal(card, in: app)

        // The editor shows every value it was saved with.
        card.press(forDuration: 1.0)
        app.buttons["Edit task"].waitToAppear().tap()
        app.navigationBars["Edit Task"].waitToAppear()
        XCTAssertEqual(element(app, "taskForm.title").value as? String, title)
        XCTAssertTrue(element(app, "taskForm.area.health").isSelected)
        XCTAssertEqual(element(app, "taskForm.value").value as? String, "8 pts")
        XCTAssertEqual(element(app, "taskForm.minutes").value as? String, "30 min")
        XCTAssertTrue(element(app, "schedule.mode.everyDay").isSelected)
        XCTAssertEqual(app.switches["schedule.timeWindow"].firstMatch.value as? String, "1")

        // Edit: tiered, five more minutes, one date.
        element(app, "taskForm.shape.tiered").tap()
        increment(app, "taskForm.minutes", times: 1)
        XCTAssertEqual(element(app, "taskForm.minutes").value as? String, "35 min")
        let oneDate = element(app, "schedule.mode.oneDate")
        formReveal(oneDate, in: app)
        oneDate.tap()
        element(app, "schedule.oneDate").waitToAppear()
        app.buttons["taskForm.save"].tap()
        app.navigationBars["Edit Task"].waitToVanish()

        // Edits persist across a relaunch.
        app.relaunchKeepingState()
        openEditor(app)
        XCTAssertEqual(element(app, "taskForm.title").value as? String, title)
        XCTAssertTrue(element(app, "taskForm.area.health").isSelected)
        XCTAssertTrue(element(app, "taskForm.shape.tiered").isSelected, "shape kept")
        XCTAssertFalse(element(app, "taskForm.shape.flat").isSelected)
        XCTAssertEqual(element(app, "taskForm.minutes").value as? String, "35 min")
        XCTAssertTrue(element(app, "schedule.mode.oneDate").isSelected, "schedule kept")
        XCTAssertEqual(app.switches["schedule.timeWindow"].firstMatch.value as? String, "1", "window kept")
    }
}
