//
//  NotificationsUITests.swift
//  FrisFocusUITests
//
//  REQ-055: Settings → Notifications → "Allow notifications" asks iOS
//  while the permission is undetermined, and opens iOS Settings once it
//  has been denied.
//
//  The simulator keeps an app's notification answer across installs and
//  XCUITest cannot reset it, so the starting permission is pinned with
//  `-FFNotificationStatus` (Harness/HarnessNotifications.swift): the app
//  reads the status from there and the system dialog is answered with
//  `-FFNotificationAnswer`. Opening iOS Settings is the real hand-off.
//

import XCTest

final class NotificationsUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func openNotificationSettings(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["nav.home"].waitToAppear(25)
        app.buttons["nav.profile"].tap()
        app.buttons["quickcard.account"].waitToAppear().tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Plan nudges'")).firstMatch
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp() }
        row.waitToAppear().tap()
        app.navigationBars["Notifications"].waitToAppear()
        return app.switches["notifications.allow"].waitToAppear()
    }

    @MainActor
    private func flip(_ toggle: XCUIElement) {
        // The switch itself, not the row around it.
        let inner = toggle.switches.firstMatch
        (inner.exists ? inner : toggle).tap()
    }

    @MainActor
    private func waitForValue(_ toggle: XCUIElement, _ value: String, _ message: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        let e = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: toggle)
        XCTAssertEqual(XCTWaiter().wait(for: [e], timeout: 8), .completed,
                       "\(message) (value is \(toggle.value ?? "nil"))", file: file, line: line)
    }

    @MainActor
    func testAllowToggle() throws {
        XCUIApplication(bundleIdentifier: "com.apple.Preferences").terminate()

        // Never asked: the toggle is off and turning it on asks iOS.
        let app = XCUIApplication.harness("home", extra: ["-FFNotificationStatus", "notDetermined",
                                                          "-FFNotificationAnswer", "allow"])
        app.launch()
        var toggle = openNotificationSettings(app)
        XCTAssertEqual(toggle.value as? String, "0", "off while iOS has never asked")
        XCTAssertTrue(app.anyElement(containing: "iOS asks once").exists)
        XCTAssertFalse(app.anyElement(containing: "Notifications are off").exists)
        flip(toggle)
        waitForValue(toggle, "1", "after the system dialog is allowed, the toggle reads on")
        XCTAssertTrue(app.anyElement(containing: "Turn it off in iOS Settings").waitForExistence(timeout: 3))
        XCTAssertNotEqual(XCUIApplication(bundleIdentifier: "com.apple.Preferences").state, .runningForeground,
                          "asking happens in the app, not in iOS Settings")
        app.terminate()

        // Denied: the banner shows, and the toggle opens iOS Settings.
        let denied = XCUIApplication.harness("home", extra: ["-FFNotificationStatus", "denied"])
        denied.launch()
        toggle = openNotificationSettings(denied)
        XCTAssertTrue(denied.anyElement(containing: "Notifications are off").waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "0")
        flip(toggle)
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10), "once denied, the toggle opens iOS Settings")
        settings.terminate()
    }

    /// REQ-265: with permission denied, "Notifications are off" links to
    /// iOS Settings and every switch below it dims and stops answering.
    @MainActor
    func testDeniedBanner() throws {
        XCUIApplication(bundleIdentifier: "com.apple.Preferences").terminate()

        // Control: while permission is not denied there is no banner and the switches work.
        let open = XCUIApplication.harness("home", extra: ["-FFNotificationStatus", "authorized"])
        open.launch()
        _ = openNotificationSettings(open)
        XCTAssertTrue(open.switches["notifications.plan.morningDigest"].waitToAppear().isEnabled)
        XCTAssertTrue(open.switches["notifications.friends.messages"].isEnabled)
        XCTAssertFalse(open.anyElement(containing: "Notifications are off").exists)
        open.terminate()

        let app = XCUIApplication.harness("home", extra: ["-FFNotificationStatus", "denied"])
        app.launch()
        _ = openNotificationSettings(app)
        let banner = app.buttons["notifications.deniedBanner"].waitToAppear(5)
        XCTAssertTrue(banner.label.contains("Notifications are off"))

        // Every switch below the banner is dimmed and frozen: plan and friends.
        for id in ["notifications.plan.morningDigest", "notifications.plan.timedWindows",
                   "notifications.plan.partOfDayNudge", "notifications.plan.eveningCheckIn"] {
            let toggle = app.switches[id]
            for _ in 0..<6 where !toggle.exists { app.swipeUp() }
            XCTAssertTrue(toggle.exists, id)
            XCTAssertFalse(toggle.isEnabled, "\(id) dims while notifications are off")
        }
        for id in ["messages", "friends", "circles", "reactions", "golden", "together"] {
            let toggle = app.switches["notifications.friends.\(id)"]
            for _ in 0..<8 where !toggle.exists { app.swipeUp() }
            XCTAssertTrue(toggle.exists, id)
            XCTAssertFalse(toggle.isEnabled, "\(id) dims while notifications are off")
        }

        // The banner is the way out: it opens iOS Settings.
        for _ in 0..<8 where !banner.isHittable { app.swipeDown() }
        banner.tap()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10), "the banner opens iOS Settings")
        settings.terminate()
    }
}
