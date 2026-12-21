//
//  HarnessUITests.swift
//  FrisFocusUITests
//
//  REQ-374: UI tests run against a deterministic stub backend.
//

import XCTest

final class HarnessUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// The "home" scenario starts signed in, on a live season, with the
    /// stub server answering — so Home shows the seeded season and the
    /// signed-in profile control, without onboarding or sign-in.
    @MainActor
    func testStubbedSignedInLaunch() throws {
        let app = XCUIApplication.harness("home")
        app.launch()
        // Signed in: the profile control exists on the bottom pill.
        app.buttons["Profile"].waitToAppear(20)
        // The seeded local season is the one on Home.
        XCTAssertTrue(app.anyElement(containing: "Album Season").waitForExistence(timeout: 10),
                      "the seeded season should be on Home")
        // No onboarding cover.
        XCTAssertFalse(app.anyElement(containing: "lit by what you do").exists)
    }
}
