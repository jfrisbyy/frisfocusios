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
}
