//
//  GoldenHourUITests.swift
//  FrisFocusUITests
//
//  Golden Hour (VISION §17) through the app: a member's read-only summary,
//  post-to-see, the wall's details, the residue card, the gold orb, and
//  the strict camera with no editor.
//

import XCTest

final class GoldenHourUITests: XCTestCase {

    private let circle = "00000000-0000-4000-8000-0000000000c1"
    private let mayasCircle = "00000000-0000-4000-8000-0000000000c3"

    override func setUp() { continueAfterFailure = false }

    private func openGolden(_ scenario: String, camera: Bool = false) -> XCUIApplication {
        var extra = ["-FFPushTap", "route=golden&circleId=\(circle)"]
        if camera { extra.append("-FFStubCamera") }
        let app = XCUIApplication.harness(scenario, extra: extra)
        app.launch()
        return app
    }

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tile(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons["\(name)'s Golden Hour capture"].firstMatch
    }

    // MARK: REQ-200

    @MainActor
    func testMemberReadOnly() throws {
        let app = XCUIApplication.harness("goldenMember", extra: ["-FFPushTap", "route=circle&circleId=\(mayasCircle)"])
        app.launch()
        let entry = app.buttons["Golden Hour settings"].firstMatch
        var n = 0
        while !(entry.exists && entry.isHittable) && n < 10 { app.swipeUp(); n += 1 }
        entry.waitToAppear(20).tap()

        let summary = el(app, "golden.readOnly").waitToAppear(10)
        XCTAssertTrue(summary.label.contains("Golden Hour is on"), summary.label)
        XCTAssertTrue(summary.label.contains("only the owner or an admin can change this"), summary.label)
        XCTAssertFalse(app.switches["Daily Golden Hour"].exists, "no toggle for a member")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Members take turns'")).firstMatch.exists,
                       "no mode picker for a member")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Save'")).firstMatch.exists, "nothing to save")
    }

    // MARK: REQ-205

    @MainActor
    func testPostToSee() throws {
        // Missed it: the wall stays blurred, with tomorrow's promise.
        let missed = openGolden("goldenViewingMissed")
        el(missed, "golden.wall").waitToAppear(20)
        let mayaTile = tile(missed, "Maya Reyes")
        XCTAssertTrue(mayaTile.waitForExistence(timeout: 10))
        XCTAssertEqual(mayaTile.value as? String, "blurred")
        XCTAssertTrue(missed.anyElement(containing: "Tomorrow's hour is yours.").exists)
        missed.terminate()

        // Live and not posted: the camera. Post, and the wall clears.
        let live = openGolden("goldenLive", camera: true)
        el(live, "golden.camera").waitToAppear(20)
        XCTAssertFalse(tile(live, "Maya Reyes").exists, "no peeking before posting")
        el(live, "golden.shutter").waitToAppear(10).tap()
        live.buttons["Post to the Golden Hour wall"].waitToAppear(10).tap()
        el(live, "golden.wall").waitToAppear(20)
        let cleared = tile(live, "Maya Reyes")
        XCTAssertTrue(cleared.waitForExistence(timeout: 10))
        XCTAssertTrue(cleared.waitForValue("clear"), "after posting, tiles clear")
        XCTAssertTrue(tile(live, "Robin Harness").waitForExistence(timeout: 10), "my capture is on the wall")
    }

    // MARK: REQ-206

    @MainActor
    func testWallDetails() throws {
        let app = openGolden("goldenLivePosted")
        el(app, "golden.wall").waitToAppear(20)
        let closes = app.staticTexts.matching(NSPredicate(format: "label MATCHES 'WALL CLOSES IN [0-9]{2}:[0-9]{2}'")).firstMatch
        XCTAssertTrue(closes.waitForExistence(timeout: 10), "the wall timer")
        let first = closes.label
        RunLoop.current.run(until: Date().addingTimeInterval(2.5))
        XCTAssertNotEqual(closes.label, first, "it counts down")
        let jun = app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES 'Jun Park still has [0-9]:[0-9]{2}'")).firstMatch
        XCTAssertTrue(jun.waitForExistence(timeout: 10), "a member still in the window")
        XCTAssertTrue(app.anyElement(containing: "Everything here is deleted when the timer ends. No archive, no replay.").exists)

        let maya = tile(app, "Maya Reyes")
        XCTAssertTrue(maya.waitForExistence(timeout: 10))
        maya.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Report"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Hide this capture"].exists)
        XCTAssertTrue(app.buttons["Block Maya Reyes"].exists)
        app.terminate()

        // In the viewing hour, someone who never posted was quiet today.
        let viewing = openGolden("goldenViewingMissed")
        el(viewing, "golden.wall").waitToAppear(20)
        XCTAssertTrue(viewing.descendants(matching: .any)["Jun Park was quiet today"].waitForExistence(timeout: 10))
    }

    // MARK: REQ-207

    @MainActor
    func testResidue() throws {
        let app = openGolden("goldenOver")
        el(app, "golden.residue").waitToAppear(20)
        let attendance = el(app, "golden.attendance").waitToAppear(10)
        XCTAssertEqual(attendance.label, "2 of 3 made it")
        XCTAssertTrue(el(app, "golden.streak").label.contains("Circle streak: 3 days"), el(app, "golden.streak").label)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Golden Hour capture'")).count, 0, "no media")
        XCTAssertEqual(app.images.matching(NSPredicate(format: "label CONTAINS 'capture'")).count, 0)
        XCTAssertFalse(el(app, "golden.wall").exists)
    }

    // MARK: REQ-323

    @MainActor
    func testOrbOpensMoment() throws {
        let app = XCUIApplication.harness("goldenLive", extra: ["-FFStubCamera"])
        app.launch()
        let orb = el(app, "goldenOrb")
        XCTAssertTrue(orb.waitForExistence(timeout: 25), "the gold orb is on Home")
        XCTAssertEqual(orb.value as? String, "\(circle):live", "the live circle wins over the one still to come")
        tapUntil(orb, el(app, "golden.camera"))
        XCTAssertTrue(el(app, "golden.camera").waitForExistence(timeout: 10), "it opens that circle's Golden Hour: " + String(app.debugDescription.prefix(4000)))
        app.buttons["Close Golden Hour camera"].firstMatch.tap()

        // On Circles too.
        app.terminate()
        let circles = XCUIApplication.harness("goldenLive", extra: ["-FFPushTap", "route=circles"])
        circles.launch()
        XCTAssertTrue(el(circles, "goldenOrb").waitForExistence(timeout: 25), "the gold orb is on Circles")

        // With nothing on, no orb.
        circles.terminate()
        let none = XCUIApplication.harness("social")
        none.launch()
        XCTAssertTrue(none.buttons["nav.home"].waitForExistence(timeout: 25))
        RunLoop.current.run(until: Date().addingTimeInterval(3))
        XCTAssertFalse(el(none, "goldenOrb").exists, "no Golden Hour, no orb")
    }

    // MARK: REQ-324

    @MainActor
    func testCameraNoEditor() throws {
        let app = openGolden("goldenLive", camera: true)
        el(app, "golden.camera").waitToAppear(20)
        XCTAssertTrue(app.anyElement(containing: "GOLDEN HOUR").exists)
        XCTAssertFalse(el(app, "golden.shutterClosed").exists, "the shutter is open inside the 5 minutes")
        el(app, "golden.shutter").waitToAppear(10).tap()

        // Straight to post: retake or post, nothing to edit.
        XCTAssertTrue(app.buttons["Post to the Golden Hour wall"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.anyElement(containing: "Retake").exists)
        for word in ["Edit", "Draw", "Crop", "Filter", "Add text", "Sticker", "Caption"] {
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", word)).firstMatch.exists,
                           "no editor: found '\(word)'")
        }
    }
}
