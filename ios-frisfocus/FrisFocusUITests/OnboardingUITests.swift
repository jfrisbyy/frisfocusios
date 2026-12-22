//
//  OnboardingUITests.swift
//  FrisFocusUITests
//
//  The onboarding cover end to end (VISION §2): welcome, manifesto, the
//  age check on every route, sign-in resolution, claim name and the fork.
//

import XCTest

final class OnboardingUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: Helpers

    /// The welcome screen's title ("Your day,\nlit by what you do.").
    private func welcome(_ app: XCUIApplication) -> XCUIElement { app.anyElement(containing: "lit by what you do") }

    private func button(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func ageQuestion(_ app: XCUIApplication) -> XCUIElement { app.staticTexts["When were you born?"] }

    /// The fork's title ("How do you\nwant to start?").
    private func fork(_ app: XCUIApplication) -> XCUIElement { app.anyElement(containing: "want to start?") }

    private func claimName(_ app: XCUIApplication) -> XCUIElement { app.anyElement(containing: "This is your handle.") }

    /// Answer the age check by turning the year wheel.
    private func answerAge(_ app: XCUIApplication, year: String) {
        ageQuestion(app).waitToAppear(15)
        let wheels = app.datePickers.firstMatch.pickerWheels
        XCTAssertEqual(wheels.count, 3, "the age check is a date wheel")
        wheels.element(boundBy: 2).adjust(toPickerWheelValue: year)
        let next = app.buttons["Continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 3))
        next.tap()
    }

    /// Welcome → Already have an account? → Continue with Google.
    private func signInFromWelcome(_ app: XCUIApplication) {
        welcome(app).waitToAppear(20)
        button(app, "Already have an account?").tap()
        app.anyElement(containing: "Continue with Google").waitToAppear().tap()
    }

    // MARK: REQ-016

    @MainActor
    func testWelcomeChoices() throws {
        let app = XCUIApplication.harness("fresh")
        app.launch()

        welcome(app).waitToAppear(20)
        XCTAssertTrue(app.anyElement(containing: "Your day,").exists)
        XCTAssertTrue(button(app, "Get started").exists, "Get started")
        XCTAssertTrue(button(app, "Explore a demo first").exists, "Explore a demo first")
        let signIn = button(app, "Already have an account?")
        XCTAssertTrue(signIn.exists, "Already have an account? Sign in")
        XCTAssertTrue(signIn.label.contains("Sign in"), "the sign-in link reads \(signIn.label)")

        // Non-dismissible: a swipe down leaves the cover where it is.
        welcome(app).swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)
        sleep(1)
        XCTAssertTrue(welcome(app).exists, "the welcome cover was dismissed")
        XCTAssertTrue(button(app, "Get started").isHittable)

        // And it's still the first thing after a relaunch.
        app.relaunchKeepingState()
        XCTAssertTrue(welcome(app).waitForExistence(timeout: 20))
    }

    // MARK: REQ-017

    @MainActor
    func testManifestoCards() throws {
        let app = XCUIApplication.harness("fresh")
        app.launch()
        welcome(app).waitToAppear(20)
        button(app, "Get started").tap()

        let skip = app.buttons["Skip"]
        // Card 1: the anchor.
        app.anyElement(containing: "FrisFocus. For you.").waitToAppear()
        XCTAssertTrue(skip.exists, "Skip on card 1")
        XCTAssertFalse(button(app, "Make it yours").exists, "the CTA belongs to the last card")

        // Card 2, by swiping.
        app.swipeLeft()
        app.anyElement(containing: "This isn't a habit tracker.").waitToAppear()
        XCTAssertTrue(skip.exists, "Skip on card 2")

        // Card 3: the tap-to-try task responds.
        app.swipeLeft()
        app.anyElement(containing: "Your life isn't a checklist.").waitToAppear()
        XCTAssertTrue(skip.exists, "Skip on card 3")
        let tryOne = button(app, "Tap to try one").waitToAppear()
        tryOne.tap()
        XCTAssertTrue(button(app, "That lifted your sun").waitForExistence(timeout: 5), "the tap-to-try card did not respond")

        // Card 4, the last.
        app.swipeLeft()
        app.anyElement(containing: "No two good days look alike.").waitToAppear()
        XCTAssertTrue(skip.exists, "Skip on card 4")
        let cta = button(app, "Make it yours").waitToAppear()
        cta.tap()
        XCTAssertTrue(ageQuestion(app).waitForExistence(timeout: 10), "Make it yours should continue the flow")

        // Skip from the first card continues too.
        let again = XCUIApplication.harness("fresh")
        again.launch()
        welcome(again).waitToAppear(20)
        button(again, "Get started").tap()
        again.anyElement(containing: "FrisFocus. For you.").waitToAppear()
        again.buttons["Skip"].tap()
        XCTAssertTrue(ageQuestion(again).waitForExistence(timeout: 10), "Skip should continue the flow")
    }

    // MARK: REQ-018

    @MainActor
    func testManifestoReplay() throws {
        let app = XCUIApplication.harness("home")
        app.launch()
        app.buttons["Profile"].firstMatch.waitToAppear(20).tap()
        app.anyElement(containing: "Account & settings").waitToAppear().tap()
        app.anyElement(containing: "Why FrisFocus").waitToAppear().tap()

        app.anyElement(containing: "FrisFocus. For you.").waitToAppear()
        XCTAssertTrue(app.buttons["Skip"].exists)
        for heading in ["This isn't a habit tracker.", "Your life isn't a checklist.", "No two good days look alike."] {
            app.swipeLeft()
            app.anyElement(containing: heading).waitToAppear()
        }
        XCTAssertFalse(button(app, "Make it yours").exists, "the replay is not the onboarding flow")
        let close = button(app, "Close").waitToAppear()
        close.tap()

        // Back on settings, still signed in, nothing else changed.
        XCTAssertTrue(app.anyElement(containing: "Why FrisFocus").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Sign out"].exists)
        XCTAssertFalse(app.anyElement(containing: "When were you born?").exists)
    }

    // MARK: REQ-019

    @MainActor
    func testUnder13BlockedAcrossRelaunch() throws {
        let app = XCUIApplication.harness("fresh")
        app.launch()
        welcome(app).waitToAppear(20)
        button(app, "Get started").tap()
        app.buttons["Skip"].waitToAppear().tap()

        let tenYearsAgo = Calendar.current.component(.year, from: Date()) - 10
        answerAge(app, year: String(tenYearsAgo))
        XCTAssertTrue(app.anyElement(containing: "Not just yet.").waitForExistence(timeout: 5))

        func assertNoWayPast() {
            XCTAssertFalse(app.datePickers.firstMatch.exists, "the question can be answered again")
            for label in ["Continue", "Get started", "Explore a demo first", "Already have an account?", "Skip", "Sign in", "Continue with Google"] {
                XCTAssertFalse(button(app, label).exists, "\(label) is a route past the block")
            }
            XCTAssertFalse(welcome(app).exists)
            XCTAssertFalse(fork(app).exists)
        }
        assertNoWayPast()

        for _ in 0..<2 {
            app.relaunchKeepingState()
            XCTAssertTrue(app.anyElement(containing: "Not just yet.").waitForExistence(timeout: 20), "the block did not survive a relaunch")
            sleep(1)
            app.swipeDown(velocity: .fast)
            XCTAssertTrue(app.anyElement(containing: "Not just yet.").exists)
            assertNoWayPast()
        }
    }

    // MARK: REQ-021

    /// Sign in on a fresh phone with an account that never answered: the
    /// age check comes before anything the account has.
    @MainActor
    func testSignInRouteAgeGated() throws {
        let app = XCUIApplication.harness("freshWithAccounts", extra: ["-FFSignInAs", "00000000-0000-4000-8000-0000000000d3"])
        app.launch()
        signInFromWelcome(app)

        XCTAssertTrue(ageQuestion(app).waitForExistence(timeout: 15), "Sign in must pass the age check")
        XCTAssertFalse(claimName(app).exists)
        XCTAssertFalse(fork(app).exists)

        // A force-quit on the question doesn't route around it.
        app.relaunchKeepingState()
        XCTAssertTrue(ageQuestion(app).waitForExistence(timeout: 20), "a relaunch skipped the age check")
        XCTAssertFalse(claimName(app).exists)

        answerAge(app, year: "1990")
        XCTAssertTrue(claimName(app).waitForExistence(timeout: 15), "after the age check the account carries on")
    }

    @MainActor
    func testDemoRouteAgeGated() throws {
        let app = XCUIApplication.harness("fresh")
        app.launch()
        welcome(app).waitToAppear(20)
        button(app, "Explore a demo first").tap()

        XCTAssertTrue(ageQuestion(app).waitForExistence(timeout: 10), "the demo must pass the age check")
        XCTAssertFalse(app.anyElement(containing: "Demo — a sample life").exists, "the demo opened before the age check")

        answerAge(app, year: "1990")
        XCTAssertTrue(app.anyElement(containing: "Demo — a sample life").waitForExistence(timeout: 15), "the demo opens after a pass")
        XCTAssertFalse(ageQuestion(app).exists)
    }

    // MARK: REQ-023

    @MainActor
    func testSignInResolution() throws {
        // A handle and a synced season → Home.
        let seasoned = XCUIApplication.harness("signInReturning", extra: ["-FFSignInAs", "00000000-0000-4000-8000-0000000000d1"])
        seasoned.launch()
        signInFromWelcome(seasoned)
        XCTAssertTrue(seasoned.anyElement(containing: "Album Season").waitForExistence(timeout: 10), "a season should land on Home")
        XCTAssertFalse(fork(seasoned).exists)
        XCTAssertFalse(claimName(seasoned).exists)
        XCTAssertFalse(ageQuestion(seasoned).exists)
        seasoned.terminate()

        // A handle, no season → the fork.
        let handleOnly = XCUIApplication.harness("signInReturning", extra: ["-FFSignInAs", "00000000-0000-4000-8000-0000000000d2"])
        handleOnly.launch()
        signInFromWelcome(handleOnly)
        XCTAssertTrue(fork(handleOnly).waitForExistence(timeout: 10), "a handle without a season should land on the fork")
        XCTAssertFalse(claimName(handleOnly).exists)
        XCTAssertFalse(handleOnly.anyElement(containing: "Album Season").exists)
        handleOnly.terminate()

        // No handle → Claim name.
        let newcomer = XCUIApplication.harness("signInReturning", extra: ["-FFSignInAs", "00000000-0000-4000-8000-0000000000d3"])
        newcomer.launch()
        signInFromWelcome(newcomer)
        XCTAssertTrue(claimName(newcomer).waitForExistence(timeout: 10), "no handle should land on Claim name")
        XCTAssertFalse(fork(newcomer).exists)
    }

    // MARK: REQ-024

    private func handleField(_ app: XCUIApplication) -> XCUIElement { app.textFields["claimHandleField"] }
    private func handleStatus(_ app: XCUIApplication) -> XCUIElement { app.staticTexts["claimHandleStatus"] }

    private func retype(_ app: XCUIApplication, _ text: String) {
        let field = handleField(app)
        field.tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
        field.typeText(text)
    }

    private func waitForStatus(_ app: XCUIApplication, containing text: String, timeout: TimeInterval = 8) -> Bool {
        // Polled tightly: the Checking beat is short and an expectation
        // only re-evaluates about once a second.
        let status = handleStatus(app)
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if status.exists, status.label.localizedCaseInsensitiveContains(text) { return true }
            usleep(50_000)
        }
        return false
    }

    @MainActor
    func testClaimHandleValidation() throws {
        let app = XCUIApplication.harness("claimName")
        app.launch()
        claimName(app).waitToAppear(20)
        handleField(app).waitToAppear()

        // Too short.
        retype(app, "ab")
        XCTAssertTrue(waitForStatus(app, containing: "Use 3–20 letters, numbers, or _"), "2 chars should read invalid: \(handleStatus(app).label)")
        XCTAssertFalse(app.buttons["Continue"].isEnabled)

        // Taken (someone already has @maya), with a live Checking beat first.
        retype(app, "maya")
        XCTAssertTrue(waitForStatus(app, containing: "Checking", timeout: 3), "no Checking badge")
        XCTAssertTrue(waitForStatus(app, containing: "Taken"), "@maya should read Taken: \(handleStatus(app).label)")
        XCTAssertFalse(app.buttons["Continue"].isEnabled)

        // Only lowercase letters, digits and _ are kept.
        retype(app, "Ro-bin! 7_x")
        XCTAssertEqual(handleField(app).value as? String, "robin7_x")
        XCTAssertTrue(waitForStatus(app, containing: "@robin7_x is available"), "a free handle should read available: \(handleStatus(app).label)")
        XCTAssertTrue(app.buttons["Continue"].isEnabled)

        // At most 20.
        retype(app, "abcdefghijklmnopqrstuvwxyz")
        XCTAssertEqual(handleField(app).value as? String, "abcdefghijklmnopqrst")
        XCTAssertTrue(waitForStatus(app, containing: "is available"))
    }

    @MainActor
    func testClaimHandleTakenOnSave() throws {
        let app = XCUIApplication.harness("claimNameRace")
        app.launch()
        claimName(app).waitToAppear(20)
        retype(app, "robin_new")
        XCTAssertTrue(waitForStatus(app, containing: "@robin_new is available"))

        app.buttons["Continue"].tap()
        let alert = app.alerts["Couldn't save"].waitToAppear(10)
        XCTAssertTrue(alert.staticTexts["That @username is already taken. Try another."].exists)
        alert.buttons["OK"].tap()

        // Still on the step, and the badge now tells the truth.
        XCTAssertTrue(claimName(app).exists)
        XCTAssertTrue(waitForStatus(app, containing: "Taken"), "the badge should now read Taken: \(handleStatus(app).label)")
        XCTAssertFalse(fork(app).exists)
        XCTAssertEqual(handleField(app).value as? String, "robin_new", "the typed handle should stay")
    }

    // MARK: REQ-025

    @MainActor
    func testForkDoors() throws {
        let app = XCUIApplication.harness("signedInNoSeason")
        app.launch()
        fork(app).waitToAppear(20)
        XCTAssertTrue(app.buttons["Build it in about a minute"].exists)
        XCTAssertTrue(app.buttons["Talk it through"].exists)
        XCTAssertFalse(app.buttons["Pick the conversation back up"].exists)
        app.terminate()

        let saved = XCUIApplication.harness("forkSavedConversation")
        saved.launch()
        fork(saved).waitToAppear(20)
        XCTAssertTrue(saved.buttons["Build it in about a minute"].exists)
        XCTAssertTrue(saved.buttons["Pick the conversation back up"].exists, "a saved conversation should be offered back")
        XCTAssertFalse(saved.buttons["Talk it through"].exists)

        // The quick door opens the quick path.
        saved.buttons["Build it in about a minute"].tap()
        fork(saved).waitToVanish()
    }

    // MARK: REQ-026

    @MainActor
    func testForkIsLandingWithoutSeason() throws {
        let app = XCUIApplication.harness("signedInNoSeason")
        app.launch()
        fork(app).waitToAppear(20)
        XCTAssertFalse(welcome(app).exists)

        for _ in 0..<2 {
            app.relaunchKeepingState()
            XCTAssertTrue(fork(app).waitForExistence(timeout: 20), "the fork should be the landing again")
            XCTAssertFalse(welcome(app).exists)
            XCTAssertFalse(app.anyElement(containing: "Album Season").exists)
        }

        // Also for an account that signs in with a handle and no season.
        let returning = XCUIApplication.harness("signInReturning", extra: ["-FFSignInAs", "00000000-0000-4000-8000-0000000000d2"])
        returning.launch()
        signInFromWelcome(returning)
        fork(returning).waitToAppear(15)
        returning.relaunchKeepingState()
        XCTAssertTrue(fork(returning).waitForExistence(timeout: 20), "the fork should be the landing after a relaunch")
    }

    // MARK: REQ-031

    /// Give the debounced drafts time to land before the force-quit.
    private func forceQuitAndRelaunch(_ app: XCUIApplication) {
        sleep(2)
        app.relaunchKeepingState()
    }

    @MainActor
    func testResumeAfterForceQuit() throws {
        let app = XCUIApplication.harness("fresh", extra: ["-FFNoAnimations"])
        app.launch()

        // Manifesto.
        welcome(app).waitToAppear(20)
        button(app, "Get started").tap()
        app.anyElement(containing: "FrisFocus. For you.").waitToAppear()
        forceQuitAndRelaunch(app)
        XCTAssertTrue(app.anyElement(containing: "FrisFocus. For you.").waitForExistence(timeout: 20), "manifesto did not resume")
        XCTAssertFalse(welcome(app).exists)

        // Age.
        app.buttons["Skip"].tap()
        ageQuestion(app).waitToAppear()
        forceQuitAndRelaunch(app)
        XCTAssertTrue(ageQuestion(app).waitForExistence(timeout: 20), "age check did not resume")

        // Account.
        answerAge(app, year: "1990")
        let account = app.anyElement(containing: "every season kept.")
        account.waitToAppear()
        forceQuitAndRelaunch(app)
        XCTAssertTrue(account.waitForExistence(timeout: 20), "the account step did not resume")
        XCTAssertFalse(ageQuestion(app).exists, "a passed age check was asked again")

        // Claim name, with the typed handle kept.
        app.anyElement(containing: "Continue with Google").waitToAppear().tap()
        claimName(app).waitToAppear(15)
        XCTAssertTrue(waitForStatus(app, containing: "available"), "the suggestion settles first")
        retype(app, "robin_resume")
        XCTAssertTrue(waitForStatus(app, containing: "@robin_resume is available"))
        forceQuitAndRelaunch(app)
        XCTAssertTrue(claimName(app).waitForExistence(timeout: 20), "claim name did not resume")
        XCTAssertTrue(handleField(app).waitForExistence(timeout: 5))
        XCTAssertEqual(handleField(app).value as? String, "robin_resume", "the typed handle was lost")

        // Fork.
        XCTAssertTrue(waitForStatus(app, containing: "@robin_resume is available"))
        app.buttons["Continue"].tap()
        fork(app).waitToAppear(15)
        forceQuitAndRelaunch(app)
        XCTAssertTrue(fork(app).waitForExistence(timeout: 20), "the fork did not resume")

        // Quick path: the direction picker, with the pick kept.
        app.openQuickPath()
        app.pickDirection("Health & Fitness")
        forceQuitAndRelaunch(app)
        XCTAssertTrue(app.pickTitle.waitForExistence(timeout: 20), "the direction picker did not resume")
        XCTAssertEqual(app.button(containing: "Health & Fitness").value as? String, "Selected", "the picked direction was lost")

        // A board page, with a placed card kept.
        app.continueFromPick()
        app.place("Water", in: "floor")
        app.place("Hit your steps", in: "normal")
        forceQuitAndRelaunch(app)
        XCTAssertTrue(app.boardCard("Water", in: "floor").waitForExistence(timeout: 20), "the board page did not resume with its cards")
        XCTAssertTrue(app.boardCard("Hit your steps", in: "normal").exists)

        // Capstone, with the milestone kept.
        app.nextBoardPage()
        app.addMilestone("Run the 10K")
        forceQuitAndRelaunch(app)
        XCTAssertTrue(app.capstoneTitle.waitForExistence(timeout: 20), "the capstone did not resume")
        XCTAssertEqual(app.element("capstoneMilestone.0").value as? String, "Run the 10K")

        // Calibrate, with the adjusted target kept.
        app.leaveCapstone()
        let suggested = app.calibratedTarget
        app.buttons["Raise the target"].tap()
        forceQuitAndRelaunch(app)
        XCTAssertTrue(app.element("calibrateTarget").waitForExistence(timeout: 20), "calibrate did not resume")
        XCTAssertEqual(app.calibratedTarget, suggested + 1, "the adjusted target was lost")

        // Naming, with the typed name kept.
        app.acceptTarget()
        app.nameSeason("Resume Season")
        forceQuitAndRelaunch(app)
        XCTAssertTrue(app.seasonNameTitle.waitForExistence(timeout: 20), "the naming step did not resume")
        XCTAssertEqual(app.element("seasonNameField").value as? String, "Resume Season")

        // People card.
        app.beginSeason()
        forceQuitAndRelaunch(app)
        XCTAssertTrue(app.anyElement(containing: "or don't.").waitForExistence(timeout: 20), "the people card did not resume")

        // Invites.
        app.buttons["Bring your people"].firstMatch.tap()
        app.anyElement(containing: "Find by username").waitToAppear()
        forceQuitAndRelaunch(app)
        XCTAssertTrue(app.anyElement(containing: "Find by username").waitForExistence(timeout: 20), "invites did not resume")

        // Done: everything entered on the way made it into the season.
        app.button(containing: "Start my season").tap()
        let probe = ProbeSnapshot(app.probe())
        XCTAssertEqual(probe.seasonName, "Resume Season")
        XCTAssertEqual(probe.milestones, ["Run the 10K"])
        XCTAssertEqual(probe.dailyGoal, suggested + 1)
        XCTAssertEqual(Set(probe.taskTitles), ["Water", "Hit your steps"])
    }

    // MARK: REQ-032

    @MainActor
    func testPeopleCardAndInvites() throws {
        let app = XCUIApplication.harness("peopleCard", extra: ["-FFNoAnimations"])
        app.launch()

        // The people card, over a committed season.
        app.anyElement(containing: "or don't.").waitToAppear(20)
        XCTAssertTrue(app.buttons["Bring your people"].firstMatch.exists)
        XCTAssertTrue(app.buttons["Not now"].firstMatch.exists)

        // Bring your people → the three invite routes.
        app.buttons["Bring your people"].firstMatch.tap()
        app.anyElement(containing: "Share your link").waitToAppear()
        XCTAssertTrue(app.anyElement(containing: "Find by username").exists)
        XCTAssertTrue(app.anyElement(containing: "Connect contacts").exists)
        XCTAssertTrue(app.anyElement(containing: "it asks if they want to add you").exists,
                      "the link copy says it opens an add prompt after sign-in")
        XCTAssertTrue(app.buttons["Connect"].firstMatch.exists, "connect contacts is one tap")

        // Share your link opens the share sheet with the link.
        app.buttons["Share"].firstMatch.tap()
        let shareSheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(shareSheet.waitForExistence(timeout: 10), "the share sheet did not open")
        let close = shareSheet.buttons["Close"]
        if close.exists { close.tap() } else { app.swipeDown(velocity: .fast) }
        shareSheet.waitToVanish()

        // Find by username → add.
        let search = app.textFields["@username or name"].waitToAppear()
        search.tap()
        search.typeText("maya")
        app.anyElement(containing: "Maya Reyes").waitToAppear(10)
        app.button(containing: "Add").tap()
        XCTAssertTrue(app.button(containing: "Added").waitForExistence(timeout: 5), "the add request did not register")

        // Start my season → Home.
        app.button(containing: "Start my season").tap()
        XCTAssertTrue(app.element("harnessProbe").waitForExistence(timeout: 15), "Start my season should land on Home")
        XCTAssertEqual(ProbeSnapshot(app.probe()).seasonName, "Album Season")
        XCTAssertFalse(app.anyElement(containing: "or don't.").exists)
        app.relaunchKeepingState()
        XCTAssertTrue(app.element("harnessProbe").waitForExistence(timeout: 20), "onboarding came back after finishing")
        XCTAssertFalse(app.anyElement(containing: "Find by username").exists)
        app.terminate()

        // Not now → Home.
        let skip = XCUIApplication.harness("peopleCard", extra: ["-FFNoAnimations"])
        skip.launch()
        skip.anyElement(containing: "or don't.").waitToAppear(20)
        skip.buttons["Not now"].firstMatch.tap()
        XCTAssertTrue(skip.element("harnessProbe").waitForExistence(timeout: 15), "Not now should land on Home")
        XCTAssertFalse(skip.anyElement(containing: "Find by username").exists, "Not now skips the invites")
        skip.relaunchKeepingState()
        XCTAssertTrue(skip.element("harnessProbe").waitForExistence(timeout: 20))
        XCTAssertFalse(skip.anyElement(containing: "or don't.").exists)
    }

    // MARK: REQ-035

    /// From a brand-new install through every onboarding step to Home,
    /// with every permission undecided: iOS never asks anything.
    @MainActor
    func testNoSystemAlertAtStartup() throws {
        let app = XCUIApplication.harness("fresh", extra: ["-FFNoAnimations"])
        for resource: XCUIProtectedResource in [.location, .contacts, .camera, .microphone, .photos, .calendar, .reminders] {
            app.resetAuthorizationStatus(for: resource)
        }
        let springboard = XCUIApplication.springboard
        func assertNoSystemAlert(_ moment: String, file: StaticString = #filePath, line: UInt = #line) {
            let alerts = springboard.alerts
            XCTAssertEqual(alerts.count, 0, "a system alert showed \(moment): \(alerts.firstMatch.label)", file: file, line: line)
        }

        app.launch()
        welcome(app).waitToAppear(20)
        assertNoSystemAlert("on the welcome")
        button(app, "Get started").tap()
        app.buttons["Skip"].waitToAppear().tap()
        answerAge(app, year: "1990")
        app.anyElement(containing: "every season kept.").waitToAppear()
        assertNoSystemAlert("on the account step")

        app.anyElement(containing: "Continue with Google").waitToAppear().tap()
        claimName(app).waitToAppear(15)
        XCTAssertTrue(waitForStatus(app, containing: "is available"), "the suggested handle settles")
        assertNoSystemAlert("on claim name")
        app.buttons["Continue"].tap()

        app.buildQuickSeasonToHome()
        assertNoSystemAlert("as Home first appears")
        // Home's first-appear work (sun, location, sync, prime card) has run.
        sleep(5)
        assertNoSystemAlert("after Home settled")
        XCTAssertTrue(app.element("harnessProbe").exists, "still on Home")
    }

    // MARK: REQ-036

    /// A reinstall with the refresh token still in the keychain: the
    /// cold launch holds "Restoring your account…" while the silent
    /// refresh is out, never the welcome, then lands on the account's home.
    @MainActor
    func testRestoringCover() throws {
        let app = XCUIApplication.harness("restoringAccount")
        app.launch()

        let cover = app.anyElement(containing: "Restoring your account…")
        XCTAssertTrue(cover.waitForExistence(timeout: 15), "no restoring cover on a cold launch with restorable credentials")
        XCTAssertFalse(welcome(app).exists, "the welcome showed with the restoring cover")
        XCTAssertFalse(button(app, "Get started").exists)

        // Until the restore resolves the welcome never flashes.
        var landed = false
        let end = Date().addingTimeInterval(40)
        while Date() < end {
            XCTAssertFalse(welcome(app).exists || button(app, "Get started").exists, "the welcome flashed during the restore")
            if app.element("harnessProbe").exists, !cover.exists { landed = true; break }
            usleep(150_000)
        }
        XCTAssertTrue(landed, "the restore never resolved to Home")
        XCTAssertFalse(cover.exists, "the restoring cover outlived the restore")
        XCTAssertEqual(ProbeSnapshot(app.probe()).seasonName, "Album Season", "the account's season came back")
    }

    // MARK: REQ-313

    @MainActor
    func testAccountStepPromiseAndLegal() throws {
        let app = XCUIApplication.harness("fresh", extra: ["-FFNoAnimations"])
        app.launch()
        welcome(app).waitToAppear(20)
        button(app, "Get started").tap()
        app.buttons["Skip"].waitToAppear().tap()
        answerAge(app, year: "1990")
        app.anyElement(containing: "every season kept.").waitToAppear()

        XCTAssertTrue(app.anyElement(containing: "Nothing you build here is public").exists, "the privacy promise")

        // Each legal link opens its document, and closing it returns here.
        for (link, heading) in [("Privacy Policy", "The short version"), ("Terms of Use", "The agreement")] {
            let anchor = app.links[link]
            XCTAssertTrue(anchor.waitForExistence(timeout: 5), "no \(link) link")
            anchor.tap()
            XCTAssertTrue(app.navigationBars[link].waitForExistence(timeout: 5), "\(link) did not open")
            XCTAssertTrue(app.anyElement(containing: heading).exists, "\(link) shows its text")
            app.navigationBars[link].buttons["Done"].tap()
            app.navigationBars[link].waitToVanish()
            XCTAssertTrue(app.anyElement(containing: "Nothing you build here is public").exists, "back on the account step")
        }
    }

    // MARK: REQ-314

    /// The cloud season answers only after 14 s. Sign-in waits its 8 s,
    /// then onboarding carries on by the handle rule with the restore
    /// banner up, which goes when the restore resolves.
    @MainActor
    func testSlowRestoreFallsThrough() throws {
        let cases: [(id: String, landing: (XCUIApplication) -> XCUIElement, name: String)] = [
            ("00000000-0000-4000-8000-0000000000d2", { self.fork($0) }, "the fork"),        // has a handle
            ("00000000-0000-4000-8000-0000000000d3", { self.claimName($0) }, "claim name"), // no handle
        ]
        for c in cases {
            let app = XCUIApplication.harness("signInSlowRestore", extra: ["-FFSignInAs", c.id, "-FFNoAnimations"])
            app.launch()
            signInFromWelcome(app)
            let signedInAt = Date()

            let landing = c.landing(app)
            XCTAssertTrue(landing.waitForExistence(timeout: 20), "a slow restore should fall through to \(c.name)")
            XCTAssertLessThan(Date().timeIntervalSince(signedInAt), 13, "the flow waited on the restore instead of falling through")

            // The restore is still out: the banner says so, over onboarding.
            let banner = app.element("cloudRestoreBanner")
            XCTAssertTrue(banner.waitForExistence(timeout: 3), "no restoring banner on \(c.name)")
            XCTAssertTrue(banner.label.contains("Restoring"), banner.label)

            // It goes when the restore resolves, and the person is where they were.
            banner.waitToVanish(25)
            XCTAssertTrue(landing.exists, "the late restore moved the person off \(c.name)")
            app.terminate()
        }
    }

    // MARK: REQ-315

    private func coverProbe(_ app: XCUIApplication) -> [String: Any] {
        let el = app.element("harnessCoverProbe").waitToAppear(10)
        guard let text = el.value as? String, let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            XCTFail("unreadable cover probe: \(String(describing: el.value))")
            return [:]
        }
        return obj
    }

    /// The saved row on the server for the signed-in person.
    private func savedProfile(_ app: XCUIApplication) -> [String: Any] {
        coverProbe(app)["serverProfile"] as? [String: Any] ?? [:]
    }

    @MainActor
    func testClaimNameSuggestionAndPhoto() throws {
        // Robin Harness, with @robin already someone else's.
        let app = XCUIApplication.harness("claimNameSuggest", extra: ["-FFNoAnimations"])
        app.launch()
        claimName(app).waitToAppear(20)

        // A suggested, available handle is waiting in the field.
        XCTAssertTrue(waitForStatus(app, containing: "@robin1 is available", timeout: 10),
                      "the suggestion should walk past the taken @robin: \(handleStatus(app).label)")
        XCTAssertEqual(handleField(app).value as? String, "robin1")
        XCTAssertTrue(app.buttons["Continue"].isEnabled)

        // Add a photo from the library. The system picker draws its grid
        // out of process, so its first photo is tapped by where it sits.
        app.buttons["Add a photo"].waitToAppear().tap()
        app.navigationBars["PUPickerUnavailableView"].waitToAppear(10)
        let loading = app.staticTexts["Loading…"]
        if loading.exists { loading.waitToVanish(30) }
        sleep(2)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.165, dy: 0.42)).tap()
        XCTAssertTrue(app.buttons["Change photo"].waitForExistence(timeout: 15), "the picked photo did not land")

        // Save: the profile carries the handle and the photo.
        app.buttons["Continue"].tap()
        fork(app).waitToAppear(20)
        let saved = savedProfile(app)
        XCTAssertEqual(saved["username"] as? String, "robin1")
        let avatar = saved["avatarUrl"] as? String ?? ""
        XCTAssertFalse(avatar.isEmpty, "the photo was not saved on the profile: \(saved)")
        app.terminate()

        // Skipping the photo is fine too: the handle saves, no photo.
        let skip = XCUIApplication.harness("claimNameSuggest", extra: ["-FFNoAnimations"])
        skip.launch()
        claimName(skip).waitToAppear(20)
        XCTAssertTrue(waitForStatus(skip, containing: "@robin1 is available", timeout: 10))
        retype(skip, "robin_nophoto")
        XCTAssertTrue(waitForStatus(skip, containing: "@robin_nophoto is available"))
        skip.buttons["Continue"].tap()
        fork(skip).waitToAppear(20)
        let plain = savedProfile(skip)
        XCTAssertEqual(plain["username"] as? String, "robin_nophoto")
        XCTAssertTrue(plain["avatarUrl"] == nil || plain["avatarUrl"] is NSNull, "no photo was chosen: \(plain)")
    }

    // MARK: REQ-319

    @MainActor
    func testFirstCheckCoachBanner() throws {
        let app = XCUIApplication.harness("tourFirstRun", extra: ["-FFNoAnimations"])
        app.launch()
        app.buildQuickSeasonToHome()

        // Home after onboarding: the coaching banner.
        XCTAssertTrue(app.coachBanner.waitForExistence(timeout: 10), "no coaching banner after onboarding")
        XCTAssertTrue(app.coachBanner.label.contains("Check your first task"), app.coachBanner.label)

        // Pin the card (the tour's "Do it for me"), then leave and come back
        // before checking anything: the coaching waits for the first check.
        app.buttons["Do it for me"].waitToAppear(12).tap()
        app.buttons["Complete Water"].waitToAppear()
        sleep(2)
        app.relaunchKeepingState()
        app.element("harnessProbe").waitToAppear(25)
        XCTAssertTrue(app.coachBanner.waitForExistence(timeout: 10), "the coaching went before the first check")

        // The first check retires it.
        app.buttons["Complete Water"].waitToAppear().tap()
        XCTAssertTrue(app.buttons["Mark Water incomplete"].waitForExistence(timeout: 5))
        app.coachBanner.waitToVanish(8)

        // For good.
        sleep(2)
        app.relaunchKeepingState()
        app.element("harnessProbe").waitToAppear(25)
        XCTAssertFalse(app.coachBanner.waitForExistence(timeout: 4), "the coaching came back after the first check")
    }
}
