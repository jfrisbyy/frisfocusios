//
//  ShareUITests.swift
//  FrisFocusUITests
//
//  VISION §22, the share preview. On `shareDay`: Maya, Jun and Ola are
//  friends, Morning Pages is a circle, and two tasks are done today so the
//  day card carries their chips.
//
//  The simulator has no camera: under -FFStubCamera the shutter is a still
//  source; the preview, the destinations and the send are the app's own.
//

import XCTest

final class ShareUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private let maya = "00000000-0000-4000-8000-0000000000a1"

    private func server(_ app: XCUIApplication) -> [String: Any] {
        // The probe lives on a friend's page.
        let probe = app.descendants(matching: .any)["harness.server"].firstMatch
        guard probe.exists else { return [:] }
        let value = probe.value as? String ?? "{}"
        return (try? JSONSerialization.jsonObject(with: Data(value.utf8))) as? [String: Any] ?? [:]
    }

    private func waitFor(_ timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return condition()
    }

    // MARK: REQ-365

    @MainActor
    func testPreviewDestinations() throws {
        let app = XCUIApplication.harness("shareDay", extra: ["-FFNoAnimations", "-FFStubCamera"])
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)

        // Camera → a photo of the day card → the preview.
        app.buttons["Camera"].firstMatch.waitToAppear(15).tap()
        app.descendants(matching: .any)["Tap to photograph, hold to record"].firstMatch.waitToAppear(15).tap()

        // "Friends · 24h" is already chosen.
        let pill = app.buttons["share.audience"]
        pill.waitToAppear(15)
        XCTAssertEqual(pill.label, "Send to Friends \u{00B7} 24h. Tap to change.")
        XCTAssertTrue(app.buttons["Send to Friends \u{00B7} 24h"].exists, "Send is aimed at the story by default")

        // The two completed tasks are on the card as chips.
        let chip = app.descendants(matching: .any).matching(identifier: "share.chip").firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 8), "the day card carries its task chips")
        let chipLabels = Set(app.descendants(matching: .any).matching(identifier: "share.chip").allElementsBoundByIndex.map(\.label))
        XCTAssertTrue(chipLabels.contains("Lift \u{2014} push day"), "a chip per completed task: \(chipLabels)")
        XCTAssertEqual(chipLabels.count, 2, "two tasks are done today: \(chipLabels)")

        // Story, a circle and a friend can all be chosen together.
        pill.tap()
        let mayaRow = app.buttons["Maya Reyes"]
        let circleRow = app.buttons["Morning Pages"]
        mayaRow.waitToAppear()
        XCTAssertEqual(mayaRow.value as? String, "not selected")
        mayaRow.tap()
        XCTAssertEqual(mayaRow.value as? String, "selected")
        // Choosing a person sets the story down; it comes back with a tap.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Friends \u{00B7} 24h'")).firstMatch.tap()
        circleRow.tap()
        XCTAssertEqual(circleRow.value as? String, "selected")
        XCTAssertEqual(mayaRow.value as? String, "selected", "the friend stays chosen")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertEqual(pill.label, "Send to Friends \u{00B7} 24h + 2 others. Tap to change.",
                       "story, circle and friend together: \(pill.label)")

        // Hide task chips: they leave the card.
        let hide = app.buttons["share.hideChips"]
        XCTAssertEqual(hide.label, "Hide task chips")
        hide.tap()
        chip.waitToVanish(8)
        XCTAssertEqual(app.buttons["share.hideChips"].label, "Show task chips", "and it can be undone")
        app.buttons["share.hideChips"].tap()
        XCTAssertTrue(chip.waitForExistence(timeout: 8), "showing them again brings them back")
        app.buttons["share.hideChips"].tap()
        chip.waitToVanish(8)

        // Send: Maya gets it as a proof, and only then does it say so.
        app.buttons["Send to Friends \u{00B7} 24h + 2 others"].tap()
        let sent = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Maya Reyes'")).firstMatch
        XCTAssertTrue(sent.waitForExistence(timeout: 20), "the confirmation names Maya")
        XCTAssertTrue(sent.label.contains("sent to Maya Reyes") && !sent.label.lowercased().contains("not sent"), sent.label)

        // (That the proof really reaches Maya's inbox is proven against the
        // server by DirectSendTests; here the line only appears once it did.)
    }
}
