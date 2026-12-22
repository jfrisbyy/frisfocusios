//
//  CaptureUITests.swift
//  FrisFocusUITests
//
//  VISION §10, capture.
//  REQ-121: a captured photo takes a filter, a caption, a drawing and a
//           task sticker; the export includes them, and the sticker does
//           not complete the task.
//  REQ-333: the + capture sheet's Task, To-do, Note and Voice memo each
//           save the right kind of item to today and the season.
//
//  The simulator has no camera: under -FFStubCamera the shutter's
//  `CaptureSource` is a still source (Harness/HarnessMedia.swift) and
//  everything from the shutter on (ShutterController, the review editor,
//  the flatten, the post) is the app's own. The export's pixels are
//  checked in-app by CaptureExportReceipt and read from the probe.
//

import XCTest

final class CaptureUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication.harness("notes", extra: ["-FFNoAnimations", "-FFStubCamera", "-FFStubMicrophone"])
        app.launch()
        app.buttons["nav.home"].waitToAppear(25)
        return app
    }

    private func waitFor(_ timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return condition()
    }

    private func openCaptureSheet(_ app: XCUIApplication) {
        app.buttons["nav.capture"].firstMatch.waitToAppear().tap()
        app.anyElement(containing: "What wants to be written down?").waitToAppear()
    }

    private func option(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    private func closeSheetIfOpen(_ app: XCUIApplication) {
        let header = app.anyElement(containing: "What wants to be written down?")
        if header.exists {
            app.swipeDown(velocity: .fast)
            header.waitToVanish()
        }
    }

    // MARK: REQ-121

    func testEditor() {
        let app = launch()
        let task = "Lift — push day"
        XCTAssertFalse((app.probe()["doneToday"] as? [String] ?? []).contains(task))

        openCaptureSheet(app)
        option(app, "Photo / Video").tap()

        // Tap the shutter: a photo.
        let shutter = app.descendants(matching: .any)["Tap to photograph, hold to record"].firstMatch
        shutter.waitToAppear().tap()

        // The editor opens on it. A filter…
        app.buttons["Show filters"].firstMatch.waitToAppear().tap()
        app.buttons["Warm filter"].firstMatch.waitToAppear().tap()

        // …a caption…
        app.buttons["Add text"].firstMatch.tap()
        app.typeText("first light")
        app.buttons["Done"].firstMatch.waitToAppear().tap()

        // …a drawing…
        app.buttons["Draw on the photo"].firstMatch.tap()
        let a = app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.32))
        a.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.42)))
        app.buttons["Finish drawing"].firstMatch.waitToAppear().tap()

        // …and a task sticker.
        app.buttons["Add a task sticker"].firstMatch.tap()
        app.buttons["Add \(task)"].firstMatch.waitToAppear().tap()
        app.buttons["Add \(task)"].firstMatch.waitToVanish()

        // Share it.
        app.buttons["Share"].firstMatch.waitToAppear().tap()
        // The editor confirms and closes itself, then the camera closes.
        app.buttons["Share"].firstMatch.waitToVanish(20)
        let close = app.buttons["Close capture"].firstMatch
        if close.waitForExistence(timeout: 3) { close.tap() }
        closeSheetIfOpen(app)
        app.buttons["nav.home"].waitToAppear()

        // The export carries all four.
        var export: [String: Any] = [:]
        XCTAssertTrue(waitFor { export = app.probe()["captureExport"] as? [String: Any] ?? [:]; return !export.isEmpty },
                      "the editor exported")
        XCTAssertEqual(export["filter"] as? String, "warm")
        XCTAssertEqual(export["filterApplied"] as? Bool, true, "the filter is in the export: \(export)")
        let captions = export["captions"] as? [[String: Any]] ?? []
        XCTAssertEqual(captions.map { $0["text"] as? String }, ["first light"])
        XCTAssertEqual(captions.first?["inExport"] as? Bool, true, "the caption is in the export: \(export)")
        XCTAssertEqual((export["drawing"] as? [String: Any])?["inExport"] as? Bool, true, "the drawing is in the export: \(export)")
        let stickers = export["stickers"] as? [[String: Any]] ?? []
        XCTAssertEqual(stickers.map { $0["title"] as? String }, [task])
        XCTAssertEqual(stickers.first?["inExport"] as? Bool, true, "the sticker is in the export: \(export)")
        XCTAssertGreaterThan(export["bytes"] as? Int ?? 0, 10_000)

        // The sticker tagged the task; it did not complete it.
        XCTAssertFalse((app.probe()["doneToday"] as? [String] ?? []).contains(task), "a sticker never completes a task")    }

    // MARK: REQ-333

    func testCaptureSheetFourKinds() {
        let app = launch()
        let before = app.probe()
        let tasksBefore = (before["taskTitles"] as? [String] ?? []).count
        let notesBefore = (before["notes"] as? [[String: Any]] ?? []).count

        // The sheet offers all four.
        openCaptureSheet(app)
        for title in ["New Task", "New To-do", "New Note", "Voice Memo"] {
            XCTAssertTrue(option(app, title).exists, "\(title) is offered")
        }

        // Task: a repeatable, point-bearing task in the season, on today's plan.
        option(app, "New Task").tap()
        let taskName = app.textFields.firstMatch
        taskName.waitToAppear().tap()
        taskName.typeText("Stretch hamstrings")
        app.buttons["taskForm.save"].firstMatch.tap()
        app.buttons["nav.home"].waitToAppear()
        XCTAssertTrue(waitFor {
            let p = app.probe()
            return (p["taskTitles"] as? [String] ?? []).contains("Stretch hamstrings")
                && (p["todaysPlan"] as? [String] ?? []).contains("Stretch hamstrings")
        }, "the task is in the season and on today: \(app.probe())")
        XCTAssertEqual((app.probe()["taskTitles"] as? [String] ?? []).count, tasksBefore + 1)
        let season = app.probe()["season"] as? [String: Any]
        XCTAssertNotNil(season?["name"])

        // To-do: a one-time item, due today.
        closeSheetIfOpen(app)
        openCaptureSheet(app)
        option(app, "New To-do").tap()
        let todoName = app.textFields.firstMatch
        todoName.waitToAppear().tap()
        todoName.typeText("Return library book")
        app.buttons["todoForm.save"].firstMatch.tap()
        XCTAssertTrue(waitFor {
            let p = app.probe()
            let todo = (p["todos"] as? [[String: Any]] ?? []).first { $0["title"] as? String == "Return library book" }
            // Due today. (Only a pointed to-do joins Today's Plan, per
            // the one to-do rule in TodoDayRule.swift; this one has none.)
            return todo?["dueDay"] as? Int == 0
        }, "the to-do is due today: \(app.probe())")
        XCTAssertFalse((app.probe()["taskTitles"] as? [String] ?? []).contains("Return library book"), "a to-do is not a task")

        // Note: a note on today's page.
        closeSheetIfOpen(app)
        openCaptureSheet(app)
        option(app, "New Note").tap()
        let body = app.textViews["Note body"].firstMatch
        body.waitToAppear().tap()
        body.typeText("Evening walk was quiet")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(waitFor {
            let n = (app.probe()["notes"] as? [[String: Any]] ?? []).first { ($0["body"] as? String) == "Evening walk was quiet" }
            return n?["day"] as? Int == 0 && n?["voiceMemos"] as? Int == 0
        }, "the note is on today: \(app.probe())")

        // Voice memo: a note carrying one recording, on today.
        closeSheetIfOpen(app)
        openCaptureSheet(app)
        option(app, "Voice Memo").tap()
        app.buttons["Start recording"].firstMatch.waitToAppear().tap()
        Thread.sleep(forTimeInterval: 1.2)
        app.buttons["Stop recording"].firstMatch.waitToAppear().tap()
        app.buttons["voiceMemoForm.save"].firstMatch.waitToAppear().tap()
        XCTAssertTrue(waitFor {
            let notes = app.probe()["notes"] as? [[String: Any]] ?? []
            return notes.contains { $0["voiceMemos"] as? Int == 1 && $0["voiceMemoFilesOnDisk"] as? Int == 1 && $0["day"] as? Int == 0 }
        }, "the memo is a note with its recording, on today: \(app.probe())")
        XCTAssertEqual((app.probe()["notes"] as? [[String: Any]] ?? []).count, notesBefore + 2)
        XCTAssertEqual((app.probe()["taskTitles"] as? [String] ?? []).count, tasksBefore + 1, "only the Task made a task")
    }
}
