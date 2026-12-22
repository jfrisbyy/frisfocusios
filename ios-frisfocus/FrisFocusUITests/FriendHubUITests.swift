//
//  FriendHubUITests.swift
//  FrisFocusUITests
//
//  VISION §13 friend profile hub: their day at the tier THEY chose for me,
//  areas, shared circles and pacts, mutual friends, and the actions (Cheer,
//  send proof, thread, propose pact, stories); then the menu (What {name}
//  sees, Mute, Report, Block, Remove friend). On the `friends` scenario:
//  Maya shares Full and is in Morning Pages and a pact with me, Jun shares
//  Quiet, Ola never chose (Open).
//

import XCTest

final class FriendHubUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    let maya = "00000000-0000-4000-8000-0000000000a1"
    let jun = "00000000-0000-4000-8000-0000000000a2"

    func openHub(_ app: XCUIApplication, _ name: String) {
        app.buttons["nav.friends"].waitToAppear(25).tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name),")).firstMatch
        row.waitToAppear(15).tap()
        app.buttons["Back to Friends"].waitToAppear(10)
    }

    func closeHub(_ app: XCUIApplication) {
        app.buttons["Back to Friends"].tap()
        app.buttons["Back to Friends"].waitToVanish()
    }

    func scrollTo(_ app: XCUIApplication, _ element: XCUIElement, max: Int = 8) {
        var n = 0
        while !(element.exists && element.isHittable) && n < max { app.swipeUp(); n += 1 }
    }

    func server(_ app: XCUIApplication) -> [String: [String]] {
        let value = app.descendants(matching: .any)["harness.server"].firstMatch.value as? String ?? "{}"
        return (try? JSONSerialization.jsonObject(with: Data(value.utf8))) as? [String: [String]] ?? [:]
    }

    func waitForServer(_ app: XCUIApplication, _ key: String, contains id: String, _ expected: Bool = true) -> Bool {
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            if (server(app)[key] ?? []).contains(where: { $0.hasPrefix(id) }) == expected { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return false
    }

    // MARK: REQ-164 — the hub

    @MainActor
    func testHub() throws {
        let app = XCUIApplication.harness("friends")
        app.launch()

        // Maya shares Full: her real day, by name, with its area.
        openHub(app, "Maya Reyes")
        XCTAssertTrue(app.anyElement(containing: "Write three pages").waitForExistence(timeout: 10), "Full shows the real day")
        XCTAssertTrue(app.anyElement(containing: "1 in common").waitForExistence(timeout: 10), "mutual friends (Jun)")
        let pointsRow = app.descendants(matching: .any)["Maya Reyes's points are private"]
        scrollTo(app, pointsRow)
        XCTAssertTrue(pointsRow.exists, "the points-private row")
        let circle = app.anyElement(containing: "Morning Pages")
        scrollTo(app, circle)
        XCTAssertTrue(circle.exists, "the shared circle")
        XCTAssertTrue(app.anyElement(containing: "Ten-minute stretch").exists, "the shared pact")

        // Propose pact.
        let makePact = app.buttons["Make a pact with Maya Reyes"]
        scrollTo(app, makePact)
        makePact.tap()
        XCTAssertTrue(app.staticTexts["PROPOSE A PACT"].waitForExistence(timeout: 8), "propose a pact opens")
        app.buttons["Cancel"].firstMatch.tap()
        app.staticTexts["PROPOSE A PACT"].waitToVanish()

        // Cheer: a real cheer reaches the server.
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        let cheer = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Cheer'")).firstMatch
        scrollTo(app, cheer)
        cheer.tap()
        XCTAssertTrue(app.staticTexts["SEND A CHEER"].waitForExistence(timeout: 8))
        app.typeText("Proud of you")
        app.buttons["Send cheer to Maya Reyes"].tap()
        XCTAssertTrue(waitForServer(app, "cheered", contains: maya), "the cheer was sent: \(server(app))")

        // Send proof opens the camera aimed at Maya.
        let proof = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Send a proof'")).firstMatch
        scrollTo(app, proof)
        proof.tap()
        let closeCapture = app.buttons["Close capture"].waitToAppear(10)
        closeCapture.tap()
        closeCapture.waitToVanish()

        // Thread.
        app.swipeDown(); app.swipeDown()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Message Maya Reyes'")).firstMatch.waitToAppear().tap()
        let closeThread = app.buttons["Close"].firstMatch.waitToAppear(10)
        XCTAssertTrue(app.anyElement(containing: "Maya").exists)
        closeThread.tap()

        // Stories: her story plays from the ring.
        app.buttons["Maya Reyes, new story"].waitToAppear(10).tap()
        XCTAssertTrue(app.anyElement(containing: "Studio, first light").waitForExistence(timeout: 10), "her story plays")
        app.buttons["Close story"].firstMatch.tap()
        closeHub(app)

        // Jun shares Quiet: the season and a line, nothing about the day.
        app.buttons["nav.home"].firstMatch.tap()
        openHub(app, "Jun Park")
        XCTAssertTrue(app.anyElement(containing: "Jun Park shares a little with you").waitForExistence(timeout: 10))
        XCTAssertTrue(app.anyElement(containing: "Marathon").exists, "Quiet still shows the season")
        XCTAssertFalse(app.anyElement(containing: "Run a sub-four").exists, "Quiet hides the intention")
        XCTAssertFalse(app.descendants(matching: .any)["Jun Park's points are private"].exists)
        closeHub(app)

        // Ola never chose: Open — the day's shape and areas, never task names.
        app.buttons["nav.home"].firstMatch.tap()
        openHub(app, "Ola Bello")
        let olaPoints = app.descendants(matching: .any)["Ola Bello's points are private"]
        scrollTo(app, olaPoints)
        XCTAssertTrue(olaPoints.exists, "Open shows the day's shape")
        XCTAssertFalse(app.anyElement(containing: "Write three pages").exists, "Open names no tasks")
        XCTAssertFalse(app.anyElement(containing: "shares a little").exists)
    }

    // MARK: REQ-165 — the hub menu

    func menu(_ app: XCUIApplication) {
        app.buttons["More options"].firstMatch.waitToAppear().tap()
    }

    @MainActor
    func testMenuActions() throws {
        let app = XCUIApplication.harness("friends")
        app.launch()
        openHub(app, "Maya Reyes")

        // What Maya sees: my dial for her, saved to the server.
        menu(app)
        app.buttons["What Maya Reyes sees"].waitToAppear().tap()
        XCTAssertTrue(app.staticTexts["What Maya Reyes sees"].waitForExistence(timeout: 8))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Shares a little'")).firstMatch.tap()
        XCTAssertTrue(waitForServer(app, "tiers", contains: "\(maya):quiet"), "Quiet saved: \(server(app))")
        app.buttons["Back to Maya Reyes"].tap()

        // Mute (after a confirm), and the menu then offers Unmute.
        menu(app)
        app.buttons["Mute Maya Reyes"].waitToAppear().tap()
        app.buttons.matching(NSPredicate(format: "label == 'Mute'")).firstMatch.waitToAppear().tap()
        XCTAssertTrue(waitForServer(app, "muted", contains: maya), "muted on the server")
        menu(app)
        XCTAssertTrue(app.buttons["Unmute Maya Reyes"].waitForExistence(timeout: 5), "the menu offers Unmute")
        app.buttons["Report Maya Reyes"].tap()

        // Report.
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Harassment'")).firstMatch.waitToAppear().tap()
        app.buttons["Submit report"].tap()
        XCTAssertTrue(waitForServer(app, "reported", contains: maya), "the report was filed")

        // Remove friend, after a confirm: the hub closes and Maya is no friend.
        menu(app)
        app.buttons["Remove friend"].waitToAppear().tap()
        XCTAssertTrue(app.staticTexts["Unfriend Maya Reyes?"].waitForExistence(timeout: 5), "removing asks first")
        XCTAssertTrue((server(app)["friends"] ?? []).contains(maya), "nothing happens before confirming")
        app.buttons["Unfriend"].tap()
        app.buttons["Back to Friends"].waitToVanish()
        XCTAssertTrue(app.buttons["nav.home"].firstMatch.waitForExistence(timeout: 5))

        // Block Jun, after a confirm.
        app.buttons["nav.home"].firstMatch.tap()
        openHub(app, "Jun Park")
        menu(app)
        app.buttons["Block Jun Park"].waitToAppear().tap()
        XCTAssertTrue(app.staticTexts["Block Jun Park?"].waitForExistence(timeout: 5), "blocking asks first")
        app.buttons.matching(NSPredicate(format: "label == 'Block'")).firstMatch.tap()
        app.buttons["Back to Friends"].waitToVanish()
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Jun Park,'")).firstMatch
            .waitForExistence(timeout: 5), "Jun leaves the people list")
        // The server: Maya unfriended, Jun blocked.
        openHub(app, "Ola Bello")
        XCTAssertTrue(waitForServer(app, "friends", contains: maya, false), "Maya is no longer a friend")
        XCTAssertTrue(waitForServer(app, "blocked", contains: jun), "Jun is blocked")
    }
}
