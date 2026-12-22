//
//  SettingsUITests.swift
//  FrisFocusUITests
//
//  VISION §14a: Account & settings lists Edit profile, Friends, Circles,
//  Cadence (when eligible), Proofs, Language, Notifications, Why
//  FrisFocus, Blocked and muted, Privacy Policy and Terms, with Sign out
//  and Delete account below; each opens its own screen.
//

import XCTest

final class SettingsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch
    }

    /// Scrolls the hub until the row can be tapped.
    private func reveal(_ element: XCUIElement, _ app: XCUIApplication) {
        element.waitToAppear(10)
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "\(element) is reachable")
    }

    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// REQ-383
    @MainActor
    func testHubRows() throws {
        let app = XCUIApplication.harness("home", extra: ["-FFNoAnimations"])
        app.launch()
        app.buttons["Profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.account"].waitToAppear().tap()
        app.buttons["Sign out"].waitToAppear(10)

        // Rows that push a screen with its own navigation bar. Each is
        // opened, shown, and left again.
        let pushed: [(row: String, bar: String)] = [
            ("Edit profile", "Edit profile"),
            ("Friends", "Friends"),
            ("Circles", "Circles"),
            ("Cadence", "Cadence"),
            ("Language", "Language"),
            ("Notifications", "Notifications"),
            ("Blocked and muted", "Blocked and muted"),
            ("Privacy Policy", "Privacy Policy"),
            ("Terms of Use", "Terms of Use"),
        ]
        for (title, bar) in pushed {
            let r = row(app, title)
            reveal(r, app)
            r.tap()
            XCTAssertTrue(app.navigationBars[bar].waitForExistence(timeout: 10), "\(title) opens its screen")
            back(app)
            row(app, title).waitToAppear(10)
        }

        // Proofs is its own inbox, over the hub.
        let proofs = row(app, "Proofs")
        reveal(proofs, app)
        proofs.tap()
        XCTAssertTrue(app.staticTexts["PRIVATELY SHARED"].waitForExistence(timeout: 10), "Proofs opens the inbox")
        app.swipeDown(velocity: .fast)
        app.staticTexts["PRIVATELY SHARED"].waitToVanish(10)

        // Why FrisFocus replays the manifesto, which can be skipped.
        let why = row(app, "Why FrisFocus")
        reveal(why, app)
        why.tap()
        let skip = app.buttons["Skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10), "Why FrisFocus opens the manifesto")
        skip.tap()
        skip.waitToVanish(10)

        // Delete account asks first, and cancelling keeps everything.
        let delete = app.buttons["Delete account"]
        reveal(delete, app)
        delete.tap()
        let alert = app.alerts["Delete your account?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Delete account asks for confirmation")
        alert.buttons["Cancel"].tap()
        alert.waitToVanish()

        // Sign out returns to the welcome screen.
        let signOut = app.buttons["Sign out"]
        reveal(signOut, app)
        signOut.tap()
        app.anyElement(containing: "lit by what you do").waitToAppear(20)
    }
}
