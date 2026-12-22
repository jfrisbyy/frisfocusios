//
//  ProofLibraryUITests.swift
//  FrisFocusUITests
//
//  VISION §20. Scenario `library`: five archived proofs on home.
//    1. "Lift — push day" task, kept only      2. same task, sent to a friend
//    3. a note, kept only                      4. a milestone, sent to a circle
//    5. tied to nothing, kept only
//  REQ-223: the filters narrow the grid correctly.
//  REQ-225: deleting says it removes only the library copy.
//

import XCTest

final class ProofLibraryUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    private func openLibrary(_ app: XCUIApplication) {
        app.buttons["nav.home"].waitToAppear(25)
        app.buttons["nav.profile"].tap()
        app.buttons["quickcard.tile.proofLibrary"].waitToAppear().tap()
        app.navigationBars["Proof library"].waitToAppear(8)
        app.buttons.matching(identifier: "proof.tile").firstMatch.waitToAppear(8)
    }

    @MainActor
    private func tiles(_ app: XCUIApplication) -> Int {
        app.buttons.matching(identifier: "proof.tile").count
    }

    @MainActor
    private func waitForTiles(_ app: XCUIApplication, _ expected: Int, _ message: String,
                              file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(6)
        while tiles(app) != expected, Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
        XCTAssertEqual(tiles(app), expected, message, file: file, line: line)
    }

    /// A filter pill, scrolled into view first (the row is wider than the screen).
    @MainActor
    private func pill(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let element = app.buttons["proof.filter.\(label)"]
        let width = app.windows.firstMatch.frame.width
        // Drag the row itself, from a pill that is on screen.
        func drag(left: Bool) {
            let grab = ["Just for me", "Shared", "Tasks", "Milestones", "All"]
                .map { app.buttons["proof.filter.\($0)"] }
                .first { $0.exists && $0.frame.minX > 8 && $0.frame.maxX < width - 8 }
            guard let grab else { return }
            let start = grab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let end = start.withOffset(CGVector(dx: left ? -260 : 260, dy: 0))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        for _ in 0..<4 where element.exists && element.frame.maxX > width - 6 { drag(left: true) }
        for _ in 0..<4 where element.exists && element.frame.minX < 6 { drag(left: false) }
        return element
    }

    @MainActor
    func testFilters() throws {
        let app = XCUIApplication.harness("library", reset: true)
        app.launch()
        openLibrary(app)

        waitForTiles(app, 5, "All: every proof the person made")

        // Where it went.
        pill(app, "Just for me").waitToAppear().tap()
        waitForTiles(app, 3, "Just for me: the three that never left")
        pill(app, "Shared").waitToAppear().tap()
        waitForTiles(app, 2, "Shared: the one sent to a friend and the one to a circle")

        // What it was tied to: a task, a note, a milestone.
        pill(app, "Tasks").waitToAppear().tap()
        pill(app, "Lift — push day").waitToAppear().tap()
        waitForTiles(app, 2, "The task: both of its proofs, kept and sent")
        XCTAssertTrue(pill(app, "Lift — push day").isSelected)

        pill(app, "Milestones").tap()
        pill(app, "Finish 3 demos").waitToAppear().tap()
        waitForTiles(app, 1, "The milestone: its one proof")

        pill(app, "Notes").tap()
        pill(app, "Grandma's recipe card").waitToAppear().tap()
        waitForTiles(app, 1, "The note: its one proof")

        // Back to everything.
        pill(app, "All").tap()
        waitForTiles(app, 5, "All again")
    }

    @MainActor
    func testDeleteConfirmCopy() throws {
        let app = XCUIApplication.harness("library", reset: true)
        app.launch()
        openLibrary(app)
        waitForTiles(app, 5, "five proofs to start")

        // The one that was sent to a friend ("Shared" holds two; the first is newest).
        pill(app, "Shared").waitToAppear().tap()
        waitForTiles(app, 2, "two went out")
        app.buttons.matching(identifier: "proof.tile").firstMatch.press(forDuration: 1.2)
        app.buttons["Remove from library"].waitToAppear(5).tap()

        // The confirm says exactly what goes and what stays.
        XCTAssertTrue(app.anyElement(containing: "removes only your library copy").waitForExistence(timeout: 5),
                      "the confirm says only the library copy is removed")
        XCTAssertTrue(app.anyElement(containing: "stay with the people who got them").exists,
                      "and that recipients keep theirs")

        // Confirm removes that one proof only.
        app.buttons["Remove from library"].waitToAppear(5).tap()
        waitForTiles(app, 1, "the confirmed proof leaves the grid")
        pill(app, "All").tap()
        waitForTiles(app, 4, "the other four are untouched")
    }
}
