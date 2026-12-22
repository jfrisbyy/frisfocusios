//
//  TodaysReadUITests.swift
//  FrisFocusUITests
//
//  REQ-097: against the stub `todays-read` function the panel shows the
//  resting prompt, then the thinking state (the reply is held two
//  seconds), then the read with its CTA; a failing service leaves a calm
//  note; signed out, the prompt asks to sign in.
//
//  Scenarios `needsYou` / `needsYouSignedOut` (Scenarios+NeedsYou.swift)
//  at a fixed 2 PM.
//

import XCTest

final class TodaysReadUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private let readText = "The single has been waiting all week. One hour on the mix is the day."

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

    func testStates() {
        // Resting → thinking → the read with its CTA.
        var app = XCUIApplication.harness("needsYou", extra: ["-FFNow", "14:00"])
        app.launch()
        let prompt = app.buttons["todaysRead.prompt"].firstMatch
        prompt.waitToAppear(15)
        reveal(prompt, in: app)
        XCTAssertTrue(prompt.label.contains("Get a read on today"), prompt.label)
        prompt.tap()

        app.staticTexts["todaysRead.thinking"].waitToAppear(2)
        XCTAssertEqual(app.staticTexts["todaysRead.thinking"].label, "Reading your day\u{2026}")
        XCTAssertFalse(app.staticTexts["todaysRead.text"].exists, "no read while thinking")

        let read = app.staticTexts["todaysRead.text"]
        read.waitToAppear(10)
        XCTAssertEqual(read.label, readText)
        XCTAssertEqual(app.buttons["todaysRead.cta"].label, "Start the mix")
        XCTAssertFalse(app.buttons["todaysRead.prompt"].exists, "the prompt gives way to the read")
        app.staticTexts["todaysRead.thinking"].waitToVanish()

        // The service fails: a calm note, and the prompt to try again.
        app.terminate()
        app = XCUIApplication.harness("needsYou", extra: ["-FFNow", "14:00", "-FFFail", "todays-read"])
        app.launch()
        let again = app.buttons["todaysRead.prompt"].firstMatch
        again.waitToAppear(15)
        reveal(again, in: app)
        again.tap()
        let note = app.descendants(matching: .any)["todaysRead.failed"].firstMatch
        note.waitToAppear(10)
        XCTAssertTrue(note.label.contains("The read didn\u{2019}t come through"), note.label)
        XCTAssertFalse(note.label.contains("500"), "no codes in the note")
        XCTAssertFalse(app.staticTexts["todaysRead.text"].exists)
        XCTAssertTrue(app.buttons["todaysRead.prompt"].exists, "it can be asked again")

        // Signed out: the prompt asks to sign in, and opens sign-in.
        app.terminate()
        app = XCUIApplication.harness("needsYouSignedOut", extra: ["-FFNow", "14:00"])
        app.launch()
        let signIn = app.buttons["todaysRead.signIn"].firstMatch
        signIn.waitToAppear(15)
        reveal(signIn, in: app)
        XCTAssertTrue(signIn.label.contains("Sign in to get a read on today"), signIn.label)
        XCTAssertFalse(app.buttons["todaysRead.prompt"].exists)
        signIn.tap()
        app.staticTexts["Sign in to FrisFocus"].waitToAppear()
    }
}
