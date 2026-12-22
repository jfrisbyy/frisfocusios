//
//  NotesUITests.swift
//  FrisFocusUITests
//
//  VISION §10, notes and journal.
//  REQ-114: the composer takes text, two voice memos, a photo, a folder,
//           a tag and a pin, and the saved note shows them after relaunch.
//  REQ-116: an open note autosaves; killing the app keeps the edit.
//  REQ-117: Home's Note zone writes a quick note for the day; an empty
//           day reads "the page is blank" (today) or "no notes were
//           written this day" (past).
//  REQ-118: the library's search, folder chips, Unfiled, Pinned and day
//           groups; an empty search says so.
//  REQ-119: deleting a folder asks whether to move its notes out or
//           delete them too, and does that.
//
//  `notes` (Scenarios+Notes.swift): Home with tags on, folders "Recipes"
//  and "Trips", and four notes, none today: pinned "Packing list"
//  (Trips, 3 days ago), "Sourdough starter" (Recipes, yesterday),
//  "Banana bread" (Recipes, 2 days ago), unfiled "Call grandma"
//  (yesterday). The microphone and the photo picker are stand-ins at
//  the hardware boundary (-FFStubMicrophone, -FFStubPhotos; see
//  Harness/HarnessMedia.swift); everything above them is the app's own.
//

import XCTest

