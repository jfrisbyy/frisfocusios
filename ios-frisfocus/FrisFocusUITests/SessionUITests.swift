//
//  SessionUITests.swift
//  FrisFocusUITests
//

import XCTest

final class SessionUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// REQ-006: a refresh the auth server rejects signs the person out and
    /// Home says so, with a way straight back in.
    @MainActor
    func testRejectedRefreshShowsExpiredBanner() throws {
        let app = XCUIApplication.harness("expiredSession")
        app.launch()

        app.staticTexts["You've been signed out"].waitToAppear(20)
        XCTAssertTrue(app.staticTexts["Your days are safe on this phone. Sign back in so they keep syncing and friends stay in reach."].exists)
        XCTAssertTrue(app.buttons["Sign in with Apple"].exists, "inline Apple button")
        XCTAssertTrue(app.buttons["Google"].exists, "inline Google button")
        // Signed out: the local season is still on Home.
        XCTAssertTrue(app.anyElement(containing: "Album Season").exists)

        // The rejected tokens are gone: a relaunch opens signed out on the
        // same days rather than retrying a dead session.
        app.relaunchKeepingState()
        XCTAssertTrue(app.anyElement(containing: "Album Season").waitForExistence(timeout: 20))
    }
}
