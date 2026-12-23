//
//  OfflineUITests.swift
//  FrisFocusUITests
//
//  VISION §28, sync and offline.
//  REQ-272: with no network a task can be completed, a note written and a
//           milestone added, and all of it reaches the account when the
//           network returns, without the app being reopened.
//  REQ-273: with no network, a social surface and the season
//           conversation say "You're offline. This will send when you're
//           back."; the line clears when the network returns.
//
//  `offline` (Harness/Scenarios+Offline.swift) is Home with a season, its
//  tasks, milestones and notes, plus Maya, Jun and Ola. The tests launch it
//  with `-FFOffline` and bring the network back by posting the Darwin
//  notification the harness listens for; `harness.offline` reports what
//  the stub server holds of the personal record.
//

import XCTest

final class OfflineUITests: XCTestCase {

    override func setUp() { continueAfterFailure = false }

    private let offlineLine = "You're offline. This will send when you're back."

    // MARK: Helpers

    private func launch(_ scenario: String = "offline", _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication.harness(scenario, extra: ["-FFOffline", "-FFNoAnimations"] + extra)
        app.launch()
        return app
    }

    private func post(_ name: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true
        )
    }

    private func networkReturns() { post("com.frisfocus.harness.online") }

    /// What the stub server holds of the personal record.
    private func cloud(_ app: XCUIApplication) -> [String: Any] {
        let el = app.descendants(matching: .any)["harness.offline"].firstMatch.waitToAppear(15)
        guard let text = el.value as? String, let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
    }

    private func waitFor(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return condition()
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        element.waitToAppear(20)
        let top: CGFloat = 110, bottom = app.frame.height * 0.7
        for _ in 0..<14 {
            let f = element.frame
            if element.isHittable && f.minY > top && f.maxY < bottom { break }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            let dy: CGFloat = f.minY <= top ? 160 : -160
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: dy)))
        }
        XCTAssertTrue(element.isHittable, "\(element) can be reached")
    }

    /// Complete a plan row: a swipe right, or its own tap when it sits low.
    private func complete(_ app: XCUIApplication, _ title: String) {
        let row = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@",
                                                   "Complete \(title)", "Mark \(title) incomplete")).firstMatch
        reveal(row, in: app)
        Thread.sleep(forTimeInterval: 0.5)
        if row.frame.maxY < app.frame.height * 0.7 {
            let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 170, dy: 0)),
                        withVelocity: .default, thenHoldForDuration: 0.05)
        } else {
            row.tap()
        }
        let done = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH 'Mark '"), object: row)
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 8), .completed, "\(title) completed")
    }

    private func offlineNote(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["offline.note"].firstMatch
    }

    // MARK: REQ-272

    func testPersonalRecordOffline() throws {
        let app = launch()
        app.buttons["nav.home"].waitToAppear(25)
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(20)

        // No network, from the first frame.
        var server = cloud(app)
        XCTAssertEqual(server["offline"] as? Bool, true)
        XCTAssertEqual((server["cloudNotes"] as? [String])?.count, 0)

        // A task is completed.
        let task = "Water the plants"
        complete(app, task)
        let probe = ProbeSnapshot(app.probe())
        let logged = (probe.raw["needsYou"] as? [String: Any])?["loggedToday"] as? [String] ?? []
        XCTAssertTrue(logged.contains(task), "the completion is kept on the phone: \(logged)")

        // A note is written.
        app.buttons["rail.note"].firstMatch.waitToAppear().tap()
        app.buttons["New note"].firstMatch.waitToAppear().tap()
        let composer = app.textViews["Quick note"].firstMatch
        composer.waitToAppear().tap()
        composer.typeText("Written with no signal")
        Thread.sleep(forTimeInterval: 1.0)
        app.buttons["Close quick note"].firstMatch
            .coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        if !composer.waitForNonExistence(timeout: 4) { app.swipeDown() }
        XCTAssertTrue(app.anyElement(containing: "Written with no signal").waitForExistence(timeout: 5),
                      "the note is on today's page")

        // A milestone is added.
        app.buttons["rail.milestones"].waitToAppear(20).tap()
        app.buttons["New milestone"].firstMatch.waitToAppear().tap()
        app.navigationBars["New milestone"].waitToAppear()
        let field = app.textFields["e.g. Release the single"]
        let title = field.waitForExistence(timeout: 5) ? field : app.textViews["e.g. Release the single"]
        title.tap()
        title.typeText("Tour the record")
        app.navigationBars["New milestone"].buttons["Save"].tap()
        app.navigationBars["New milestone"].waitToVanish()
        app.buttons["Tour the record"].waitToAppear()

        // Nothing reached the account.
        Thread.sleep(forTimeInterval: 2)
        server = cloud(app)
        XCTAssertEqual(server["offline"] as? Bool, true)
        XCTAssertFalse((server["cloudNotes"] as? [String] ?? []).contains { $0.contains("Written with no signal") })
        XCTAssertFalse((server["cloudMilestones"] as? [String] ?? []).contains("Tour the record"))

        // The network returns. Without reopening anything, it all goes up.
        networkReturns()
        XCTAssertTrue(waitFor(40) {
            let s = cloud(app)
            return (s["cloudNotes"] as? [String] ?? []).contains { $0.contains("Written with no signal") }
                && (s["cloudMilestones"] as? [String] ?? []).contains("Tour the record")
                && (s["cloudLogEntries"] as? Int ?? 0) > 0
        }, "the note, the milestone and the completion reached the account: \(cloud(app))")
        XCTAssertEqual(cloud(app)["offline"] as? Bool, false)
    }

    // MARK: REQ-273

    func testOfflineIndicator() throws {
        // A social surface: Friends.
        let app = launch("offline")
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.tile.friends"].waitToAppear().tap()
        app.navigationBars["Friends"].waitToAppear(10)

        let note = offlineNote(app).waitToAppear(10)
        XCTAssertEqual(note.label, offlineLine)

        // The network returns: the line clears on its own.
        networkReturns()
        note.waitToVanish(15)
        XCTAssertFalse(app.anyElement(containing: "You're offline").exists)

        // And it comes back if the network goes again.
        post("com.frisfocus.harness.offline")
        offlineNote(app).waitToAppear(10)
        networkReturns()
        offlineNote(app).waitToVanish(15)
        app.terminate()

        // The season conversation.
        let setup = launch("seasonSetup", [])
        setup.forkTitle.waitToAppear(45)
        setup.buttons["Talk it through"].tap()
        setup.buttons["Begin →"].waitToAppear().tap()
        let line = offlineNote(setup).waitToAppear(15)
        XCTAssertEqual(line.label, offlineLine)
        networkReturns()
        line.waitToVanish(15)
    }
}
