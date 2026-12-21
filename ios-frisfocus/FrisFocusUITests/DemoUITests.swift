//
//  DemoUITests.swift
//  FrisFocusUITests
//
//  VISION §3: "Explore a demo first" seeds a sample life locally, a
//  "Demo — a sample life · Exit" pill stays on Home, and leaving wipes it.
//

import XCTest

final class DemoUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// From the welcome screen into the demo. The age check comes first on
    /// every route (VISION §2); when it is shown, a plausible adult date is
    /// chosen and Continue passes it.
    @MainActor
    private func enterDemo(_ app: XCUIApplication) {
        let demo = app.buttons["welcome.demo"].waitToAppear(20)
        XCTAssertTrue(demo.label.hasPrefix("Explore a demo first"), demo.label)
        demo.tap()
        let ageTitle = app.staticTexts["When were you born?"]
        if ageTitle.waitForExistence(timeout: 3) {
            let wheel = app.pickerWheels.element(boundBy: 2)
            wheel.waitToAppear()
            wheel.adjust(toPickerWheelValue: "1990")
            app.buttons["Continue"].tap()
        }
        // A sample life is a first visit too, so a concept lesson may rise
        // on Home; set it aside the way a person would.
        app.anyElement(containing: "Album Season").waitToAppear(15)
        let gotIt = app.buttons["Got it"]
        if gotIt.waitForExistence(timeout: 4) {
            gotIt.tap()
            gotIt.waitToVanish()
        }
    }

    /// REQ-038: a sample season and a social graph appear, and the demo
    /// pill stays on Home (still there after moving around and relaunching).
    @MainActor
    func testDemoSeeds() throws {
        let app = XCUIApplication.harness("fresh")
        app.launch()
        enterDemo(app)

        // The sample season is on Home.
        XCTAssertTrue(app.anyElement(containing: "Album Season").waitForExistence(timeout: 15),
                      "the sample season should be on Home")
        // The pill: "Demo — a sample life · Exit".
        let pill = app.buttons["demo.pill"]
        pill.waitToAppear()
        XCTAssertEqual(pill.label, "Demo — a sample life · Exit")

        // The sample social graph: friends on the Friends page.
        app.buttons["Friends"].firstMatch.tap()
        XCTAssertTrue(app.anyElement(containing: "Maya R.").waitForExistence(timeout: 10),
                      "the sample friends should be on the Friends page")
        XCTAssertTrue(app.anyElement(containing: "Theo K.").exists)

        // Back on Home the pill is still there, and it survives a relaunch.
        app.buttons["Home"].firstMatch.tap()
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "the demo pill stays on Home")
        app.relaunchKeepingState()
        XCTAssertTrue(app.buttons["demo.pill"].waitForExistence(timeout: 20), "the demo pill survives a relaunch")
        XCTAssertTrue(app.anyElement(containing: "Album Season").exists)
    }

    /// REQ-039: Exit → "Leave the demo?" → confirm wipes every sample row
    /// and onboarding resumes at the account step, also after a relaunch.
    @MainActor
    func testExitDemoWipes() throws {
        let app = XCUIApplication.harness("fresh")
        app.launch()
        enterDemo(app)
        let pill = app.buttons["demo.pill"].waitToAppear(15)
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: pill)
        XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: 10), .completed, "the demo pill should be tappable")
        pill.tap()

        XCTAssertTrue(app.staticTexts["Leave the demo?"].waitForExistence(timeout: 5))
        app.buttons["Exit demo and start for real"].tap()

        // Onboarding resumes at the account step.
        XCTAssertTrue(app.anyElement(containing: "Nothing you build here is public").waitForExistence(timeout: 10),
                      "the account step should show")
        XCTAssertTrue(app.buttons["Sign in with Apple"].exists || app.anyElement(containing: "Apple").exists)
        XCTAssertFalse(app.buttons["demo.pill"].exists)
        XCTAssertFalse(app.anyElement(containing: "Album Season").exists, "no sample season remains")
        XCTAssertFalse(app.anyElement(containing: "Maya R.").exists, "no sample friend remains")

        // The wipe is on disk: a relaunch opens at the account step, not in the demo.
        app.relaunchKeepingState()
        XCTAssertTrue(app.anyElement(containing: "Nothing you build here is public").waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["demo.pill"].exists)
        XCTAssertFalse(app.anyElement(containing: "Album Season").exists)
    }
}
