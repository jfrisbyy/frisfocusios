//
//  StoriesUITests.swift
//  FrisFocusUITests
//
//  VISION §21 Stories, driven from the story row on the People page.
//  Scenarios in Harness/Scenarios+Stories.swift:
//   • storiesPost  — no story of mine; the server refuses the first one.
//   • stories      — Maya's tape of three (5 s, 5 s, a 7 s clip), Jun and
//                    Ola one each, and my story that Maya and Jun liked.
//   • storiesQuiet — the same, nobody has reacted to my story yet.
//  The camera is the -FFStubCamera still source; everything after the
//  shutter is the app's own. Server state is read off `harness.server`.
//

import XCTest

final class StoriesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    static let me = "00000000-0000-4000-8000-000000000001"
    static let maya = "00000000-0000-4000-8000-0000000000a1"
    static let jun = "00000000-0000-4000-8000-0000000000a2"
    static let ola = "00000000-0000-4000-8000-0000000000a3"
    static let myStory = "00000000-0000-4000-8000-0000000006f1"

    // MARK: Helpers

    func openPeople(_ app: XCUIApplication) {
        app.buttons["nav.friends"].firstMatch.waitToAppear(25).tap()
        app.buttons["Add a story"].firstMatch.waitToAppear(15)
    }

    func server(_ app: XCUIApplication) -> [String: Any] {
        let probe = app.descendants(matching: .any)["harness.server"].firstMatch
        guard probe.waitForExistence(timeout: 5),
              let raw = probe.value as? String,
              let obj = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any] else { return [:] }
        return obj
    }

    func strings(_ app: XCUIApplication, _ key: String) -> [String] { server(app)[key] as? [String] ?? [] }

    @discardableResult
    func waitFor(_ what: String, timeout: TimeInterval = 12, _ ok: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if ok() { return true }
            Thread.sleep(forTimeInterval: 0.3)
        }
        if ok() { return true }
        XCTFail("timed out waiting for \(what)")
        return false
    }

    var progress: (XCUIApplication) -> XCUIElement = { $0.descendants(matching: .any)["story.progress"].firstMatch }

    func progressValue(_ app: XCUIApplication) -> String {
        let p = progress(app)
        return p.exists ? (p.value as? String ?? "") : "closed"
    }

    func tapZone(_ app: XCUIApplication, right: Bool) {
        app.coordinate(withNormalizedOffset: CGVector(dx: right ? 0.85 : 0.12, dy: 0.5)).tap()
    }

    func openStory(_ app: XCUIApplication, _ label: String) {
        app.buttons[label].firstMatch.waitToAppear(15).tap()
        progress(app).waitToAppear(10)
    }

    func closeStory(_ app: XCUIApplication) {
        let close = app.buttons["Close story"].firstMatch
        if close.exists { close.tap() }
        close.waitToVanish()
    }

    func relaunch(_ app: XCUIApplication, scenario: String, as who: String) {
        app.terminate()
        app.launchArguments = ["-FFHarness", "-FFScenario", scenario, "-FFNoAnimations", "-FFActAs", who]
        app.launch()
    }

    // MARK: REQ-227

    @MainActor
    func testPostAndRetry() throws {
        let app = XCUIApplication.harness("storiesPost", extra: ["-FFNoAnimations", "-FFStubCamera"])
        app.launch()
        openPeople(app)

        // No story yet: "Your story" opens the camera.
        let yours = app.buttons["Add to your story"].firstMatch.waitToAppear()
        XCTAssertTrue(app.staticTexts["Your story"].exists)
        yours.tap()
        let shutter = app.descendants(matching: .any)["Tap to photograph, hold to record"].firstMatch
        shutter.waitToAppear(10).tap()
        app.buttons["Share"].firstMatch.waitToAppear(10).tap()
        app.buttons["Share"].firstMatch.waitToVanish(20)
        let closeCapture = app.buttons["Close capture"].firstMatch
        if closeCapture.waitForExistence(timeout: 3) { closeCapture.tap() }

        // The server refused it: the bubble says so, and nothing landed.
        app.staticTexts["Didn't send"].waitToAppear(15)
        XCTAssertFalse(strings(app, "storyPosts").contains { $0.contains("|\(Self.me)|") }, "no story reached the server yet")

        // A tap retries, and this time it lands.
        app.buttons["Your story didn't send. Retry upload."].firstMatch.tap()
        app.staticTexts["Didn't send"].waitToVanish(15)
        XCTAssertTrue(app.staticTexts["Your story"].exists)
        waitFor("my story on the server") { self.strings(app, "storyPosts").contains { $0.contains("|\(Self.me)|") } }
        XCTAssertEqual(strings(app, "storyPosts").filter { $0.contains("|\(Self.me)|") }.count, 1, "sent once, not twice")

        // With a story, "Your story" plays it.
        app.buttons["View your story"].firstMatch.waitToAppear().tap()
        progress(app).waitToAppear(10)
        XCTAssertTrue(progressValue(app).hasPrefix("1 of 1"), progressValue(app))
        XCTAssertTrue(app.buttons["Delete this post"].exists, "it is my own tape")
        XCTAssertFalse(app.buttons["Close capture"].exists, "it played rather than opening the camera")
        closeStory(app)

        // "+" always captures.
        app.buttons["Add a story"].firstMatch.tap()
        app.descendants(matching: .any)["Tap to photograph, hold to record"].firstMatch.waitToAppear(10)
    }

    // MARK: REQ-229

    @MainActor
    func testPlayerControls() throws {
        let app = XCUIApplication.harness("stories", extra: ["-FFNoAnimations"])
        app.launch()
        openPeople(app)
        openStory(app, "Maya Reyes, new story")
        XCTAssertEqual(progressValue(app), "1 of 3", "three segments, the first playing")
        XCTAssertTrue(app.anyElement(containing: "Maya one").exists)

        // Hold to pause: six seconds held is longer than a photo lasts.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 6)
        XCTAssertEqual(progressValue(app), "1 of 3", "holding paused the tape")

        // Tap zones: right goes forward, left goes back.
        tapZone(app, right: true)
        waitFor("the second segment") { self.progressValue(app) == "2 of 3" }
        XCTAssertTrue(app.anyElement(containing: "Maya two").exists)
        tapZone(app, right: false)
        waitFor("back to the first") { self.progressValue(app) == "1 of 3" }

        // A photo lasts five seconds.
        var start = Date()
        waitFor("the photo to run out", timeout: 10) { self.progressValue(app) == "2 of 3" }
        let photo = Date().timeIntervalSince(start)
        XCTAssertGreaterThan(photo, 3.5, "a photo stays about 5 s (\(photo))")
        XCTAssertLessThan(photo, 7.5, "a photo stays about 5 s (\(photo))")

        // A clip plays through its own length (7 s), longer than a photo.
        tapZone(app, right: true)
        waitFor("the clip") { self.progressValue(app) == "3 of 3" }
        XCTAssertTrue(app.anyElement(containing: "Maya clip").exists)
        start = Date()
        waitFor("the clip to finish", timeout: 14) { self.progressValue(app) != "3 of 3" }
        let clip = Date().timeIntervalSince(start)
        XCTAssertGreaterThan(clip, 5.5, "the clip played past a photo's 5 s (\(clip))")
        XCTAssertLessThan(clip, 10, "the clip ended after its 7 s (\(clip))")
        // Maya's tape ended and the feed carried on into the next friend's.
        waitFor("the next tape") { self.progressValue(app) == "1 of 1" }

        // Swipe down dismisses.
        app.swipeDown(velocity: .fast)
        app.buttons["Close story"].firstMatch.waitToVanish()
        XCTAssertFalse(progress(app).exists)
        app.buttons["Add a story"].firstMatch.waitToAppear()
    }

    // MARK: REQ-230

    @MainActor
    func testActions() throws {
        let app = XCUIApplication.harness("stories", extra: ["-FFNoAnimations"])
        app.launch()
        openPeople(app)

        // Hide: Jun's only story leaves; his bubble loses its ring.
        openStory(app, "Jun Park, new story")
        app.buttons["More options"].firstMatch.tap()
        app.buttons["Hide this story"].waitToAppear().tap()
        app.buttons["Close story"].firstMatch.waitToVanish()
        XCTAssertTrue(app.buttons["Jun Park"].firstMatch.waitForExistence(timeout: 5), "Jun's story is hidden")
        XCTAssertFalse(app.buttons["Jun Park, new story"].exists)
        XCTAssertFalse(app.buttons["Jun Park, story watched"].exists)

        // Mute: Ola's stories leave the feed; the mute is on the server.
        openStory(app, "Ola Bello, new story")
        app.buttons["More options"].firstMatch.tap()
        app.buttons["Mute Ola Bello"].waitToAppear().tap()
        app.buttons["Mute"].firstMatch.waitToAppear().tap()
        app.buttons["Close story"].firstMatch.waitToVanish()
        waitFor("Ola muted on the server") { self.strings(app, "muted") == [Self.ola] }
        XCTAssertTrue(app.buttons["Ola Bello"].firstMatch.waitForExistence(timeout: 5), "Ola's ring is gone")
        XCTAssertFalse(app.buttons["Ola Bello, new story"].exists)
        XCTAssertTrue(strings(app, "friends").contains(Self.ola), "still friends")

        // Report: Maya's story is reported with its reason.
        openStory(app, "Maya Reyes, new story")
        app.buttons["More options"].firstMatch.tap()
        app.buttons["Report this story"].waitToAppear().tap()
        app.buttons["Spam"].waitToAppear().tap()
        app.buttons["Submit report"].tap()
        app.buttons["Submit report"].waitToVanish()

        // Block, from the same tape: Maya is gone, from the row and from my friends.
        progress(app).waitToAppear(10)
        app.buttons["More options"].firstMatch.waitToAppear().tap()
        app.buttons["Block Maya Reyes"].waitToAppear().tap()
        app.buttons["Block"].firstMatch.waitToAppear().tap()
        app.buttons["Close story"].firstMatch.waitToVanish(15)
        waitFor("the report on the server") {
            self.strings(app, "reportRows").contains { row in
                row.hasPrefix("\(Self.maya)|") && row.lowercased().contains("|00000000-0000-4000-8000-0000000006a") && row.contains("|open|Spam|")
            }
        }
        waitFor("Maya blocked") { self.strings(app, "blocked") == [Self.maya] && !self.strings(app, "friends").contains(Self.maya) }
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maya Reyes'")).firstMatch.waitForNonExistence(timeout: 10),
                      "Maya's bubble left the row")

        // My own story: delete removes it from the server.
        XCTAssertTrue(strings(app, "storyPosts").contains { $0.hasPrefix(Self.myStory) })
        app.buttons["View your story"].firstMatch.waitToAppear().tap()
        app.buttons["Delete this post"].waitToAppear().tap()
        XCTAssertTrue(app.anyElement(containing: "Friends won't see it anymore").waitForExistence(timeout: 5))
        app.buttons["Delete"].firstMatch.tap()
        app.buttons["Close story"].firstMatch.waitToVanish()
        waitFor("my story gone from the server") { !self.strings(app, "storyPosts").contains { $0.hasPrefix(Self.myStory) } }
        app.buttons["Add to your story"].firstMatch.waitToAppear()

        // …so a friend doesn't see it: on Jun's phone I have no story.
        relaunch(app, scenario: "stories", as: Self.jun)
        openPeople(app)
        XCTAssertTrue(app.buttons["Robin Harness"].firstMatch.waitForExistence(timeout: 15), "Jun sees me without a story")
        XCTAssertFalse(app.buttons["Robin Harness, new story"].exists)
    }

    // MARK: REQ-232

    @MainActor
    func testNoLikeCount() throws {
        let app = XCUIApplication.harness("stories", extra: ["-FFNoAnimations"])
        app.launch()
        openPeople(app)
        app.buttons["View your story"].firstMatch.waitToAppear(15).tap()
        progress(app).waitToAppear(10)

        let likers = app.descendants(matching: .any)["story.likers"].firstMatch.waitToAppear(10)
        XCTAssertEqual(likers.label, "Liked by Maya Reyes and Jun Park", "the likers' faces show")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'See who viewed this story'")).firstMatch.exists)
        let bareNumbers = app.staticTexts.matching(NSPredicate(format: "label MATCHES '^[0-9]+$'"))
        XCTAssertEqual(bareNumbers.count, 0, "no bare number in the footer: \(bareNumbers.allElementsBoundByIndex.map(\.label))")
        XCTAssertFalse(app.staticTexts["2"].exists, "two likes never read as '2'")
    }

    // MARK: REQ-364

    @MainActor
    func testLikeAndComment() throws {
        // Jun's phone: my story, liked and commented on from the player.
        let app = XCUIApplication.harness("storiesQuiet", extra: ["-FFNoAnimations", "-FFActAs", Self.jun])
        app.launch()
        openPeople(app)
        openStory(app, "Robin Harness, new story")
        app.buttons["Like"].firstMatch.waitToAppear().tap()
        app.buttons["Unlike"].firstMatch.waitToAppear()
        app.buttons["Comments"].firstMatch.tap()
        let field = app.descendants(matching: .any)["comments.field"].firstMatch.waitToAppear()
        field.tap()
        field.typeText("So good")
        app.buttons["Post comment"].tap()
        app.buttons["Your comment: So good"].firstMatch.waitToAppear()

        // No reply and no edit, even on your own comment.
        XCTAssertFalse(app.buttons["Reply"].exists)
        app.buttons["Options for your comment"].firstMatch.tap()
        app.buttons["Delete comment"].waitToAppear()
        XCTAssertFalse(app.buttons["Edit"].exists)
        XCTAssertFalse(app.buttons["Edit comment"].exists)
        XCTAssertFalse(app.buttons["Reply"].exists)

        // Back to the People page, where the server probe lives.
        app.buttons["Delete comment"].firstMatch.waitToAppear()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        app.buttons["Delete comment"].firstMatch.waitToVanish()
        let field2 = app.descendants(matching: .any)["comments.field"].firstMatch
        var swipes = 0
        while field2.exists && swipes < 4 {
            app.swipeDown(velocity: .fast)
            Thread.sleep(forTimeInterval: 0.8)
            swipes += 1
        }
        field2.waitToVanish()
        closeStory(app)

        let post = Self.myStory
        waitFor("the like and the comment on the server") {
            self.strings(app, "storyLikes").contains("\(post)|\(Self.jun)")
                && self.strings(app, "storyComments").contains("\(post)|\(Self.jun)|So good")
        }

        // My phone: I see who liked it and what they said.
        relaunch(app, scenario: "storiesQuiet", as: Self.me)
        openPeople(app)
        app.buttons["View your story"].firstMatch.waitToAppear(15).tap()
        progress(app).waitToAppear(10)
        let likers = app.descendants(matching: .any)["story.likers"].firstMatch.waitToAppear(10)
        XCTAssertEqual(likers.label, "Liked by Jun Park")
        app.buttons["Comments"].firstMatch.tap()
        app.buttons["Jun Park, tap to open profile. So good"].firstMatch.waitToAppear(10)
        XCTAssertFalse(app.buttons["Reply"].exists, "comments cannot be replied to")
        app.buttons["Options for Jun Park's comment"].firstMatch.tap()
        app.buttons["Report comment"].waitToAppear()
        XCTAssertTrue(app.buttons["Remove comment"].exists, "on my post I can remove it")
        XCTAssertFalse(app.buttons["Edit"].exists)
        XCTAssertFalse(app.buttons["Edit comment"].exists)
        XCTAssertFalse(app.buttons["Reply"].exists)
    }
}
