//
//  PactsUITests.swift
//  FrisFocusUITests
//
//  VISION §18 Pacts: reaching the list from inside the app, proposing one
//  (from the list and from Start together), the friend's side of it, and
//  the symmetric detail. Scenario `pacts` (Harness/Scenarios+Pacts.swift):
//  Maya, Jun and Ola are friends; an active 10-day pact with Jun, "Morning
//  run", where I kept 1 day and Jun 2.
//

import XCTest

final class PactsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    static let me = "00000000-0000-4000-8000-000000000001"
    static let maya = "00000000-0000-4000-8000-0000000000a1"
    static let ola = "00000000-0000-4000-8000-0000000000a3"

    // MARK: Helpers

    func openFriends(_ app: XCUIApplication) {
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.tile.friends"].waitToAppear().tap()
        app.navigationBars["Friends"].waitToAppear(10)
    }

    func openPacts(_ app: XCUIApplication) {
        openFriends(app)
        app.buttons["friends.pacts"].waitToAppear().tap()
        app.staticTexts["TWO PEOPLE · ONE WINDOW"].waitToAppear()
    }

    /// The stub server's state, as the on-screen probe reports it.
    func server(_ app: XCUIApplication) -> [String: Any] {
        let probe = app.descendants(matching: .any)["harness.server"].firstMatch
        guard probe.waitForExistence(timeout: 5),
              let raw = probe.value as? String,
              let obj = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any] else { return [:] }
        return obj
    }

    func waitForServer(_ app: XCUIApplication, _ what: String, timeout: TimeInterval = 10,
                       _ ok: ([String: Any]) -> Bool) -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        var last: [String: Any] = [:]
        while Date() < deadline {
            last = server(app)
            if ok(last) { return last }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTFail("server never showed \(what): \(last)")
        return last
    }

    func strings(_ obj: [String: Any], _ key: String) -> [String] { obj[key] as? [String] ?? [] }

    /// Fill in and send ProposePactView: friend, title, a second task, a week.
    func compose(_ app: XCUIApplication, friend: String, title: String, extraTask: String) {
        app.staticTexts["PROPOSE A PACT"].waitToAppear()
        app.buttons["Propose to \(friend)"].waitToAppear().tap()
        let titleField = app.textFields["pact.title"].waitToAppear()
        titleField.tap()
        titleField.typeText(title)
        app.buttons["Add a shared task"].tap()
        let taskField = app.textFields["e.g. Write — 20 minutes"].waitToAppear()
        taskField.tap()
        taskField.typeText(extraTask)
        app.buttons["Save"].tap()
        app.staticTexts[extraTask].waitToAppear()
        app.buttons["1 week"].tap()
        XCTAssertTrue(app.buttons["1 week"].isSelected)
        XCTAssertTrue(app.staticTexts["\(friend) accepts, and you both start together."].exists)
        let send = app.buttons["Send the pact to \(friend)"]
        if !send.isHittable { app.swipeUp() }
        send.tap()
        app.staticTexts["PROPOSE A PACT"].waitToVanish()
    }

    /// Relaunch as another person on the same stub server.
    func relaunch(_ app: XCUIApplication, as who: String) {
        app.terminate()
        app.launchArguments = ["-FFHarness", "-FFScenario", "pacts", "-FFActAs", who]
        app.launch()
    }

    // MARK: REQ-213

    @MainActor
    func testPactsListReachable() throws {
        let app = XCUIApplication.harness("pacts")
        app.launch()
        openFriends(app)
        let entry = app.buttons["friends.pacts"].waitToAppear()
        XCTAssertTrue(entry.isHittable, "the entry is visible on Friends")
        XCTAssertEqual(entry.label, "Your pacts")
        entry.tap()

        XCTAssertTrue(app.staticTexts["Pacts"].waitForExistence(timeout: 8), "the Pacts list opens")
        XCTAssertTrue(app.buttons["Pact: Morning run"].waitForExistence(timeout: 10), "my pact with Jun is listed")
        XCTAssertTrue(app.buttons["pacts.propose"].exists)

        // And it closes, back to Friends.
        app.buttons["pacts.close"].tap()
        app.navigationBars["Friends"].waitToAppear()
        XCTAssertFalse(app.staticTexts["TWO PEOPLE · ONE WINDOW"].exists)
        XCTAssertTrue(app.buttons["friends.pacts"].exists)
    }

    // MARK: REQ-209

    @MainActor
    func testPropose() throws {
        let app = XCUIApplication.harness("pacts")
        app.launch()
        openPacts(app)
        app.buttons["pacts.propose"].tap()
        compose(app, friend: "Maya Reyes", title: "Write every day", extraTask: "Read ten pages")

        // My list shows it waiting on Maya.
        XCTAssertTrue(app.buttons["Pact: Write every day"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.anyElement(containing: "PENDING · WAITING ON MAYA REYES").exists)

        // The server holds it pending, with its tasks and length, and Maya was pushed an invite.
        let s = waitForServer(app, "the pending pact and the invite") { s in
            self.strings(s, "pacts").contains("Write every day|pending|\(Self.me)|\(Self.maya)|7")
                && self.strings(s, "pushes").contains("pact_invite|\(Self.maya)|Write every day")
        }
        XCTAssertTrue(Set(strings(s, "pactTasks")).isSuperset(of: ["Write — 20 minutes", "Read ten pages"]))
        XCTAssertEqual(strings(s, "pushes").filter { $0.hasPrefix("pact_invite|") }.count, 1, "one invite, to Maya")

        // Maya's phone: the pact is waiting for her answer.
        relaunch(app, as: Self.maya)
        openPacts(app)
        let invite = app.buttons["Pact: Write every day"].waitToAppear(15)
        XCTAssertTrue(app.anyElement(containing: "INVITE FROM ROBIN HARNESS").waitForExistence(timeout: 10))
        XCTAssertTrue(app.anyElement(containing: "Tap to accept or decline.").exists)
        invite.tap()
        XCTAssertTrue(app.buttons["pact.accept"].waitForExistence(timeout: 8), "Accept")
        XCTAssertTrue(app.buttons["pact.decline"].exists, "Decline")
        XCTAssertEqual(app.buttons["pact.accept"].label, "Accept")
        XCTAssertEqual(app.buttons["pact.decline"].label, "Decline")
        XCTAssertTrue(app.staticTexts["Robin Harness proposed this pact."].exists)
    }

    // MARK: REQ-211

    @MainActor
    func testDetail() throws {
        let app = XCUIApplication.harness("pacts")
        app.launch()
        openPacts(app)
        app.buttons["Pact: Morning run"].waitToAppear(10).tap()

        // Both people, facing each other, in the hero.
        app.buttons["Open your profile"].waitToAppear()
        XCTAssertTrue(app.buttons["Open Jun Park's profile"].exists)
        XCTAssertTrue(app.anyElement(containing: "A PACT WITH JUN PARK").exists)

        // Symmetric cards: the same "N of 10 days" shape for each.
        let cards = app.descendants(matching: .any).matching(identifier: "pact.progress")
        XCTAssertEqual(cards.count, 2)
        XCTAssertTrue(cards.matching(NSPredicate(format: "label == 'You, 1 of 10 days'")).firstMatch.exists)
        XCTAssertTrue(cards.matching(NSPredicate(format: "label == 'Jun Park, 2 of 10 days'")).firstMatch.exists)
        let you = cards.element(boundBy: 0).frame, jun = cards.element(boundBy: 1).frame
        XCTAssertEqual(you.width, jun.width, accuracy: 1, "equal weight")
        XCTAssertEqual(you.minY, jun.minY, accuracy: 1, "side by side")

        // Today's tasks, and checking one off counts my day.
        XCTAssertTrue(app.staticTexts["Today"].exists)
        let task = app.buttons["Run 2k"]
        if !task.isHittable { app.swipeUp() }
        task.tap()
        XCTAssertTrue(cards.matching(NSPredicate(format: "label == 'You, 2 of 10 days'")).firstMatch.waitForExistence(timeout: 5))

        // Cheer the partner.
        let cheer = app.buttons["Cheer Jun Park"]
        if !cheer.isHittable { app.swipeUp() }
        XCTAssertTrue(cheer.exists && cheer.isEnabled)

        // No winner, anywhere on the page.
        XCTAssertTrue(app.anyElement(containing: "no winner — you both finish").exists)
        // Whole words only: "losing" must not match inside "closing" ("The
        // window's closing"), which is calm copy, not a ranking word.
        for word in ["winning", "ahead", "behind", "leading", "losing", "you win", "won"] {
            let pattern = ".*\\b\(NSRegularExpression.escapedPattern(for: word))\\b.*"
            XCTAssertFalse(app.descendants(matching: .any)
                .matching(NSPredicate(format: "label MATCHES[c] %@", pattern)).firstMatch.exists,
                           "no ranking word: \(word)")
        }
    }

    // MARK: REQ-362

    @MainActor
    func testProposeFromStartTogether() throws {
        let app = XCUIApplication.harness("pacts")
        app.launch()
        app.buttons["nav.friends"].waitToAppear(25).tap()
        let start = app.buttons["Start a circle or join one"]
        var n = 0
        while !(start.exists && start.isHittable) && n < 8 { app.swipeUp(); n += 1 }
        start.tap()
        app.staticTexts["START SOMETHING TOGETHER"].waitToAppear()
        app.buttons["Make a pact"].tap()

        compose(app, friend: "Ola Bello", title: "Sketch daily", extraTask: "Ink one page")

        // The friend gets the invite.
        openPacts(app)
        XCTAssertTrue(app.buttons["Pact: Sketch daily"].waitForExistence(timeout: 8))
        let s = waitForServer(app, "the invite to Ola") { s in
            self.strings(s, "pacts").contains("Sketch daily|pending|\(Self.me)|\(Self.ola)|7")
                && self.strings(s, "pushes").contains("pact_invite|\(Self.ola)|Sketch daily")
        }
        XCTAssertFalse(strings(s, "pushes").contains { $0.hasPrefix("pact_invite|\(Self.maya)") }, "only Ola is invited")

        // Ola's phone sees it waiting for her.
        relaunch(app, as: Self.ola)
        openPacts(app)
        app.buttons["Pact: Sketch daily"].waitToAppear(15).tap()
        XCTAssertTrue(app.buttons["pact.accept"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["pact.decline"].exists)
    }
}
