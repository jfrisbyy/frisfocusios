//
//  TourUITests.swift
//  FrisFocusUITests
//
//  REQ-321: the mechanics tour (VISION §4) offers Next and "Do it for me"
//  once the person has not acted for the step's delay; "Do it for me"
//  performs the step on the real UI and the tour advances.
//
//  The tour is started the way anyone can restart it: Help → "Replay the
//  guided tour". `home` has today's plan already pinned, so the replay
//  starts at the check-off step.
//

import XCTest

final class TourUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func title(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.staticTexts[text]
    }

    @MainActor
    func testNextAndDoItForMe() throws {
        let app = XCUIApplication.harness("home")
        app.launch()
        let band = app.buttons["sun.scoreBand"].firstMatch
        band.waitToAppear(25)
        XCTAssertEqual(band.value as? String, "32 of 50 points today")

        // Help → Replay the guided tour.
        app.buttons["nav.profile"].tap()
        app.buttons["quickcard.tile.help"].waitToAppear().tap()
        let replay = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Replay the guided tour'")).firstMatch
        for _ in 0..<8 where !(replay.exists && replay.isHittable) { app.swipeUp() }
        replay.tap()

        // Step: check off. Nothing but Skip at first.
        let checkOff = title(app, "Tap the circle to check it off.")
        checkOff.waitToAppear(10)
        let next = app.buttons["tour.next"]
        let doIt = app.buttons["tour.doItForMe"]
        XCTAssertFalse(next.exists, "no Next before the pause")
        XCTAssertFalse(doIt.exists, "no Do it for me before the pause")
        XCTAssertTrue(app.buttons["Skip tour"].exists, "Skip is always there")

        // After the step's delay, both appear.
        XCTAssertTrue(doIt.waitForExistence(timeout: 12), "Do it for me appears after a pause")
        XCTAssertTrue(next.exists, "Next appears with it")

        // Do it for me checks a real task off: the sun's score moves, and
        // the tour moves on to the swipe lesson.
        doIt.tap()
        let scored = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != '32 of 50 points today'"), object: band)
        XCTAssertEqual(XCTWaiter().wait(for: [scored], timeout: 8), .completed, "the check really happened: \(band.value ?? "")")
        let swipe = title(app, "Swipe a finished task to capture it.")
        XCTAssertTrue(swipe.waitForExistence(timeout: 8), "the tour advanced after doing the step")
        checkOff.waitToVanish(3)

        // Next skips past a step without doing it.
        XCTAssertFalse(next.exists, "the fallback resets on each step")
        XCTAssertTrue(next.waitForExistence(timeout: 12))
        XCTAssertTrue(doIt.exists)
        next.tap()
        let rhythm = title(app, "Some things repeat. Give one a rhythm.")
        let quantity = title(app, "Some tasks track an amount.")
        let either = app.staticTexts.matching(NSPredicate(format: "label == %@ OR label == %@",
                                                          "Some things repeat. Give one a rhythm.",
                                                          "Some tasks track an amount.")).firstMatch
        XCTAssertTrue(either.waitForExistence(timeout: 8), "Next advanced past the swipe step")
        swipe.waitToVanish(3)
        if quantity.exists {
            // The plan holds an amount task: Do it for me logs an amount.
            XCTAssertTrue(doIt.waitForExistence(timeout: 12))
            doIt.tap()
        }
        XCTAssertTrue(rhythm.waitForExistence(timeout: 8), "on to the rhythm step")

        // Do it for me on the rhythm step gives a real task a daily rhythm
        // and moves on to the agenda.
        XCTAssertTrue(doIt.waitForExistence(timeout: 12))
        doIt.tap()
        XCTAssertTrue(title(app, "Shape the day in blocks.").waitForExistence(timeout: 8),
                      "the rhythm was set and the tour advanced")

        // Do it for me on the agenda step opens the real agenda.
        XCTAssertTrue(doIt.waitForExistence(timeout: 12))
        doIt.tap()
        XCTAssertTrue(app.navigationBars["Agenda"].waitForExistence(timeout: 8), "the real agenda opened")
    }
}
