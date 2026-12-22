//
//  DiscoverUITests.swift
//  FrisFocusUITests
//
//  VISION §13 discovery: the Discover screen's sections, the "People you
//  may know" card and the Discover profile preview. Scenarios live in
//  Harness/Scenarios+Friends.swift: Sky shares two of my friends, Lee
//  one; Theo and Nia are new; Bo is blocked and Tess is a test account
//  (neither may ever appear); Ren is near me when Near you is on.
//

import XCTest

final class DiscoverUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func openFriends(_ app: XCUIApplication) {
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.tile.friends"].waitToAppear().tap()
        app.navigationBars["Friends"].waitToAppear(10)
    }

    func openDiscover(_ app: XCUIApplication) {
        openFriends(app)
        let seeAll = app.buttons["See all suggestions"]
        var swipes = 0
        while !(seeAll.exists && seeAll.isHittable) && swipes < 6 { app.swipeUp(); swipes += 1 }
        seeAll.tap()
        app.navigationBars["Discover people"].waitToAppear(10)
    }

    func row(_ app: XCUIApplication, _ name: String) -> XCUIElement { app.buttons["Open \(name)'s profile"] }

    func scrollTo(_ app: XCUIApplication, _ element: XCUIElement) {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < 6 { app.swipeUp(); swipes += 1 }
    }

    func assertNeverShown(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for hidden in ["Bo Banks", "Tess Tester"] {
            XCTAssertFalse(app.anyElement(containing: hidden).exists, "\(hidden) must never appear", file: file, line: line)
        }
    }

    // MARK: REQ-161 — Discover sections

    @MainActor
    func testDiscoverSections() throws {
        var app = XCUIApplication.harness("friends")
        app.launch()
        openDiscover(app)

        // Friends of friends, most in common first.
        XCTAssertTrue(app.staticTexts["FRIENDS OF FRIENDS"].waitForExistence(timeout: 10))
        let sky = row(app, "Sky Moss").waitToAppear()
        let lee = row(app, "Lee Ford").waitToAppear()
        XCTAssertLessThan(sky.frame.minY, lee.frame.minY, "Sky (2 in common) ranks above Lee (1)")
        XCTAssertTrue(app.anyElement(containing: "2 mutual").exists && app.anyElement(containing: "1 mutual").exists)
        // Opt-in Near you, off by default.
        XCTAssertTrue(app.staticTexts["People near you"].exists, "the Near you opt-in card")
        XCTAssertTrue(app.buttons["Turn on Near you"].exists)
        XCTAssertFalse(app.staticTexts["NEAR YOU"].exists, "no Near you section until it's on")
        // Newest members.
        let newest = app.staticTexts["NEW TO FRISFOCUS"]
        scrollTo(app, newest)
        XCTAssertTrue(newest.exists, "the newest members section")
        XCTAssertTrue(row(app, "Nia Cole").exists || { scrollTo(app, row(app, "Nia Cole")); return row(app, "Nia Cole").exists }(),
                      "Nia, the newest member, is suggested")
        XCTAssertFalse(row(app, "Pia Moreno").exists, "someone with a pending request isn't suggested")
        XCTAssertFalse(row(app, "Maya Reyes").exists, "friends aren't suggested")
        assertNeverShown(app)

        // Live search.
        app.swipeDown(); app.swipeDown()
        let field = app.textFields["discover.search"].waitToAppear()
        field.tap()
        field.typeText("Theo")
        XCTAssertTrue(app.buttons["Add Theo Lane"].waitForExistence(timeout: 10), "search answers as you type")
        XCTAssertFalse(app.staticTexts["FRIENDS OF FRIENDS"].exists, "search replaces the sections")
        app.buttons["Clear search"].tap()
        XCTAssertTrue(app.staticTexts["FRIENDS OF FRIENDS"].waitForExistence(timeout: 5))
        app.terminate()

        // Near you on: people in my coarse area, named by the area.
        app = XCUIApplication.harness("friendsNearYou")
        app.launch()
        openDiscover(app)
        XCTAssertTrue(app.staticTexts["NEAR YOU"].waitForExistence(timeout: 10), "the Near you section")
        XCTAssertTrue(app.staticTexts["Near Anchorage"].exists, "named by the coarse area")
        XCTAssertTrue(row(app, "Ren Okafor").exists, "Ren, one cell over, is near")
        XCTAssertTrue(app.buttons["Turn off Near you"].exists)
        app.terminate()

        // Nobody left to suggest.
        app = XCUIApplication.harness("discoverEmpty")
        app.launch()
        openDiscover(app)
        XCTAssertTrue(app.staticTexts["No one new right now"].waitForExistence(timeout: 10), "empty says so calmly")
        XCTAssertFalse(app.staticTexts["FRIENDS OF FRIENDS"].exists)
        XCTAssertFalse(app.staticTexts["NEW TO FRISFOCUS"].exists)
    }

    // MARK: REQ-351 — People you may know

    @MainActor
    func testPeopleYouMayKnow() throws {
        var app = XCUIApplication.harness("pymk")
        app.launch()
        app.buttons["nav.friends"].waitToAppear(25).tap()
        XCTAssertTrue(app.staticTexts["PEOPLE YOU MAY KNOW"].waitForExistence(timeout: 15), "the card shows")
        let addTheo = app.buttons["Add Theo Lane"].waitToAppear()
        XCTAssertTrue(app.buttons["Add Nia Cole"].exists, "Nia has Add")
        XCTAssertTrue(app.buttons["Dismiss Nia Cole"].exists, "each person can be dismissed")
        assertNeverShown(app)

        // Add sends a request: the row turns Pending.
        addTheo.tap()
        XCTAssertTrue(app.staticTexts["Pending"].waitForExistence(timeout: 10), "Add sends the request")

        // Dismiss: Nia leaves the card, and stays gone after a relaunch.
        app.buttons["Dismiss Nia Cole"].tap()
        XCTAssertTrue(app.buttons["Add Nia Cole"].waitForNonExistence(timeout: 5), "dismissed")
        app.relaunchKeepingState()
        app.buttons["nav.friends"].waitToAppear(25).tap()
        XCTAssertTrue(app.staticTexts["PEOPLE YOU MAY KNOW"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Add Sky Moss"].waitForExistence(timeout: 10), "the card still suggests others")
        XCTAssertFalse(app.buttons["Add Nia Cole"].exists, "a dismissed person doesn't come back")
        app.terminate()

        // Only blocked and test accounts to suggest: no card at all.
        app = XCUIApplication.harness("pymkNone")
        app.launch()
        app.buttons["nav.friends"].waitToAppear(25).tap()
        XCTAssertTrue(app.staticTexts["It's just you so far."].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["PEOPLE YOU MAY KNOW"].waitForExistence(timeout: 5), "with no one, the card is hidden")
        assertNeverShown(app)
    }

    // MARK: REQ-352 — Discover profile preview

    @MainActor
    func testProfilePreview() throws {
        let app = XCUIApplication.harness("friends")
        app.launch()
        openDiscover(app)
        row(app, "Sky Moss").waitToAppear(10).tap()

        // Header with the current season, the name, what we share, and Add.
        XCTAssertTrue(app.staticTexts["CURRENTLY IN"].waitForExistence(timeout: 10), "the header")
        XCTAssertTrue(app.staticTexts["Garden"].waitForExistence(timeout: 10), "their current season")
        XCTAssertTrue(app.staticTexts["DAY 12 OF 60"].exists, "and its day")
        XCTAssertTrue(app.staticTexts["Sky Moss"].exists)
        XCTAssertTrue(app.staticTexts["2 in common"].exists, "N in common")
        XCTAssertFalse(app.anyElement(containing: "Grow our food").exists, "a stranger's intention stays private")

        let add = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add friend'")).firstMatch
        add.waitToAppear().tap()
        XCTAssertTrue(app.anyElement(containing: "Request sent").waitForExistence(timeout: 10), "Add sends a request")
        app.buttons["Close"].firstMatch.tap()
        // The row underneath agrees.
        XCTAssertTrue(app.staticTexts["Pending"].waitForExistence(timeout: 10))
    }
}
