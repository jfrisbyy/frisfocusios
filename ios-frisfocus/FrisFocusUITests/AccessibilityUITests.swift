//
//  AccessibilityUITests.swift
//  FrisFocusUITests
//
//  VISION §30 quality bars. The key screens (Home, Friends, a circle, a
//  thread, My profile, Settings, season setup, onboarding) are audited with
//  Apple's own accessibility audit for element descriptions, Dynamic Type,
//  clipped text and hit regions (contrast is excluded by the owner's
//  decision), and then again at the largest size the app supports
//  (accessibility2) where nothing may be clipped or out of reach.
//

import XCTest

/// One key screen: the scenario it starts from and how to get to it.
struct KeyScreen {
    let name: String
    let scenario: String
    let open: (XCUIApplication) -> Void
}

enum KeyScreens {
    static func profileTile(_ app: XCUIApplication, _ id: String) {
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons[id].waitToAppear().tap()
    }

    static let all: [KeyScreen] = [
        KeyScreen(name: "Home", scenario: "home") { app in
            app.buttons["nav.profile"].firstMatch.waitToAppear(25)
        },
        KeyScreen(name: "Friends", scenario: "friends") { app in
            profileTile(app, "quickcard.tile.friends")
            app.navigationBars["Friends"].waitToAppear(10)
        },
        KeyScreen(name: "Circle", scenario: "social") { app in
            app.buttons["nav.friends"].waitToAppear(25).tap()
            let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Morning Pages")).firstMatch
            var swipes = 0
            while !(card.exists && card.isHittable) && swipes < 10 { app.swipeUp(); swipes += 1 }
            card.waitToAppear(15).tap()
            app.buttons["Back to Circles"].firstMatch.waitToAppear(15)
        },
        KeyScreen(name: "Thread", scenario: "proofs") { app in
            profileTile(app, "quickcard.account")
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Proofs'")).firstMatch
            row.waitToAppear()
            if !row.isHittable { app.swipeUp() }
            row.tap()
            app.buttons["Conversation with Maya Reyes"].firstMatch.waitToAppear(15).tap()
            app.buttons["Close"].firstMatch.waitToAppear(10)
        },
        KeyScreen(name: "My profile", scenario: "home") { app in
            profileTile(app, "quickcard.tile.myProfile")
            app.buttons["Close your profile"].waitToAppear(10)
        },
        KeyScreen(name: "Settings", scenario: "home") { app in
            profileTile(app, "quickcard.account")
            app.buttons["Sign out"].waitToAppear(10)
        },
        KeyScreen(name: "Season setup", scenario: "seasonSetup") { app in
            app.anyElement(containing: "want to start?").waitToAppear(45)
            app.buttons["Talk it through"].tap()
            app.buttons["Begin →"].waitToAppear()
        },
        KeyScreen(name: "Onboarding", scenario: "fresh") { app in
            app.buttons.firstMatch.waitToAppear(30)
        },
    ]
}

