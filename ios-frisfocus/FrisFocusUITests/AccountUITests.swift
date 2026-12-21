//
//  AccountUITests.swift
//  FrisFocusUITests
//
//  Sign out, a second account on the same phone, and delete account.
//

import XCTest

final class AccountUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// The welcome screen's title ("Your day,\nlit by what you do.").
    private func welcome(_ app: XCUIApplication) -> XCUIElement { app.anyElement(containing: "lit by what you do") }

    /// Home → avatar → quick card → Account & settings.
    private func openAccountSettings(_ app: XCUIApplication) {
        app.buttons["Profile"].firstMatch.waitToAppear(20).tap()
        app.anyElement(containing: "Account & settings").waitToAppear().tap()
        app.buttons["Sign out"].waitToAppear()
    }

    private func signOut(_ app: XCUIApplication) {
        openAccountSettings(app)
        app.buttons["Sign out"].tap()
        welcome(app).waitToAppear(20)
    }

    /// REQ-008
    @MainActor
    func testSignOutReturnsToWelcome() throws {
        let app = XCUIApplication.harness("home")
        app.launch()
        XCTAssertTrue(app.anyElement(containing: "Album Season").waitForExistence(timeout: 20))

        signOut(app)
        XCTAssertTrue(app.buttons["Get started"].exists || app.staticTexts["Get started"].exists)

        // Nothing comes back on relaunch: the season and session are gone.
        app.relaunchKeepingState()
        welcome(app).waitToAppear(20)
        XCTAssertFalse(app.anyElement(containing: "Album Season").exists)
    }

    /// REQ-009: account A signs out; account B signs in on the same phone
    /// and sees none of A's season, notes or friends.
    @MainActor
    func testSecondAccountStartsClean() throws {
        let other = "00000000-0000-4000-8000-0000000000b2"
        let app = XCUIApplication.harness("social", extra: ["-FFSignInAs", other])
        app.launch()
        XCTAssertTrue(app.anyElement(containing: "Album Season").waitForExistence(timeout: 20))

        signOut(app)

        // B signs in from the welcome screen.
        app.anyElement(containing: "Already have an account?").tap()
        if app.buttons["Continue"].waitForExistence(timeout: 3), app.staticTexts["When were you born?"].exists {
            app.buttons["Continue"].tap()
        }
        app.anyElement(containing: "Continue with Google").waitToAppear().tap()

        // B has no season and no handle yet: onboarding continues for B.
        XCTAssertTrue(app.anyElement(containing: "This is your handle.").waitForExistence(timeout: 20),
                      "B should land on Claim name")
        XCTAssertFalse(app.anyElement(containing: "Album Season").exists, "A's season must not show")
        XCTAssertFalse(app.anyElement(containing: "Maya").exists, "A's friends must not show")
        XCTAssertFalse(app.anyElement(containing: "Slept rough").exists, "A's notes must not show")

        // And not after a relaunch either.
        app.relaunchKeepingState()
        sleep(3)
        XCTAssertFalse(app.anyElement(containing: "Album Season").exists, "A's season must not come back")
        XCTAssertFalse(app.anyElement(containing: "Morning Pages").exists, "A's circle must not come back")
    }

    /// REQ-010
    @MainActor
    func testDeleteAccountFlow() throws {
        let app = XCUIApplication.harness("home")
        app.launch()
        openAccountSettings(app)

        app.buttons["Delete account"].tap()
        let alert = app.alerts["Delete your account?"].waitToAppear()
        // The confirm copy lists what is erased.
        for item in ["profile", "seasons and days", "notes", "proofs", "messages", "stories", "circles", "friends"] {
            XCTAssertTrue(alert.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", item)).count > 0,
                          "confirm copy should mention \(item)")
        }
        alert.buttons["Delete account"].tap()

        welcome(app).waitToAppear(20)
        app.relaunchKeepingState()
        welcome(app).waitToAppear(20)
        XCTAssertFalse(app.anyElement(containing: "Album Season").exists)
    }

    /// REQ-011
    @MainActor
    func testDeleteAccountPartialFailureMessage() throws {
        let app = XCUIApplication.harness("deleteFails")
        app.launch()
        openAccountSettings(app)

        app.buttons["Delete account"].tap()
        app.alerts["Delete your account?"].waitToAppear().buttons["Delete account"].tap()

        let failure = app.alerts["Account not deleted"].waitToAppear(15)
        XCTAssertTrue(failure.staticTexts["Some data couldn't be removed. Try again."].exists)
        failure.buttons["OK"].tap()

        // Still signed in, still on settings, data intact.
        XCTAssertTrue(app.buttons["Sign out"].exists)
        XCTAssertFalse(welcome(app).exists)
    }

    /// REQ-312: delete-account can't be reached — nothing is wiped and the
    /// person stays signed in.
    @MainActor
    func testDeleteAccountNetworkFailure() throws {
        let app = XCUIApplication.harness("home", extra: ["-FFFail", "delete-account"])
        app.launch()
        openAccountSettings(app)

        app.buttons["Delete account"].tap()
        app.alerts["Delete your account?"].waitToAppear().buttons["Delete account"].tap()

        let failure = app.alerts["Account not deleted"].waitToAppear(15)
        XCTAssertTrue(failure.staticTexts["Couldn't delete your account. Please try again."].exists)
        failure.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["Sign out"].exists, "still signed in")

        // Nothing local was wiped: the season is still there after a relaunch.
        app.relaunchKeepingState()
        XCTAssertTrue(app.anyElement(containing: "Album Season").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Profile"].firstMatch.exists)
        XCTAssertFalse(welcome(app).exists)
    }
}
