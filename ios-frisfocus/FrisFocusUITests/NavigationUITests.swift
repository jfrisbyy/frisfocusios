//
//  NavigationUITests.swift
//  FrisFocusUITests
//
//  VISION §4, the app shell: the bottom pill, Home's zones and side rail,
//  the edge swipe to the camera, shake to undo, the profile quick card,
//  and Help ("How FrisFocus moves").
//

import XCTest

final class NavigationUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: Helpers

    @MainActor
    private func launch(_ scenario: String) -> XCUIApplication {
        let app = XCUIApplication.harness(scenario)
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)
        return app
    }

    @MainActor
    private func isSelected(_ app: XCUIApplication, zone: String) -> Bool {
        app.buttons["rail.\(zone)"].isSelected
    }

    /// Waits until `zone` is the one the rail marks as current.
    @MainActor
    private func waitForZone(_ app: XCUIApplication, _ zone: String, timeout: TimeInterval = 5,
                             file: StaticString = #filePath, line: UInt = #line) {
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"),
                                                 object: app.buttons["rail.\(zone)"])
        if XCTWaiter().wait(for: [selected], timeout: timeout) != .completed {
            let current = ["sun", "work", "note", "milestones"].filter { isSelected(app, zone: $0) }
            XCTFail("the rail should show \(zone); it shows \(current)", file: file, line: line)
        }
    }

    /// A drag that starts inside the screen's edge strip and travels inward.
    @MainActor
    private func edgeSwipe(_ app: XCUIApplication, fromLeft: Bool, y: CGFloat = 0.3) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: fromLeft ? 0.01 : 0.99, dy: y))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: fromLeft ? 0.7 : 0.3, dy: y))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.05)
    }

    /// Close the camera and let its cover finish leaving, as a person would
    /// before swiping again.
    @MainActor
    private func closeCameraAndSettle(_ close: XCUIElement) {
        close.tap()
        close.waitToVanish()
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor
    private func openQuickCard(_ app: XCUIApplication) {
        app.buttons["nav.profile"].tap()
        app.buttons["quickcard.account"].waitToAppear()
    }

    // MARK: REQ-041 — the bottom pill

    @MainActor
    func testBottomPill() throws {
        let app = launch("navigation")
        let home = app.buttons["nav.home"]
        let friends = app.buttons["nav.friends"]
        let profile = app.buttons["nav.profile"]

        // Badges: two unread DMs on Friends; the avatar's dot for Sam's
        // request nobody has looked at yet.
        XCTAssertTrue(friends.waitForExistence(timeout: 5))
        let badged = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Friends, 2 unread'"), object: friends)
        XCTAssertEqual(XCTWaiter().wait(for: [badged], timeout: 15), .completed, "Friends badge: \(friends.label)")
        let dotted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == 'Profile, new friend requests waiting'"), object: profile)
        XCTAssertEqual(XCTWaiter().wait(for: [dotted], timeout: 15), .completed, "avatar dot: \(profile.label)")

        // Home scrolls to the top: leave the Sun zone, tap Home, back at Sun.
        app.buttons["rail.milestones"].tap()
        waitForZone(app, "milestones")
        home.tap()
        waitForZone(app, "sun")

        // The avatar opens the profile quick card.
        profile.tap()
        XCTAssertTrue(app.buttons["quickcard.account"].waitForExistence(timeout: 5), "the quick card should open")
        app.buttons["quickcard.backdrop"].coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.8)).tap()
        app.buttons["quickcard.account"].waitToVanish()

        // Friends opens the Friends page.
        friends.tap()
        XCTAssertTrue(app.anyElement(containing: "Maya Reyes").waitForExistence(timeout: 10), "the Friends page should open")
        // Its pill goes home.
        app.buttons["nav.home"].firstMatch.tap()
        XCTAssertTrue(app.buttons["rail.sun"].waitForExistence(timeout: 5))

        // The pill hides while typing, and comes back after.
        app.buttons["rail.note"].tap()
        waitForZone(app, "note")
        app.buttons["New note"].firstMatch.tap()
        let editor = app.textViews.firstMatch
        if !editor.waitForExistence(timeout: 3) {
            app.buttons["Add a new note"].firstMatch.tap()
        }
        editor.waitToAppear()
        editor.tap()
        editor.typeText("A line")
        home.waitToVanish(5)
        XCTAssertFalse(friends.exists, "the whole pill hides while typing")
        app.buttons["rail.sun"].tap()   // scrolling away settles the note and the keyboard
        if app.keyboards.firstMatch.exists { app.swipeDown() }
        XCTAssertTrue(app.buttons["nav.home"].waitForExistence(timeout: 8), "the pill returns once typing stops")
    }

    // MARK: REQ-042 — zones and the side rail

    @MainActor
    func testSideRail() throws {
        let app = launch("home")
        for zone in ["sun", "work", "note", "milestones"] {
            XCTAssertTrue(app.buttons["rail.\(zone)"].exists, "rail item \(zone)")
        }
        waitForZone(app, "sun")

        // Tap jumps.
        app.buttons["rail.work"].tap()
        waitForZone(app, "work")
        XCTAssertTrue(app.buttons["Complete Morning prayer + reading"].isHittable, "the Work zone is on screen")
        app.buttons["rail.milestones"].tap()
        waitForZone(app, "milestones")
        app.buttons["rail.note"].tap()
        waitForZone(app, "note")
        XCTAssertTrue(app.buttons["Open notes library"].isHittable, "the Note zone is on screen")
        app.buttons["rail.sun"].tap()
        waitForZone(app, "sun")

        // Drag scrubs: hold on the rail and pull down to the bottom, then up.
        // Grab at the rail's right edge: a scrub has to start on the rail itself.
        let top = app.buttons["rail.sun"].coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        let bottom = app.buttons["rail.milestones"].coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
            .withOffset(CGVector(dx: 0, dy: 30))
        top.press(forDuration: 0.1, thenDragTo: bottom, withVelocity: .slow, thenHoldForDuration: 0.3)
        waitForZone(app, "milestones")
        let railTop = app.buttons["rail.sun"].coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
            .withOffset(CGVector(dx: 0, dy: -30))
        app.buttons["rail.milestones"].coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: railTop, withVelocity: .slow, thenHoldForDuration: 0.3)
        waitForZone(app, "sun")
    }

    // MARK: REQ-043 — edge swipe opens the camera

    @MainActor
    func testEdgeSwipeCamera() throws {
        let app = launch("social")
        let closeCamera = app.buttons["Close share camera"]

        // Home, from the left edge and from the right edge.
        edgeSwipe(app, fromLeft: true)
        XCTAssertTrue(closeCamera.waitForExistence(timeout: 8), "left-edge swipe on Home opens the camera")
        closeCameraAndSettle(closeCamera)
        edgeSwipe(app, fromLeft: false)
        XCTAssertTrue(closeCamera.waitForExistence(timeout: 8), "right-edge swipe on Home opens the camera")
        closeCameraAndSettle(closeCamera)

        // The Friends page, both edges.
        app.buttons["nav.friends"].tap()
        let maya = app.anyElement(containing: "Maya Reyes")
        XCTAssertTrue(maya.waitForExistence(timeout: 10))
        edgeSwipe(app, fromLeft: true)
        XCTAssertTrue(closeCamera.waitForExistence(timeout: 8), "left-edge swipe on Friends opens the camera")
        closeCameraAndSettle(closeCamera)
        edgeSwipe(app, fromLeft: false)
        XCTAssertTrue(closeCamera.waitForExistence(timeout: 8), "right-edge swipe on Friends opens the camera")
        closeCameraAndSettle(closeCamera)

        // A deep page (a friend's profile): the same swipe goes back.
        maya.tap()
        let deep = app.buttons["More options"]
        XCTAssertTrue(deep.waitForExistence(timeout: 10), "Maya's profile should open")
        edgeSwipe(app, fromLeft: true)
        deep.waitToVanish(8)
        XCTAssertFalse(closeCamera.exists, "on a deep page the swipe goes back, not to the camera")
        XCTAssertTrue(maya.waitForExistence(timeout: 5), "back on the Friends page")
    }

    // MARK: REQ-044 — shake to undo

    /// XCUITest cannot shake the simulator. The test posts a Darwin
    /// notification; the DEBUG harness (Harness/HarnessMotion.swift) hands
    /// the key window `motionEnded(.motionShake, with: nil)`, which is the
    /// call UIKit makes on a real shake, so the app's own shake path runs.
    private func shakeDevice() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName("com.frisfocus.harness.shake" as CFString),
            nil, nil, true
        )
    }

    @MainActor
    func testShakeToUndo() throws {
        let app = launch("home")
        app.buttons["rail.work"].tap()
        waitForZone(app, "work")

        let row = app.buttons["Complete Email landlord about the radiator"]
        row.waitToAppear()
        // A reversible plan action: Plan options → Clear today's plan.
        app.buttons["Plan options"].firstMatch.tap()
        app.buttons["Clear today's plan"].firstMatch.waitToAppear().tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@", "Clear today's plan")).element(boundBy: 0)
        confirm.waitToAppear().tap()
        row.waitToVanish(5)

        shakeDevice()

        let pill = app.staticTexts["Undone — Cleared today’s plan"]
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "the 'Undone — …' pill shows")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "the plan is back: the action was undone")

        // Nothing left to undo: another shake changes nothing.
        pill.waitToVanish(6)
        shakeDevice()
        XCTAssertFalse(app.anyElement(containing: "Undone —").waitForExistence(timeout: 2))
        XCTAssertTrue(row.exists)
    }

    // MARK: REQ-045 — the profile quick card

    @MainActor
    func testQuickCard() throws {
        let app = launch("social")

        // Header → My profile.
        openQuickCard(app)
        app.buttons["quickcard.header"].tap()
        let closeProfile = app.buttons["Close your profile"]
        XCTAssertTrue(closeProfile.waitForExistence(timeout: 8), "header opens My profile")
        closeProfile.tap()
        closeProfile.waitToVanish()

        // Tile: My profile.
        openQuickCard(app)
        app.buttons["quickcard.tile.myProfile"].tap()
        XCTAssertTrue(closeProfile.waitForExistence(timeout: 8), "the My profile tile opens My profile")
        closeProfile.tap()
        closeProfile.waitToVanish()

        // Tile: Friends.
        openQuickCard(app)
        app.buttons["quickcard.tile.friends"].tap()
        XCTAssertTrue(app.navigationBars["Friends"].waitForExistence(timeout: 8), "the Friends tile opens Friends")
        app.navigationBars["Friends"].buttons["Done"].tap()
        app.navigationBars["Friends"].waitToVanish()

        // Tile: Proofs.
        openQuickCard(app)
        app.buttons["quickcard.tile.proofLibrary"].tap()
        XCTAssertTrue(app.navigationBars["Proof library"].waitForExistence(timeout: 8), "the Proofs tile opens the proof library")
        app.navigationBars["Proof library"].buttons["Done"].tap()
        app.navigationBars["Proof library"].waitToVanish()

        // Tile: Help.
        openQuickCard(app)
        app.buttons["quickcard.tile.help"].tap()
        let helpTitle = app.staticTexts["How FrisFocus moves"]
        XCTAssertTrue(helpTitle.waitForExistence(timeout: 8), "the Help tile opens Help")
        let grab = helpTitle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        grab.press(forDuration: 0.1, thenDragTo: grab.withOffset(CGVector(dx: 0, dy: 600)),
                   withVelocity: .fast, thenHoldForDuration: 0)
        helpTitle.waitToVanish()

        // Row: Account & settings.
        openQuickCard(app)
        app.buttons["quickcard.account"].tap()
        XCTAssertTrue(app.buttons["Sign out"].waitForExistence(timeout: 8) || app.staticTexts["Sign out"].exists,
                      "the row opens Account & settings")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["Sign out"].waitToVanish()

        // Backdrop dismisses, and nothing opens.
        openQuickCard(app)
        app.buttons["quickcard.backdrop"].coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.8)).tap()
        app.buttons["quickcard.account"].waitToVanish()
        XCTAssertFalse(closeProfile.exists)
        XCTAssertTrue(app.buttons["nav.home"].isHittable, "back on Home")
    }

    // MARK: REQ-046 — Help explains every move

    /// Every card in "How FrisFocus moves", in order (MoveDemo.allCases).
    private let helpCards = [
        "pinToToday", "checkOff", "swipeRow", "holdToSchedule", "agendaBands", "sunFills",
        "visibilityDial", "storyProofCheer", "circleRoom", "goldenHour", "pact", "muteBlock",
        "edgeCamera", "holdShutter", "railScrub", "shakeUndo", "storyDismiss",
        "focusTree", "milestoneFlag", "journal", "seasonChart", "boosters",
    ]

    @MainActor
    func testHelpCards() throws {
        let app = launch("home")
        openQuickCard(app)
        app.buttons["quickcard.tile.help"].tap()
        XCTAssertTrue(app.staticTexts["How FrisFocus moves"].waitForExistence(timeout: 8))

        // Exactly these cards, no more.
        let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'help.card.'"))
        XCTAssertEqual(cards.count, helpCards.count, "every gesture and concept has one card")

        for id in helpCards {
            let card = app.buttons["help.card.\(id)"]
            XCTAssertTrue(card.exists, "card \(id)")
            XCTAssertFalse(card.label.isEmpty, "card \(id) explains itself")
            card.tap()
            let demo = app.otherElements["help.demo.\(id)"].firstMatch
            XCTAssertTrue(demo.waitForExistence(timeout: 4), "card \(id) unfolds a demo")
            // It moves: frames sampled across one loop (the longest is
            // 4.2 s, and a scene may hold still for a beat) are not all alike.
            var frames = Set<Data>()
            for _ in 0..<5 {
                frames.insert(demo.screenshot().pngRepresentation)
                if frames.count > 1 { break }
                Thread.sleep(forTimeInterval: 0.9)
            }
            XCTAssertGreaterThan(frames.count, 1, "the \(id) demo should be moving")
        }
    }
}
