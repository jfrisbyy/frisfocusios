//
//  ProfileUITests.swift
//  FrisFocusUITests
//
//  VISION §14 / §14a: My profile's eye menu, "See your page as friends do",
//  previews Quiet, Open and Full exactly as those friends receive them, and
//  no point value shows anywhere on the page. The season card's cover,
//  accent and mood line change from the profile and are republished for
//  friends (VISION §12). Scenario `profilePreview`:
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

    private func seasonView(_ app: XCUIApplication) -> [String: Any] {
        (app.probe()["seasonView"] as? [String: Any]) ?? [:]
    }

    /// Polls the probe until the published card satisfies `check`.
    private func waitForPublishedCard(_ app: XCUIApplication, _ check: ([String: Any]) -> Bool) -> [String: Any]? {
        let end = Date().addingTimeInterval(10)
        var last: [String: Any]?
        while Date() < end {
            last = seasonView(app)["publishedCard"] as? [String: Any]
            if let last, check(last) { return last }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return last
    }

    // MARK: REQ-348

    @MainActor
    func testCustomiseSeasonCard() throws {
        let app = XCUIApplication.harness("home", extra: ["-FFNoAnimations"])
        app.launch()
        let accentHex = "5B8AA6"

        // My profile → Edit profile → the header studio: a crafted sky.
        // Home → avatar → quick card → its header opens My profile.
        app.buttons["Profile"].firstMatch.waitToAppear(20).tap()
        app.buttons["quickcard.header"].waitToAppear().tap()
        app.buttons["Close your profile"].waitToAppear(8)
        let edit = app.buttons["Edit profile"].firstMatch
        edit.waitToAppear(10).tap()
        let studio = app.buttons["Open the header studio"]
        studio.waitToAppear(10)
        for _ in 0..<4 where !studio.isHittable { app.swipeUp() }
        studio.tap()
        app.staticTexts["Your header"].waitToAppear()
        // The pages run: your photo/colour, then the seven skies.
        app.swipeLeft()
        app.staticTexts["FIRST LIGHT"].waitToAppear(5)
        app.buttons["Use this header"].tap()
        app.staticTexts["Your header"].waitToVanish()

        // Accent colour, then save.
        let swatch = app.buttons["accent.\(accentHex)"]
        for _ in 0..<4 where !swatch.isHittable { app.swipeUp() }
        swatch.tap()
        XCTAssertTrue(swatch.isSelected)
        app.buttons["Save"].firstMatch.tap()
        edit.waitToAppear(10)

        // The mood line.
        let mood = app.buttons["Edit your status"].firstMatch
        mood.waitToAppear(10).tap()
        let alert = app.alerts["Your status"]
        alert.waitToAppear()
        let field = alert.textFields.firstMatch
        field.tap()
        field.typeText("resting this week")
        alert.buttons["Save"].tap()
        alert.waitToVanish()

        // The card on the profile updates.
        XCTAssertTrue(app.anyElement(containing: "resting this week").waitForExistence(timeout: 5),
                      "the mood line on the card")

        // The season holds the new look, and friends get the same card.
        let season = seasonView(app)
        XCTAssertEqual(season["coverId"] as? String, "firstLight")
        XCTAssertEqual(season["accentHex"] as? String, accentHex)
        XCTAssertEqual(season["moodLine"] as? String, "resting this week")
        let card = waitForPublishedCard(app) {
            $0["moodLine"] as? String == "resting this week" && $0["coverId"] as? String == "firstLight"
                && $0["accentHex"] as? String == accentHex
        }
        XCTAssertEqual(card?["coverId"] as? String, "firstLight", "the published card's cover")
        XCTAssertEqual(card?["accentHex"] as? String, accentHex, "the published card's accent")
        XCTAssertEqual(card?["moodLine"] as? String, "resting this week", "the published card's mood line")
    }
}
