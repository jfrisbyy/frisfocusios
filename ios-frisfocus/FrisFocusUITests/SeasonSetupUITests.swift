//
//  SeasonSetupUITests.swift
//  FrisFocusUITests
//
//  The season conversation on screen (VISION §12): Begin → conversation
//  → review → shape your week → naming → begins, its doors, saving and
//  leaving, and what happens when the service can't answer.
//
//  Scenarios live in FrisFocus/Harness/Scenarios+SeasonSetup.swift. The
//  `season-setup` function is scripted in its real response shape: the
//  opener ("…working toward this season?") with a teaching note and two
//  pills; the reply to the first answer with nine areas and Yes/No; the
//  reply to the second answer is the finished season "Strong & Sounding"
//  (Lift 6, Studio session 8 / 180 min, Practice scales 3; daily 14).
//

import XCTest

final class SeasonSetupUITests: XCTestCase {

    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    private let opener = "Let's start with what matters most. What are you working toward this season?"
    private let second = "Strength and music, then. Should mornings carry the training?"

    private func launch(_ scenario: String, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication.harness(scenario, extra: ["-FFNoAnimations"] + extra)
        app.launch()
        return app
    }

    private func beginScreen(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts["about 10–15 minutes · it's worth it"]
    }

    private func question(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'setup.question' AND label == %@", text)).firstMatch
    }

    private func pill(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == 'setup.answerOption' AND label == %@", text)).firstMatch
    }

    private func failure(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'setup.failureMessage' AND label == %@", text)).firstMatch
    }

    /// From the fork, "Talk it through" → Begin.
    private func openFromFork(_ app: XCUIApplication) {
        app.forkTitle.waitToAppear(45)
        app.buttons["Talk it through"].tap()
        beginScreen(app).waitToAppear()
    }

    /// Begin → the opener.
    private func begin(_ app: XCUIApplication) {
        app.buttons["Begin →"].waitToAppear().tap()
        question(app, opener).waitToAppear(15)
    }

    private func typeAnswer(_ app: XCUIApplication, _ text: String) {
        let input = app.descendants(matching: .any)["setup.answerField"].firstMatch
        if !input.exists { app.buttons["Type instead"].waitToAppear().tap() }
        input.waitToAppear()
        input.tap()
        input.typeText(text)
        app.buttons["Send answer"].tap()
    }

    /// Opener → both answers → the reveal → review.
    private func converse(_ app: XCUIApplication) {
        pill(app, "Getting stronger").waitToAppear().tap()
        question(app, second).waitToAppear(15)
        pill(app, "Yes").waitToAppear().tap()
        app.buttons["See your season →"].waitToAppear(20).tap()
        reviewTitle(app).waitToAppear()
    }

    private func reviewTitle(_ app: XCUIApplication) -> XCUIElement { app.buttons["Shape your week →"] }
    private func shapeTitle(_ app: XCUIApplication) -> XCUIElement { app.staticTexts["How the week runs"] }
    private func lockInButton(_ app: XCUIApplication) -> XCUIElement { app.buttons["Lock it in & start →"] }

    /// Shape → naming → (optional intention) → begins → the fork's people card → home.
    private func nameAndBegin(_ app: XCUIApplication, intention: String? = nil, viaFork: Bool) {
        app.buttons["Name your season →"].waitToAppear().tap()
        lockInButton(app).waitToAppear()
        if let intention {
            let field = app.textFields["setup.intention"].waitToAppear()
            field.tap()
            field.typeText(intention)
        }
        lockInButton(app).tap()
        app.anyElement(containing: "Your season's begun.").waitToAppear()
        app.buttons["See today →"].tap()
        if viaFork { app.notNowToHome() }
    }

    private func probe(_ app: XCUIApplication) -> ProbeSnapshot { ProbeSnapshot(app.probe()) }

