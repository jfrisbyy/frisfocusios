//
//  TappableProfileUITests.swift
//  FrisFocusUITests
//
//  VISION §24 Every person is tappable: a person's photo or name opens
//  their profile over whatever you were doing, and closing it returns
//  you exactly there. Scenarios: `stories`, `social`, `circleWitness`,
//  `pacts`, `proofs` plus the ones in Harness/Scenarios+Tappable.swift.
//

import XCTest

final class TappableProfileUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    static let me = "00000000-0000-4000-8000-000000000001"

    // MARK: Helpers

    private var progress: (XCUIApplication) -> XCUIElement = { $0.descendants(matching: .any)["story.progress"].firstMatch }

    private func launch(_ scenario: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication.harness(scenario, extra: ["-FFNoAnimations"] + extra)
        app.launch()
        return app
    }

    private func openPeople(_ app: XCUIApplication) {
        app.buttons["nav.friends"].firstMatch.waitToAppear(25).tap()
        app.buttons["Add a story"].firstMatch.waitToAppear(15)
    }

    /// A friend's hub is open when its back control is on screen.
    private func waitForHub(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let back = app.buttons["Back to Friends"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10),
                      "the friend's profile opened",
                      file: file, line: line)
    }

    private func closeHub(_ app: XCUIApplication) {
        app.buttons["Back to Friends"].firstMatch.tap()
        app.buttons["Back to Friends"].firstMatch.waitToVanish()
    }

    private func waitForMyProfile(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.descendants(matching: .any)["myProfile.page"].firstMatch.waitForExistence(timeout: 10),
                      "my profile opened", file: file, line: line)
    }

    private func closeMyProfile(_ app: XCUIApplication) {
        app.buttons["Close your profile"].firstMatch.tap()
        app.buttons["Close your profile"].firstMatch.waitToVanish()
    }

    private func reveal(_ app: XCUIApplication, _ element: XCUIElement, maxSwipes: Int = 10) {
        var n = 0
        while !(element.exists && element.isHittable) && n < maxSwipes { app.swipeUp(); n += 1 }
    }

    private func button(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func openFromFriends(_ app: XCUIApplication, _ name: String) {
        app.buttons["nav.friends"].waitToAppear(25).tap()
        let card = button(app, containing: name)
        reveal(app, card)
        card.waitToAppear(15).tap()
        app.buttons["Back to Circles"].firstMatch.waitToAppear(15)
    }

    // MARK: REQ-250

    /// My story's "Seen by" list: each viewer opens; closing returns to the list.
    @MainActor
    func testSeenBy() throws {
        let app = launch("stories")
        openPeople(app)
        app.buttons["View your story"].firstMatch.waitToAppear(15).tap()
        progress(app).waitToAppear(10)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'See who viewed this story'")).firstMatch
            .waitToAppear(10).tap()
        let maya = app.buttons["Open Maya Reyes's profile"].firstMatch.waitToAppear(10)
        XCTAssertTrue(app.buttons["Open Jun Park's profile"].exists)
        maya.tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(app.buttons["Open Maya Reyes's profile"].firstMatch.waitForExistence(timeout: 8),
                      "closing returns to the same Seen by list")
        XCTAssertTrue(app.staticTexts["Seen by 3"].exists)
    }

    /// Comments on my story: the commenter's photo and name open them.
    @MainActor
    func testComments() throws {
        let app = launch("stories")
        openPeople(app)
        app.buttons["View your story"].firstMatch.waitToAppear(15).tap()
        progress(app).waitToAppear(10)
        app.buttons["Comments"].firstMatch.waitToAppear(10).tap()
        let row = app.buttons["Ola Bello, tap to open profile. That light!"].firstMatch.waitToAppear(10)
        row.tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(app.buttons["Ola Bello, tap to open profile. That light!"].firstMatch.waitForExistence(timeout: 8),
                      "closing returns to the same comments")
    }

    // MARK: REQ-251

    /// "The circle today" rows (parallel) and the witness "In the room" rows.
    @MainActor
    func testCircleMemberRows() throws {
        let app = launch("social")
        openFromFriends(app, "Morning Pages")
        let today = app.staticTexts["The circle today"]
        reveal(app, today)
        let maya = button(app, containing: "Maya Reyes, 0 of 2")
        reveal(app, maya)
        maya.waitToAppear().tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(app.staticTexts["The circle today"].waitForExistence(timeout: 8), "back in the same circle")

        // My own row opens My profile.
        let mine = button(app, containing: "You, ")
        reveal(app, mine)
        mine.waitToAppear().tap()
        waitForMyProfile(app)
        closeMyProfile(app)
        app.staticTexts["The circle today"].waitToAppear(8)
        app.terminate()

        let witness = launch("circleWitness")
        openFromFriends(witness, "Quiet Room")
        witness.staticTexts["In the room"].waitToAppear(10)
        let jun = button(witness, containing: "Jun Park")
        reveal(witness, jun)
        jun.waitToAppear().tap()
        waitForHub(witness)
        closeHub(witness)
        XCTAssertTrue(witness.staticTexts["In the room"].waitForExistence(timeout: 8), "back in the same room")
    }

    // MARK: REQ-253

    /// A friend's story header opens the author; closing resumes the story.
    @MainActor
    func testStoryHeader() throws {
        let app = launch("stories")
        openPeople(app)
        app.buttons["Maya Reyes, new story"].firstMatch.waitToAppear(15).tap()
        progress(app).waitToAppear(10)
        app.buttons["Open Maya Reyes's profile"].firstMatch.waitToAppear(8).tap()
        waitForHub(app)
        closeHub(app)
        progress(app).waitToAppear(8)
        XCTAssertTrue(app.buttons["Open Maya Reyes's profile"].firstMatch.exists, "back in Maya's story")
        app.terminate()

        // A circle clip: the header's photo and name open its author.
        let clip = launch("tappableCrowdClip")
        clip.buttons["nav.friends"].firstMatch.waitToAppear(25).tap()
        let badge = button(clip, containing: "New story")
        reveal(clip, badge)
        badge.waitToAppear(15).tap()
        progress(clip).waitToAppear(10)
        clip.buttons["Open Maya Reyes's profile"].firstMatch.waitToAppear(8).tap()
        waitForHub(clip)
        closeHub(clip)
        progress(clip).waitToAppear(8)
        XCTAssertTrue(clip.buttons["Open Maya Reyes's profile"].firstMatch.exists, "back in the circle clip")
    }

    // MARK: REQ-256

    /// Pact detail: the partner's disc opens their profile, mine opens My profile.
    @MainActor
    func testPactDetail() throws {
        let app = launch("pacts")
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.tile.friends"].waitToAppear().tap()
        app.navigationBars["Friends"].waitToAppear(10)
        app.buttons["friends.pacts"].waitToAppear().tap()
        app.buttons["Pact: Morning run"].waitToAppear(10).tap()
        let partner = app.buttons["Open Jun Park's profile"].firstMatch.waitToAppear(10)
        partner.tap()
        waitForHub(app)
        closeHub(app)
        let you = app.buttons["Open your profile"].firstMatch.waitToAppear(8)
        you.tap()
        waitForMyProfile(app)
        closeMyProfile(app)
        XCTAssertTrue(app.buttons["Open Jun Park's profile"].firstMatch.waitForExistence(timeout: 8), "back in the pact")
    }

    // MARK: REQ-252

    /// Circle cards on the Friends page, the circle's own header, the synced
    /// circles list, and pact cards (Friends page and Pacts list): a visible
    /// photo opens that person.
    @MainActor
    func testAvatarStacks() throws {
        let app = launch("tappableCrowd")
        app.buttons["nav.friends"].firstMatch.waitToAppear(25).tap()
        let card = button(app, containing: "Morning Pages")
        reveal(app, card)
        card.waitToAppear(15)
        let onCard = app.buttons["Open Maya Reyes's profile"].firstMatch
        reveal(app, onCard)
        onCard.waitToAppear(10).tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(card.waitForExistence(timeout: 8), "back on the Friends page")

        // The circle's own header.
        card.tap()
        app.buttons["Back to Circles"].firstMatch.waitToAppear(15)
        app.buttons["Open Maya Reyes's profile"].firstMatch.waitToAppear(10).tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(app.buttons["Back to Circles"].firstMatch.waitForExistence(timeout: 8), "back in the circle")
        app.terminate()

        // Profile > Circles: the synced list.
        let list = launch("tappableCrowd")
        list.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        list.buttons["quickcard.account"].waitToAppear().tap()
        let row = button(list, containing: "Shared goals you run with friends")
        reveal(list, row)
        row.waitToAppear(10).tap()
        list.navigationBars["Circles"].waitToAppear(10)
        list.buttons["Open Maya Reyes's profile"].firstMatch.waitToAppear(10).tap()
        waitForHub(list)
        closeHub(list)
        XCTAssertTrue(list.navigationBars["Circles"].waitForExistence(timeout: 8), "back on the circles list")
        list.terminate()

        // Pact cards: the Friends page, then the Pacts list.
        let pacts = launch("pacts")
        pacts.buttons["nav.friends"].firstMatch.waitToAppear(25).tap()
        let pactCard = pacts.buttons["Pact: Morning run"].firstMatch
        reveal(pacts, pactCard)
        pactCard.waitToAppear(10)
        let onPact = pacts.buttons["Open Jun Park's profile"].firstMatch
        reveal(pacts, onPact)
        onPact.waitToAppear(10).tap()
        waitForHub(pacts)
        closeHub(pacts)
        XCTAssertTrue(pactCard.waitForExistence(timeout: 8), "back on the Friends page")
        pacts.terminate()

        let pactList = launch("pacts")
        pactList.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        pactList.buttons["quickcard.tile.friends"].waitToAppear().tap()
        pactList.navigationBars["Friends"].waitToAppear(10)
        pactList.buttons["friends.pacts"].waitToAppear().tap()
        pactList.buttons["Pact: Morning run"].waitToAppear(10)
        pactList.buttons["Open Jun Park's profile"].firstMatch.waitToAppear(8).tap()
        waitForHub(pactList)
        // (The Pacts list's own way out is labelled the same, so wait on the card.)
        pactList.buttons["Back to Friends"].firstMatch.tap()
        XCTAssertTrue(pactList.buttons["Pact: Morning run"].waitForExistence(timeout: 8), "back in the Pacts list")
        // The rest of the card still opens the pact.
        pactList.buttons["Pact: Morning run"].tap()
        XCTAssertTrue(pactList.buttons["Open your profile"].firstMatch.waitForExistence(timeout: 8), "the pact opened")
    }

    /// "+2" opens a members list where everyone, you included, is tappable.
    @MainActor
    func testPlusNMemberList() throws {
        let app = launch("tappableCrowd")
        app.buttons["nav.friends"].firstMatch.waitToAppear(25).tap()
        let card = button(app, containing: "Morning Pages")
        reveal(app, card)
        card.waitToAppear(15)
        let more = app.buttons["2 more members"].firstMatch
        reveal(app, more)
        more.waitToAppear(10).tap()
        XCTAssertTrue(app.staticTexts["MEMBERS"].waitForExistence(timeout: 8),
                      "the members list opened")
        app.buttons["Open Maya Reyes's profile"].firstMatch.waitToAppear(8)
        app.swipeUp()  // the sheet opens half-height; pull it up to see everyone
        for name in ["Maya Reyes", "Jun Park", "Ola Bello", "Rae Lin", "Tove Aldous"] {
            XCTAssertTrue(app.buttons["Open \(name)'s profile"].firstMatch.waitForExistence(timeout: 8),
                          "\(name) is in the list and opens")
        }
        XCTAssertTrue(app.buttons["You"].firstMatch.exists, "so am I")
        app.buttons["Open Tove Aldous's profile"].firstMatch.tap()
        waitForHub(app)
        XCTAssertTrue(app.staticTexts["Tove Aldous"].firstMatch.waitForExistence(timeout: 8), "it is Tove's profile")
        closeHub(app)
        XCTAssertTrue(card.waitForExistence(timeout: 8), "back on the Friends page")
        app.terminate()

        // The same list from the circle's own header.
        let room = launch("tappableCrowd")
        openFromFriends(room, "Morning Pages")
        room.buttons["Show all 6 members"].firstMatch.waitToAppear(10).tap()
        room.buttons["Open Maya Reyes's profile"].firstMatch.waitToAppear(8)
        room.swipeUp()
        room.buttons["Open Rae Lin's profile"].firstMatch.waitToAppear(8).tap()
        waitForHub(room)
        XCTAssertTrue(room.staticTexts["Rae Lin"].firstMatch.waitForExistence(timeout: 8), "it is Rae's profile")
        closeHub(room)
        XCTAssertTrue(room.buttons["Back to Circles"].firstMatch.waitForExistence(timeout: 8), "back in the circle")
    }

    // MARK: REQ-254

    private func openProofsInbox(_ app: XCUIApplication) {
        app.buttons["Profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.account"].waitToAppear().tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Proofs'")).firstMatch
        row.waitToAppear()
        if !row.isHittable { app.swipeUp() }
        row.tap()
        app.staticTexts["PRIVATELY SHARED"].waitToAppear()
    }

    /// The thread's header, then the proof player's header, open the person;
    /// closing the profile returns to where it was opened.
    @MainActor
    func testThreadAndPlayerHeaders() throws {
        let app = launch("proofs", extra: ["-FFStubCamera"])
        openProofsInbox(app)
        app.buttons["Conversation with Maya Reyes"].firstMatch.waitToAppear(15).tap()
        let pill = app.buttons["Maya Reyes sent a proof. Tap to view."].firstMatch.waitToAppear(10)

        // Thread header.
        app.buttons["Open Maya Reyes's profile"].firstMatch.waitToAppear(8).tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(pill.waitForExistence(timeout: 8), "back in the thread")

        // Player header: the profile opens over the playing proof.
        pill.tap()
        app.descendants(matching: .any)["proof.progress"].firstMatch.waitToAppear(15)
        app.buttons["Open Maya Reyes's profile"].firstMatch.waitToAppear(8).tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(app.descendants(matching: .any)["proof.progress"].firstMatch.waitForExistence(timeout: 8),
                      "closing returns to the same proof")
    }

    // MARK: REQ-255

    /// An inbox row: the photo opens the profile, the rest opens the thread.
    @MainActor
    func testInboxPhotoTarget() throws {
        let app = launch("proofs", extra: ["-FFStubCamera"])
        openProofsInbox(app)
        let row = app.buttons["Conversation with Maya Reyes"].firstMatch.waitToAppear(15)

        let photo = app.buttons["Open Maya Reyes's profile"].firstMatch.waitToAppear(8)
        photo.tap()
        waitForHub(app)
        XCTAssertFalse(app.buttons["Maya Reyes sent a proof. Tap to view."].exists, "the photo did not open the thread")
        closeHub(app)
        XCTAssertTrue(row.waitForExistence(timeout: 8), "back in the inbox")

        row.tap()
        XCTAssertTrue(app.buttons["Maya Reyes sent a proof. Tap to view."].firstMatch.waitForExistence(timeout: 10),
                      "the rest of the row opened the thread")
        XCTAssertFalse(app.buttons["Back to Friends"].exists, "and not the profile")
    }
}
