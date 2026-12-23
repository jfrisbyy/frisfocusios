//
//  ProfileUITests.swift
//  FrisFocusUITests
//
//  VISION §14 / §14a: My profile's eye menu, "See your page as friends do",
//  previews Quiet, Open and Full exactly as those friends receive them, and
//  no point value shows anywhere on the page. The season card's cover,
//  accent and mood line change from the profile and are republished for
//  friends (VISION §12). Scenario `profilePreview`:
//  the intention "Finish the album", the status "steady and slow", one task
//  done today (Morning prayer + reading) and one still open (Wash face).
//

import XCTest

final class ProfileUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    let done = "Morning prayer + reading"
    let open = "Wash face · brush teeth"

    func preview(_ app: XCUIApplication, _ tier: String) {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Preview how friends see you'")).firstMatch.tap()
        app.buttons[tier].waitToAppear(5).tap()
        app.buttons["profile.previewing"].waitToAppear(5)
    }

    /// On My profile itself (Home stays in the hierarchy underneath).
    func shows(_ app: XCUIApplication, _ text: String) -> Bool {
        app.descendants(matching: .any)["myProfile.page"]
            .descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch.exists
    }

    /// Scroll the whole page, collecting every label, to check for points.
    func assertNoPointValues(_ app: XCUIApplication, _ tier: String, file: StaticString = #filePath, line: UInt = #line) {
        let pattern = try! NSRegularExpression(pattern: "(\\d+\\s*(pts?|points?)\\b)|(\\+\\s*\\d+)|(\\d+\\s*/\\s*\\d+)", options: [.caseInsensitive])
        for pass in 0..<4 {
            let page = app.descendants(matching: .any)["myProfile.page"]
            for label in page.staticTexts.allElementsBoundByIndex.map(\.label) {
                let range = NSRange(label.startIndex..., in: label)
                XCTAssertNil(pattern.firstMatch(in: label, range: range), "\(tier): a point value shows: \(label)", file: file, line: line)
            }
            if pass < 3 { app.swipeUp() }
        }
        for _ in 0..<4 { app.swipeDown() }
    }

    @MainActor
    func testPreviewTiers() throws {
        let app = XCUIApplication.harness("profilePreview")
        app.launch()
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.tile.myProfile"].waitToAppear().tap()
        app.buttons["Close your profile"].waitToAppear(10)
        XCTAssertTrue(app.descendants(matching: .any)["myProfile.page"].staticTexts.count > 3, "the page's own text is checked")

        // My own page: everything, both done and open.
        XCTAssertTrue(app.staticTexts["profile.intention"].waitForExistence(timeout: 5))
        XCTAssertTrue(shows(app, done) && shows(app, open), "my own page shows my whole day")
        assertNoPointValues(app, "own page")

        // Full: the real day, finished items only (the sub-switch is off).
        preview(app, "Full")
        XCTAssertTrue(shows(app, done), "Full shows what I finished, by name")
        XCTAssertFalse(shows(app, open), "Full hides open items without the sub-switch")
        XCTAssertTrue(app.staticTexts["profile.intention"].exists)
        XCTAssertTrue(shows(app, "Points are private"))
        assertNoPointValues(app, "Full")

        // Open: the shape — areas and counts, no task names.
        preview(app, "Open")
        XCTAssertFalse(shows(app, done) || shows(app, open), "Open names no tasks")
        XCTAssertTrue(shows(app, "SPIRITUAL"), "Open shows the areas")
        XCTAssertTrue(shows(app, "1 today"), "with their counts")
        XCTAssertTrue(app.staticTexts["profile.intention"].exists)
        assertNoPointValues(app, "Open")

        // Quiet: season and status line only.
        preview(app, "Quiet")
        XCTAssertTrue(shows(app, "At the Quiet level"), "Quiet says what it shares")
        XCTAssertTrue(shows(app, "steady and slow"), "the status line")
        XCTAssertTrue(shows(app, "Album"), "the season")
        XCTAssertFalse(app.staticTexts["profile.intention"].exists, "Quiet hides the intention")
        XCTAssertFalse(shows(app, done) || shows(app, open) || shows(app, "SPIRITUAL"), "Quiet shows nothing of the day")
        XCTAssertFalse(shows(app, "days shown up"), "Quiet hides the counter")
        assertNoPointValues(app, "Quiet")

        // Tapping the note returns to my own page.
        app.buttons["profile.previewing"].tap()
        XCTAssertTrue(app.buttons["profile.previewing"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(shows(app, open), "back to my whole page")
    }

    private func seasonView(_ app: XCUIApplication) -> [String: Any] {
        (app.probe()["seasonView"] as? [String: Any]) ?? [:]
    }

    /// Polls the probe until the published card satisfies `check`.
    private func waitForPublishedCard(_ app: XCUIApplication, _ check: ([String: Any]) -> Bool) -> [String: Any]? {
        let end = Date().addingTimeInterval(10)
        var last: [String: Any]?
        while Date() < end {
            last = seasonView(app)["publishedCard"] as? [String: Any]
            if let last, check(last) { return last }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return last
    }

    // MARK: REQ-348

    @MainActor
    func testCustomiseSeasonCard() throws {
        let app = XCUIApplication.harness("home", extra: ["-FFNoAnimations"])
        app.launch()
        let accentHex = "5B8AA6"

        // My profile → Edit profile → the header studio: a crafted sky.
        // Home → avatar → quick card → its header opens My profile.
        app.buttons["Profile"].firstMatch.waitToAppear(20).tap()
        app.buttons["quickcard.header"].waitToAppear().tap()
        app.buttons["Close your profile"].waitToAppear(8)
        let edit = app.buttons["Edit profile"].firstMatch
        edit.waitToAppear(10).tap()
        let studio = app.buttons["Open the header studio"]
        studio.waitToAppear(10)
        for _ in 0..<4 where !studio.isHittable { app.swipeUp() }
        studio.tap()
        app.staticTexts["Your header"].waitToAppear()
        // The pages run: your photo/colour, then the seven skies.
        app.swipeLeft()
        app.staticTexts["FIRST LIGHT"].waitToAppear(5)
        app.buttons["Use this header"].tap()
        app.staticTexts["Your header"].waitToVanish()

        // Accent colour, then save.
        let swatch = app.buttons["accent.\(accentHex)"]
        for _ in 0..<4 where !swatch.isHittable { app.swipeUp() }
        swatch.tap()
        XCTAssertTrue(swatch.isSelected)
        app.buttons["Save"].firstMatch.tap()
        edit.waitToAppear(10)

        // The mood line.
        let mood = app.buttons["Edit your status"].firstMatch
        mood.waitToAppear(10).tap()
        let alert = app.alerts["Your status"]
        alert.waitToAppear()
        let field = alert.textFields.firstMatch
        field.tap()
        field.typeText("resting this week")
        alert.buttons["Save"].tap()
        alert.waitToVanish()

        // The card on the profile updates.
        XCTAssertTrue(app.anyElement(containing: "resting this week").waitForExistence(timeout: 5),
                      "the mood line on the card")

        // The season holds the new look, and friends get the same card.
        let season = seasonView(app)
        XCTAssertEqual(season["coverId"] as? String, "firstLight")
        XCTAssertEqual(season["accentHex"] as? String, accentHex)
        XCTAssertEqual(season["moodLine"] as? String, "resting this week")
        let card = waitForPublishedCard(app) {
            $0["moodLine"] as? String == "resting this week" && $0["coverId"] as? String == "firstLight"
                && $0["accentHex"] as? String == accentHex
        }
        XCTAssertEqual(card?["coverId"] as? String, "firstLight", "the published card's cover")
        XCTAssertEqual(card?["accentHex"] as? String, accentHex, "the published card's accent")
        XCTAssertEqual(card?["moodLine"] as? String, "resting this week", "the published card's mood line")
    }

    // MARK: Shared steps (REQ-378 – REQ-382)

    /// Home → avatar → quick card → its header opens My profile.
    private func openMyProfile(_ app: XCUIApplication) {
        app.buttons["Profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.header"].waitToAppear().tap()
        app.buttons["Close your profile"].waitToAppear(10)
    }

    /// My profile → its "Edit profile" pill.
    private func openEditProfile(_ app: XCUIApplication) {
        app.buttons["Edit profile"].firstMatch.waitToAppear(10).tap()
        app.navigationBars["Edit profile"].waitToAppear(10)
    }

    private func page(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["myProfile.page"] }

    /// The status line's own text (a curly-quoted sentence), not the controls.
    private func statusLine(_ app: XCUIApplication) -> String? {
        let quoted = page(app).staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "\u{201C}"))
        // The intention is quoted too; the status is the one without its identifier.
        for text in quoted.allElementsBoundByIndex where text.identifier != "profile.intention" { return text.label }
        return nil
    }

    private func profileServer(_ app: XCUIApplication) -> [String: Any] {
        (app.probe()["profileServer"] as? [String: Any]) ?? [:]
    }

    /// Polls the stub server's copy of my profile until `check` holds.
    private func waitForServer(_ app: XCUIApplication, _ check: ([String: Any]) -> Bool) -> [String: Any] {
        let end = Date().addingTimeInterval(15)
        var last = profileServer(app)
        while Date() < end, !check(last) {
            Thread.sleep(forTimeInterval: 0.5)
            last = profileServer(app)
        }
        return last
    }

    /// Polls the probe's season view until `check` holds.
    private func waitForSeason(_ app: XCUIApplication, _ check: ([String: Any]) -> Bool) -> [String: Any] {
        let end = Date().addingTimeInterval(10)
        var last = seasonView(app)
        while Date() < end, !check(last) {
            Thread.sleep(forTimeInterval: 0.4)
            last = seasonView(app)
        }
        return last
    }

    private func clearText(_ field: XCUIElement) {
        field.tap()
        let current = (field.value as? String) ?? ""
        guard !current.isEmpty else { return }
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
    }

    private func scrollTo(_ element: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
    }

    // MARK: REQ-378

    @MainActor
    func testMyProfileContents() throws {
        let app = XCUIApplication.harness("profilePreview", extra: ["-FFNoAnimations"])
        app.launch()
        openMyProfile(app)

        // Top bar: close, "See your page as friends do", Account & settings.
        XCTAssertTrue(app.buttons["Close your profile"].exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Preview how friends see you'")).firstMatch.exists)
        XCTAssertTrue(app.buttons["Account and settings"].exists)

        // The identity card: name, handle, days shown up, season pill with its day.
        XCTAssertTrue(page(app).staticTexts["Robin Harness"].waitForExistence(timeout: 5), "the name")
        XCTAssertTrue(shows(app, "@robin"), "the handle")
        let daysLine = page(app).staticTexts.matching(NSPredicate(format: "label MATCHES %@", "@robin · [1-9][0-9]* days shown up")).firstMatch
        XCTAssertTrue(daysLine.exists, "'N days shown up' with N above zero")
        XCTAssertTrue(shows(app, "Album · day "), "the season pill carries the day number")
        XCTAssertTrue(app.staticTexts["profile.intention"].exists)
        XCTAssertEqual(statusLine(app), "\u{201C}steady and slow\u{201D}", "the status line")

        // The seven-sun horizon: today and six days back.
        XCTAssertTrue(app.buttons["Today's sun"].exists)
        for back in 1...6 { XCTAssertTrue(app.buttons["\(back) days ago"].exists, "\(back) days ago") }
        app.buttons["2 days ago"].tap()
        let wanted = Calendar.current.date(byAdding: .day, value: -2, to: Date())!
            .formatted(.dateTime.weekday(.wide).month().day())
        app.navigationBars[wanted].waitToAppear(8)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "What happened")).firstMatch.waitForExistence(timeout: 5), "the past day's sheet")
        app.buttons["Done"].tap()
        app.navigationBars[wanted].waitToVanish()

        // Today's board by area, the destinations timeline, Cheers and Activity.
        XCTAssertTrue(shows(app, "SPIRITUAL") && shows(app, done), "today's board, by area")
        XCTAssertTrue(shows(app, "THE SEASON\u{2019}S DESTINATIONS"), "the destinations timeline")
        XCTAssertTrue(shows(app, "Points are private"))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Cheers'")).firstMatch.exists, "Cheers tile")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Activity'")).firstMatch.exists, "Activity tile")
        assertNoPointValues(app, "my page")

        // With no story up, the sun-ring avatar opens Edit profile.
        app.buttons["Your profile photo — tap to change"].firstMatch.tap()
        app.navigationBars["Edit profile"].waitToAppear(8)
    }

    @MainActor
    func testMyProfileAvatarOpensStories() throws {
        let app = XCUIApplication.harness("profileStories", extra: ["-FFNoAnimations"])
        app.launch()
        openMyProfile(app)
        app.buttons["Your story — tap to view"].firstMatch.waitToAppear(10).tap()
        XCTAssertTrue(app.anyElement(containing: "First light on the hill").waitForExistence(timeout: 10),
                      "the avatar opens my story")
        XCTAssertFalse(app.navigationBars["Edit profile"].exists)
    }

    @MainActor
    func testMyProfileHidesZeroDays() throws {
        let app = XCUIApplication.harness("profileNewDay", extra: ["-FFNoAnimations"])
        app.launch()
        openMyProfile(app)
        XCTAssertTrue(page(app).staticTexts["@robin"].waitForExistence(timeout: 5), "the handle alone")
        XCTAssertFalse(shows(app, "days shown up"), "'0 days shown up' is not shown")
    }

    // MARK: REQ-379

    @MainActor
    func testStatusLine() throws {
        let app = XCUIApplication.harness("profileEdit", extra: ["-FFNoAnimations"])
        app.launch()
        openMyProfile(app)

        // Empty: a witness line stands in, true to the day and never a judgement.
        let witness = try XCTUnwrap(statusLine(app), "a witness line shows when the status is empty")
        let witnessLines = ["Reached", "Came back after", "A strong week", "Showed up", "A quieter stretch"]
        XCTAssertTrue(witnessLines.contains { witness.hasPrefix("\u{201C}\($0)") }, "a witness line, got \(witness)")

        // Cancel leaves it alone.
        app.buttons["Edit your status"].tap()
        let alert = app.alerts["Your status"]
        alert.waitToAppear()
        XCTAssertTrue(alert.buttons["Save"].exists && alert.buttons["Clear"].exists)
        alert.textFields.firstMatch.tap()
        alert.textFields.firstMatch.typeText("never saved")
        alert.buttons["Cancel"].tap()
        alert.waitToVanish()
        XCTAssertEqual(statusLine(app), witness)

        // Save sets it, on the page and in the season.
        app.buttons["Edit your status"].tap()
        alert.waitToAppear()
        alert.textFields.firstMatch.tap()
        alert.textFields.firstMatch.typeText("rebuilding quietly")
        alert.buttons["Save"].tap()
        alert.waitToVanish()
        XCTAssertEqual(statusLine(app), "\u{201C}rebuilding quietly\u{201D}")
        XCTAssertEqual(waitForSeason(app) { $0["moodLine"] as? String == "rebuilding quietly" }["moodLine"] as? String,
                       "rebuilding quietly")

        // The alert opens on what is there; Clear removes it and the witness line returns.
        app.buttons["Edit your status"].tap()
        alert.waitToAppear()
        XCTAssertEqual(alert.textFields.firstMatch.value as? String, "rebuilding quietly")
        alert.buttons["Clear"].tap()
        alert.waitToVanish()
        XCTAssertEqual(statusLine(app), witness, "empty again: the witness line")
        XCTAssertTrue(waitForSeason(app) { $0["moodLine"] is NSNull }["moodLine"] is NSNull, "the saved status is cleared")
    }

    // MARK: REQ-380

    @MainActor
    func testEditProfile() throws {
        let app = XCUIApplication.harness("profileEdit", extra: ["-FFNoAnimations", "-FFStubPhotos", "-FFStubLocation"])
        app.launch()
        openMyProfile(app)
        openEditProfile(app)
        let save = app.buttons["Save"].firstMatch

        // Header photo: framed, then it can be removed again.
        app.buttons["editProfile.headerPhoto"].waitToAppear(10).tap()
        app.staticTexts["Frame your header"].waitToAppear(8)
        app.buttons["Use this framing"].tap()
        app.staticTexts["Frame your header"].waitToVanish()
        let removeHeader = app.buttons["Remove header photo"]
        XCTAssertTrue(removeHeader.waitForExistence(timeout: 5), "a framed photo can be removed")
        removeHeader.tap()
        XCTAssertTrue(removeHeader.waitForNonExistence(timeout: 5))
        app.buttons["editProfile.headerPhoto"].tap()
        app.buttons["Use this framing"].waitToAppear(8).tap()
        removeHeader.waitToAppear(5)

        // Avatar: circular crop.
        app.buttons["editProfile.avatar"].tap()
        app.staticTexts["Frame your photo"].waitToAppear(8)
        app.buttons["Use this framing"].tap()
        app.staticTexts["Frame your photo"].waitToVanish()

        // Accent colour and the intention (80 characters at most).
        let swatch = app.buttons["accent.5B8AA6"]
        scrollTo(swatch, app)
        swatch.tap()
        XCTAssertTrue(swatch.isSelected)
        let intention = app.descendants(matching: .any)["editProfile.intention"]
        scrollTo(intention, app)
        intention.tap()
        intention.typeText(String(repeating: "a", count: 90))
        // The field trims to 80 as the text changes; under load the read can
        // land a beat before the trim, so wait for the value to settle.
        let settled = Date().addingTimeInterval(8)
        while (intention.value as? String)?.count != 80, Date() < settled { Thread.sleep(forTimeInterval: 0.25) }
        XCTAssertEqual((intention.value as? String)?.count, 80, "the intention holds 80 characters")
        clearText(intention)
        intention.typeText("Finish the album")

        // Name.
        let name = app.textFields["editProfile.name"]
        scrollTo(name, app)
        clearText(name)
        name.typeText("Robin Frost")

        // @username: live check. Save is off while checking, invalid or taken.
        let username = app.textFields["editProfile.username"]
        scrollTo(username, app)
        clearText(username)
        username.typeText("ab")
        XCTAssertTrue(app.staticTexts["3–20 letters, numbers, or underscores."].waitForExistence(timeout: 5), "too short")
        XCTAssertFalse(save.isEnabled, "Save is off while the handle is invalid")
        clearText(username)
        username.typeText("maya")
        XCTAssertFalse(save.isEnabled, "Save is off while the handle is being checked")
        XCTAssertTrue(app.staticTexts["That @username is already taken."].waitForExistence(timeout: 10), "Maya has it")
        XCTAssertFalse(save.isEnabled, "Save is off while the handle is taken")
        clearText(username)
        username.typeText("robin_f")
        XCTAssertFalse(save.isEnabled, "Save is off while checking")
        XCTAssertTrue(app.staticTexts["That handle is free."].waitForExistence(timeout: 10))
        XCTAssertTrue(save.isEnabled, "Save is on once the handle is free")

        // Phone, and Near you (a fixed position stands in for GPS).
        let phone = app.textFields["editProfile.phone"]
        scrollTo(phone, app)
        phone.tap()
        phone.typeText("2025550143")
        let nearYou = app.switches["editProfile.nearYou"]
        scrollTo(nearYou, app)
        nearYou.tap()
        let near = waitForServer(app) { $0["areaKey"] is String }
        XCTAssertTrue(near["areaKey"] is String, "Near you saved a coarse area")

        // Save: everything lands on the server.
        save.tap()
        app.navigationBars["Edit profile"].waitToVanish(15)
        let server = waitForServer(app) { $0["username"] as? String == "robin_f" && $0["headerUrl"] is String && $0["avatarUrl"] is String }
        XCTAssertEqual(server["name"] as? String, "Robin Frost")
        XCTAssertEqual(server["username"] as? String, "robin_f")
        XCTAssertEqual(server["phone"] as? String, "2025550143")
        XCTAssertTrue(server["areaKey"] is String, "Near you stays on")
        let avatarUrl = try XCTUnwrap(server["avatarUrl"] as? String)
        let headerUrl = try XCTUnwrap(server["headerUrl"] as? String)
        let objects = (server["avatarObjects"] as? [[String: Any]]) ?? []
        let avatarObject = try XCTUnwrap(objects.first { avatarUrl.hasSuffix(($0["path"] as? String) ?? "\u{0}") }, "the avatar was uploaded")
        let headerObject = try XCTUnwrap(objects.first { headerUrl.hasSuffix(($0["path"] as? String) ?? "\u{0}") }, "the header was uploaded")
        XCTAssertTrue((avatarObject["path"] as? String)?.hasPrefix("00000000-0000-4000-8000-000000000001/") == true, "in my own folder")
        XCTAssertEqual(avatarObject["width"] as? Int, 512, "the avatar is downscaled to 512")
        XCTAssertEqual(avatarObject["height"] as? Int, 512)
        XCTAssertTrue((headerObject["width"] as? Int ?? 0) > 512, "the header keeps its framing")

        // The season holds the accent and the intention, and the page shows the new identity.
        let season = waitForSeason(app) { $0["accentHex"] as? String == "5B8AA6" }
        XCTAssertEqual(season["accentHex"] as? String, "5B8AA6")
        XCTAssertEqual(season["intention"] as? String, "Finish the album")
        XCTAssertTrue(page(app).staticTexts["Robin Frost"].waitForExistence(timeout: 8), "the new name on my page")
        XCTAssertTrue(shows(app, "@robin_f"), "the new handle on my page")
        XCTAssertTrue(app.staticTexts["profile.intention"].exists)

        // And in Account & settings.
        app.buttons["Account and settings"].tap()
        XCTAssertTrue(app.staticTexts["Robin Frost"].waitForExistence(timeout: 8), "the new name in the hub")
        XCTAssertTrue(app.staticTexts["robin_f"].exists || app.staticTexts["@robin_f"].exists, "the new handle in the hub")
    }

    // MARK: REQ-382

    @MainActor
    func testHeaderStudio() throws {
        let app = XCUIApplication.harness("profileEdit", extra: ["-FFNoAnimations", "-FFStubPhotos"])
        app.launch()
        openMyProfile(app)
        app.buttons["Design your header"].waitToAppear(10).tap()
        app.staticTexts["Your header"].waitToAppear(10)

        // It previews as the real thing: the season carved in, the real name on the card.
        XCTAssertTrue(app.staticTexts["CURRENTLY IN"].exists)
        XCTAssertTrue(app.staticTexts["Robin Harness"].exists)
        XCTAssertTrue(app.staticTexts["YOUR COLOR"].exists, "no photo yet: the colour")

        // Strong day / quiet day.
        let strong = app.buttons["Preview on a strong day"], quiet = app.buttons["Preview on a quiet day"]
        XCTAssertTrue(strong.isSelected && !quiet.isSelected)
        quiet.tap()
        XCTAssertTrue(quiet.isSelected && !strong.isSelected, "the quiet day previews")
        strong.tap()
        XCTAssertTrue(strong.isSelected)

        // Your photo, framed, previews before anything is saved.
        app.buttons["studio.photo"].tap()
        app.staticTexts["Frame your header"].waitToAppear(8)
        app.buttons["Use this framing"].tap()
        XCTAssertTrue(app.staticTexts["YOUR PHOTO"].waitForExistence(timeout: 5), "the framed photo is the page")
        XCTAssertTrue(profileServer(app)["headerUrl"] is NSNull, "nothing is saved while previewing")
        XCTAssertTrue(((app.probe()["seasonView"] as? [String: Any])?["coverId"]) is NSNull)

        // Swipe through the crafted skies, in order.
        let skies = ["FIRST LIGHT", "GOLDEN HOUR", "HARVEST", "DEEP WINTER", "NIGHT SKY", "COASTLINE", "FOREST"]
        for sky in skies {
            app.swipeLeft()
            XCTAssertTrue(app.staticTexts[sky].waitForExistence(timeout: 5), "the \(sky) page")
        }
        // Back to Golden hour, and use it.
        for _ in 0..<5 { app.swipeRight() }
        app.staticTexts["GOLDEN HOUR"].waitToAppear(5)
        app.buttons["Use this header"].tap()
        app.staticTexts["Your header"].waitToVanish()

        // The header saved: the cover on the season, the photo on the profile.
        let season = waitForSeason(app) { $0["coverId"] as? String == "goldenHour" }
        XCTAssertEqual(season["coverId"] as? String, "goldenHour")
        let server = waitForServer(app) { $0["headerUrl"] is String }
        XCTAssertTrue(server["headerUrl"] is String, "the framed photo was uploaded and saved")

        // Opening the studio again starts on what was saved.
        app.buttons["Design your header"].tap()
        app.staticTexts["GOLDEN HOUR"].waitToAppear(8)
    }
}
