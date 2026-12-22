//
//  PlanUITests.swift
//  FrisFocusUITests
//
//  REQ-074: the first open of a new day offers yesterday's leftovers once.
//  REQ-076: on a plan row, swipe right completes, swipe right on a done
//  row opens the proof camera, swipe left takes it off today only.
//  REQ-077: a tiered / quantity task opens a sheet that prices the amount
//  live, and confirming logs that amount.
//
//  `plan` (Scenarios+Plan.swift): daily "Stretch for ten" (5), daily
//  "Inbox to zero" (3), tiered "Sleep" (6h → 2, 8h → 4, half-hour steps)
//  and quantity "Pushups" (20 → 3, +1 per 10).
//

import XCTest

final class PlanUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Helpers

    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@",
                                         "Complete \(title)", "Mark \(title) incomplete")).firstMatch
    }

    private func isDone(_ row: XCUIElement) -> Bool { row.label.hasPrefix("Mark ") }

    /// Brings the plan row into view.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        element.waitToAppear(15)
        // Clear of the bottom pill and the home indicator, where a drag
        // belongs to the system rather than the row.
        let limit = app.frame.height * 0.7
        for _ in 0..<12 where !(element.isHittable && element.frame.maxY < limit) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -180)))
        }
        XCTAssertTrue(element.isHittable, "\(element) can be reached")
    }

    /// A real horizontal drag across the row: touch down, slide, lift.
    private func swipe(_ row: XCUIElement, right: Bool) {
        let start = row.coordinate(withNormalizedOffset: CGVector(dx: right ? 0.25 : 0.75, dy: 0.5))
        let end = start.withOffset(CGVector(dx: right ? 170 : -170, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.05)
    }

    private func waitFor(_ predicate: String, _ object: Any, timeout: TimeInterval = 5) -> Bool {
        let e = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: object)
        return XCTWaiter().wait(for: [e], timeout: timeout) == .completed
    }

    private func score(_ app: XCUIApplication) -> String {
        app.buttons["sun.scoreBand"].firstMatch.value as? String ?? ""
    }

    // MARK: REQ-074

    func testCarryForwardSheet() {
        let app = XCUIApplication.harness("carryForward")
        app.launch()

        let prompt = app.staticTexts["Bring yesterday's to-dos forward?"]
        prompt.waitToAppear(15)
        XCTAssertTrue(app.anyElement(containing: "Return the library book").exists, "yesterday's open to-do is offered")
        // Never red, never "late": the sheet just says where it came from.
        XCTAssertTrue(app.anyElement(containing: "due yesterday").exists)

        // Put it away without choosing.
        app.buttons["Not today"].tap()
        prompt.waitToVanish()

        // Reopening the same day does not ask again.
        app.relaunchKeepingState()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        XCTAssertFalse(prompt.waitForExistence(timeout: 4), "the sheet shows once a morning")
        XCTAssertFalse(row(app, "Return the library book").exists, "and the leftover did not sneak onto today")

        // A second install of the same morning, this time swiped away: still once.
        let again = XCUIApplication.harness("carryForward")
        again.launch()
        prompt.waitToAppear(15)
        again.swipeDown(velocity: .fast)
        prompt.waitToVanish()
        again.relaunchKeepingState()
        again.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        XCTAssertFalse(prompt.waitForExistence(timeout: 4), "a swipe-away counts as offered")

        // Carrying forward puts it on today.
        let third = XCUIApplication.harness("carryForward")
        third.launch()
        prompt.waitToAppear(15)
        third.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Add")).firstMatch.tap()
        prompt.waitToVanish()
        reveal(row(third, "Return the library book"), in: third)
    }

    // MARK: REQ-076

    func testRowGestures() {
        let app = XCUIApplication.harness("plan")
        app.launch()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        let scoreBefore = score(app)

        // Swipe right completes.
        let stretch = row(app, "Stretch for ten")
        reveal(stretch, in: app)
        XCTAssertFalse(isDone(stretch))
        swipe(stretch, right: true)
        XCTAssertTrue(waitFor("label BEGINSWITH 'Mark '", stretch), "swipe right completes: \(stretch.label)")
        XCTAssertNotEqual(score(app), scoreBefore, "the points landed")

        // On a done row, swipe right opens the proof camera instead.
        swipe(stretch, right: true)
        // The simulator asks for the camera the first time; decline.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = springboard.alerts.buttons
            .matching(NSPredicate(format: "identifier ENDSWITH %@", "-deny-button")).firstMatch
        for _ in 0..<3 where deny.waitForExistence(timeout: 5) {
            deny.tap()
            Thread.sleep(forTimeInterval: 0.8)
        }
        let closeCamera = app.buttons["Close capture"]
        XCTAssertTrue(closeCamera.waitForExistence(timeout: 8), "swipe right on a done row opens the proof camera")
        closeCamera.tap()
        closeCamera.waitToVanish()
        XCTAssertTrue(isDone(row(app, "Stretch for ten")), "still done, not toggled back")

        // Swipe left takes a recurring task off today only.
        let inbox = row(app, "Inbox to zero")
        reveal(inbox, in: app)
        swipe(inbox, right: false)
        inbox.waitToVanish()
        XCTAssertTrue(row(app, "Stretch for ten").exists, "only that row left")

        // Off today only: still in the season library, its daily schedule untouched.
        let band = app.buttons["sun.scoreBand"].firstMatch
        for _ in 0..<8 where !band.isHittable { app.swipeDown() }
        band.tap()
        let detail = app.otherElements["season.inlineDetail"].waitToAppear()
        XCTAssertTrue(app.anyElement(containing: "4 tasks · 3 on today").waitForExistence(timeout: 5),
                      "four in the library, three on today")
        let card = detail.buttons["Complete Inbox to zero"].firstMatch
        reveal(card, in: app)
        card.press(forDuration: 1.0)
        app.buttons["Edit task"].waitToAppear().tap()
        XCTAssertTrue(app.descendants(matching: .any)["schedule.mode.everyDay"].firstMatch.waitToAppear().isSelected,
                      "still every day, so it is back tomorrow")
    }

    // MARK: REQ-077

    func testAmountSheet() {
        let app = XCUIApplication.harness("plan")
        app.launch()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)

        // Tiered: tapping opens the sheet; points follow the dial.
        let sleep = row(app, "Sleep")
        reveal(sleep, in: app)
        sleep.tap()
        let points = app.descendants(matching: .any)["amount.points"].firstMatch
        let amount = app.descendants(matching: .any)["amount.value"].firstMatch
        points.waitToAppear()
        XCTAssertEqual(amount.value as? String, "6 hours", "starts at the first level")
        XCTAssertEqual(points.value as? String, "2")
        let plus = app.buttons["amount.plus"], minus = app.buttons["amount.minus"]
        minus.tap()
        XCTAssertEqual(amount.value as? String, "5.5 hours")
        XCTAssertEqual(points.value as? String, "0", "below the first level")
        XCTAssertTrue(app.anyElement(containing: "Below your first level").exists)
        for _ in 0..<5 { plus.tap() }
        XCTAssertEqual(amount.value as? String, "8 hours")
        XCTAssertEqual(points.value as? String, "4", "the top level")
        XCTAssertTrue(app.buttons["amount.log"].label.contains("4"))
        app.buttons["amount.log"].tap()
        points.waitToVanish()
        XCTAssertTrue(waitFor("label BEGINSWITH 'Mark '", row(app, "Sleep")), "logged")
        XCTAssertTrue(score(app).hasPrefix("4 of"), "the dialled level paid: \(score(app))")

        // Quantity: swiping right also asks for the amount rather than paying 0.
        let pushups = row(app, "Pushups")
        reveal(pushups, in: app)
        swipe(pushups, right: true)
        points.waitToAppear()
        XCTAssertEqual(amount.value as? String, "20 pushups")
        XCTAssertEqual(points.value as? String, "3", "the base at the floor")
        plus.tap(); plus.tap(); plus.tap()
        XCTAssertEqual(amount.value as? String, "50 pushups")
        XCTAssertEqual(points.value as? String, "6", "base plus three units")
        app.buttons["amount.log"].tap()
        points.waitToVanish()
        XCTAssertTrue(waitFor("label BEGINSWITH 'Mark '", row(app, "Pushups")), "logged")
        // 4 + 6 landed on today's score.
        XCTAssertTrue(score(app).hasPrefix("10 of"), "score: \(score(app))")
    }

    // MARK: REQ-079

    func testEmptyPlanCTA() {
        let app = XCUIApplication.harness("emptyPlan")
        app.launch()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)

        // Nothing pinned today: the dashed invitation stands in for the plan.
        let cta = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today's Plan is empty.")).firstMatch
        reveal(cta, in: app)
        XCTAssertTrue(cta.label.contains("Your tasks live in your season"), cta.label)
        XCTAssertTrue(app.staticTexts["Your tasks live in your season. Pin the ones you want to focus on today."].exists)
        XCTAssertFalse(row(app, "Lift — push day").exists, "nothing on the plan yet")

        // It opens the season's library, ready to pin from.
        cta.tap()
        app.navigationBars["Add to today"].waitToAppear()
        let pin = app.buttons["Pin Lift — push day to today"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 5), "the season's tasks are offered")
        XCTAssertTrue(app.buttons["Pin Ship v2 onboarding to TestFlight to today"].exists)
        pin.tap()
        XCTAssertTrue(app.buttons["Lift — push day already on today"].waitForExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        app.navigationBars["Add to today"].waitToVanish()

        // The pinned task is on today and the invitation steps aside.
        reveal(row(app, "Lift — push day"), in: app)
        XCTAssertFalse(cta.exists, "a plan with something on it needs no invitation")
    }
}