final class AccessibilityUITests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    /// Runs the audit; every issue found is a failure that names the screen,
    /// the kind of issue and the element. Nothing is suppressed.
    func audit(_ app: XCUIApplication, _ screen: String, _ types: XCUIAccessibilityAuditType) throws {
        try app.performAccessibilityAudit(for: types) { issue in
            let element = issue.element.map { "\($0.elementType.rawValue) \"\($0.label)\" id=\($0.identifier) frame=\($0.frame)" } ?? "no element"
            XCTFail("\(screen): \(issue.auditType) - \(issue.compactDescription) [\(issue.detailedDescription)] on \(element)")
            return true
        }
    }

    /// The audit categories the owner asked for. Contrast is excluded by
    /// the owner's no-WCAG decision; nothing else is suppressed.
    static let audited: XCUIAccessibilityAuditType = [
        .sufficientElementDescription, .dynamicType, .textClipped, .hitRegion,
    ]

    /// REQ-293
    @MainActor
    func testAuditKeyScreens() throws {
        for screen in KeyScreens.all {
            try XCTContext.runActivity(named: "Audit: \(screen.name)") { _ in
                let app = XCUIApplication.harness(screen.scenario, extra: ["-FFNoAnimations"])
                app.launch()
                screen.open(app)
                try audit(app, screen.name, Self.audited)
                app.terminate()
            }
        }
    }

    /// REQ-293: labels and targets only (element descriptions, hit regions,
    /// clipped text). Dynamic Type and contrast are left out. Each screen is
    /// audited in its own launch and its own activity, and a screen whose
    /// audit throws (a timeout under load) is reported by name without
    /// hiding the screens after it. `TEST_RUNNER_FF_AUDIT_ONLY="Home,Friends"` narrows the
    /// run while developing.
    @MainActor
    func testAuditLabelsAndTargets() throws {
        let types: XCUIAccessibilityAuditType = [.sufficientElementDescription, .hitRegion, .textClipped]
        let only = ProcessInfo.processInfo.environment["FF_AUDIT_ONLY"]?.components(separatedBy: ",")
        for screen in KeyScreens.all where only == nil || only!.contains(screen.name) {
            XCTContext.runActivity(named: "Labels and targets: \(screen.name)") { _ in
                // The audit can time out on a loaded machine (not an issue in
                // the app); that screen gets one fresh launch before it is
                // reported. Real issues are never retried: they fail at once.
                for attempt in 1...2 {
                    let app = XCUIApplication.harness(screen.scenario, extra: ["-FFNoAnimations"])
                    app.launch()
                    screen.open(app)
                    var finished = true
                    do {
                        try audit(app, screen.name, types)
                    } catch {
                        finished = false
                        if attempt == 2 { XCTFail("\(screen.name): the audit did not complete: \(error)") }
                    }
                    app.terminate()
                    if finished { break }
                }
            }
        }
    }

    /// REQ-294: the largest supported Dynamic Type size (accessibility2).
    static let largestType = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]

    @MainActor
    func testLargestTypeKeyScreens() throws {
        for screen in KeyScreens.all {
            try XCTContext.runActivity(named: "AX2: \(screen.name)") { _ in
                let app = XCUIApplication.harness(screen.scenario, extra: ["-FFNoAnimations"] + Self.largestType)
                app.launch()
                screen.open(app)
                let width = app.windows.firstMatch.frame.width

                // Nothing is clipped and every control keeps a usable hit
                // region (Apple's audit) at the largest size. The Dynamic
                // Type audit is not run here: the app is already AT its
                // accessibility2 cap, so that check, which looks for text
                // growing beyond the current size, can only report the cap
                // itself. It runs at the default size in REQ-293.
                try audit(app, "\(screen.name) at AX2", [.textClipped, .hitRegion])

                // Every visible piece of text sits inside the screen's width,
                // and every button on screen can be tapped (after scrolling).
                for text in app.staticTexts.allElementsBoundByIndex where text.exists && !text.frame.isEmpty {
                    let f = text.frame
                    XCTAssertGreaterThanOrEqual(f.minX, -0.5, "\(screen.name): \"\(text.label)\" runs off the left edge")
                    XCTAssertLessThanOrEqual(f.maxX, width + 0.5, "\(screen.name): \"\(text.label)\" runs off the right edge")
                }
                for button in app.buttons.allElementsBoundByIndex where button.exists && !button.frame.isEmpty {
                    let f = button.frame
                    guard f.intersects(app.windows.firstMatch.frame) else { continue }
                    XCTAssertLessThanOrEqual(f.maxX, width + 0.5, "\(screen.name): button \"\(button.label)\" runs off the right edge")
                    XCTAssertGreaterThanOrEqual(f.width, 24, "\(screen.name): button \"\(button.label)\" is too narrow to hit")
                    XCTAssertGreaterThanOrEqual(f.height, 24, "\(screen.name): button \"\(button.label)\" is too short to hit")
                }
                app.terminate()
            }
        }
    }
}
