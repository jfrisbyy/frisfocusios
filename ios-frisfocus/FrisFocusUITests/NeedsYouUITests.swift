//
//  NeedsYouUITests.swift
//  FrisFocusUITests
//
//  REQ-094: each Needs You card action does its thing — Open hands the
//  routine to Cadence, Log it logs the task, "Not today" and "Snooze til
//  evening" put the card away, Start focus opens a focus block on the
//  task — and the put-away cards stay away across a relaunch that day.
//  REQ-095: with nothing needing attention inside the hours, the section
//  says "You're where you need to be today."
//
//  Scenarios (Scenarios+NeedsYou.swift), launched at a fixed 2 PM
//  (`-FFNow 14:00`) so the 10 AM–10 PM window is open whenever this runs.
//

import XCTest

final class NeedsYouUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private let lead = "Mix the single"
    private let inbox = "Inbox to zero"
    private let lift = "Lift"
    private let routine = "Wind down"

    // MARK: Helpers

    private func card(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons["needsYou.card.\(title)"].firstMatch
    }

    /// Scrolls the home until the element sits comfortably on screen.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<15 where !(element.waitForExistence(timeout: 1) && element.isHittable
                                && element.frame.maxY < app.frame.height * 0.72) {
            // From the left page margin: the plan rows own their drags.
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.62))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -260)))
            // Let the scroll settle so the frame read next is where it stays.
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertTrue(element.isHittable, "\(element) can be reached")
    }

    private func expand(_ app: XCUIApplication, _ title: String) {
        let c = card(app, title)
        reveal(c, in: app)
        c.tap()
    }

    private func action(_ app: XCUIApplication, _ kind: String, on title: String) -> XCUIElement {
        let el = app.buttons["needsYou.\(kind).\(title)"].firstMatch
        el.waitToAppear()
        reveal(el, in: app)
        return el
    }

    private func later(_ app: XCUIApplication, _ kind: String, on title: String) {
        action(app, "later", on: title).tap()
        action(app, kind, on: title).tap()
    }

    private func needsYou(_ app: XCUIApplication) -> [String: Any] {
        let el = app.descendants(matching: .any)["harnessProbe"].firstMatch.waitToAppear(15)
        guard let text = el.value as? String, let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            XCTFail("unreadable probe")
            return [:]
        }
        return obj["needsYou"] as? [String: Any] ?? [:]
    }

    private func eventually(_ timeout: TimeInterval = 5, _ check: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !check() && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.25)) }
        return check()
    }

    // MARK: REQ-094

    func testCardActions() {
        let app = XCUIApplication.harness("needsYou", extra: ["-FFNow", "14:00"])
        app.launch()

        card(app, lead).waitToAppear(15)
        XCTAssertEqual(needsYou(app)["cards"] as? [String], [lead, routine, inbox, lift],
                       "the cards, ranked as the Store ranks them")

        // Open: the routine card hands that routine to Cadence.
        expand(app, routine)
        action(app, "open", on: routine).tap()
        let routineURL = "cadence://run?routineId=00000000-0000-4000-8000-0000000000E1"
        XCTAssertTrue(eventually { (self.needsYou(app)["openedURLs"] as? [String]) == [routineURL] },
                      "opened \(String(describing: needsYou(app)["openedURLs"]))")
        app.activate()

        // Not today: the card goes, nothing is logged.
        expand(app, inbox)
        later(app, "notToday", on: inbox)
        card(app, inbox).waitToVanish()
        XCTAssertEqual(needsYou(app)["loggedToday"] as? [String], [])

        // Log it: the task is logged and its card leaves.
        expand(app, lift)
        action(app, "log", on: lift).tap()
        card(app, lift).waitToVanish()
        XCTAssertEqual(needsYou(app)["loggedToday"] as? [String], [lift])

        // Snooze til evening: the card goes until 5 PM.
        later(app, "snooze", on: routine)
        card(app, routine).waitToVanish()
        XCTAssertEqual(needsYou(app)["cards"] as? [String], [lead])

        // Reopen the same day: what was put away stays away.
        app.relaunchKeepingState()
        card(app, lead).waitToAppear(15)
        XCTAssertEqual(needsYou(app)["cards"] as? [String], [lead], "dismiss and snooze hold for the day")
        for title in [inbox, routine, lift] {
            XCTAssertFalse(card(app, title).exists, "\(title) stays put away")
        }

        // Start focus: a focus block on that task.
        expand(app, lead)
        action(app, "startFocus", on: lead).tap()
        app.staticTexts["FOCUS \u{00B7} \(lead.uppercased())"].waitToAppear()
        XCTAssertTrue(app.staticTexts["of 60 minutes"].exists, "the block runs the task's own 60 minutes")
    }

    // MARK: REQ-095

    func testEmptyState() {
        let app = XCUIApplication.harness("needsYouCalm", extra: ["-FFNow", "14:00"])
        app.launch()

        let calm = app.staticTexts["You\u{2019}re where you need to be today."]
        calm.waitToAppear(15)
        reveal(calm, in: app)
        XCTAssertEqual(needsYou(app)["cards"] as? [String], [], "nothing needs attention")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'needsYou.card.'")).firstMatch.exists)
        XCTAssertFalse(app.buttons["todaysRead.prompt"].exists, "no read to offer when nothing needs you")
    }
}
