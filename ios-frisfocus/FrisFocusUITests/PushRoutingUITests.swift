//
//  PushRoutingUITests.swift
//  FrisFocusUITests
//
//  VISION §4 push routing: a tapped push of each kind opens its screen,
//  from a cold launch and from the foreground; every screen opened from a
//  push can be closed back to where the person was; a push whose target is
//  gone shows a calm fallback with a way back.
//
//  XCUITest cannot tap a real notification, so the harness delivers the
//  push's payload to the same call a real tap makes
//  (`NotificationManager.handleTap(userInfo:)`, Harness/HarnessLinks.swift):
//  a cold launch passes `-FFPushTap "<payload>"` (what didFinishLaunching
//  does with launchOptions[.remoteNotification]); a foreground tap opens
//  `frisfocus://harness/push?<payload>` (what didReceive does).
//
//  `routing` = social (friends Maya/Jun/Ola, circle "Morning Pages"), with
//  the milestone "Finish 3 demos" at a known id and a story of mine.
//

import XCTest

final class PushRoutingUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private static let maya = "00000000-0000-4000-8000-0000000000a1"
    private static let circle = "00000000-0000-4000-8000-0000000000c1"
    private static let milestone = "00000000-0000-4000-8000-0000000000e1"
    private static let gone = "00000000-0000-4000-8000-00000000dead"

    /// One push kind: its payload, what proves its screen is up, and how it closes.
    private struct Route {
        let name: String
        let payload: String
        /// Nil for the kinds whose destination is Home itself.
        let screen: ((XCUIApplication) -> XCUIElement)?
        let close: ((XCUIApplication) -> XCUIElement)?
    }

    private static let routes: [Route] = [
        Route(name: "thread", payload: "route=thread&peerId=\(maya)",
              // The thread's header is the person's profile button (REQ-254);
              // it exists only on the thread screen.
              screen: { $0.buttons["Open Maya Reyes's profile"].firstMatch },
              close: { $0.buttons["Close"].firstMatch }),
        Route(name: "friends", payload: "route=friends",
              screen: { $0.navigationBars["Friends"] },
              close: { $0.navigationBars["Friends"].buttons["Done"] }),
        Route(name: "circles", payload: "route=circles",
              screen: { $0.navigationBars["Circles"] },
              close: { $0.navigationBars["Circles"].buttons["Done"] }),
        Route(name: "circle", payload: "route=circle&circleId=\(circle)",
              screen: { $0.buttons["Back to Circles"].firstMatch },
              close: { $0.buttons["Back to Circles"].firstMatch }),
        Route(name: "golden", payload: "route=golden&circleId=\(circle)",
              screen: { $0.buttons["Close Golden Hour"].firstMatch },
              close: { $0.buttons["Close Golden Hour"].firstMatch }),
        Route(name: "milestone", payload: "route=milestone&milestoneId=\(milestone)",
              screen: { $0.anyElement(containing: "Finish 3 demos") },
              close: { $0.buttons["Done"].firstMatch }),
        Route(name: "stories", payload: "route=stories",
              screen: { $0.buttons["Close story"].firstMatch },
              close: { $0.buttons["Close story"].firstMatch }),
        Route(name: "pacts", payload: "route=pacts",
              screen: { $0.staticTexts["TWO PEOPLE · ONE WINDOW"] },
              close: { $0.buttons["pacts.close"].firstMatch }),
        Route(name: "home", payload: "route=home", screen: nil, close: nil),
        Route(name: "grove", payload: "route=grove", screen: nil, close: nil),
    ]

    private func pushURL(_ payload: String) -> URL { URL(string: "frisfocus://harness/push?\(payload)")! }

    @MainActor
    private func waitForHome(_ app: XCUIApplication, _ why: String, file: StaticString = #filePath, line: UInt = #line) {
        let band = app.buttons["sun.scoreBand"].firstMatch
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: app.buttons["nav.home"])
        XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: 15), .completed, why, file: file, line: line)
        XCTAssertTrue(band.exists, why, file: file, line: line)
    }

    @MainActor
    private func assertOpened(_ route: Route, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        guard let screen = route.screen else {
            // Home is the destination: no cover, Home in front.
            Thread.sleep(forTimeInterval: 1.5)
            waitForHome(app, "\(route.name) lands on Home", file: file, line: line)
            return
        }
        XCTAssertTrue(screen(app).waitForExistence(timeout: 15), "\(route.name) push opens its screen", file: file, line: line)
        XCTAssertFalse(app.buttons["nav.home"].isHittable, "\(route.name) is in front of Home", file: file, line: line)
    }

    @MainActor
    private func close(_ route: Route, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        guard let close = route.close else { return }
        let button = close(app)
        XCTAssertTrue(button.waitForExistence(timeout: 8), "\(route.name) has a visible way to close", file: file, line: line)
        button.tap()
        waitForHome(app, "closing \(route.name) returns to Home", file: file, line: line)
    }

    // MARK: REQ-050

    @MainActor
    func testEveryRouteFromColdLaunch() throws {
        for route in Self.routes {
            let app = XCUIApplication.harness("routing", extra: ["-FFPushTap", route.payload])
            app.launch()
            assertOpened(route, in: app)
            app.terminate()
        }
    }

    @MainActor
    func testEveryRouteFromForeground() throws {
        let app = XCUIApplication.harness("routing")
        app.launch()
        waitForHome(app, "Home first")
        for route in Self.routes {
            app.open(pushURL(route.payload))
            assertOpened(route, in: app)
            close(route, in: app)
        }
    }

    // MARK: REQ-051

    @MainActor
    func testPushedScreensClosable() throws {
        let app = XCUIApplication.harness("routing")
        app.launch()
        waitForHome(app, "Home first")

        for route in Self.routes where route.screen != nil {
            app.open(pushURL(route.payload))
            assertOpened(route, in: app)
            // A visible way out, and it leads back to Home — not to some
            // other screen the push stacked up (a thread closes its inbox
            // too; the pacts list says Done, not "Back to Friends").
            close(route, in: app)
            if route.name != "milestone" {   // its title is also on Home's Milestones zone
                XCTAssertFalse(route.screen!(app).exists, "\(route.name) is fully closed")
            }
            XCTAssertTrue(app.buttons["sun.scoreBand"].firstMatch.exists, "\(route.name) closes onto Home")
        }
    }

    // MARK: REQ-052

    @MainActor
    func testInvalidTargetFallback() throws {
        let app = XCUIApplication.harness("routing")
        app.launch()
        waitForHome(app, "Home first")

        let cases: [(payload: String, message: String, back: String)] = [
            ("route=circle&circleId=\(Self.gone)", "This circle is no longer available", "Back to circles"),
            ("route=circle&circleId=not-a-circle", "This circle link is no longer valid.", "Done"),
            ("route=golden&circleId=not-a-circle", "This Golden Hour link is no longer valid.", "Done"),
            ("route=milestone&milestoneId=\(Self.gone)", "This milestone was completed or removed.", "Done"),
            ("route=thread&peerId=\(Self.gone)", "This conversation is no longer available.", "Done"),
        ]
        for c in cases {
            app.open(pushURL(c.payload))
            XCTAssertTrue(app.anyElement(containing: c.message).waitForExistence(timeout: 15),
                          "fallback for \(c.payload)")
            let back = app.buttons[c.back].firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 3), "a way back from \(c.payload)")
            back.tap()
            waitForHome(app, "back home from \(c.payload)")
        }
    }
}