    /// Scrolls the season detail until `element` can be tapped.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<15 where !(element.waitForExistence(timeout: 1) && element.isHittable
                                && element.frame.maxY < app.frame.height * 0.8) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -220)))
        }
        XCTAssertTrue(element.isHittable, "\(element) can be reached")
    }

    private func openSeasonDetail(_ app: XCUIApplication) {
        let detail = app.otherElements["season.inlineDetail"]
        // Still open from before a setup sheet closed over it.
        if detail.waitForExistence(timeout: 2) { return }
        let band = app.buttons["sun.scoreBand"].firstMatch
        band.waitToAppear(20)
        band.tap()
        detail.waitToAppear()
    }

    /// Season detail → "Next season" → "Start guided setup".
    private func openFromNextSeason(_ app: XCUIApplication) {
        openSeasonDetail(app)
        let next = app.buttons["Next season"].firstMatch
        if !next.waitForExistence(timeout: 2) {
            let options = app.buttons["Season options"].firstMatch
            reveal(options, in: app)
            options.tap()
        }
        reveal(next, in: app)
        next.tap()
        app.buttons["Start guided setup"].waitToAppear().tap()
        beginScreen(app).waitToAppear()
    }

    private func closeBegin(_ app: XCUIApplication) {
        // The Begin screen's close (the only button before "Begin →").
        app.buttons["Close setup"].waitToAppear().tap()
        beginScreen(app).waitToVanish()
    }

    // MARK: REQ-131

    @MainActor
    func testEndToEnd() throws {
        let app = launch("seasonSetup")
        openFromFork(app)
        begin(app)
        converse(app)

        // Review: correct the daily target.
        XCTAssertEqual(app.staticTexts["review.dailyTarget"].label, "14")
        app.buttons["Raise daily target"].tap()
        XCTAssertEqual(app.staticTexts["review.dailyTarget"].label, "15")
        reviewTitle(app).tap()

        // Shape your week, left as it was read.
        shapeTitle(app).waitToAppear()
        nameAndBegin(app, viaFork: true)

        let p = probe(app)
        XCTAssertEqual(p.seasonName, "Strong & Sounding")
        XCTAssertFalse(p.isProvisional)
        XCTAssertEqual(p.dailyGoal, 15, "the reviewed target, not the AI's")
        XCTAssertEqual(Set(p.taskTitles), ["Lift", "Studio session", "Practice scales"])
        XCTAssertEqual(p.milestones, ["Release the EP"])
        XCTAssertEqual(p.categories.compactMap { $0["name"] as? String }, ["Strength", "Music"])
        XCTAssertEqual((p.raw["boosters"] as? [[String: Any]])?.compactMap { $0["name"] as? String }, ["Three lifting days"])
        XCTAssertEqual((p.raw["avoidance"] as? [[String: Any]])?.compactMap { $0["name"] as? String }, ["Doomscrolling"])
        XCTAssertEqual((p.raw["setup"] as? [String: Any])?["hasSavedConversation"] as? Bool, false)
    }

    // MARK: REQ-132

    @MainActor
    func testBeginWithSave() throws {
        let app = launch("seasonSetupHomeSaved")
        openFromNextSeason(app)

        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Continue where you left off")).firstMatch
        card.waitToAppear()
        XCTAssertTrue(card.label.contains("paused 3 days ago"), "the card says how long ago: \(card.label)")
        XCTAssertFalse(app.buttons["Begin →"].exists)

        // Begin asks first.
        app.buttons["Start fresh instead"].tap()
        let keep = app.buttons["Keep my saved conversation"].waitToAppear()
        XCTAssertTrue(app.buttons["Start fresh"].exists)
        keep.tap()
        keep.waitToVanish()
        XCTAssertTrue(card.exists, "keeping it keeps the card")

        // The card picks the conversation back up where it was.
        card.tap()
        question(app, second).waitToAppear(15)
        XCTAssertTrue(app.staticTexts["Getting stronger"].exists, "the last answer is back")
        app.buttons["Close"].tap()
        app.buttons["Save & exit"].waitToAppear().tap()

        // Start fresh replaces it.
        openFromNextSeason(app)
        app.buttons["Start fresh instead"].waitToAppear().tap()
        app.buttons["Start fresh"].waitToAppear().tap()
        question(app, opener).waitToAppear(15)
    }

    // MARK: REQ-133

    @MainActor
    func testConversationSurface() throws {
        let app = launch("seasonSetup", ["-FFSlowTypewriter"])
        openFromFork(app)
        app.buttons["Begin →"].tap()

        // The question types out, then rests in full.
        let q = question(app, opener).waitToAppear(15)
        let typing = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'typing'"), object: q)
        XCTAssertEqual(XCTWaiter().wait(for: [typing], timeout: 4), .completed, "the question types out")
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'shown'"), object: q)
        XCTAssertEqual(XCTWaiter().wait(for: [shown], timeout: 15), .completed)

        // The teaching note and the pills.
        let note = app.descendants(matching: .any)["setup.teaching"].firstMatch.waitToAppear()
        XCTAssertTrue(note.label.contains("There are no wrong answers here"), note.label)
        let pills = app.buttons.matching(identifier: "setup.answerOption")
        XCTAssertEqual(pills.count, 2)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "setup.thread").count, 0)

        // Tapping a pill sends it: it becomes the answer, and the next
        // turn brings its thread chips — eight at most, of nine.
        pill(app, "Getting stronger").tap()
        question(app, second).waitToAppear(15)
        XCTAssertTrue(app.staticTexts["Getting stronger"].exists, "the pill was sent as the answer")
        let chips = app.descendants(matching: .any).matching(identifier: "setup.thread")
        chips.firstMatch.waitToAppear()
        XCTAssertEqual(chips.count, 8, "no more than eight areas")
        for name in ["Strength", "Music", "Faith"] {
            XCTAssertTrue(chips.matching(NSPredicate(format: "label == %@", name)).firstMatch.exists, name)
        }
        XCTAssertFalse(chips.matching(NSPredicate(format: "label == 'Garden'")).firstMatch.exists, "the ninth is left off")
        XCTAssertEqual(app.buttons.matching(identifier: "setup.answerOption").count, 2)
        XCTAssertTrue(pill(app, "Yes").exists)

        // The keyboard is always there too.
        typeAnswer(app, "Yes, mornings")
        app.buttons["See your season →"].waitToAppear(20)
        XCTAssertTrue(app.staticTexts["Yes, mornings"].exists)
    }

    // MARK: REQ-135

    @MainActor
    func testCloseOptions() throws {
        let app = launch("seasonSetup")
        openFromFork(app)
        begin(app)
        pill(app, "Getting stronger").tap()
        question(app, second).waitToAppear(15)

        // Keep going returns to the conversation.
        app.buttons["Close"].tap()
        app.buttons["Keep going"].waitToAppear().tap()
        XCTAssertTrue(question(app, second).waitForExistence(timeout: 5))
        XCTAssertFalse(app.forkTitle.exists)

        // Save & exit keeps it: the fork offers it back, and it resumes.
        app.buttons["Close"].tap()
        app.buttons["Save & exit"].waitToAppear().tap()
        app.forkTitle.waitToAppear()
        let pickUp = app.buttons["Pick the conversation back up"].waitToAppear()
        app.relaunchKeepingState()
        app.forkTitle.waitToAppear(45)
        XCTAssertTrue(pickUp.waitForExistence(timeout: 5), "the save survives a relaunch")
        pickUp.tap()
        question(app, second).waitToAppear(15)

        // Discard clears it.
        app.buttons["Close"].tap()
        app.buttons["Discard"].waitToAppear().tap()
        app.forkTitle.waitToAppear()
        XCTAssertTrue(app.buttons["Talk it through"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Pick the conversation back up"].exists)
    }

    // MARK: REQ-137

    @MainActor
    func testShapeYourWeek() throws {
        let app = launch("seasonSetup")
        openFromFork(app)
        begin(app)
        converse(app)
        reviewTitle(app).tap()
        shapeTitle(app).waitToAppear()

        // A fixed block: the long studio session is offered as one.
        let offer = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                     "Studio session", "does this sit at a time")).firstMatch
        offer.waitToAppear().tap()
        app.navigationBars["Block"].waitToAppear()
        app.navigationBars["Block"].buttons["Save"].tap()
        app.navigationBars["Block"].waitToVanish()
        let block = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                     "Studio session", "9:00")).firstMatch
        XCTAssertTrue(block.waitForExistence(timeout: 5), "the block is on the week")

        // A part of day for one task.
        let scales = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Practice scales")).firstMatch
        for _ in 0..<6 where !scales.isHittable { app.swipeUp() }
        scales.tap()
        app.navigationBars["Practice scales"].waitToAppear()
        app.buttons["Morning"].tap()
        app.navigationBars["Practice scales"].buttons["Save"].tap()
        app.navigationBars["Practice scales"].waitToVanish()

        nameAndBegin(app, viaFork: true)
        var p = probe(app)
        let buckets = ((p.raw["setup"] as? [String: Any])?["buckets"] as? [[String: Any]]) ?? []
        XCTAssertEqual(buckets.compactMap { $0["title"] as? String }, ["Studio session"], "the block commits as a bucket")
        XCTAssertEqual(buckets.first?["start"] as? Int, 9 * 60)
        XCTAssertEqual(buckets.first?["end"] as? Int, 17 * 60)
        XCTAssertEqual(p.task("Practice scales")?["partOfDay"] as? String, "morning", "the placement commits")
        XCTAssertEqual(p.task("Lift")?["partOfDay"] as? String, "anytime")
        app.terminate()

        // Skipping the screen commits the defaults: no blocks, the tray.
        let skip = launch("seasonSetup")
        openFromFork(skip)
        begin(skip)
        converse(skip)
        reviewTitle(skip).tap()
        shapeTitle(skip).waitToAppear()
        nameAndBegin(skip, viaFork: true)
        p = probe(skip)
        XCTAssertEqual((((p.raw["setup"] as? [String: Any])?["buckets"]) as? [[String: Any]])?.count, 0)
        // The places read off the rubric: the long, heavy session in the
        // evening, everything else in the tray.
        XCTAssertEqual(p.task("Studio session")?["partOfDay"] as? String, "evening")
        XCTAssertEqual(p.task("Practice scales")?["partOfDay"] as? String, "anytime")
        XCTAssertEqual(p.task("Lift")?["partOfDay"] as? String, "anytime")
        XCTAssertEqual(Set(p.taskTitles), ["Lift", "Studio session", "Practice scales"])
    }

    // MARK: REQ-143

    @MainActor
    func testFailureInline() throws {
        let app = launch("seasonSetup", ["-FFSetupFail", "offline,429,503,502"])
        openFromFork(app)
        begin(app)
        typeAnswer(app, "Mostly getting stronger")

        let messages = [
            "You're offline right now. What you said is kept — try again when you're back online.",
            "You've used today's season conversations. Try again tomorrow.",
            "Season setup AI is not configured yet (missing OPENROUTER_API_KEY secret)",
            "The AI returned an unreadable reply. Try again.",
        ]
        for message in messages {
            failure(app, message).waitToAppear(15)
            // Inline from the fork: the one-minute door is offered.
            XCTAssertTrue(app.buttons["Build it in about a minute"].exists, "offered for: \(message)")
            XCTAssertFalse(app.buttons["Start from a simple board"].exists)
            app.buttons["Try again"].tap()
            failure(app, message).waitToVanish()
        }
        // The last Try again resent the preserved words, and they landed.
        question(app, second).waitToAppear(15)
        XCTAssertTrue(app.staticTexts["Mostly getting stronger"].exists, "the words were kept and resent")
        XCTAssertFalse(app.buttons["Try again"].exists)

        // "Build it in about a minute" saves and goes to the quick path.
        app.terminate()
        let quick = launch("seasonSetup", ["-FFSetupFail", "502"])
        openFromFork(quick)
        begin(quick)
        pill(quick, "Getting stronger").tap()
        failure(quick, messages[3]).waitToAppear(15)
        quick.buttons["Build it in about a minute"].tap()
        quick.pickTitle.waitToAppear()
        // What was said is saved: back at the fork it is offered again,
        // with the unsent answer waiting in the field.
        quick.buttons["Back"].firstMatch.tap()
        quick.forkTitle.waitToAppear()
        quick.buttons["Pick the conversation back up"].waitToAppear().tap()
        let field = quick.descendants(matching: .any)["setup.answerField"].firstMatch.waitToAppear()
        XCTAssertEqual(field.value as? String, "Getting stronger")
    }

    @MainActor
    func testFailureSheet() throws {
        let app = launch("seasonSetupHome", ["-FFSetupFail", "429"])
        openFromNextSeason(app)
        begin(app)
        pill(app, "Getting stronger").tap()

        failure(app, "You've used today's season conversations. Try again tomorrow.").waitToAppear(15)
        XCTAssertTrue(app.buttons["Try again"].exists)
        XCTAssertFalse(app.buttons["Build it in about a minute"].exists, "no fork behind a sheet")
        app.buttons["Start from a simple board"].tap()

        reviewTitle(app).waitToAppear()
        XCTAssertTrue(app.staticTexts["A SIMPLE STARTING BOARD"].exists || app.anyElement(containing: "simple starting board").exists)
    }

    // MARK: REQ-144

    @MainActor
    func testSignedOut() throws {
        let app = launch("seasonSetupSignedOut")
        openFromNextSeason(app)
        app.buttons["Begin →"].tap()
        failure(app, "You need to be signed in to set up a season.").waitToAppear(15)
        XCTAssertFalse(question(app, opener).exists, "nothing reached the service")
    }

    // MARK: REQ-339

    @MainActor
    func testEntryPoints() throws {
        // The fork.
        let fork = launch("seasonSetup")
        openFromFork(fork)
        XCTAssertTrue(fork.buttons["Begin →"].exists)
        closeBegin(fork)
        fork.forkTitle.waitToAppear()
        fork.terminate()

        // Season detail → Next season.
        let app = launch("seasonSetupHome")
        openFromNextSeason(app)
        XCTAssertTrue(app.buttons["Begin →"].exists)
        closeBegin(app)

        // Scoring settings → New season.
        if !app.buttons["Scoring"].waitForExistence(timeout: 2) {
            let options = app.buttons["Season options"].firstMatch
            reveal(options, in: app)
            options.tap()
        }
        let scoring = app.buttons["Scoring"].firstMatch
        reveal(scoring, in: app)
        scoring.tap()
        app.navigationBars["Scoring & reminders"].waitToAppear()
        let build = app.buttons["Build one in conversation"]
        for _ in 0..<8 where !build.isHittable { app.swipeUp() }
        build.tap()
        beginScreen(app).waitToAppear()
        XCTAssertTrue(app.buttons["Begin →"].exists)
        closeBegin(app)
        app.terminate()

        // The "Every milestone landed" alert.
        let landed = launch("seasonSetupLastMilestone", ["-FFPushTap", "route=milestone&milestoneId=00000000-0000-4000-8000-0000000000f1"])
        let complete = landed.buttons["Mark milestone complete"]
        complete.waitToAppear(20)
        for _ in 0..<6 where !complete.isHittable { landed.swipeUp() }
        complete.tap()
        let alert = landed.alerts["Every milestone landed"]
        if !alert.waitForExistence(timeout: 5) {
            // The detail closes over the alert it raised.
            let done = landed.buttons["Done"].firstMatch
            if done.exists { done.tap() }
        }
        alert.waitToAppear(10)
        alert.buttons["Start the next season"].tap()
        beginScreen(landed).waitToAppear()
        XCTAssertTrue(landed.buttons["Begin →"].exists)
        landed.terminate()

        // The Home invitation card.
        let invited = launch("seasonSetupInvitation")
        let card = invited.buttons.matching(NSPredicate(format: "label CONTAINS %@", "price it properly")).firstMatch
        card.waitToAppear(20)
        for _ in 0..<6 where !card.isHittable { invited.swipeUp() }
        card.tap()
        beginScreen(invited).waitToAppear()
        XCTAssertTrue(invited.buttons["Begin →"].exists)
    }

    // MARK: REQ-340

    @MainActor
    func testSkipToStarterBoard() throws {
        let app = launch("seasonSetup")
        openFromFork(app)
        begin(app)
        app.buttons["Skip"].tap()

        reviewTitle(app).waitToAppear()
        XCTAssertTrue(app.anyElement(containing: "simple starting board").exists)
        XCTAssertTrue(app.buttons["Back to guided setup"].exists)
        reviewTitle(app).tap()
        shapeTitle(app).waitToAppear()
        nameAndBegin(app, viaFork: true)

        let p = probe(app)
        XCTAssertEqual(p.seasonName, "New Season")
        XCTAssertFalse(p.isProvisional)
        XCTAssertTrue(p.taskTitles.contains("Move for 30 minutes"), "the starter board was committed: \(p.taskTitles)")
        XCTAssertTrue(p.taskTitles.contains("Read 10 pages"))
    }
}
