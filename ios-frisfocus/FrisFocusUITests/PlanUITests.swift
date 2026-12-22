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
}
