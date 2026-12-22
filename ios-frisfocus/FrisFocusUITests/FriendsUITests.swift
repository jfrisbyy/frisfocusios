//
//  FriendsUITests.swift
//  FrisFocusUITests
//
//  VISION §13 Friends: add by @username / name / email, the invite link
//  and QR, the add-friend sheet's states, contacts, requests and the
//  friend row menu. Runs on the `friends` scenarios (Harness/
//  Scenarios+Friends.swift): Maya, Jun and Ola are friends, Pia asked me,
//  I asked Quinn, Theo is a stranger, Bo is blocked, Tess is a test account.
//

import CoreImage
import XCTest

final class FriendsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    static let theo = "00000000-0000-4000-8000-0000000000b2"
    static let pia = "00000000-0000-4000-8000-0000000000b3"
    static let quinn = "00000000-0000-4000-8000-0000000000b4"
    static let maya = "00000000-0000-4000-8000-0000000000a1"
    static let me = "00000000-0000-4000-8000-000000000001"

    // MARK: Helpers

    /// Friends, from the profile quick card.
    func openFriends(_ app: XCUIApplication) {
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.tile.friends"].waitToAppear().tap()
        app.navigationBars["Friends"].waitToAppear(10)
    }

    /// Replace whatever is in the search field with `text`.
    func search(_ app: XCUIApplication, _ text: String) {
        let field = app.textFields["friends.search"].waitToAppear()
        field.tap()
        if let current = field.value as? String, !current.isEmpty, current != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
        }
        field.typeText(text)
    }

    func noOneFound(_ app: XCUIApplication) -> XCUIElement { app.anyElement(containing: "No one found") }

    /// The Add on a search result (Discover rows on the same page say Add too).
    func searchAdd(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons.matching(identifier: "friends.searchResult.add")
            .matching(NSPredicate(format: "label == %@", "Add \(name)")).firstMatch
    }

    /// Scroll the page until `element` is hittable.
    func reveal(_ app: XCUIApplication, _ element: XCUIElement, maxSwipes: Int = 6) {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
    }

    // MARK: REQ-155 — find and add by @username, name or email

    @MainActor
    func testSearchAdd() throws {
        let app = XCUIApplication.harness("friends")
        app.launch()
        openFriends(app)

        // @username.
        search(app, "@theo")
        let addTheo = searchAdd(app, "Theo Lane").waitToAppear(10)
        XCTAssertTrue(app.staticTexts["Theo Lane"].exists, "the match shows by name")

        // Add sends the request: Theo moves to Sent, with a cancel.
        addTheo.tap()
        XCTAssertTrue(app.buttons["Cancel the request to Theo Lane"].waitForExistence(timeout: 10),
                      "the request shows under Sent")
        XCTAssertFalse(searchAdd(app, "Theo Lane").exists, "no second Add once the request is out")

        // Name.
        search(app, "Sky")
        XCTAssertTrue(searchAdd(app, "Sky Moss").waitForExistence(timeout: 10), "a name search finds Sky with Add")

        // Exact email.
        search(app, "nia@harness.test")
        XCTAssertTrue(searchAdd(app, "Nia Cole").waitForExistence(timeout: 10), "an email search finds Nia with Add")

        // Nobody: the calm empty line. Blocked and test accounts count as nobody.
        search(app, "zzqx")
        XCTAssertTrue(noOneFound(app).waitForExistence(timeout: 10), "no match says No one found…")
        search(app, "Bo Banks")
        XCTAssertTrue(noOneFound(app).waitForExistence(timeout: 10), "a blocked person is not found")
        search(app, "Tess")
        XCTAssertTrue(noOneFound(app).waitForExistence(timeout: 10), "a test account is not found")
    }

    // MARK: REQ-156 — invite link and QR

    /// The invite id an invite URL carries, if it is one.
    func invitee(_ text: String?) -> String? {
        guard let text, let url = URL(string: text), url.path.hasSuffix("/functions/v1/invite") else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "u" }?.value
    }

    func pasteboard(_ app: XCUIApplication) -> String? { app.descendants(matching: .any)["harness.pasteboard"].value as? String }

    func waitForPasteboard(_ app: XCUIApplication, toCarry id: String, timeout: TimeInterval = 8) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if invitee(pasteboard(app)) == id { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return false
    }

    @MainActor
    func testInviteLinkAndQR() throws {
        let app = XCUIApplication.harness("friends")
        app.launch()
        openFriends(app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Invite friends'")).firstMatch.waitToAppear().tap()
        app.navigationBars["Invite friends"].waitToAppear()

        // The QR code decodes to my invite link.
        let qr = app.images["invite.qr"].waitToAppear(10)
        let image = try XCTUnwrap(CIImage(image: qr.screenshot().image))
        let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                                options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let decoded = detector.features(in: image).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
        XCTAssertEqual(decoded.count, 1, "one readable QR code")
        XCTAssertEqual(invitee(decoded.first), Self.me, "the QR carries my id: \(decoded)")

        // Share: the system share sheet gets the same link (copied from it
        // here). A reset launch starts with an empty pasteboard.
        XCTAssertNil(invitee(pasteboard(app)), "the pasteboard starts empty")
        app.buttons["Share invite link"].tap()
        let sheetCopy = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Copy'")).firstMatch
        XCTAssertTrue(sheetCopy.waitForExistence(timeout: 15), "the share sheet opens")
        sheetCopy.tap()
        XCTAssertTrue(waitForPasteboard(app, toCarry: Self.me), "the shared link carries my id: \(pasteboard(app) ?? "nil")")

        // Copy link, from an empty pasteboard again.
        app.terminate()
        app.launch()
        openFriends(app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Invite friends'")).firstMatch.waitToAppear().tap()
        app.navigationBars["Invite friends"].waitToAppear()
        XCTAssertNil(invitee(pasteboard(app)), "the pasteboard is empty again")
        app.buttons["Copy link"].waitToAppear().tap()
        XCTAssertTrue(app.buttons["Link copied"].waitForExistence(timeout: 3), "Copy link confirms")
        XCTAssertTrue(waitForPasteboard(app, toCarry: Self.me), "the copied link carries my id")
    }

    // MARK: REQ-158 — the add-friend sheet's states

    func openLink(_ app: XCUIApplication, _ id: String) {
        app.open(URL(string: "frisfocus://add-friend?u=\(id)")!)
        app.staticTexts["FRIEND INVITE"].waitToAppear(10)
    }

    func closeSheet(_ app: XCUIApplication) {
        app.buttons["Close"].firstMatch.tap()
        app.staticTexts["FRIEND INVITE"].waitToVanish()
    }

    func control(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    func addFriendButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add friend'")).firstMatch
    }

    @MainActor
    func testAddFriendSheetStates() throws {
        let app = XCUIApplication.harness("friends")
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)

        // A stranger: Add → Request sent, which can be cancelled → Add again.
        openLink(app, Self.theo)
        XCTAssertEqual(app.staticTexts["addFriend.name"].waitToAppear(10).label, "Theo Lane")
        addFriendButton(app).waitToAppear(10).tap()
        XCTAssertTrue(control(app, "Request sent").waitForExistence(timeout: 10), "Add turns into Request sent")
        app.buttons["Cancel the friend request"].waitToAppear().tap()
        XCTAssertTrue(addFriendButton(app).waitForExistence(timeout: 10), "a cancelled request offers Add again")
        closeSheet(app)

        // Someone I already asked: Request sent, from the server's state.
        openLink(app, Self.quinn)
        XCTAssertEqual(app.staticTexts["addFriend.name"].waitToAppear(10).label, "Quinn Hale")
        XCTAssertTrue(control(app, "Request sent").waitForExistence(timeout: 10), "an outgoing request shows Request sent")
        XCTAssertTrue(app.buttons["Cancel the friend request"].exists)
        closeSheet(app)

        // Someone who asked me: Accept → Already friends.
        openLink(app, Self.pia)
        XCTAssertEqual(app.staticTexts["addFriend.name"].waitToAppear(10).label, "Pia Moreno")
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Accept request'")).firstMatch.waitToAppear(10).tap()
        XCTAssertTrue(control(app, "Already friends").waitForExistence(timeout: 10), "accepting makes us friends")
        closeSheet(app)

        // A friend: Already friends.
        openLink(app, Self.maya)
        XCTAssertEqual(app.staticTexts["addFriend.name"].waitToAppear(10).label, "Maya Reyes")
        XCTAssertTrue(control(app, "Already friends").waitForExistence(timeout: 10))
        XCTAssertFalse(addFriendButton(app).exists)
        closeSheet(app)

        // Nobody by that id.
        openLink(app, "00000000-0000-4000-8000-00000000dead")
        XCTAssertTrue(app.staticTexts["We couldn't find that person"].waitForExistence(timeout: 10))
        closeSheet(app)
    }

    // MARK: REQ-160 — contacts states

    func openContacts(_ app: XCUIApplication) {
        openFriends(app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Invite friends'")).firstMatch.waitToAppear().tap()
        app.navigationBars["Invite friends"].waitToAppear()
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Find friends from contacts'")).firstMatch
        reveal(app, entry)
        entry.tap()
        app.navigationBars["Friends from contacts"].waitToAppear()
    }

    @MainActor
    func testContactsStates() throws {
        // Denied: the calm explainer with a way to Settings.
        var app = XCUIApplication.harness("friends", extra: ["-FFContacts", "denied"])
        app.launch()
        openContacts(app)
        XCTAssertTrue(app.staticTexts["Contacts access is off"].waitForExistence(timeout: 10))
        app.buttons["Open Settings"].tap()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10), "Open Settings opens Settings")
        settings.terminate()
        app.terminate()

        // Allowed, but no one to show.
        app = XCUIApplication.harness("friends", extra: ["-FFContacts", "empty"])
        app.launch()
        openContacts(app)
        XCTAssertTrue(app.staticTexts["No matches yet"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["ON FRISFOCUS"].exists)
        app.terminate()

        // Matches: Theo (by email) and Nia (by phone) are here; Ana can be invited.
        app = XCUIApplication.harness("friends", extra: ["-FFContacts", "some"])
        app.launch()
        openContacts(app)
        XCTAssertTrue(app.staticTexts["ON FRISFOCUS"].waitForExistence(timeout: 10), "the On FrisFocus section")
        let addTheo = app.buttons["Add Theo Lane"].waitToAppear()
        XCTAssertTrue(app.buttons["Add Nia Cole"].exists, "a phone match is on FrisFocus too")
        XCTAssertTrue(app.staticTexts["INVITE"].exists, "the Invite section")
        XCTAssertFalse(app.buttons["Invite Theo Lane"].exists, "a match is not also an invite")
        addTheo.tap()
        XCTAssertTrue(app.staticTexts["Pending"].waitForExistence(timeout: 10), "Add sends a request")

        // Invite opens a text pre-filled with my link.
        app.buttons["Invite Ana Gray"].tap()
        let opened = app.descendants(matching: .any)["harness.openedURLs"]
        let texted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS 'sms:5550101234'"), object: opened)
        XCTAssertEqual(XCTWaiter().wait(for: [texted], timeout: 5), .completed, "Invite opens Messages: \(opened.value ?? "")")
        let sms = (opened.value as? String ?? "").removingPercentEncoding ?? ""
        XCTAssertTrue(sms.contains("/functions/v1/invite?u=\(Self.me)"), "the text carries my invite link: \(sms)")
    }

    // MARK: REQ-163 — friend requests

    func banner(_ app: XCUIApplication, _ message: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", message)).firstMatch
    }

    @MainActor
    func testRequests() throws {
        // Others act on the server while the app runs (Lee asks at 25 s,
        // Quinn accepts at 45 s); the app catches up as on a realtime change.
        let app = XCUIApplication.harness("friends", extra: [
            "-FFServerEvent", "leeAsks@25", "-FFServerEvent", "quinnAccepts@45",
        ])
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)
        // The notification prime card shares the top of Home; set it aside.
        let noThanks = app.buttons["No thanks"]
        if noThanks.waitForExistence(timeout: 12) {
            noThanks.tap()
            noThanks.waitToVanish()
        }

        // A request arrives: the Home banner says so.
        XCTAssertTrue(banner(app, "Lee Ford sent you a friend request").waitForExistence(timeout: 30),
                      "the Home banner announces a new request")
        // Quinn accepts mine: the banner says we're friends.
        XCTAssertTrue(banner(app, "You and Quinn Hale are now friends").waitForExistence(timeout: 30),
                      "the Home banner announces an acceptance")

        openFriends(app)
        // Incoming: Pia and Lee. Accept Pia, decline Lee.
        let acceptPia = app.buttons["Accept Pia Moreno"].waitToAppear(10)
        XCTAssertTrue(app.buttons["Decline Lee Ford"].exists, "Lee's request is listed")
        acceptPia.tap()
        XCTAssertTrue(app.buttons["Accept Pia Moreno"].waitForNonExistence(timeout: 10), "Pia leaves the requests")
        app.buttons["Decline Lee Ford"].tap()
        XCTAssertTrue(app.buttons["Decline Lee Ford"].waitForNonExistence(timeout: 10), "Lee leaves the requests")
        // Quinn accepted, so nothing is waiting under Sent.
        XCTAssertFalse(app.buttons["Cancel the request to Quinn Hale"].exists)

        // Sent: ask Theo, then cancel.
        search(app, "@theo")
        searchAdd(app, "Theo Lane").waitToAppear(10).tap()
        let cancelTheo = app.buttons["Cancel the request to Theo Lane"].waitToAppear(10)
        cancelTheo.tap()
        XCTAssertTrue(cancelTheo.waitForNonExistence(timeout: 10), "a cancelled request leaves Sent")

        // After a relaunch, from the server: Pia and Quinn are friends, Lee
        // and Theo are neither friends nor pending.
        app.launchArguments.removeAll { $0 == "-FFServerEvent" || $0.contains("@") }
        app.relaunchKeepingState()
        openFriends(app)
        for name in ["Pia Moreno", "Quinn Hale"] {
            let row = app.buttons["More for \(name)"]
            reveal(app, row)
            XCTAssertTrue(row.exists, "\(name) is a friend")
        }
        XCTAssertFalse(app.buttons["Accept Lee Ford"].exists, "a declined request stays declined")
        XCTAssertFalse(app.buttons["More for Lee Ford"].exists)
        XCTAssertFalse(app.buttons["Cancel the request to Theo Lane"].exists, "a cancelled request stays gone")
    }

    // MARK: REQ-353 — the friend row menu

    func server(_ app: XCUIApplication) -> [String: [String]] {
        let value = app.descendants(matching: .any)["harness.server"].value as? String ?? "{}"
        return (try? JSONSerialization.jsonObject(with: Data(value.utf8))) as? [String: [String]] ?? [:]
    }

    func waitForServer(_ app: XCUIApplication, _ key: String, contains id: String, _ expected: Bool = true) -> Bool {
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            if (server(app)[key] ?? []).contains(id) == expected { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return false
    }

    /// The confirming button of a confirmation dialog (drawn as a popover).
    func confirm(_ app: XCUIApplication, _ title: String) {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch.waitToAppear().tap()
    }

    func openRowMenu(_ app: XCUIApplication, _ name: String) {
        let more = app.buttons["More for \(name)"]
        reveal(app, more)
        more.tap()
    }

    @MainActor
    func testRowMenu() throws {
        let app = XCUIApplication.harness("friends")
        app.launch()
        openFriends(app)
        let ola = "00000000-0000-4000-8000-0000000000a3"
        let jun = "00000000-0000-4000-8000-0000000000a2"

        // Report: the report sheet files a report about Ola.
        openRowMenu(app, "Ola Bello")
        app.buttons["Report"].waitToAppear().tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Spam'")).firstMatch.waitToAppear(5).tap()
        app.buttons["Submit report"].tap()
        XCTAssertTrue(waitForServer(app, "reported", contains: ola), "the report was filed: \(server(app))")
        XCTAssertTrue(app.buttons["More for Ola Bello"].waitForExistence(timeout: 5), "reporting keeps the friendship")

        // Remove friend asks first; nothing changes until it's confirmed.
        openRowMenu(app, "Jun Park")
        app.buttons["Remove friend"].waitToAppear().tap()
        XCTAssertTrue(app.staticTexts["Remove Jun Park?"].waitForExistence(timeout: 5), "removing asks first")
        XCTAssertTrue((server(app)["friends"] ?? []).contains(jun), "nothing happens before confirming")
        confirm(app, "Remove friend")
        XCTAssertTrue(app.buttons["More for Jun Park"].waitForNonExistence(timeout: 10), "Jun leaves the list")
        XCTAssertTrue(waitForServer(app, "friends", contains: jun, false), "the friendship is gone on the server")

        // Block asks first, then blocks and unfriends Maya.
        openRowMenu(app, "Maya Reyes")
        app.buttons["Block"].waitToAppear().tap()
        XCTAssertTrue(app.staticTexts["Block Maya Reyes?"].waitForExistence(timeout: 5), "blocking asks first")
        XCTAssertFalse((server(app)["blocked"] ?? []).contains(Self.maya), "nothing happens before confirming")
        confirm(app, "Block")
        XCTAssertTrue(app.buttons["More for Maya Reyes"].waitForNonExistence(timeout: 10), "Maya leaves the list")
        XCTAssertTrue(waitForServer(app, "blocked", contains: Self.maya), "Maya is blocked on the server")
        XCTAssertTrue(waitForServer(app, "friends", contains: Self.maya, false), "and no longer a friend")
    }
}
