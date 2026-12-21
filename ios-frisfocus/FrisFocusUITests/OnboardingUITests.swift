//
//  OnboardingUITests.swift
//  FrisFocusUITests
//
//  The onboarding cover end to end (VISION §2): welcome, manifesto, the
//  age check on every route, sign-in resolution, claim name and the fork.
//

import XCTest

final class OnboardingUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: Helpers

    /// The welcome screen's title ("Your day,\nlit by what you do.").
    private func welcome(_ app: XCUIApplication) -> XCUIElement { app.anyElement(containing: "lit by what you do") }

    private func button(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func ageQuestion(_ app: XCUIApplication) -> XCUIElement { app.staticTexts["When were you born?"] }

    /// The fork's title ("How do you\nwant to start?").
    private func fork(_ app: XCUIApplication) -> XCUIElement { app.anyElement(containing: "want to start?") }

    private func claimName(_ app: XCUIApplication) -> XCUIElement { app.anyElement(containing: "This is your handle.") }

    /// Answer the age check by turning the year wheel.
    private func answerAge(_ app: XCUIApplication, year: String) {
        ageQuestion(app).waitToAppear(15)
        let wheels = app.datePickers.firstMatch.pickerWheels
        XCTAssertEqual(wheels.count, 3, "the age check is a date wheel")
        wheels.element(boundBy: 2).adjust(toPickerWheelValue: year)
        let next = app.buttons["Continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 3))
        next.tap()
    }

    /// Welcome → Already have an account? → Continue with Google.
    private func signInFromWelcome(_ app: XCUIApplication) {
        welcome(app).waitToAppear(20)
        button(app, "Already have an account?").tap()
        app.anyElement(containing: "Continue with Google").waitToAppear().tap()
    }

    // MARK: REQ-016

    @MainActor
    func testWelcomeChoices() throws {
        let app = XCUIApplication.harness("fresh")
        app.launch()

        welcome(app).waitToAppear(20)
        XCTAssertTrue(app.anyElement(containing: "Your day,").exists)
        XCTAssertTrue(button(app, "Get started").exists, "Get started")
        XCTAssertTrue(button(app, "Explore a demo first").exists, "Explore a demo first")
        let signIn = button(app, "Already have an account?")
        XCTAssertTrue(signIn.exists, "Already have an account? Sign in")
        XCTAssertTrue(signIn.label.contains("Sign in"), "the sign-in link reads \(signIn.label)")

        // Non-dismissible: a swipe down leaves the cover where it is.
        welcome(app).swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        sleep(1)
        XCTAssertTrue(welcome(app).exists, "the welcome cover was dismissed")
        XCTAssertTrue(button(app, "Get started").isHittable)

        // And it's still the first thing after a relaunch.
        app.relaunchKeepingState()
        XCTAssertTrue(welcome(app).waitForExistence(timeout: 20))
    }
}
