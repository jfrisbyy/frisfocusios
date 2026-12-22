//
//  ModerationUITests.swift
//  FrisFocusUITests
//
//  VISION §23: the Blocked and muted page lists both kinds of people with
//  Unblock / Unmute, and says "No one blocked or muted" when it has none.
//  Runs on the `moderation` scenario (Bo is blocked, Ola is muted; both
//  rows are on the stub server, and a relaunch re-reads them) and the plain `home` scenario (neither).
//

import XCTest

final class ModerationUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    static let bo = "00000000-0000-4000-8000-0000000000b8"
    static let ola = "00000000-0000-4000-8000-0000000000a3"

    /// Home → profile → Account & settings → Blocked and muted.
    private func openPage(_ app: XCUIApplication) {
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.account"].waitToAppear().tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Blocked and muted'")).firstMatch
        var swipes = 0
        while !(row.exists && row.isHittable) && swipes < 8 {
            app.swipeUp()
            swipes += 1
        }
        row.waitToAppear().tap()
        app.navigationBars["Blocked and muted"].waitToAppear(10)
    }

    // MARK: REQ-248

    @MainActor
    func testBlockedMutedPage() throws {
        // Someone blocked and someone muted: both lists, each with its undo.
        let app = XCUIApplication.harness("moderation")
        app.launch()
        openPage(app)

        XCTAssertTrue(app.staticTexts["Blocked"].waitForExistence(timeout: 10), "the Blocked list is titled")
        XCTAssertTrue(app.staticTexts["Muted"].exists, "the Muted list is titled")
        XCTAssertTrue(app.staticTexts["Bo Banks"].exists, "the blocked person is listed")
        XCTAssertTrue(app.staticTexts["Ola Bello"].exists, "the muted person is listed")
        XCTAssertTrue(app.buttons["Unblock"].exists)
        XCTAssertTrue(app.buttons["Unmute"].exists)
        XCTAssertFalse(app.staticTexts["No one blocked or muted"].exists, "the empty line is only for an empty page")

        // Unblock lifts only the block. A relaunch reads the server again,
        // so the page after it is what the server now holds.
        app.buttons["Unblock"].tap()
        app.staticTexts["Bo Banks"].waitToVanish()
        XCTAssertTrue(app.staticTexts["Ola Bello"].exists, "the mute stays")
        XCTAssertFalse(app.buttons["Unblock"].exists)
        app.relaunchKeepingState()
        openPage(app)
        XCTAssertTrue(app.staticTexts["Ola Bello"].waitForExistence(timeout: 10), "Ola is still muted on the server")
        XCTAssertFalse(app.staticTexts["Bo Banks"].exists, "the block is gone on the server")
        XCTAssertFalse(app.staticTexts["Blocked"].exists, "no blocked list is left")

        // Unmute lifts the mute, and now the page is empty, then stays so.
        app.buttons["Unmute"].tap()
        XCTAssertTrue(app.staticTexts["No one blocked or muted"].waitForExistence(timeout: 10), "an empty page says so")
        XCTAssertFalse(app.buttons["Unmute"].exists)
        app.relaunchKeepingState()
        openPage(app)
        XCTAssertTrue(app.staticTexts["No one blocked or muted"].waitForExistence(timeout: 10), "the mute is gone on the server")
        XCTAssertFalse(app.staticTexts["Ola Bello"].exists)
    }

    @MainActor
    func testBlockedMutedPageEmpty() throws {
        let app = XCUIApplication.harness("home")
        app.launch()
        openPage(app)
        XCTAssertTrue(app.staticTexts["No one blocked or muted"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Blocked"].exists)
        XCTAssertFalse(app.staticTexts["Muted"].exists)
    }
}
