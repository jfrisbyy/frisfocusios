//
//  ProfileUITests.swift
//  FrisFocusUITests
//
//  VISION §14 / §14a: My profile's eye menu, "See your page as friends do",
//  previews Quiet, Open and Full exactly as those friends receive them, and
//  no point value shows anywhere on the page. Scenario `profilePreview`:
//  the intention "Finish the album", the status "steady and slow", one task
//  done today (Morning prayer + reading) and one still open (Wash face).
//

import XCTest

final class ProfileUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    let done = "Morning prayer + reading"
    let open = "Wash face · brush teeth"

    func preview(_ app: XCUIApplication, _ tier: String) {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Preview how friends see you'")).firstMatch.tap()
        app.buttons[tier].waitToAppear(5).tap()
        app.buttons["profile.previewing"].waitToAppear(5)
    }

    /// On My profile itself (Home stays in the hierarchy underneath).
    func shows(_ app: XCUIApplication, _ text: String) -> Bool {
        app.descendants(matching: .any)["myProfile.page"]
            .descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch.exists
    }

    /// Scroll the whole page, collecting every label, to check for points.
    func assertNoPointValues(_ app: XCUIApplication, _ tier: String, file: StaticString = #filePath, line: UInt = #line) {
        let pattern = try! NSRegularExpression(pattern: "(\\d+\\s*(pts?|points?)\\b)|(\\+\\s*\\d+)|(\\d+\\s*/\\s*\\d+)", options: [.caseInsensitive])
        for pass in 0..<4 {
            let page = app.descendants(matching: .any)["myProfile.page"]
            for label in page.staticTexts.allElementsBoundByIndex.map(\.label) {
                let range = NSRange(label.startIndex..., in: label)
                XCTAssertNil(pattern.firstMatch(in: label, range: range), "\(tier): a point value shows: \(label)", file: file, line: line)
            }
            if pass < 3 { app.swipeUp() }
        }
        for _ in 0..<4 { app.swipeDown() }
    }

    @MainActor
    func testPreviewTiers() throws {
        let app = XCUIApplication.harness("profilePreview")
        app.launch()
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.tile.myProfile"].waitToAppear().tap()
        app.buttons["Close your profile"].waitToAppear(10)
        XCTAssertTrue(app.descendants(matching: .any)["myProfile.page"].staticTexts.count > 3, "the page's own text is checked")

        // My own page: everything, both done and open.
        XCTAssertTrue(app.staticTexts["profile.intention"].waitForExistence(timeout: 5))
        XCTAssertTrue(shows(app, done) && shows(app, open), "my own page shows my whole day")
        assertNoPointValues(app, "own page")

        // Full: the real day, finished items only (the sub-switch is off).
        preview(app, "Full")
        XCTAssertTrue(shows(app, done), "Full shows what I finished, by name")
        XCTAssertFalse(shows(app, open), "Full hides open items without the sub-switch")
        XCTAssertTrue(app.staticTexts["profile.intention"].exists)
        XCTAssertTrue(shows(app, "Points are private"))
        assertNoPointValues(app, "Full")

        // Open: the shape — areas and counts, no task names.
        preview(app, "Open")
        XCTAssertFalse(shows(app, done) || shows(app, open), "Open names no tasks")
        XCTAssertTrue(shows(app, "SPIRITUAL"), "Open shows the areas")
        XCTAssertTrue(shows(app, "1 today"), "with their counts")
        XCTAssertTrue(app.staticTexts["profile.intention"].exists)
        assertNoPointValues(app, "Open")

        // Quiet: season and status line only.
        preview(app, "Quiet")
        XCTAssertTrue(shows(app, "At the Quiet level"), "Quiet says what it shares")
        XCTAssertTrue(shows(app, "steady and slow"), "the status line")
        XCTAssertTrue(shows(app, "Album"), "the season")
        XCTAssertFalse(app.staticTexts["profile.intention"].exists, "Quiet hides the intention")
        XCTAssertFalse(shows(app, done) || shows(app, open) || shows(app, "SPIRITUAL"), "Quiet shows nothing of the day")
        XCTAssertFalse(shows(app, "days shown up"), "Quiet hides the counter")
        assertNoPointValues(app, "Quiet")

        // Tapping the note returns to my own page.
        app.buttons["profile.previewing"].tap()
        XCTAssertTrue(app.buttons["profile.previewing"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(shows(app, open), "back to my whole page")
    }
}
