//
//  ProofsUITests.swift
//  FrisFocusUITests
//
//  VISION §19 proofs and messages, on screen.
//
//  `proofs` (Harness/Scenarios+Proofs.swift): friends Maya, Jun, Ola and
//  Rae. Maya sent me a photo proof "First light" 10 min ago (unread) after
//  my note "See you at the pool?"; I sent Jun a proof he opened; Ola and I
//  traded twenty notes, my last one read; Rae and I have never talked.
//  The message window is 12 rows, so Ola's oldest notes need "Load
//  earlier messages". `proofsSlowUpload` holds every proof upload for 4 s.
//  The simulator has no camera: -FFStubCamera puts a still behind the
//  shutter (Harness/HarnessMedia.swift); everything after it is the app's.
//

import XCTest

final class ProofsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ scenario: String = "proofs") -> XCUIApplication {
        let app = XCUIApplication.harness(scenario, extra: ["-FFNoAnimations", "-FFStubCamera"])
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)
        return app
    }

    /// Profile → account hub → Proofs.
    private func openInbox(_ app: XCUIApplication) {
        app.buttons["Profile"].firstMatch.waitToAppear(20).tap()
        app.buttons["quickcard.account"].waitToAppear().tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Proofs'")).firstMatch
        row.waitToAppear()
        if !row.isHittable { app.swipeUp() }
        row.tap()
        app.staticTexts["PRIVATELY SHARED"].waitToAppear()
    }

    private func conversation(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons["Conversation with \(name)"].firstMatch
    }

    private func value(_ element: XCUIElement) -> String { (element.value as? String) ?? "" }

    private func closeThread(_ app: XCUIApplication, _ name: String) {
        app.buttons["Close"].firstMatch.tap()
        conversation(app, name).waitToAppear()
    }

    /// Start a conversation with someone from the compose picker.
    private func compose(_ app: XCUIApplication, to name: String) {
        app.buttons["Start a new conversation"].firstMatch.waitToAppear().tap()
        app.staticTexts["New conversation"].waitToAppear()
        app.buttons["Message \(name)"].waitToAppear().tap()
    }

    private func scrollUntil(_ element: XCUIElement, in app: XCUIApplication, up: Bool = true, tries: Int = 8) {
        var n = 0
        while !(element.exists && element.isHittable), n < tries {
            up ? app.swipeDown() : app.swipeUp()
            n += 1
        }
    }

    // MARK: REQ-214

    /// From Rae's (empty) thread: the camera, a photo, Send. The pill lands
    /// in the thread with upload progress while the bytes go up, then reads
    /// Sent. After a relaunch the conversation comes back from the server,
    /// so the message really is in direct_messages for Rae.
    @MainActor
    func testSendProof() throws {
        let app = launch("proofsSlowUpload")
        openInbox(app)
        compose(app, to: "Rae Lin")
        app.staticTexts["Just you two"].waitToAppear()

        app.buttons["Send a proof to Rae Lin"].waitToAppear().tap()
        app.descendants(matching: .any)["Tap to photograph, hold to record"].firstMatch.waitToAppear(15).tap()
        XCTAssertTrue(app.anyElement(containing: "To Rae Lin").waitForExistence(timeout: 10), "the proof is addressed to Rae alone")
        app.buttons["Send a proof"].firstMatch.waitToAppear().tap()

        // Back in the thread while the upload runs: the pill with its progress.
        let progress = app.descendants(matching: .any)["proof.uploadProgress"].firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 10), "upload progress shows on the pill")
        XCTAssertTrue(value(progress).hasSuffix("%"), "progress reads as a percentage: \(value(progress))")
        XCTAssertTrue(app.buttons["You sent a proof. Tap to watch again."].exists)
        XCTAssertFalse(app.staticTexts["Just you two"].exists)

        // Landed: progress gone, the receipt reads Sent.
        progress.waitToVanish(15)
        XCTAssertTrue(app.descendants(matching: .any)["Sent"].firstMatch.waitForExistence(timeout: 5), "the delivered proof reads Sent")
        XCTAssertFalse(app.anyElement(containing: "Not sent").exists)

        // From the server, after a relaunch: Rae's conversation with my proof.
        app.relaunchKeepingState()
        app.buttons["nav.home"].waitToAppear(25)
        openInbox(app)
        let rae = conversation(app, "Rae Lin").waitToAppear(15)
        XCTAssertTrue(value(rae).hasPrefix("You: Photo proof"), "the server holds my proof to Rae: \(value(rae))")
    }

    // MARK: REQ-217

    /// One row per person, newest first, each with its preview, time,
    /// unread dot and receipt. Tap opens the thread, compose starts a new
    /// one, hold opens the camera at that person.
    @MainActor
    func testInbox() throws {
        let app = launch()
        openInbox(app)

        let maya = conversation(app, "Maya Reyes").waitToAppear(15)
        let jun = conversation(app, "Jun Park").waitToAppear()
        let ola = conversation(app, "Ola Bello").waitToAppear()
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Conversation with'"))
        XCTAssertEqual(rows.count, 3, "one row per person I've talked with (and none for Rae)")
        XCTAssertLessThan(maya.frame.minY, jun.frame.minY, "newest conversation first")
        XCTAssertLessThan(jun.frame.minY, ola.frame.minY)

        // Maya: her proof's caption, its time, unread; no receipt (it's hers).
        XCTAssertEqual(value(maya), "First light. 10 min ago. Unread")
        // Jun: my proof, which he opened.
        XCTAssertEqual(value(jun), "You: Photo proof. Opened. 2 hr ago")
        // Ola: my last note, which she read.
        XCTAssertTrue(value(ola).hasPrefix("You: Ola note 20. Seen. "), value(ola))
        XCTAssertFalse(value(ola).contains("Unread"))

        // Tap: Maya's thread, and the unread dot clears.
        maya.tap()
        app.staticTexts["Maya Reyes"].waitToAppear()
        app.buttons["Maya Reyes sent a proof. Tap to view."].waitToAppear()
        closeThread(app, "Maya Reyes")
        XCTAssertFalse(value(conversation(app, "Maya Reyes")).contains("Unread"), "opening the thread read it")

        // Compose: a new conversation with Rae.
        compose(app, to: "Rae Lin")
        app.staticTexts["Just you two"].waitToAppear()
        app.buttons["Close"].firstMatch.tap()
        app.staticTexts["PRIVATELY SHARED"].waitToAppear()

        // Hold: the camera, addressed to Jun.
        conversation(app, "Jun Park").press(forDuration: 1.2)
        app.descendants(matching: .any)["Tap to photograph, hold to record"].firstMatch.waitToAppear(15).tap()
        XCTAssertTrue(app.anyElement(containing: "To Jun Park").waitForExistence(timeout: 10), "the hold aimed the camera at Jun")
    }

    // MARK: REQ-218

    /// Notes are bubbles, proofs are "Tap to view" pills, earlier history
    /// loads on demand, the header carries report and block, and a thread
    /// with nothing in it says "Just you two".
    @MainActor
    func testThread() throws {
        let app = launch()
        openInbox(app)

        conversation(app, "Maya Reyes").waitToAppear(15).tap()
        app.staticTexts["See you at the pool?"].waitToAppear()
        let pill = app.buttons["Maya Reyes sent a proof. Tap to view."].waitToAppear()
        XCTAssertTrue(pill.staticTexts["Tap to view"].exists || app.staticTexts["Tap to view"].exists, "the proof is a Tap to view pill")

        // Report and block live in the header.
        app.buttons["More options"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Report"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Block Maya Reyes"].exists)
        app.buttons["Report"].tap()
        XCTAssertTrue(app.anyElement(containing: "Report").waitForExistence(timeout: 5))
        app.swipeDown(velocity: .fast)
        app.buttons["Close"].firstMatch.waitToAppear().tap()

        // Ola: the newest notes are here; the oldest wait behind Load earlier.
        conversation(app, "Ola Bello").waitToAppear().tap()
        app.staticTexts["Ola note 20"].waitToAppear()
        XCTAssertFalse(app.staticTexts["Ola note 1"].exists, "older history isn't loaded up front")
        let earlier = app.buttons["Load earlier messages"]
        scrollUntil(earlier, in: app)
        XCTAssertTrue(earlier.isHittable, "a Load earlier control at the top of the thread")
        earlier.tap()
        let first = app.staticTexts["Ola note 1"]
        _ = first.waitForExistence(timeout: 8)
        scrollUntil(first, in: app)
        XCTAssertTrue(first.exists, "earlier messages load on demand")
        XCTAssertTrue(app.staticTexts["Ola note 11"].exists || app.staticTexts["Ola note 2"].exists)
        scrollUntil(earlier, in: app, tries: 2)
        XCTAssertFalse(earlier.exists, "with all of it loaded the control goes away")
        app.buttons["Close"].firstMatch.tap()

        // Rae: nothing yet.
        compose(app, to: "Rae Lin")
        app.staticTexts["Just you two"].waitToAppear()
        XCTAssertTrue(app.anyElement(containing: "Send Rae Lin a proof of a real moment").exists)
    }
}
