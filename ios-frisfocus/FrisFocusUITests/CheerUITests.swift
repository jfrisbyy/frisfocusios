//
//  CheerUITests.swift
//  FrisFocusUITests
//
//  VISION §22 cheers: the composer caps a cheer at 80 characters, the three
//  quick phrases send in one tap, and My profile lists the cheers that found
//  you with any reaction. On `cheers`: Maya cheered me ("Proud of your
//  week", answered with a flame) and Jun cheered me ("You've got this",
//  not answered).
//

import XCTest

final class CheerUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private let maya = "00000000-0000-4000-8000-0000000000a1"

    private func cheerRows(_ app: XCUIApplication) -> [String] {
        let value = app.descendants(matching: .any)["harness.server"].firstMatch.value as? String ?? "{}"
        let obj = (try? JSONSerialization.jsonObject(with: Data(value.utf8))) as? [String: Any]
        return obj?["cheerRows"] as? [String] ?? []
    }

    private func waitFor(_ timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return condition()
    }

    private func openCheerComposer(_ app: XCUIApplication) {
        let cheer = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Cheer'")).firstMatch
        var n = 0
        while !(cheer.exists && cheer.isHittable) && n < 8 { app.swipeUp(); n += 1 }
        cheer.tap()
        XCTAssertTrue(app.staticTexts["SEND A CHEER"].waitForExistence(timeout: 8))
    }

    // MARK: REQ-366

    @MainActor
    func testComposerAndHistory() throws {
        let app = XCUIApplication.harness("cheers", extra: ["-FFNoAnimations"])
        app.launch()

        // Maya's page, then her composer.
        app.buttons["nav.friends"].waitToAppear(25).tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Maya Reyes,")).firstMatch.waitToAppear(15).tap()
        app.buttons["Back to Friends"].waitToAppear(10)
        openCheerComposer(app)

        // Typing more than 80 characters stops at 80.
        let field = app.textViews["cheer.field"].exists ? app.textViews["cheer.field"] : app.textFields["cheer.field"]
        field.waitToAppear(8).tap()
        let long = String(repeating: "a", count: 85) + "bcde"
        field.typeText(long)
        // The cap lands a beat after the last key.
        _ = waitFor(6) { (field.value as? String ?? "").count == 80 }
        let typed = field.value as? String ?? ""
        XCTAssertEqual(typed.count, 80, "capped at 80 characters, not \(typed.count)")
        XCTAssertEqual(app.staticTexts["cheer.count"].label, "0 characters left")
        app.buttons["Send cheer to Maya Reyes"].tap()
        app.staticTexts["SEND A CHEER"].waitToVanish(8)
        XCTAssertTrue(waitFor { self.cheerRows(app).contains("\(self.maya)|\(String(repeating: "a", count: 80))") },
                      "the capped cheer reached Maya: \(cheerRows(app))")

        // A quick phrase sends in one tap.
        openCheerComposer(app)
        app.buttons["cheer.phrase.1"].waitToAppear(8).tap()
        app.staticTexts["SEND A CHEER"].waitToVanish(8)
        XCTAssertTrue(waitFor { self.cheerRows(app).contains("\(self.maya)|proud of you") },
                      "one tap sent the phrase: \(cheerRows(app))")
        XCTAssertEqual(cheerRows(app).count, 2, "and nothing else was sent")

        // My profile lists the cheers I received, with any reaction.
        app.buttons["Back to Friends"].tap()
        app.buttons["Back to Friends"].waitToVanish()
        app.buttons["nav.profile"].firstMatch.waitToAppear(10).tap()
        app.buttons["quickcard.tile.myProfile"].waitToAppear().tap()
        app.buttons["Close your profile"].waitToAppear(10)
        let tile = app.buttons["Cheers. Every word that found you"]
        var n = 0
        while !(tile.exists && tile.isHittable) && n < 10 { app.swipeUp(); n += 1 }
        tile.tap()

        XCTAssertTrue(app.staticTexts["Every word that found you"].waitForExistence(timeout: 8), "the cheers list opens")
        XCTAssertTrue(app.anyElement(containing: "Proud of your week").waitForExistence(timeout: 8), "Maya's cheer is listed")
        XCTAssertTrue(app.anyElement(containing: "You\u{2019}ve got this").exists || app.anyElement(containing: "You've got this").exists,
                      "Jun's cheer is listed")
        XCTAssertTrue(app.staticTexts["\u{1F525}"].exists, "Maya's cheer shows the reaction it was answered with")
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", "\u{1F525}")).count, 1,
                       "only the answered cheer carries one")
    }
}
