//
//  ProfileUITests.swift
//  FrisFocusUITests
//
//  My profile (VISION §12 season card, §14a): the season card's cover,
//  accent and mood line change from the profile and are republished for
//  friends (`season_cards`, read through `get_season_cards`).
//

import XCTest

final class ProfileUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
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