final class NotesUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: Helpers

    private func launch(_ scenario: String = "notes") -> XCUIApplication {
        let app = XCUIApplication.harness(scenario, extra: ["-FFNoAnimations", "-FFStubMicrophone", "-FFStubPhotos"])
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)
        return app
    }

    /// The notes the app holds, from the DEBUG probe.
    private func notes(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) -> [[String: Any]] {
        app.probe(file: file, line: line)["notes"] as? [[String: Any]] ?? []
    }

    private func note(_ app: XCUIApplication, body: String) -> [String: Any]? {
        notes(app).first { ($0["body"] as? String)?.contains(body) == true || ($0["label"] as? String) == body }
    }

    private func waitFor(_ timeout: TimeInterval = 8, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return condition()
    }

    private func goToNoteZone(_ app: XCUIApplication) {
        app.buttons["rail.note"].firstMatch.waitToAppear().tap()
        app.buttons["New note"].firstMatch.waitToAppear()
    }

    private func openLibrary(_ app: XCUIApplication) {
        goToNoteZone(app)
        app.buttons["Open notes library"].firstMatch.tap()
        app.anyElement(containing: "Manage folders").waitToAppear()
    }

    private func openCaptureSheet(_ app: XCUIApplication) {
        app.buttons["nav.capture"].firstMatch.waitToAppear().tap()
        app.anyElement(containing: "What wants to be written down?").waitToAppear()
    }

    private func openDay(_ app: XCUIApplication, offset: Int) {
        // The date lives in the Sun zone at the top.
        app.buttons["nav.home"].firstMatch.waitToAppear().tap()
        app.buttons["Open day picker"].firstMatch.waitToAppear(15).tap()
        app.datePickers.firstMatch.waitToAppear()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let target = cal.date(byAdding: .day, value: offset, to: today)!
        if cal.component(.month, from: target) != cal.component(.month, from: today) {
            app.datePickers.buttons["Previous Month"].firstMatch.waitToAppear().tap()
            Thread.sleep(forTimeInterval: 0.6)
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMMM"
        let pattern = ".*\\b(\(f.string(from: target)) \(cal.component(.day, from: target))|\(cal.component(.day, from: target)) \(f.string(from: target)))\\b.*"
        let button = app.datePickers.buttons.matching(NSPredicate(format: "label MATCHES %@", pattern)).firstMatch
        button.waitToAppear()
        button.tap()
    }

    // MARK: REQ-114

    func testComposeRichNote() {
        let app = launch()
        openCaptureSheet(app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "New Note")).firstMatch.tap()

        // Title and text.
        let title = app.textFields["Note title"].firstMatch
        title.waitToAppear()
        title.tap()
        title.typeText("Saturday market")
        let body = app.textViews["Note body"].firstMatch
        body.waitToAppear().tap()
        body.typeText("Peaches were perfect")

        // Two voice memos.
        let mic = app.buttons["Record voice memo"].firstMatch
        for take in 1...2 {
            mic.waitToAppear().tap()
            app.buttons["Stop recording"].firstMatch.waitToAppear()
            Thread.sleep(forTimeInterval: 1.2)
            app.buttons["Stop recording"].firstMatch.tap()
            XCTAssertTrue(waitFor { app.buttons.matching(identifier: "voiceMemo.row").count == take },
                          "voice memo \(take) is on the note")
        }

        // A photo.
        app.buttons["Attach photos"].firstMatch.tap()
        XCTAssertTrue(waitFor { app.buttons["Remove photo"].exists }, "the photo is on the note")

        // A folder.
        app.buttons["Folder"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Recipes")).firstMatch.waitToAppear().tap()
        if app.buttons["Done"].firstMatch.waitForExistence(timeout: 2) { app.buttons["Done"].firstMatch.tap() }
        app.buttons["Folder: Recipes"].firstMatch.waitToAppear()

        // A tag.
        app.buttons["Tags"].firstMatch.tap()
        let tagField = app.textFields.matching(NSPredicate(format: "placeholderValue CONTAINS[c] %@", "tag")).firstMatch
        tagField.waitToAppear().tap()
        tagField.typeText("market\n")
        if app.buttons["Done"].firstMatch.waitForExistence(timeout: 2) { app.buttons["Done"].firstMatch.tap() }

        // A pin.
        app.buttons["Pin note"].firstMatch.tap()
        app.buttons["Unpin note"].firstMatch.waitToAppear()

        app.buttons["Save"].firstMatch.tap()
        app.buttons["nav.home"].waitToAppear()

        // After a relaunch it's all still there: in the data…
        app.relaunchKeepingState()
        app.buttons["nav.home"].waitToAppear(25)
        guard let saved = note(app, body: "Peaches were perfect") else { return XCTFail("the note was saved: \(notes(app))") }
        XCTAssertEqual(saved["label"] as? String, "Saturday market")
        XCTAssertEqual(saved["voiceMemos"] as? Int, 2)
        XCTAssertEqual(saved["voiceMemoFilesOnDisk"] as? Int, 2, "both recordings are real files")
        XCTAssertEqual(saved["photos"] as? Int, 1)
        XCTAssertEqual(saved["photoFilesOnDisk"] as? Int, 1)
        XCTAssertEqual(saved["folder"] as? String, "Recipes")
        XCTAssertEqual(saved["tags"] as? [String], ["market"])
        XCTAssertEqual(saved["pinned"] as? Bool, true)

        // …and on screen, when the note is opened.
        openLibrary(app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Peaches were perfect")).firstMatch.waitToAppear().tap()
        app.navigationBars["Note"].waitToAppear()
        XCTAssertEqual(app.textFields["Note title"].firstMatch.value as? String, "Saturday market")
        XCTAssertEqual(app.buttons.matching(identifier: "voiceMemo.row").count, 2, "two voice memos show")
        XCTAssertTrue(app.buttons["Remove photo"].exists, "the photo shows")
        XCTAssertTrue(app.buttons["Folder: Recipes"].exists, "the folder shows")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "#market")).firstMatch.exists, "the tag shows")
        XCTAssertTrue(app.buttons["Unpin note"].exists, "the pin shows")
    }

    // MARK: REQ-116

    func testAutosave() {
        let app = launch()
        openLibrary(app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Call grandma")).firstMatch.waitToAppear().tap()
        let body = app.textViews["Note body"].firstMatch
        body.waitToAppear().tap()
        body.typeText("Before Sunday: ")
        // No save button: the edit is kept as it is typed.
        XCTAssertFalse(app.buttons["Save"].exists)
        app.staticTexts["Saved"].waitToAppear()

        // Kill the app (no backgrounding, no back button) and come back.
        app.terminate()
        app.launchArguments.removeAll { $0 == "-FFReset" }
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)
        let kept = notes(app).first { ($0["body"] as? String)?.contains("Before Sunday") == true }
        XCTAssertNotNil(kept, "the edit survived the kill: \(notes(app))")
        XCTAssertTrue((kept?["body"] as? String)?.contains("Call grandma") == true, "the rest of the note is intact")
        openLibrary(app)
        XCTAssertTrue(app.anyElement(containing: "Before Sunday").waitForExistence(timeout: 5))
    }

    // MARK: REQ-117

    func testJournalZone() {
        let app = launch()
        goToNoteZone(app)

        // Today has nothing yet.
        XCTAssertTrue(app.anyElement(containing: "the page is blank").exists)

        // A quick note, written inline.
        app.buttons["New note"].firstMatch.tap()
        let composer = app.textViews["Quick note"].firstMatch
        composer.waitToAppear().tap()
        composer.typeText("Tulips on the table")
        // Let the composer settle above the keyboard, then close it.
        Thread.sleep(forTimeInterval: 1.0)
        // Close sits beside the floating activity glance at the right
        // edge; tap the X itself (left part of its 44 pt target).
        app.buttons["Close quick note"].firstMatch
            .coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        if !composer.waitForNonExistence(timeout: 4) {
            // Scrolling the page also puts the composer away.
            app.swipeDown()
        }
        XCTAssertTrue(composer.waitForNonExistence(timeout: 5), "the composer closed")
        XCTAssertTrue(app.anyElement(containing: "Tulips on the table").waitForExistence(timeout: 5),
                      "the quick note is on today's page")
        XCTAssertFalse(app.anyElement(containing: "the page is blank").exists)
        let saved = note(app, body: "Tulips on the table")
        XCTAssertEqual(saved?["day"] as? Int, 0, "it belongs to today")

        // Yesterday shows yesterday's notes, not today's.
        openDay(app, offset: -1)
        goToNoteZone(app)
        XCTAssertTrue(app.anyElement(containing: "Call grandma").waitForExistence(timeout: 5))
        XCTAssertTrue(app.anyElement(containing: "Sourdough starter").exists)
        XCTAssertFalse(app.anyElement(containing: "Tulips on the table").exists)

        // A past day with nothing written.
        openDay(app, offset: -5)
        goToNoteZone(app)
        XCTAssertTrue(app.anyElement(containing: "no notes were written this day").waitForExistence(timeout: 5))
        XCTAssertFalse(app.anyElement(containing: "the page is blank").exists)
    }

    // MARK: REQ-118

    func testLibrary() {
        let app = launch()
        openLibrary(app)

        // Pinned floats above the day groups.
        let pinnedHeader = app.staticTexts["PINNED"].firstMatch
        XCTAssertTrue(pinnedHeader.exists)
        let packing = app.anyElement(containing: "Packing list")
        let sourdough = app.anyElement(containing: "Sourdough starter")
        XCTAssertTrue(packing.exists)
        XCTAssertLessThan(packing.frame.minY, sourdough.frame.minY, "the pinned note sits above the day groups")

        // Day groups: yesterday's two notes share one group, above the older ones.
        let yesterdayGroup = app.otherElements.matching(identifier: "notes.dayGroup").element(boundBy: 0)
        XCTAssertTrue(yesterdayGroup.exists)
        XCTAssertTrue(yesterdayGroup.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Call grandma")).firstMatch.exists)
        XCTAssertTrue(yesterdayGroup.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Sourdough starter")).firstMatch.exists)
        XCTAssertEqual(yesterdayGroup.label, "Yesterday, 2 notes")
        let older = app.otherElements.matching(identifier: "notes.dayGroup").element(boundBy: 1)
        XCTAssertTrue(older.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Banana bread")).firstMatch.exists)

        // Search.
        let search = app.textFields["Search notes"].firstMatch
        search.waitToAppear().tap()
        search.typeText("banana")
        XCTAssertTrue(app.anyElement(containing: "1 match").waitForExistence(timeout: 3))
        XCTAssertTrue(app.anyElement(containing: "Banana bread").exists)
        XCTAssertFalse(app.anyElement(containing: "Call grandma").exists)

        // A search with no match says so.
        app.buttons["Clear search"].firstMatch.tap()
        search.tap()
        search.typeText("zeppelin")
        XCTAssertTrue(app.anyElement(containing: "nothing matches").waitForExistence(timeout: 3))
        app.buttons["Clear search"].firstMatch.tap()

        // Unfiled: only the note with no folder.
        app.buttons["Unfiled"].firstMatch.waitToAppear().tap()
        XCTAssertTrue(app.anyElement(containing: "Call grandma").waitForExistence(timeout: 3))
        XCTAssertFalse(app.anyElement(containing: "Sourdough starter").exists)
        XCTAssertFalse(app.anyElement(containing: "Packing list").exists)
        app.buttons["All"].firstMatch.tap()
        XCTAssertTrue(app.anyElement(containing: "Sourdough starter").waitForExistence(timeout: 3))

        // A folder chip opens that folder: its notes only.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Recipes")).firstMatch.tap()
        app.staticTexts["FOLDER"].firstMatch.waitToAppear()
        XCTAssertTrue(app.anyElement(containing: "Sourdough starter").waitForExistence(timeout: 3))
        XCTAssertTrue(app.anyElement(containing: "Banana bread").exists)
        XCTAssertFalse(app.anyElement(containing: "Call grandma").exists)
        XCTAssertFalse(app.anyElement(containing: "Packing list").exists)
    }

    // MARK: REQ-119

    private func deleteFolder(_ app: XCUIApplication, _ name: String, choice: String) {
        app.anyElement(containing: "Manage folders").tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.waitToAppear().tap()
        app.buttons["folder.delete"].firstMatch.waitToAppear().tap()
        let option = app.buttons[choice].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5), "the choice “\(choice)” is offered")
        // Both ways are offered for a folder with notes.
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Move ")).firstMatch.exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete folder and ")).firstMatch.exists)
        option.tap()
        app.buttons["Done"].firstMatch.waitToAppear().tap()
    }

    func testDeleteFolderChoice() {
        let app = launch()
        openLibrary(app)

        // Move the notes out: the folder goes, its notes stay, unfiled.
        deleteFolder(app, "Recipes", choice: "Move 2 notes to no folder")
        XCTAssertTrue(waitFor {
            let n = notes(app)
            return n.filter { ($0["body"] as? String)?.contains("Sourdough") == true || ($0["body"] as? String)?.contains("Banana") == true }
                .allSatisfy { $0["folder"] is NSNull } && n.count == 4
        }, "the two Recipes notes are kept, in no folder: \(notes(app))")
        XCTAssertEqual(app.probe()["folders"] as? [String], ["Trips"])
        app.buttons["Unfiled"].firstMatch.tap()
        XCTAssertTrue(app.anyElement(containing: "Sourdough starter").waitForExistence(timeout: 3))
        app.buttons["All"].firstMatch.tap()

        // Delete them too: the folder and its note are gone.
        deleteFolder(app, "Trips", choice: "Delete folder and 1 note")
        XCTAssertTrue(waitFor { notes(app).count == 3 }, "the Trips note is deleted: \(notes(app))")
        XCTAssertNil(note(app, body: "Packing list"))
        XCTAssertEqual(app.probe()["folders"] as? [String], [])
        XCTAssertFalse(app.anyElement(containing: "Packing list").exists)

        // It stays that way.
        app.relaunchKeepingState()
        app.buttons["nav.home"].waitToAppear(25)
        XCTAssertEqual(notes(app).count, 3)
        XCTAssertEqual(app.probe()["folders"] as? [String], [])
    }
}
