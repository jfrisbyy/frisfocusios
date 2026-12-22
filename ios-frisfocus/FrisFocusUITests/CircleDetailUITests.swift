//
//  CircleDetailUITests.swift
//  FrisFocusUITests
//
//  VISION §15 circle detail, in the one synced room: a collective
//  circle's shared number, a witness circle's "In the room", and the
//  "Our story" timeline. Scenarios in Harness/Scenarios+Circles.swift.
//

import XCTest

final class CircleDetailUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func button(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func reveal(_ app: XCUIApplication, _ element: XCUIElement, maxSwipes: Int = 10) {
        var n = 0
        while !(element.exists && element.isHittable) && n < maxSwipes { app.swipeUp(); n += 1 }
    }

    func openFromFriends(_ app: XCUIApplication, _ name: String) {
        app.buttons["nav.friends"].waitToAppear(25).tap()
        let card = button(app, containing: name)
        reveal(app, card)
        card.waitToAppear(15).tap()
        app.buttons["Back to Circles"].firstMatch.waitToAppear(15)
    }

    // MARK: REQ-183 — parallel

    @MainActor
    func testParallel() throws {
        let app = XCUIApplication.harness("social")
        app.launch()
        openFromFriends(app, "Morning Pages")
        XCTAssertTrue(app.staticTexts["The work"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["circleWork.scope.today"].exists && app.buttons["circleWork.scope.overall"].exists,
                      "Today / Overall")
        let circleToday = app.staticTexts["The circle today"]
        reveal(app, circleToday)
        XCTAssertTrue(circleToday.exists)
        XCTAssertTrue(button(app, containing: "Maya Reyes, 0 of 2").exists, "each member's done of total")

        // Check off.
        app.swipeDown(); app.swipeDown()
        app.buttons["Mark done"].firstMatch.waitToAppear().tap()
        XCTAssertTrue(app.buttons["Mark not done"].firstMatch.waitForExistence(timeout: 5), "checked off")
        let mine = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '1 of 2'")).firstMatch
        reveal(app, mine)
        XCTAssertTrue(mine.exists, "my progress counts it")
        app.swipeDown(); app.swipeDown()
        app.buttons["circleWork.scope.overall"].tap()
        XCTAssertTrue(app.buttons["circleWork.scope.overall"].isSelected)

        // Hold a task: link it to one of my own, or add it to the story.
        let row = app.staticTexts["Read one chapter"].firstMatch
        row.press(forDuration: 1.2)
        app.buttons["Link to your season task"].waitToAppear(5).tap()
        XCTAssertTrue(app.staticTexts["LINK A CIRCLE TASK"].waitForExistence(timeout: 8), "the link picker opens")
        app.swipeDown(velocity: .fast)
        app.staticTexts["LINK A CIRCLE TASK"].waitToVanish()
        app.staticTexts["Read one chapter"].firstMatch.press(forDuration: 1.2)
        app.buttons["Add to story"].waitToAppear(5).tap()
        XCTAssertTrue(app.buttons["Close capture"].waitForExistence(timeout: 10), "add to story opens the camera")
    }

    // MARK: REQ-184 — collective

    @MainActor
    func testCollective() throws {
        // Maya logs 7 miles from her phone 30 seconds in.
        let app = XCUIApplication.harness("circleCollective", extra: ["-FFServerEvent", "mayaLogsMiles@30"])
        app.launch()
        openFromFriends(app, "Miles Together")
        XCTAssertTrue(app.staticTexts["15"].waitForExistence(timeout: 10), "the shared total starts at 15")
        XCTAssertTrue(app.anyElement(containing: "/ 100 miles").exists, "toward the target")

        let add5 = app.buttons["Add 5"]
        reveal(app, add5)
        add5.tap()
        XCTAssertTrue(app.staticTexts["20"].waitForExistence(timeout: 10), "my contribution moves the bar")
        XCTAssertTrue(app.anyElement(containing: "you: 10 miles").waitForExistence(timeout: 5), "my total")

        // Maya's contribution reaches my device.
        XCTAssertTrue(app.staticTexts["27"].waitForExistence(timeout: 40), "another member's contribution updates the bar")
        XCTAssertTrue(app.anyElement(containing: "17 miles").exists, "and Maya's total")
    }

    // MARK: REQ-185 — witness

    @MainActor
    func testWitness() throws {
        let app = XCUIApplication.harness("circleWitness")
        app.launch()
        openFromFriends(app, "Quiet Room")
        XCTAssertTrue(app.staticTexts["In the room"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["4 PRESENT"].exists, "N present")
        for name in ["You", "Maya Reyes", "Jun Park", "Ola Bello"] {
            XCTAssertTrue(button(app, containing: name).exists, "\(name) is in the room")
        }
        XCTAssertFalse(app.anyElement(containing: "%").exists, "no progress readout in a witness room")
    }

    // MARK: REQ-190 — Our story

    @MainActor
    func testOurStory() throws {
        let app = XCUIApplication.harness("circleStory")
        app.launch()
        openFromFriends(app, "Morning Pages")
        app.buttons["Our story"].firstMatch.tap()
        let chapters = app.descendants(matching: .any).matching(identifier: "ourStory.chapter")
        XCTAssertTrue(chapters.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(chapters.count, 4, "every chapter is kept")
        let labels = (0..<chapters.count).map { chapters.element(boundBy: $0).label }
        XCTAssertEqual(labels, ["Back to the list, Now", "Just present, Returned", "Shared list, Set aside", "Shared number, Completed"],
                       "newest first, each with how it ended")
        XCTAssertTrue(app.anyElement(containing: "Nothing here is ever deleted").exists)
    }
}
