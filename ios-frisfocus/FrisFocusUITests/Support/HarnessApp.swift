//
//  HarnessApp.swift
//  FrisFocusUITests
//
//  Launches the app on the DEBUG stub backend with a named starting state
//  (see FrisFocus/Harness/HarnessScenarios.swift).
//

import XCTest

extension XCUIApplication {
    /// A fresh app on the stub backend. `reset` wipes the install and
    /// reseeds the scenario; pass false on a relaunch to keep state.
    static func harness(_ scenario: String, reset: Bool = true, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FFHarness", "-FFScenario", scenario] + (reset ? ["-FFReset"] : []) + extra
        return app
    }

    /// Relaunch the same scenario without wiping anything.
    func relaunchKeepingState() {
        terminate()
        launchArguments.removeAll { $0 == "-FFReset" }
        launch()
    }
}

extension XCUIElement {
    /// Waits for the element to exist, failing the test with a readable message otherwise.
    @discardableResult
    func waitToAppear(_ timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        if !waitForExistence(timeout: timeout) {
            XCTFail("Timed out waiting for \(self)", file: file, line: line)
        }
        return self
    }

    /// Waits for the element to disappear.
    func waitToVanish(_ timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: self)
        if XCTWaiter().wait(for: [gone], timeout: timeout) != .completed {
            XCTFail("\(self) is still on screen", file: file, line: line)
        }
    }
}

extension XCUIApplication {
    /// Any element (button, text, other) whose label contains `text`.
    func anyElement(containing text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }
}
