//
//  DeepLinkUITests.swift
//  FrisFocusUITests
//
//  VISION §4 deep links: `frisfocus://add-friend?u=` and the hosted
//  `…/functions/v1/invite?u=` open Add friend (held through sign-in,
//  self-invites ignored); `frisfocus://today` opens Home on today.
//
//  The hosted page reaches the app the way iOS delivers a universal link
//  (to the app's onOpenURL); an unsigned simulator build has no associated
//  domains, so the harness forwards it: `frisfocus://harness/open?url=…`.
//

import XCTest

final class DeepLinkUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private let me = "00000000-0000-4000-8000-000000000001"
    private let theo = "00000000-0000-4000-8000-0000000000b2"
    private let sol = "00000000-0000-4000-8000-0000000000d1"

    private func addFriendLink(_ id: String) -> URL { URL(string: "frisfocus://add-friend?u=\(id)")! }

    private func hostedLink(_ id: String) -> URL {
        let hosted = "https://pgrsrgctuclcmbhqnlqo.supabase.co/functions/v1/invite?u=\(id)"
        var c = URLComponents(string: "frisfocus://harness/open")!
        c.queryItems = [URLQueryItem(name: "url", value: hosted)]
        return c.url!
    }

    private func inviteSheet(_ app: XCUIApplication) -> XCUIElement { app.staticTexts["FRIEND INVITE"] }

    private func closeInvite(_ app: XCUIApplication) {
        app.buttons["Close"].firstMatch.tap()
        inviteSheet(app).waitToVanish()
    }

    // MARK: REQ-048

    @MainActor
    func testAddFriendLink() throws {
        let app = XCUIApplication.harness("routing")
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)

        // The custom scheme.
        app.open(addFriendLink(theo))
        inviteSheet(app).waitToAppear(10)
        let name = app.staticTexts["addFriend.name"].waitToAppear(10)
        XCTAssertEqual(name.label, "Theo Lane", "the sheet shows the person the link names")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add friend'")).firstMatch.waitForExistence(timeout: 5),
                      "with an Add control")
        closeInvite(app)

        // The hosted invite page's URL.
        app.open(hostedLink(theo))
        inviteSheet(app).waitToAppear(10)
        XCTAssertEqual(app.staticTexts["addFriend.name"].waitToAppear(10).label, "Theo Lane")
        closeInvite(app)

        // A self-invite is ignored, in either form.
        app.open(addFriendLink(me))
        app.open(hostedLink(me))
        XCTAssertFalse(inviteSheet(app).waitForExistence(timeout: 4), "a self-invite opens nothing")
        XCTAssertTrue(app.buttons["nav.home"].exists, "Home is still there")
    }

    @MainActor
    func testAddFriendLinkHeldThroughSignIn() throws {
        let app = XCUIApplication.harness("inviteSignedOut", extra: ["-FFSignInAs", sol])
        app.launch()
        app.anyElement(containing: "lit by what you do").waitToAppear(25)

        // Opened while signed out: nothing jumps in front of the welcome.
        app.open(addFriendLink(theo))
        XCTAssertFalse(inviteSheet(app).waitForExistence(timeout: 3), "held, not shown over onboarding")

        // Sign in (Sol has a synced season, so it goes straight to Home).
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Already have an account?'")).firstMatch.tap()
        app.anyElement(containing: "Continue with Google").waitToAppear().tap()

        // A new account's first lesson may take the floor first (one sheet
        // at a time); the held invite follows it.
        let gotIt = app.buttons["Got it"]
        if gotIt.waitForExistence(timeout: 10) { gotIt.tap() }

        // The held invite opens now.
        inviteSheet(app).waitToAppear(20)
        XCTAssertEqual(app.staticTexts["addFriend.name"].waitToAppear(10).label, "Theo Lane")
        closeInvite(app)
        XCTAssertTrue(app.anyElement(containing: "Album Season").waitForExistence(timeout: 5), "under it, Home")

        // Shown once: a relaunch does not bring it back.
        app.relaunchKeepingState()
        app.buttons["nav.home"].waitToAppear(25)
        XCTAssertFalse(inviteSheet(app).waitForExistence(timeout: 4), "a held invite is spent once shown")
    }

    // MARK: REQ-049

    @MainActor
    func testTodayLink() throws {
        let app = XCUIApplication.harness("routing")
        app.launch()
        let band = app.buttons["sun.scoreBand"].firstMatch
        band.waitToAppear(25)

        // From a past day.
        app.buttons["Open day picker"].firstMatch.waitToAppear().tap()
        app.datePickers.firstMatch.waitToAppear()
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date()))!
        if cal.component(.month, from: yesterday) != cal.component(.month, from: Date()) {
            app.datePickers.buttons["Previous Month"].firstMatch.tap()
            Thread.sleep(forTimeInterval: 0.6)
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMMM"
        let day = cal.component(.day, from: yesterday)
        let pattern = ".*\\b(\(f.string(from: yesterday)) \(day)|\(day) \(f.string(from: yesterday)))\\b.*"
        app.datePickers.buttons.matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch.waitToAppear().tap()
        app.staticTexts["VIEWING A PAST DAY"].waitToAppear()

        app.open(URL(string: "frisfocus://today")!)
        app.staticTexts["VIEWING A PAST DAY"].waitToVanish()
        XCTAssertEqual(band.value as? String, "32 of 50 points today", "Home shows today")

        // From a screen opened over Home (Recent activity).
        app.buttons["home.activityGlance"].tap()
        let activity = app.navigationBars["Recent activity"]
        activity.waitToAppear()
        app.open(URL(string: "frisfocus://today")!)
        XCTAssertTrue(app.buttons["nav.home"].waitForExistence(timeout: 8))
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: band)
        XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: 8), .completed, "Home is in front, on the sun")
        XCTAssertEqual(band.value as? String, "32 of 50 points today")

        // From a cold launch.
        app.terminate()
        app.open(URL(string: "frisfocus://today")!)
        band.waitToAppear(25)
        XCTAssertEqual(band.value as? String, "32 of 50 points today")
        XCTAssertFalse(app.staticTexts["VIEWING A PAST DAY"].exists)
    }
}
