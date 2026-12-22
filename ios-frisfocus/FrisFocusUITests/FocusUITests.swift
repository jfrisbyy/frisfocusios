//
//  FocusUITests.swift
//  FrisFocusUITests
//
//  Focus sessions and groves (VISION §9): the start sheet, the return
//  after leaving, the Screen Time explainer, and the grove history.
//  Apple's Screen Time prompt and picker can't run in the simulator, so
//  `-FFScreenTime` installs the harness stand-in for them.
//

import XCTest

final class FocusUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: Helpers

    @MainActor
    private func launch(_ scenario: String, screenTime: String? = nil) -> XCUIApplication {
        var extra = ["-FFNoAnimations"]
        if let screenTime { extra += ["-FFScreenTime", screenTime] }
        let app = XCUIApplication.harness(scenario, extra: extra)
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)
        return app
    }

    /// Work zone → FOCUS → the start sheet.
    @MainActor
    private func openStartSheet(_ app: XCUIApplication) {
        app.buttons["rail.work"].waitToAppear().tap()
        app.buttons["Start focus session"].waitToAppear().tap()
        app.buttons["Custom"].waitToAppear()
    }

    /// Scrolls the frontmost sheet until `element` can be tapped, then taps it.
    @MainActor
    private func scrollTap(_ app: XCUIApplication, _ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        element.waitToAppear(10, file: file, line: line)
        // Swipe the sheet's own scroll view: a swipe (or tap) on the dimmed
        // area behind a sheet would dismiss it.
        let sheet = app.scrollViews["focusStartScroll"]
        var tries = 0
        while !element.isHittable && tries < 8 {
            if sheet.exists { sheet.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            tries += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) can't be reached", file: file, line: line)
        element.tap()
    }

    /// The focus probe's JSON snapshot.
    @MainActor
    private func focusProbe(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> [String: Any] {
        let el = app.element("focusProbe").waitToAppear(10, file: file, line: line)
        guard let text = el.value as? String,
              let obj = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
            XCTFail("unreadable focus probe: \(String(describing: el.value))", file: file, line: line)
            return [:]
        }
        return obj
    }

    @MainActor
    private func screenTime(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> [String: Any] {
        focusProbe(app, file: file, line: line)["screenTime"] as? [String: Any] ?? [:]
    }

    /// Switch to the home screen and come back (a real leave).
    @MainActor
    private func leaveAndReturn(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
    }

    // MARK: REQ-103 — start a focus session

    @MainActor
    func testStartSheet() throws {
        let app = launch("focus", screenTime: "approved")
        openStartSheet(app)

        // Every length is offered.
        for chip in ["25m", "45m", "60m", "Custom"] {
            XCTAssertTrue(app.buttons[chip].exists, "\(chip) is offered")
        }

        // Custom length: 30 → 35 minutes.
        app.buttons["Custom"].tap()
        let stepper = app.steppers.firstMatch.waitToAppear()
        XCTAssertTrue(app.anyElement(containing: "30 min").exists)
        stepper.buttons["Increment"].tap()
        app.anyElement(containing: "35 min").waitToAppear()

        // A label.
        let field = app.textFields.firstMatch
        field.tap()
        field.typeText("Deep work\n")

        // Apps to silence: the explainer, Apple's prompt, the picker.
        scrollTap(app, app.buttons["focusSilenceRow"])
        app.buttons["blockListNextStep"].waitToAppear().tap()
        app.element("screenTimeExplainer").waitToAppear()
        app.buttons["Continue"].tap()
        app.element("harnessAppPicker").waitToAppear()
        app.buttons["Pick three apps"].tap()
        app.staticTexts["3 things silenced"].waitToAppear()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["focusSilenceRow"].waitToAppear().label.contains("3 things silenced"),
                      "the setup shows what will be silenced")

        // A to-do to check off during the session.
        scrollTap(app, app.button(containing: HarnessFixturesNames.focusTodo))

        scrollTap(app, app.buttons["Start focus"])

        // The session runs with exactly those settings.
        app.staticTexts["FOCUS · DEEP WORK"].waitToAppear(10)
        XCTAssertTrue(app.staticTexts["of 35 minutes"].exists)
        XCTAssertTrue(app.element("focusSilencedChip").waitToAppear().label.contains("3 things silenced"))
        let solo = focusProbe(app)
        let session = solo["session"] as? [String: Any] ?? [:]
        XCTAssertEqual(session["plannedMinutes"] as? Int, 35)
        XCTAssertEqual(session["label"] as? String, "Deep work")
        XCTAssertEqual(session["attachments"] as? [String], [HarnessFixturesNames.focusTodo])
        XCTAssertNil(solo["grove"], "no friends: a solo block")
        let st = solo["screenTime"] as? [String: Any] ?? [:]
        XCTAssertEqual(st["shielded"] as? Bool, true, "the chosen apps are silenced")
        XCTAssertEqual(st["items"] as? Int, 3)

        // End it; the shield lifts.
        app.buttons["End focus"].tap()
        app.buttons["Done"].waitToAppear().tap()
        app.buttons["nav.home"].waitToAppear()

        // A preset length with a friend: a grove.
        openStartSheet(app)
        app.buttons["60m"].tap()
        app.buttons["25m"].tap()
        scrollTap(app, app.button(containing: "Maya Reyes"))
        scrollTap(app, app.buttons["Start the grove"])
        app.staticTexts["TOGETHER"].waitToAppear(10)
        XCTAssertTrue(app.staticTexts["of 25 minutes · together"].exists)
        let grove = focusProbe(app)
        XCTAssertEqual((grove["session"] as? [String: Any])?["plannedMinutes"] as? Int, 25)
        XCTAssertEqual((grove["grove"] as? [String: Any])?["participants"] as? [String], ["me", "Maya Reyes"])
        XCTAssertEqual((grove["screenTime"] as? [String: Any])?["shielded"] as? Bool, true)
        app.buttons["End grove"].tap()
        app.buttons["Done"].waitToAppear().tap()
        app.buttons["nav.home"].waitToAppear()
    }

    // MARK: REQ-105 — welcome back

    @MainActor
    func testWelcomeBack() throws {
        let app = launch("focus")
        openStartSheet(app)
        app.buttons["25m"].tap()
        scrollTap(app, app.buttons["Start focus"])
        app.staticTexts["of 25 minutes"].waitToAppear(10)
        XCTAssertFalse(app.element("focusWelcomeBack").exists, "nothing to say before leaving")

        // Leave for the home screen and come back.
        leaveAndReturn(app)
        let welcome = app.element("focusWelcomeBack").waitToAppear(10)
        XCTAssertEqual(welcome.label, "Welcome back · 1 leaf fell")
        XCTAssertTrue(app.buttons["Back to it"].exists)
        XCTAssertTrue(app.buttons["End here"].exists)

        // Back to it: the block keeps running.
        app.buttons["Back to it"].tap()
        welcome.waitToVanish()
        XCTAssertTrue(app.staticTexts["of 25 minutes"].exists)
        XCTAssertEqual((focusProbe(app)["session"] as? [String: Any])?["leaves"] as? Int, 1)

        // Leave again: the count grows.
        leaveAndReturn(app)
        XCTAssertEqual(app.element("focusWelcomeBack").waitToAppear(10).label, "Welcome back · 2 leaves fell")

        // End here closes the block, calmly.
        app.buttons["End here"].tap()
        app.staticTexts["You showed up."].waitToAppear()
        XCTAssertNil(focusProbe(app)["session"], "the block has ended")
        app.buttons["Done"].tap()
        app.buttons["nav.home"].waitToAppear()
    }

    // MARK: REQ-370 — Screen Time explainer before the picker, once

    @MainActor
    func testScreenTimeExplainerOnce() throws {
        let app = launch("focus", screenTime: "notDetermined")
        openStartSheet(app)
        scrollTap(app, app.buttons["focusSilenceRow"])
        app.staticTexts["Screen Time needs a yes first"].waitToAppear()
        XCTAssertEqual(screenTime(app)["explainerSeen"] as? Bool, false)

        // First time: the explainer, before Apple is asked.
        app.buttons["Allow app blocking"].tap()
        app.element("screenTimeExplainer").waitToAppear()
        XCTAssertEqual(screenTime(app)["authRequests"] as? Int, 0, "Apple isn't asked before the explainer")
        XCTAssertFalse(app.element("harnessAppPicker").exists, "no picker before the explainer")

        // Continue: Apple's prompt, then the picker.
        app.buttons["Continue"].tap()
        app.element("harnessAppPicker").waitToAppear()
        let afterExplainer = screenTime(app)
        XCTAssertEqual(afterExplainer["authRequests"] as? Int, 1, "Apple asked once, after the explainer")
        XCTAssertEqual(afterExplainer["status"] as? String, "approved")
        XCTAssertEqual(afterExplainer["explainerSeen"] as? Bool, true)
        app.buttons["Pick three apps"].tap()
        app.staticTexts["3 things silenced"].waitToAppear()

        // Choosing again goes straight to the picker.
        app.buttons["Edit silenced apps"].tap()
        app.element("harnessAppPicker").waitToAppear()
        XCTAssertFalse(app.element("screenTimeExplainer").exists, "the explainer shows only once")
        app.buttons["Pick three apps"].tap()

        // Still once after a relaunch, even before Apple has said yes.
        app.relaunchKeepingState()
        app.buttons["nav.home"].waitToAppear(25)
        openStartSheet(app)
        scrollTap(app, app.buttons["focusSilenceRow"])
        app.buttons["Allow app blocking"].waitToAppear().tap()
        app.element("harnessAppPicker").waitToAppear()
        XCTAssertFalse(app.element("screenTimeExplainer").exists, "not shown again after a relaunch")
        XCTAssertEqual(screenTime(app)["authRequests"] as? Int, 1, "Apple asked straight away")
    }

    // MARK: REQ-369 — grove history

    @MainActor
    func testGroveHistory() throws {
        let app = launch("focusHistory")
        openStartSheet(app)
        scrollTap(app, app.buttons["Past groves"])

        app.staticTexts["70 minutes focused together, all time"].waitToAppear()
        XCTAssertTrue(app.staticTexts["Morning pages"].exists, "today's grove is listed")
        XCTAssertTrue(app.staticTexts["Study hall"].exists, "yesterday's grove is listed")
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", "with Maya Reyes")).count, 2)
        XCTAssertTrue(app.staticTexts["2-day streak"].exists, "two days running with Maya")
        // Newest first.
        XCTAssertLessThan(app.staticTexts["Morning pages"].frame.minY, app.staticTexts["Study hall"].frame.minY)
    }
}

/// Fixture names shared with the app's harness (Scenarios+Focus.swift).
enum HarnessFixturesNames {
    static let focusTodo = "Draft the intro"
}
