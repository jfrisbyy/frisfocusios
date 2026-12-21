//
//  TimeMachineUITests.swift
//  FrisFocusUITests
//
//  REQ-064..067: tapping the date opens a day picker. A past day turns
//  Home into that day's snapshot (with a way back), edits there ask
//  first and rescore that day, a future day lists its plan with
//  quick-add, and an empty past day says so.
//
//  `timeMachine` = `home` plus a full yesterday (see Scenarios+Sun.swift):
//  42 (seed) + "Morning pages" 10 with a photo proof + "Post the demo to
//  the band" 3 + a milestone step, a note, and an undone "Evening
//  stretch" (6). `home` seeds entries only on the last three days and a
//  to-do "Doctor — annual physical" two days ahead.
//

import XCTest

final class TimeMachineUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private var cal: Calendar { Calendar.current }

    // MARK: Helpers

    private func openPicker(_ app: XCUIApplication) {
        app.buttons["Open day picker"].firstMatch.waitToAppear(15).tap()
        app.datePickers.firstMatch.waitToAppear()
    }

    /// Taps `offset` days from today in the graphical calendar, paging
    /// months when needed.
    private func pickDay(_ app: XCUIApplication, offset: Int) {
        let today = cal.startOfDay(for: Date())
        let target = cal.date(byAdding: .day, value: offset, to: today)!
        let months = cal.dateComponents([.month],
                                        from: cal.dateInterval(of: .month, for: today)!.start,
                                        to: cal.dateInterval(of: .month, for: target)!.start).month ?? 0
        for _ in 0..<abs(months) {
            app.datePickers.buttons[months > 0 ? "Next Month" : "Previous Month"].firstMatch.waitToAppear().tap()
            Thread.sleep(forTimeInterval: 0.6)
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMMM"
        let month = f.string(from: target)
        let day = cal.component(.day, from: target)
        // "Monday, December 22" (en_US) or "Monday 22 December" (en_GB).
        let pattern = ".*\\b(\(month) \(day)|\(day) \(month))\\b.*"
        let button = app.datePickers.buttons.matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch
        button.waitToAppear()
        button.tap()
    }

    private func scoreValue(_ app: XCUIApplication) -> String {
        app.buttons["sun.scoreBand"].firstMatch.value as? String ?? ""
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<10 where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.isHittable, "\(element) can be reached")
    }

    private func inside(_ container: XCUIElement, containing text: String) -> XCUIElement {
        container.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func pastTask(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(identifier: "pastDay.task").matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    // MARK: Tests

    func testPastDaySnapshot() {
        let app = XCUIApplication.harness("timeMachine")
        app.launch()
        app.buttons["sun.scoreBand"].firstMatch.waitToAppear(15)
        XCTAssertEqual(scoreValue(app), "32 of 50 points today")

        openPicker(app)
        pickDay(app, offset: -1)

        // Home becomes yesterday: the banner, and the sun reads yesterday's score.
        app.staticTexts["VIEWING A PAST DAY"].waitToAppear()
        XCTAssertTrue(app.buttons["Back to today"].firstMatch.exists)
        XCTAssertFalse(app.datePickers.firstMatch.exists, "the picker closed")
        XCTAssertEqual(scoreValue(app), "55 of 50 points today")

        let record = app.otherElements["pastDay.record"]
        record.waitToAppear()

        // Every entry, with its proof.
        let entries = record.buttons.matching(identifier: "pastDay.entry")
        let proofEntry = entries.matching(NSPredicate(format: "label CONTAINS %@", "Morning pages")).firstMatch
        reveal(proofEntry, in: app)
        XCTAssertEqual(proofEntry.value as? String, "1 proof")
        XCTAssertTrue(entries.matching(NSPredicate(format: "label CONTAINS %@", "Post the demo to the band")).firstMatch.exists)
        XCTAssertTrue(entries.matching(NSPredicate(format: "label CONTAINS %@", "milestone step")).firstMatch.exists)
        proofEntry.tap()
        record.otherElements["pastDay.proof"].waitToAppear()

        // Tasks, to-dos, notes and milestone movement of that day.
        XCTAssertEqual(pastTask(app, "Morning pages").value as? String, "done")
        XCTAssertEqual(pastTask(app, "Evening stretch").value as? String, "not done")
        XCTAssertTrue(record.staticTexts["To-dos that day"].exists || inside(record, containing: "To-dos that day").exists)
        XCTAssertTrue(inside(record, containing: "Post the demo to the band").exists)
        XCTAssertTrue(app.anyElement(containing: "Yesterday the bridge finally landed.").exists, "the day's note")
        XCTAssertTrue(inside(record, containing: "Finish 3 demos · step checked: Rough mix of track two").exists,
                      "milestone movement")

        // Back to today.
        for _ in 0..<10 where !app.buttons["Back to today"].firstMatch.isHittable { app.swipeDown() }
        app.buttons["Back to today"].firstMatch.tap()
        app.staticTexts["VIEWING A PAST DAY"].waitToVanish()
        XCTAssertFalse(record.exists)
        XCTAssertEqual(scoreValue(app), "32 of 50 points today")
    }

    func testEditPastDayConfirms() {
        let app = XCUIApplication.harness("timeMachine")
        app.launch()
        openPicker(app)
        pickDay(app, offset: -1)
        app.staticTexts["VIEWING A PAST DAY"].waitToAppear()
        XCTAssertEqual(scoreValue(app), "55 of 50 points today")

        let stretch = pastTask(app, "Evening stretch")
        reveal(stretch, in: app)

        // Asked first; cancelling changes nothing.
        stretch.tap()
        let alert = app.alerts["Editing a previous day"]
        alert.waitToAppear()
        alert.buttons["Cancel"].tap()
        alert.waitToVanish()
        XCTAssertEqual(stretch.value as? String, "not done")
        XCTAssertEqual(scoreValue(app), "55 of 50 points today")

        // Confirmed: the change lands on that day and rescores it.
        stretch.tap()
        alert.waitToAppear()
        alert.buttons["Edit this day"].tap()
        alert.waitToVanish()
        XCTAssertEqual(stretch.value as? String, "done")
        XCTAssertEqual(scoreValue(app), "61 of 50 points today")

        // Today is untouched.
        for _ in 0..<10 where !app.buttons["Back to today"].firstMatch.isHittable { app.swipeDown() }
        app.buttons["Back to today"].firstMatch.tap()
        app.staticTexts["VIEWING A PAST DAY"].waitToVanish()
        XCTAssertEqual(scoreValue(app), "32 of 50 points today")
    }

    func testFutureDay() {
        let app = XCUIApplication.harness("home")
        app.launch()
        openPicker(app)

        // Two days ahead: the scheduled to-do is listed; still on the picker, not the time machine.
        pickDay(app, offset: 2)
        app.anyElement(containing: "Doctor — annual physical").waitToAppear()
        XCTAssertFalse(app.staticTexts["future.empty"].exists)
        XCTAssertFalse(app.staticTexts["VIEWING A PAST DAY"].exists)

        // Four days ahead: nothing yet; quick-add plans it.
        pickDay(app, offset: 4)
        let empty = app.staticTexts["future.empty"]
        empty.waitToAppear()
        XCTAssertEqual(empty.label, "Nothing planned yet.")

        let field = app.textFields["future.quickAdd"]
        field.waitToAppear().tap()
        field.typeText("Pick up the new strings")
        let add = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Add to ")).firstMatch
        if !add.isHittable { app.swipeUp() }
        add.tap()
        app.anyElement(containing: "Pick up the new strings").waitToAppear()
        empty.waitToVanish()

        // It belongs to that day only.
        pickDay(app, offset: 2)
        app.anyElement(containing: "Doctor — annual physical").waitToAppear()
        XCTAssertFalse(app.anyElement(containing: "Pick up the new strings").exists)
    }

    func testEmptyPastDay() {
        let app = XCUIApplication.harness("home")
        app.launch()
        openPicker(app)
        pickDay(app, offset: -5)

        app.staticTexts["VIEWING A PAST DAY"].waitToAppear()
        XCTAssertEqual(scoreValue(app), "0 of 50 points today")
        let empty = app.otherElements["pastDay.record"].staticTexts["pastDay.empty"]
        empty.waitToAppear()
        XCTAssertEqual(empty.label, "No activity logged this day.")
    }
}
