//
//  EventsUITests.swift
//  FrisFocusUITests
//
//  Circle events (VISION §16), driven through the app: create an event in
//  "Morning Pages", RSVP to Maya's "Sunrise run", the Home glance, and the
//  empty state.
//

import XCTest

final class EventsUITests: XCTestCase {

    private let circle = "00000000-0000-4000-8000-0000000000c1"
    private let maya = "00000000-0000-4000-8000-0000000000a1"
    private let me = "00000000-0000-4000-8000-000000000001"

    override func setUp() { continueAfterFailure = false }

    private func probe(_ app: XCUIApplication) -> [String: Any] {
        let value = app.descendants(matching: .any)["harness.events"].firstMatch.value as? String ?? "{}"
        return (try? JSONSerialization.jsonObject(with: Data(value.utf8))) as? [String: Any] ?? [:]
    }

    private func waitForProbe(_ app: XCUIApplication, _ what: String, _ ok: ([String: Any]) -> Bool) -> [String: Any] {
        let deadline = Date().addingTimeInterval(12)
        var last: [String: Any] = [:]
        while Date() < deadline {
            last = probe(app)
            if ok(last) { return last }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        XCTFail("timed out waiting for \(what): \(last)")
        return last
    }

    private func scrollTo(_ app: XCUIApplication, _ element: XCUIElement, max: Int = 10) {
        var n = 0
        while !(element.exists && element.isHittable) && n < max { app.swipeUp(); n += 1 }
    }

    private func openCircle(_ scenario: String) -> XCUIApplication {
        let app = XCUIApplication.harness(scenario, extra: ["-FFPushTap", "route=circle&circleId=\(circle)"])
        app.launch()
        XCTAssertTrue(app.anyElement(containing: "Morning Pages").waitForExistence(timeout: 20), "the circle opens")
        return app
    }

    // MARK: REQ-192

    @MainActor
    func testCreateEvent() throws {
        let app = openCircle("eventsEmpty")
        let newEvent = app.buttons["New event"].firstMatch
        scrollTo(app, newEvent)
        newEvent.waitToAppear(10).tap()

        let title = app.textFields["What is it? (e.g. 5-mile run)"].waitToAppear(10)
        title.tap()
        title.typeText("Sunrise run")
        let place = app.textFields["Location"]
        place.tap()
        place.typeText("Riverside")

        // Repeat weekly.
        let repeats = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Repeats'")).firstMatch
        scrollTo(app, repeats)
        repeats.tap()
        app.buttons["Weekly"].firstMatch.waitToAppear(5).tap()

        // Link a circle task.
        let task = app.buttons["eventTask.Write three pages"].firstMatch
        scrollTo(app, task)
        task.tap()
        XCTAssertTrue(task.waitForValue("linked"), "the task is linked")

        // The reminder: 30 min before is the default.
        let remind = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remind me'")).firstMatch
        scrollTo(app, remind)
        XCTAssertTrue(remind.label.contains("30 min before"), remind.label)

        app.navigationBars["New event"].buttons["Add"].tap()

        // The event's page opens; the server holds it as entered.
        XCTAssertTrue(app.descendants(matching: .any)["harness.events"].waitForExistence(timeout: 10), "the event opens")
        let state = waitForProbe(app, "the event on the server") { p in
            ((p["events"] as? [[String: Any]]) ?? []).contains { $0["title"] as? String == "Sunrise run" }
        }
        let event = try XCTUnwrap(((state["events"] as? [[String: Any]]) ?? []).first { $0["title"] as? String == "Sunrise run" })
        XCTAssertEqual(event["location"] as? String, "Riverside")
        XCTAssertEqual(event["repeat"] as? String, "weekly")
        XCTAssertFalse((event["linkedTask"] as? String ?? "").isEmpty, "linked to the circle task: \(state["eventWrites"] ?? "")")
        XCTAssertEqual(event["reminder"] as? Int, 30)
        let id = try XCTUnwrap(event["id"] as? String).uppercased()

        // Members see it (pushed to Maya), and my reminder is pending.
        let after = waitForProbe(app, "the push and the reminder") { p in
            ((p["pushes"] as? [String]) ?? []).contains("circle_event:\(self.maya)")
                && ((p["pendingReminders"] as? [String]) ?? []).contains { $0.uppercased().hasSuffix(id) }
        }
        XCTAssertFalse(((after["pushes"] as? [String]) ?? []).contains("circle_event:\(me)"), "not pushed to me")
        XCTAssertTrue(((after["rsvps"] as? [String]) ?? []).contains("\(me):going"), "the creator is going")
        XCTAssertTrue(app.anyElement(containing: "Sunrise run").exists)
    }

    // MARK: REQ-193

    @MainActor
    func testRSVP() throws {
        let app = openCircle("events")
        let row = app.anyElement(containing: "Sunrise run")
        scrollTo(app, row)
        row.waitToAppear(15).tap()

        let going = app.buttons["rsvp.going"].waitToAppear(10)
        let maybe = app.buttons["rsvp.maybe"]
        let cant = app.buttons["rsvp.cant"]
        XCTAssertEqual(going.value as? String, "1", "Maya is going")
        XCTAssertEqual(maybe.value as? String, "0")

        maybe.tap()
        XCTAssertTrue(maybe.waitForValue("1"), "the Maybe tally updates")
        XCTAssertEqual(going.value as? String, "1")
        _ = waitForProbe(app, "my Maybe on the server") { (($0["rsvps"] as? [String]) ?? []).contains("\(self.me):maybe") }

        going.tap()
        XCTAssertTrue(going.waitForValue("2"), "the Going tally updates")
        XCTAssertEqual(maybe.value as? String, "0")
        let state = waitForProbe(app, "my Going on the server") { (($0["rsvps"] as? [String]) ?? []).contains("\(self.me):going") }
        XCTAssertTrue(((state["rsvps"] as? [String]) ?? []).contains("\(maya):going"), "Maya's answer stands")

        cant.tap()
        XCTAssertTrue(cant.waitForValue("1"))
        XCTAssertTrue(going.waitForValue("1"))
        _ = waitForProbe(app, "my Can't on the server") { (($0["rsvps"] as? [String]) ?? []).contains("\(self.me):cant") }
    }

    // MARK: REQ-197

    @MainActor
    func testGlanceAndEmpty() throws {
        let app = XCUIApplication.harness("events")
        app.launch()
        let glance = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sunrise run'")).firstMatch
        XCTAssertTrue(glance.waitForExistence(timeout: 25), "the glance names the event")
        XCTAssertTrue(glance.label.contains("Morning Pages") || app.anyElement(containing: "Morning Pages").exists)
        tapUntil(glance, app.buttons["rsvp.going"])
        XCTAssertTrue(app.buttons["rsvp.going"].waitForExistence(timeout: 10), "it opens the event's page: " + String(app.debugDescription.prefix(4000)))
        XCTAssertTrue(app.anyElement(containing: "Riverside").exists)
        app.terminate()

        let empty = openCircle("eventsEmpty")
        let none = empty.anyElement(containing: "No events yet")
        scrollTo(empty, none)
        XCTAssertTrue(none.waitForExistence(timeout: 10), "an empty circle says so")
    }
}

/// Taps `element` until `opens` appears: a Home that is still settling
/// (first sync landing) can swallow the first tap on a banner.
func tapUntil(_ element: XCUIElement, _ opens: XCUIElement, tries: Int = 3) {
    // The social notification prime ("Want a quiet note…") can sit over
    // the top of Home; answer it first.
    let app = XCUIApplication()
    let noThanks = app.buttons["No thanks"].firstMatch
    if noThanks.waitForExistence(timeout: 3) { noThanks.tap() }
    for _ in 0..<tries {
        guard element.exists, element.isHittable else { break }
        element.tap()
        if opens.waitForExistence(timeout: 4) { return }
    }
}

extension XCUIElement {
    func waitForValue(_ value: String, timeout: TimeInterval = 8) -> Bool {
        let predicate = NSPredicate(format: "value == %@", value)
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: self)], timeout: timeout) == .completed
    }
}
