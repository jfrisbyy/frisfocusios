//
//  AgendaUITests.swift
//  FrisFocusUITests
//
//  REQ-080: in the agenda, items dragged between Morning, Afternoon,
//  Evening and the Anytime tray keep their new place, and choosing the
//  agenda as the default day view survives a relaunch.
//  REQ-083: the week schedule shows seven days with their items, and
//  arrange-by-time orders each day by its times.
//
//  `agenda` (Scenarios+Agenda.swift): daily "Morning pages" (morning),
//  "Long walk" (afternoon), "Call Mum" (evening), "Water plants" (tray).
//  `week`: daily "Evening swim" 18:00 and "Early pages" 07:00, "Lift
//  weights" Mon + Wed, "Saturday market" Sat 10:00.
//

import XCTest

final class AgendaUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Helpers

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func band(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        el(app, "agenda.band.\(name)")
    }

    private func item(_ title: String, in band: XCUIElement) -> XCUIElement {
        band.descendants(matching: .any)["agenda.item.\(title)"].firstMatch
    }

    /// Scrolls until `element` sits hittable in the middle of the screen,
    /// clear of the navigation bar above and the bottom pill below.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        element.waitToAppear(15)
        let top: CGFloat = 110, bottom = app.frame.height * 0.75
        for _ in 0..<16 {
            let f = element.frame
            if element.isHittable && f.minY > top && f.maxY < bottom { break }
            if f.height > bottom - top && f.minY > top && f.minY < bottom * 0.6 && element.isHittable { break }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            let dy: CGFloat = f.minY <= top ? 150 : -150
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: dy)))
        }
        XCTAssertTrue(element.isHittable, "\(element) can be reached")
    }

    private func openAgenda(_ app: XCUIApplication) {
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        let button = app.buttons["Agenda — arrange your day in blocks and bands"].firstMatch
        reveal(button, in: app)
        button.tap()
        app.navigationBars["Agenda"].waitToAppear()
    }

    /// Carry `title` from one band onto another with a real drag: a short
    /// hold so it lifts (a long one opens the row's context menu instead),
    /// a quick carry, a hold over the target. Under load the lift can miss,
    /// so a gesture that didn't register is tried again, like a person
    /// would; the move is then confirmed on screen.
    private func move(_ title: String, from source: String, to target: String, in app: XCUIApplication) {
        let dst = band(app, target)
        for attempt in 0..<3 {
            let src = item(title, in: band(app, source))
            guard src.waitForExistence(timeout: 5) else { break }
            XCTAssertTrue(waitFor("hittable == true", dst, timeout: 10), "the \(target) band can take a drop")
            XCTAssertTrue(waitFor("hittable == true", src, timeout: 10), "\(title) can be picked up")
            // Let any animation settle; a drag that starts mid-animation never lifts.
            Thread.sleep(forTimeInterval: 1.0 + Double(attempt))
            let from = src.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let to = dst.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.55, thenDragTo: to, withVelocity: XCUIGestureVelocity(1000),
                       thenHoldForDuration: 0.5)
            if item(title, in: band(app, target)).waitForExistence(timeout: 4) { return }
            // A missed lift can leave the context menu open; put it away first.
            if app.buttons["Complete \(title)"].exists || app.buttons["Mark \(title) incomplete"].exists {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
                Thread.sleep(forTimeInterval: 0.8)
            }
        }
        XCTFail("\(title) did not move from \(source) to \(target)")
    }

    private func waitFor(_ predicate: String, _ object: Any, timeout: TimeInterval) -> Bool {
        let e = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: object)
        return XCTWaiter().wait(for: [e], timeout: timeout) == .completed
    }

    private func probe(_ app: XCUIApplication) -> [String: Any] {
        let el = app.descendants(matching: .any)["harnessProbe"].firstMatch.waitToAppear(15)
        guard let text = el.value as? String, let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            XCTFail("unreadable probe")
            return [:]
        }
        return obj
    }

    private func partOfDay(_ app: XCUIApplication, _ title: String) -> String? {
        let tasks = probe(app)["tasks"] as? [[String: Any]] ?? []
        return tasks.first { $0["title"] as? String == title }?["partOfDay"] as? String
    }

    // MARK: REQ-080

    func testDragBetweenBands() {
        let app = XCUIApplication.harness("agenda")
        app.launch()
        openAgenda(app)

        let morning = band(app, "morning"), afternoon = band(app, "afternoon")
        let evening = band(app, "evening"), tray = band(app, "anytime")
        XCTAssertTrue(item("Morning pages", in: morning).waitForExistence(timeout: 5))
        XCTAssertTrue(item("Long walk", in: afternoon).exists)
        XCTAssertTrue(item("Call Mum", in: evening).exists)
        XCTAssertTrue(item("Water plants", in: tray).exists)

        // Morning → Evening.
        move("Morning pages", from: "morning", to: "evening", in: app)
        XCTAssertTrue(item("Morning pages", in: evening).exists, "moved into the evening")
        XCTAssertFalse(item("Morning pages", in: morning).exists)

        // Tray → Afternoon.
        move("Water plants", from: "anytime", to: "afternoon", in: app)
        XCTAssertTrue(item("Water plants", in: afternoon).exists, "out of the tray, into a band")
        XCTAssertFalse(item("Water plants", in: tray).exists)

        // Evening → the Anytime tray, off the clock.
        move("Call Mum", from: "evening", to: "anytime", in: app)
        XCTAssertTrue(item("Call Mum", in: tray).exists, "into the tray")
        XCTAssertFalse(item("Call Mum", in: evening).exists)

        // The Store holds the new placement…
        app.buttons["Done"].firstMatch.tap()
        app.navigationBars["Agenda"].waitToVanish()
        XCTAssertEqual(partOfDay(app, "Morning pages"), "evening")
        XCTAssertEqual(partOfDay(app, "Water plants"), "afternoon")
        XCTAssertEqual(partOfDay(app, "Call Mum"), "anytime")
        XCTAssertEqual(partOfDay(app, "Long walk"), "afternoon", "untouched")

        // …and it survives a relaunch.
        app.relaunchKeepingState()
        openAgenda(app)
        XCTAssertTrue(item("Morning pages", in: band(app, "evening")).waitForExistence(timeout: 5))
        XCTAssertTrue(item("Water plants", in: band(app, "afternoon")).exists)
        XCTAssertTrue(item("Call Mum", in: band(app, "anytime")).exists)
        XCTAssertTrue(item("Long walk", in: band(app, "afternoon")).exists)
        XCTAssertFalse(item("Morning pages", in: band(app, "morning")).exists)
    }

    func testAgendaAsDefault() {
        let app = XCUIApplication.harness("agenda")
        app.launch()

        // Out of the box the day opens on the list, not the agenda.
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        XCTAssertFalse(app.navigationBars["Agenda"].waitForExistence(timeout: 3))

        openAgenda(app)
        let toggle = el(app, "agenda.defaultToggle")
        reveal(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "off")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "on")

        // Relaunch: the day opens straight into the agenda.
        app.relaunchKeepingState()
        XCTAssertTrue(app.navigationBars["Agenda"].waitForExistence(timeout: 20), "the agenda is the default day view")

        // Turning it off sticks too.
        let toggleAgain = el(app, "agenda.defaultToggle")
        reveal(toggleAgain, in: app)
        XCTAssertEqual(toggleAgain.value as? String, "on")
        toggleAgain.tap()
        XCTAssertEqual(toggleAgain.value as? String, "off")
        app.relaunchKeepingState()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        XCTAssertFalse(app.navigationBars["Agenda"].waitForExistence(timeout: 4), "back to the list")
    }

    // MARK: REQ-083

    func testWeekSchedule() {
        let app = XCUIApplication.harness("week")
        app.launch()
        openAgenda(app)
        let weekButton = app.buttons["The week"].firstMatch
        reveal(weekButton, in: app)
        weekButton.tap()
        app.navigationBars["This week"].waitToAppear()

        // Seven days, each with its own items (weekday 1 = Sunday … 7 = Saturday).
        for weekday in 1...7 {
            let day = el(app, "week.day.\(weekday)")
            reveal(day, in: app)
            let rows = day.descendants(matching: .any)
            XCTAssertTrue(rows["week.row.Early pages"].exists, "daily task on day \(weekday)")
            XCTAssertTrue(rows["week.row.Evening swim"].exists, "daily task on day \(weekday)")
            XCTAssertEqual(rows["week.row.Lift weights"].exists, weekday == 2 || weekday == 4,
                           "Mon + Wed only (day \(weekday))")
            XCTAssertEqual(rows["week.row.Saturday market"].exists, weekday == 7, "Saturday only (day \(weekday))")
        }

        // Arrange by time: each day reads in time order with its times shown.
        let arrange = app.buttons["Arrange each day by time"].firstMatch
        reveal(arrange, in: app)
        arrange.tap()
        XCTAssertTrue(app.buttons["Switch off time arrangement"].waitForExistence(timeout: 5))
        for weekday in [2, 7] {
            let day = el(app, "week.day.\(weekday)")
            reveal(day, in: app)
            let rows = day.descendants(matching: .any)
            let early = rows["week.row.Early pages"], late = rows["week.row.Evening swim"]
            XCTAssertLessThan(early.frame.minY, late.frame.minY, "07:00 before 18:00 on day \(weekday)")
            XCTAssertTrue(rows["week.time.Early pages"].exists, "the time is shown")
            if weekday == 7 {
                let market = rows["week.row.Saturday market"]
                XCTAssertLessThan(early.frame.minY, market.frame.minY)
                XCTAssertLessThan(market.frame.minY, late.frame.minY, "10:00 sits between them")
            } else {
                XCTAssertTrue(rows["week.row.Lift weights"].exists)
                XCTAssertLessThan(late.frame.minY, rows["week.row.Lift weights"].frame.minY,
                                  "untimed items follow the timed ones")
            }
        }
    }
}
