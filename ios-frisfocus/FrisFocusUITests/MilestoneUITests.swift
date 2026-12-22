//
//  MilestoneUITests.swift
//  FrisFocusUITests
//
//  Milestones on Home and their page (VISION §11): the zone with its
//  glowing next milestone and empty state, the detail flow through to
//  the celebration, and reordering steps.
//
//  Scenario `milestones`: "Finish 3 demos" landed, "Master the EP" next
//  in motion, "Release the single" with three steps, and a journal note
//  "Studio notes: the low end needs room." to link.
//

import XCTest

final class MilestoneUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private func openZone(_ app: XCUIApplication) {
        app.buttons["rail.milestones"].waitToAppear(20).tap()
    }

    /// The composer's title field (a vertical-axis field may read as a text view).
    private func composerTitleField(_ app: XCUIApplication) -> XCUIElement {
        let field = app.textFields["e.g. Release the single"]
        return field.waitForExistence(timeout: 5) ? field : app.textViews["e.g. Release the single"]
    }

    private func journey(_ app: XCUIApplication, _ title: String) -> [String: Any] {
        ((app.probe()["milestoneJourney"] as? [String: Any])?[title] as? [String: Any]) ?? [:]
    }

    /// Scrolls the detail list until `element` is on screen.
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        var tries = 0
        while !(element.exists && element.isHittable), tries < 8 {
            app.swipeUp()
            tries += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) never came on screen", file: file, line: line)
    }

    // MARK: REQ-125

    func testZone() {
        let app = XCUIApplication.harness("milestones")
        app.launch()
        openZone(app)

        // The journey: the landed one, the next one in motion glowing, the rest ahead.
        let next = app.buttons["Master the EP"].waitToAppear()
        XCTAssertEqual(next.value as? String, "In motion, up next")
        XCTAssertEqual(app.buttons["Finish 3 demos"].value as? String, "Landed")
        XCTAssertEqual(app.buttons["Release the single"].value as? String, "Ahead")
        XCTAssertTrue(app.anyElement(containing: "1 of 3 landed").exists)

        // "+ New milestone" opens the composer, and what it saves joins the journey.
        app.buttons["New milestone"].firstMatch.tap()
        app.navigationBars["New milestone"].waitToAppear()
        let title = composerTitleField(app)
        title.tap()
        title.typeText("Tour the record")
        app.navigationBars["New milestone"].buttons["Save"].tap()
        app.navigationBars["New milestone"].waitToVanish()
        app.buttons["Tour the record"].waitToAppear()
        let glowing = app.buttons.matching(NSPredicate(format: "value == 'In motion, up next'"))
        XCTAssertEqual(glowing.count, 1, "exactly one milestone glows as the next in motion")
        XCTAssertNotEqual(app.buttons["Finish 3 demos"].value as? String, "In motion, up next", "a landed one never glows")

        // With none, the empty state teaches — and still opens the composer.
        let empty = XCUIApplication.harness("milestonesEmpty")
        empty.launch()
        openZone(empty)
        empty.element("milestones.empty").waitToAppear()
        XCTAssertTrue(empty.anyElement(containing: "no big wins mapped yet").exists)
        XCTAssertTrue(empty.anyElement(containing: "Set the season's first milestone").exists)
        XCTAssertFalse(empty.buttons["Master the EP"].exists)
        empty.buttons["Add a new milestone"].tap()
        empty.navigationBars["New milestone"].waitToAppear()
    }

    // MARK: REQ-126

    func testDetailFlow() {
        let app = XCUIApplication.harness("milestones", extra: ["-FFStubPhotos", "-FFStubMicrophone"])
        app.launch()
        openZone(app)
        app.buttons["Master the EP"].waitToAppear().tap()

        // Steps.
        let stepField = app.textFields["Break it into a smaller goal…"].waitToAppear()
        stepField.tap()
        stepField.typeText("Book the mastering engineer\n")
        app.buttons["Book the mastering engineer"].waitToAppear()
        app.textFields["Break it into a smaller goal…"].typeText("Send the final mixes\n")
        app.buttons["Send the final mixes"].waitToAppear()

        // A journey photo.
        let addPhoto = app.buttons["Add a photo"]
        scrollTo(addPhoto, in: app)
        addPhoto.tap()
        app.buttons["Open photo full screen"].waitToAppear()

        // A voice memo.
        let addMemo = app.buttons["Record a voice memo"]
        scrollTo(addMemo, in: app)
        addMemo.tap()
        app.buttons["Start recording"].waitToAppear().tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["Stop recording"].waitToAppear().tap()
        app.buttons["Use"].waitToAppear().tap()
        app.buttons["Play voice memo"].waitToAppear()

        // A linked note.
        let linkNote = app.buttons["Link a note"]
        scrollTo(linkNote, in: app)
        linkNote.tap()
        let noteRow = app.buttons.matching(NSPredicate(format: "label == 'Link note' AND value CONTAINS 'Studio notes'")).firstMatch
        noteRow.waitToAppear().tap()
        app.buttons.matching(NSPredicate(format: "label == 'Unlink note' AND value CONTAINS 'Studio notes'")).firstMatch.waitToAppear()
        app.buttons["Done"].tap()
        app.anyElement(containing: "Studio notes: the low end needs room.").waitToAppear()

        // Marked complete: the celebration offers Share / Not now.
        let complete = app.buttons["Mark milestone complete"]
        scrollTo(complete, in: app)
        complete.tap()
        app.anyElement(containing: "Milestone landed").waitToAppear()
        XCTAssertTrue(app.anyElement(containing: "Capture the moment").exists)
        XCTAssertTrue(app.buttons["Share this milestone"].exists)
        let notNow = app.buttons["Not now"]
        XCTAssertTrue(notNow.exists)
        notNow.tap()
        notNow.waitToVanish()
        app.buttons["Mark as not done"].waitToAppear()

        // Each one shows, and is what the Store now holds.
        XCTAssertTrue(app.buttons["Play voice memo"].exists)
        for _ in 0..<6 where !app.buttons["Book the mastering engineer"].exists { app.swipeDown() }
        XCTAssertTrue(app.buttons["Book the mastering engineer"].exists)
        XCTAssertTrue(app.buttons["Send the final mixes"].exists)
        XCTAssertTrue(app.buttons["Open photo full screen"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let state = journey(app, "Master the EP")
        XCTAssertEqual(state["steps"] as? Int, 2)
        XCTAssertEqual(state["photos"] as? Int, 1)
        XCTAssertEqual(state["voiceMemos"] as? Int, 1)
        XCTAssertEqual(state["notes"] as? [String], ["Studio notes: the low end needs room."])
        XCTAssertEqual(state["completed"] as? Bool, true)
        XCTAssertEqual(app.buttons["Master the EP"].value as? String, "Landed")
    }
}
