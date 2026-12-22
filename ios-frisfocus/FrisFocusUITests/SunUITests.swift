//
//  SunUITests.swift
//  FrisFocusUITests
//
//  REQ-061, REQ-063: the Sun zone headline, and the score band that
//  unfolds the season detail in place.
//
//  The `home` scenario seeds "Album Season" (started 22 days ago, goal
//  50, week 350) with 8 + 12 + 12 points today and 42 / 58 / 25 on the
//  three days before (Store.seedLogEntries).
//

import XCTest

final class SunUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    /// Week score the seed produces this calendar week, by the same
    /// locale week the app uses.
    private func expectedWeekScore() -> Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let week = cal.dateInterval(of: .weekOfYear, for: today)!
        var total = 32
        for (offset, points) in [(1, 42), (2, 58), (3, 25)] {
            let day = cal.date(byAdding: .day, value: -offset, to: today)!
            if week.contains(day) { total += points }
        }
        return total
    }

    func testHeadline() {
        let app = XCUIApplication.harness("home")
        app.launch()

        XCTAssertEqual(app.staticTexts["sun.seasonName"].waitToAppear(15).label, "Album Season")
        XCTAssertTrue(app.staticTexts["sun.seasonDay"].label.hasPrefix("day 23"),
                      "season day: \(app.staticTexts["sun.seasonDay"].label)")

        let band = app.buttons["sun.scoreBand"].firstMatch
        band.waitToAppear()
        XCTAssertEqual(band.value as? String, "32 of 50 points today", "today's score and goal")

        let week = app.buttons["sun.week"].firstMatch
        XCTAssertEqual(week.label, "Week score \(expectedWeekScore()) of 350", "week score and weekly goal")
        let stripe = week.value as? String ?? ""
        XCTAssertTrue(stripe.hasPrefix("7-day stripe"), "a 7-segment week stripe: \(stripe)")
        // 58 on day -2 is the only past day at the 50 goal.
        XCTAssertTrue(stripe.hasSuffix("1 of 6 past days at goal"), stripe)

        // Location is never asked for at launch; the sun runs on its fallback day.
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.waitForExistence(timeout: 2),
                       "no permission prompt at startup")
    }

    func testSeasonUnfoldsInline() {
        let app = XCUIApplication.harness("home")
        app.launch()

        let band = app.buttons["sun.scoreBand"].firstMatch
        band.waitToAppear(15)
        XCTAssertEqual(band.label, "Open season details")
        XCTAssertFalse(app.otherElements["season.inlineDetail"].exists)

        band.tap()
        let detail = app.otherElements["season.inlineDetail"]
        detail.waitToAppear()
        XCTAssertEqual(band.label, "Close season details")
        // Unfolded in place: the sun zone's headline is still there above it.
        XCTAssertTrue(app.staticTexts["sun.seasonName"].exists)
        XCTAssertEqual(band.value as? String, "32 of 50 points today")

        // Minimize folds it back.
        let minimize = app.buttons["season.minimize"].firstMatch
        for _ in 0..<8 where !minimize.isHittable { app.swipeUp() }
        minimize.tap()
        detail.waitToVanish()

        // And the band itself toggles it too.
        for _ in 0..<8 where !band.isHittable { app.swipeDown() }
        band.tap()
        detail.waitToAppear()
        band.tap()
        detail.waitToVanish()
        XCTAssertEqual(band.label, "Open season details")
    }

    // MARK: REQ-056 — location on first need, behind an explainer

    func testLocationExplainerBeforePrompt() {
        let app = XCUIApplication.harness("home")
        app.resetAuthorizationStatus(for: .location)
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

        // The sun is on screen and doesn't know where the person is: the
        // one-line explainer shows, and no system prompt has appeared.
        let explainer = app.otherElements["location.explainer"]
        explainer.waitToAppear(25)
        XCTAssertTrue(app.staticTexts["Your sun follows your real sunrise."].exists)
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 2), "the explainer comes before any OS prompt")

        // Until answered, the sun runs on 6:30 / 20:30.
        let times = app.staticTexts["location.explainer.times"].label
        XCTAssertTrue(times.contains("6:30") && (times.contains("8:30") || times.contains("20:30")),
                      "the fallback day: \(times)")

        // Only "Use my location" shows the system prompt.
        app.buttons["Use my location"].tap()
        let alert = springboard.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "the OS location prompt follows the explainer")
        XCTAssertTrue(alert.label.localizedCaseInsensitiveContains("location"), "it's the location prompt: \(alert.label)")
        let dontAllow = alert.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Don'")).firstMatch
        XCTAssertTrue(dontAllow.exists)
        dontAllow.tap()

        // Answered: the card goes, and it is never asked again.
        explainer.waitToVanish()
        app.relaunchKeepingState()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(25)
        XCTAssertFalse(explainer.waitForExistence(timeout: 3), "asked once")
        XCTAssertFalse(springboard.alerts.firstMatch.exists, "and never prompts again")
    }
}
