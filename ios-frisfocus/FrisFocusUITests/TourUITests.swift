//
//  TourUITests.swift
//  FrisFocusUITests
//
//  The mechanics tour (VISION §2.10, §4): seven steps on the real Home,
//  started once after onboarding, never blocking touches, Skip always
//  there, and replayable from Help; Next and "Do it for me" after a pause.
//

import XCTest

final class TourUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // Step titles, in order (quantity joins only for amount tasks).
    private let pinTitle = "today starts empty"
    private let checkTitle = "Tap the circle to check it off."
    private let swipeTitle = "Swipe a finished task to capture it."
    private let quantityTitle = "Some tasks track an amount."
    private let rhythmTitle = "Some things repeat. Give one a rhythm."
    private let agendaTitle = "Shape the day in blocks."
    private let sunsetTitle = "Tomorrow the sun starts new."

    private var allTitles: [String] { [pinTitle, checkTitle, swipeTitle, quantityTitle, rhythmTitle, agendaTitle, sunsetTitle] }

    /// Which step is on screen, if any.
    private func currentStep(_ app: XCUIApplication) -> String? {
        allTitles.first { app.anyElement(containing: $0).exists }
    }

    private func waitForStep(_ app: XCUIApplication, _ title: String, timeout: TimeInterval = 10,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.anyElement(containing: title).waitForExistence(timeout: timeout),
                      "the tour should be on \"\(title)\", it shows \(currentStep(app) ?? "nothing")", file: file, line: line)
        XCTAssertTrue(app.skipTour.exists, "Skip tour on \"\(title)\"", file: file, line: line)
        XCTAssertTrue(app.skipTour.isHittable, "Skip tour is reachable on \"\(title)\"", file: file, line: line)
    }

    /// The tap-through fallback ("Next" / "Do it for me") shows after a short idle.
    private func fallback(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let button = app.buttons[label]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no \(label) fallback on \(currentStep(app) ?? "nothing")")
        return button
    }

    /// Nothing of the tour on screen for a few seconds.
    private func assertNoTour(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(app.skipTour.waitForExistence(timeout: 4), "the tour started again", file: file, line: line)
        XCTAssertNil(currentStep(app), "a tour step is showing", file: file, line: line)
    }

    // MARK: REQ-034

    @MainActor
    func testTourRunsOnce() throws {
        let app = XCUIApplication.harness("tourFirstRun", extra: ["-FFNoAnimations"])
        app.launch()
        app.buildQuickSeasonToHome()

        // The tour starts on its own: the board has a card, today is empty.
        waitForStep(app, pinTitle, timeout: 15)

        // "Do it for me" pins the card for real; the tour follows the plan.
        fallback(app, "Do it for me").tap()
        waitForStep(app, checkTitle)

        // The scrim passes touches through: the real check circle under it
        // takes the tap, and the tour moves on because the task is done.
        let check = app.buttons["Complete Water"]
        XCTAssertTrue(check.waitForExistence(timeout: 5), "the pinned task is on today's plan")
        XCTAssertTrue(check.isHittable, "the tour blocks the task under it")
        check.tap()
        XCTAssertTrue(app.buttons["Mark Water incomplete"].waitForExistence(timeout: 5), "the check under the tour did not land")
        waitForStep(app, swipeTitle)

        // Skip ends it.
        app.skipTour.tap()
        app.skipTour.waitToVanish()
        XCTAssertNil(currentStep(app))

        // And it never starts again.
        app.relaunchKeepingState()
        app.element("harnessProbe").waitToAppear(25)
        assertNoTour(app)
        app.relaunchKeepingState()
        app.element("harnessProbe").waitToAppear(25)
        assertNoTour(app)
    }

    @MainActor
    func testTourReplayFromHelp() throws {
        // A person who finished the tour long ago.
        let app = XCUIApplication.harness("home", extra: ["-FFNoAnimations"])
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)
        assertNoTour(app)

        // Help → Replay the guided tour.
        app.buttons["nav.profile"].tap()
        app.buttons["quickcard.tile.help"].waitToAppear().tap()
        app.staticTexts["How FrisFocus moves"].waitToAppear(8)
        app.button(containing: "Replay the guided tour").waitToAppear().tap()

        // Walk every step to the end; Skip is there on each one.
        var seen: [String] = []
        for _ in 0..<8 {
            guard app.skipTour.waitForExistence(timeout: 10), let step = currentStep(app) else { break }
            XCTAssertTrue(app.skipTour.isHittable, "Skip tour is reachable on \"\(step)\"")
            if seen.last != step { seen.append(step) }
            if step == sunsetTitle {
                app.buttons["Done"].firstMatch.tap()
                break
            }
            let label = step == pinTitle ? "Do it for me" : "Next"
            fallback(app, label).tap()
            // Wait for the step to change before reading it again.
            let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                                  object: app.anyElement(containing: step))
            _ = XCTWaiter().wait(for: [moved], timeout: 5)
        }
        for title in [checkTitle, swipeTitle, rhythmTitle, agendaTitle, sunsetTitle] {
            XCTAssertTrue(seen.contains(title), "the replay skipped \"\(title)\"; it showed \(seen)")
        }
        XCTAssertEqual(seen.last, sunsetTitle, "the tour ends on the sunset")
        app.skipTour.waitToVanish()
        XCTAssertNil(currentStep(app), "Done should end the tour")

        // Finished again: a relaunch doesn't bring it back.
        app.relaunchKeepingState()
        app.buttons["nav.home"].waitToAppear(25)
        assertNoTour(app)
    }

    // MARK: REQ-321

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
