//
//  ReportUITests.swift
//  FrisFocusUITests
//
//  VISION §23: report a person (or their content) with one of five
//  reasons and an optional note. The report sheet is the same for every
//  target; this drives it from the friend row menu on the `friends`
//  scenario and reads the report row off the stub server, which must be
//  open. (What each kind of target writes is proven in
//  ModerationTests.testReportTargets and backend/tests/sql/reports.sql.)
//

import XCTest

final class ReportUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    static let ola = "00000000-0000-4000-8000-0000000000a3"
    static let jun = "00000000-0000-4000-8000-0000000000a2"

    private func openFriends(_ app: XCUIApplication) {
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.tile.friends"].waitToAppear().tap()
        app.navigationBars["Friends"].waitToAppear(10)
    }

    private func openRowMenu(_ app: XCUIApplication, _ name: String) {
        let more = app.buttons["More for \(name)"]
        var swipes = 0
        while !(more.exists && more.isHittable) && swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        more.tap()
    }

    private func reports(_ app: XCUIApplication) -> [String] {
        let probe = app.descendants(matching: .any)["harness.server"].firstMatch
        guard probe.exists else { return [] }
        let value = probe.value as? String ?? "{}"
        let json = (try? JSONSerialization.jsonObject(with: Data(value.utf8))) as? [String: [String]] ?? [:]
        return json["reportRows"] ?? []
    }

    private func waitForReport(_ app: XCUIApplication, _ row: String) -> Bool {
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            if reports(app).contains(row) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return false
    }

    // MARK: REQ-246

    @MainActor
    func testReportSheet() throws {
        let app = XCUIApplication.harness("friends")
        app.launch()
        openFriends(app)
        XCTAssertTrue(reports(app).isEmpty, "nothing reported yet")

        // The sheet: five calm reasons, a note, and Submit waits for a reason.
        openRowMenu(app, "Ola Bello")
        app.buttons["Report"].waitToAppear().tap()
        for reason in ["Spam", "Harassment or bullying", "Inappropriate or explicit", "Impersonation", "Something else"] {
            XCTAssertTrue(app.buttons[reason].waitForExistence(timeout: 8), "reason: \(reason)")
        }
        XCTAssertFalse(app.buttons["Submit report"].isEnabled, "Submit waits for a reason")

        // A reason and a note.
        app.buttons["Harassment or bullying"].tap()
        XCTAssertTrue(app.buttons["Submit report"].isEnabled)
        let note = app.textViews["report.note"].exists ? app.textViews["report.note"] : app.textFields["report.note"]
        note.waitToAppear().tap()
        note.typeText("keeps messaging me")
        app.buttons["Submit report"].tap()
        XCTAssertTrue(
            waitForReport(app, "\(Self.ola)|-|-|open|Harassment or bullying|keeps messaging me"),
            "the report is filed open with its reason and note: \(reports(app))"
        )
        XCTAssertTrue(app.buttons["More for Ola Bello"].waitForExistence(timeout: 8), "the sheet closes and the friendship stays")

        // A reason alone is enough: no note is stored.
        openRowMenu(app, "Jun Park")
        app.buttons["Report"].waitToAppear().tap()
        app.buttons["Something else"].waitToAppear().tap()
        app.buttons["Submit report"].tap()
        XCTAssertTrue(
            waitForReport(app, "\(Self.jun)|-|-|open|Something else|-"),
            "a report without a note is filed too: \(reports(app))"
        )
        XCTAssertEqual(reports(app).count, 2)
    }
}
