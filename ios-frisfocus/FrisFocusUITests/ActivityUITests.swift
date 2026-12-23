//
//  ActivityUITests.swift
//  FrisFocusUITests
//
//  REQ-322: new likes, comments or cheers show as "N new for you" on Home;
//  it opens Recent activity, and once viewed it is gone.
//
//  `activity` = social, plus my story with likes from Maya and Jun and a
//  comment from Ola, and a cheer from Maya: four new.
//
//  REQ-243: rows open the story, or say it expired; with nothing, "Quiet for
//  now". `activityExpired` = a live story Maya liked, a story from 30 hours
//  ago Ola liked, and a cheer from Maya.
//

import XCTest

final class ActivityUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testActivityGlance() throws {
        let app = XCUIApplication.harness("activity")
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)

        let glance = app.buttons["home.activityGlance"]
        let counted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH '4 new for you.'"), object: glance)
        XCTAssertEqual(XCTWaiter().wait(for: [counted], timeout: 20), .completed,
                       "four new things: \(glance.exists ? glance.label : "no glance")")

        // It opens Recent activity, with each of them in it.
        glance.tap()
        app.navigationBars["Recent activity"].waitToAppear()
        for who in ["Maya Reyes", "Jun Park", "Ola Bello"] {
            XCTAssertTrue(app.anyElement(containing: who).waitForExistence(timeout: 5), "\(who)'s activity is listed")
        }
        XCTAssertTrue(app.anyElement(containing: "Keep going!").exists, "the cheer is listed")

        // Back on Home the count is gone.
        app.navigationBars["Recent activity"].buttons["Done"].tap()
        app.navigationBars["Recent activity"].waitToVanish()
        let quiet = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Recent activity. Tap to view.'"), object: glance)
        XCTAssertEqual(XCTWaiter().wait(for: [quiet], timeout: 8), .completed, "after viewing: \(glance.label)")

        // And stays gone.
        app.relaunchKeepingState()
        app.buttons["nav.home"].waitToAppear(25)
        Thread.sleep(forTimeInterval: 4)   // let the social sync land again
        XCTAssertEqual(glance.label, "Recent activity. Tap to view.", "seen stays seen")
    }

    // MARK: REQ-243

    @MainActor
    func testRecentActivity() throws {
        let app = XCUIApplication.harness("activityExpired")
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)
        let glance = app.buttons["home.activityGlance"]
        glance.waitToAppear(20)
        let counted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH '3 new for you.'"), object: glance)
        XCTAssertEqual(XCTWaiter().wait(for: [counted], timeout: 20), .completed, "glance: \(glance.label)")
        glance.tap()
        app.navigationBars["Recent activity"].waitToAppear()

        // A like on a story that has expired says so, and goes nowhere.
        let expired = app.buttons["Ola Bello liked your story"]
        XCTAssertTrue(expired.waitForExistence(timeout: 8), "Ola's like is listed")
        XCTAssertEqual(expired.value as? String, "story expired")
        XCTAssertFalse(expired.isEnabled, "an expired story does not open")

        // A like on a live story opens that story.
        let live = app.buttons["Maya Reyes liked your story"]
        XCTAssertTrue(live.waitForExistence(timeout: 8), "Maya's like is listed")
        XCTAssertNotEqual(live.value as? String, "story expired")
        XCTAssertTrue(live.isEnabled)
        live.tap()
        let close = app.buttons["Close story"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "the story opens")
        XCTAssertTrue(app.anyElement(containing: "First light on the hill").waitForExistence(timeout: 8) ||
                      app.anyElement(containing: "Later, part").exists, "it is my story that plays")
        close.tap()
        close.waitToVanish(10)

        // A cheer row opens the cheers.
        if !app.navigationBars["Recent activity"].exists { glance.tap(); app.navigationBars["Recent activity"].waitToAppear() }
        app.buttons["Maya Reyes cheered you on"].waitToAppear(8).tap()
        XCTAssertTrue(app.staticTexts["Every word that found you"].waitForExistence(timeout: 8), "the cheers open")
        XCTAssertTrue(app.anyElement(containing: "Keep going!").exists)
        app.terminate()

        // With nothing on you yet: "Quiet for now".
        let quiet = XCUIApplication.harness("social")
        quiet.launch()
        quiet.buttons["nav.home"].waitToAppear(25)
        quiet.buttons["home.activityGlance"].waitToAppear(20).tap()
        quiet.navigationBars["Recent activity"].waitToAppear()
        XCTAssertTrue(quiet.staticTexts["Quiet for now"].waitForExistence(timeout: 8), "nothing yet reads Quiet for now")
    }
}
