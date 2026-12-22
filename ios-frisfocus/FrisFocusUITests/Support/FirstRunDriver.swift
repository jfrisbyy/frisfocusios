//
//  FirstRunDriver.swift
//  FrisFocusUITests
//
//  The shortest honest walk from the fork to the live home: one
//  direction, one card ("Water"), no milestones, the suggested target,
//  the default name, and "Not now" on the people card. Shared by the
//  tour, coaching and startup-permission tests.
//

import XCTest

extension XCUIApplication {
    /// From the fork to Home through the quick path.
    func buildQuickSeasonToHome(file: StaticString = #filePath, line: UInt = #line) {
        openQuickPath(file: file, line: line)
        pickDirection("Health & Fitness")
        continueFromPick()
        place("Water", in: "normal", file: file, line: line)
        nextBoardPage()
        leaveCapstone()
        acceptTarget()
        beginSeason()
        notNowToHome()
    }

    /// The tour's coachmark, whichever step it is on.
    var skipTour: XCUIElement { buttons["Skip tour"] }

    /// The cold-start coaching banner on Home.
    var coachBanner: XCUIElement { element("coldStartCoachBanner") }

    /// System alerts (permission prompts) are drawn by SpringBoard.
    static var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }
}
