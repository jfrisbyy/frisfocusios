//
//  TaskTuneUITests.swift
//  FrisFocusUITests
//
//  REQ-102: when the coach fails to answer what the person said, the
//  error shows inline in the conversation and that message can be sent
//  again; the resend lands the reply.
//
//  `taskTune` (Scenarios+NeedsYou.swift): a provisional season with a
//  three-day run on "Morning pages", so the home invites a scoped talk
//  about it. The stub `task-tune` opens normally, fails the first reply
//  to something typed (500), then answers.
//

import XCTest

final class TaskTuneUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    func testErrorInline() {
        let app = XCUIApplication.harness("taskTune")
        app.launch()

        // The home's invitation into a talk about this one task.
        let invite = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "a couple of minutes")).firstMatch
        invite.waitToAppear(15)
        invite.tap()

        app.navigationBars["Talk it through"].waitToAppear()
        app.anyElement(containing: "Three mornings running").waitToAppear(10)

        let message = "Mornings are chaos this week"
        let input = app.descendants(matching: .any)["taskTune.input"].firstMatch
        input.waitToAppear().tap()
        input.typeText(message)
        app.buttons["taskTune.send"].tap()

        // The failure shows inline, in the conversation, calmly.
        let error = app.staticTexts["taskTune.error"]
        error.waitToAppear(10)
        XCTAssertTrue(error.label.contains("didn\u{2019}t go through"), error.label)
        XCTAssertFalse(error.label.contains("500") || error.label.contains("Something went wrong"), error.label)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", message)).count, 1,
                       "the message stays in the conversation")
        XCTAssertTrue(app.navigationBars["Talk it through"].exists, "still in the sheet; no alert")

        // Send it again: the reply lands and the note clears.
        let resend = app.buttons["taskTune.resend"]
        XCTAssertEqual(resend.label, "Send again")
        resend.tap()
        app.anyElement(containing: "ten minutes counts").waitToAppear(10)
        error.waitToVanish()
        XCTAssertFalse(app.buttons["taskTune.resend"].exists)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", message)).count, 1,
                       "sent again, not duplicated")
        XCTAssertTrue(app.anyElement(containing: "Shrink to 10 min").exists, "the reply's proposal is offered")
    }
}
