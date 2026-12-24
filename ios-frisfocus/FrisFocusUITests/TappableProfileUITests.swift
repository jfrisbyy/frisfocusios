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

    // MARK: Part 2 helpers

    private func openFriendsPage(_ app: XCUIApplication) {
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.tile.friends"].waitToAppear().tap()
        app.navigationBars["Friends"].waitToAppear(10)
    }

    private func openProfileButton(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons["Open \(name)'s profile"].firstMatch
    }

    /// The button with `label` that can actually be tapped: views behind a
    /// full-screen cover or a sheet still answer queries, so `firstMatch`
    /// can land on one the person cannot reach.
    private func onScreen(_ app: XCUIApplication, _ label: String, nth: Int = 0, timeout: TimeInterval = 10,
                          file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let query = app.buttons.matching(NSPredicate(format: "label == %@", label))
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let hittable = (0..<query.count).map { query.element(boundBy: $0) }.filter { $0.exists && $0.isHittable }
            if hittable.count > nth { return hittable[nth] }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        let seen = (0..<query.count).map { i -> String in
            let e = query.element(boundBy: i)
            return "\(e.frame.integral) hittable=\(e.isHittable)"
        }
        XCTFail("no tappable \"\(label)\" on screen; matches: \(seen)", file: file, line: line)
        return query.firstMatch
    }

    private func limitedPage(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["limitedProfile.page"].firstMatch
    }

    private func waitForLimited(_ app: XCUIApplication, name: String, handle: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(limitedPage(app).waitForExistence(timeout: 10), "a limited profile opened", file: file, line: line)
        XCTAssertTrue(app.staticTexts["limitedProfile.name"].exists, file: file, line: line)
        XCTAssertEqual(app.staticTexts["limitedProfile.name"].label, name, file: file, line: line)
        XCTAssertEqual(app.staticTexts["limitedProfile.handle"].label, handle, file: file, line: line)
    }

    private func closeLimited(_ app: XCUIApplication) {
        app.buttons["limitedProfile.close"].firstMatch.tap()
        limitedPage(app).waitToVanish()
    }

    /// The quiet-notes prime can sit over Home once a cheer has landed; answer
    /// it so it can't interrupt what the test opens next.
    private func answerPrime(_ app: XCUIApplication) {
        let noThanks = app.buttons["No thanks"].firstMatch
        if noThanks.waitForExistence(timeout: 6) { noThanks.tap() }
    }

    // MARK: REQ-257

    /// Friends rows (friend, request, sent) and the mutual-friends list: the
    /// person opens, and the row's own actions still work.
    @MainActor
    func testFriendsAndMutuals() throws {
        let app = launch("friends")
        openFriendsPage(app)

        // A friend row opens their hub; closing returns to the list.
        let maya = openProfileButton(app, "Maya Reyes")
        reveal(app, maya)
        maya.waitToAppear(15).tap()
        waitForHub(app)

        // The hub's mutual friends: the list opens, and each is tappable.
        let mutuals = app.buttons.matching(NSPredicate(format: "label CONTAINS 'mutual friends'")).firstMatch
        reveal(app, mutuals)
        mutuals.waitToAppear(15).tap()
        app.navigationBars["In common with Maya Reyes"].waitToAppear(10)
        openProfileButton(app, "Jun Park").waitToAppear(10).tap()
        waitForHub(app)
        XCTAssertTrue(app.staticTexts["Jun Park"].firstMatch.waitForExistence(timeout: 8), "it is Jun's profile")
        app.buttons["Back to Friends"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["In common with Maya Reyes"].waitForExistence(timeout: 8),
                      "closing returns to the same mutual list")
        app.navigationBars["In common with Maya Reyes"].buttons["Done"].tap()
        closeHub(app)
        XCTAssertTrue(app.navigationBars["Friends"].waitForExistence(timeout: 8), "back on the Friends list")

        // A request: the person opens a limited profile; Accept still accepts.
        let pia = openProfileButton(app, "Pia Moreno")
        reveal(app, pia)
        pia.waitToAppear(10).tap()
        waitForLimited(app, name: "Pia Moreno", handle: "@pia")
        XCTAssertTrue(app.buttons["Accept"].firstMatch.exists || app.buttons["Accept Pia Moreno"].exists,
                      "she asked me, so the profile offers Accept")
        closeLimited(app)
        let accept = app.buttons["Accept Pia Moreno"]
        reveal(app, accept)
        accept.waitToAppear(10).tap()
        accept.waitToVanish(10)
        let piaNow = openProfileButton(app, "Pia Moreno")
        reveal(app, piaNow)
        XCTAssertTrue(piaNow.waitForExistence(timeout: 8), "Pia is on the list as a friend")

        // A request I sent: the person opens; Cancel still cancels.
        let quinn = openProfileButton(app, "Quinn Hale")
        reveal(app, quinn)
        quinn.waitToAppear(10).tap()
        waitForLimited(app, name: "Quinn Hale", handle: "@quinn")
        XCTAssertTrue(app.buttons["Request sent"].firstMatch.exists, "my request is out")
        closeLimited(app)
        let cancel = app.buttons["Cancel the request to Quinn Hale"]
        reveal(app, cancel)
        cancel.waitToAppear(10).tap()
        cancel.waitToVanish(10)
    }

    private func openMorningPages(_ scenario: String, extra: [String] = []) -> XCUIApplication {
        let app = launch(scenario, extra: extra + ["-FFPushTap", "route=circle&circleId=00000000-0000-4000-8000-0000000000c1"])
        XCTAssertTrue(app.anyElement(containing: "Morning Pages").waitForExistence(timeout: 25), "the circle opens")
        return app
    }

    /// Event RSVP and here-now avatars, and the circle's join-request rows.
    @MainActor
    func testEventsAndJoinRequests() throws {
        let app = openMorningPages("events")
        let row = app.anyElement(containing: "Sunrise run")
        reveal(app, row)
        row.waitToAppear(15).tap()
        let going = app.buttons["rsvp.going"].waitToAppear(10)

        // Maya is going: her photo opens her profile over the event.
        onScreen(app, "Open Maya Reyes's profile").tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(going.waitForExistence(timeout: 8), "back on the event")

        // My own answer shows me, and my photo is My profile.
        going.tap()
        XCTAssertTrue(going.waitForValue("2"), "I'm going too")
        onScreen(app, "Open your profile").tap()
        waitForMyProfile(app)
        closeMyProfile(app)
        XCTAssertTrue(going.waitForExistence(timeout: 8), "back on the event")

        // Checking in early puts me in "Here now"; that avatar opens too.
        let checkIn = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Check in early'")).firstMatch
        checkIn.waitToAppear(10).tap()
        XCTAssertTrue(app.staticTexts["Here now"].waitForExistence(timeout: 10), "the here-now row")
        _ = onScreen(app, "Open your profile", nth: 1)   // the going row and the here-now row
        onScreen(app, "Open your profile", nth: 1).tap()
        waitForMyProfile(app)
        closeMyProfile(app)
        app.terminate()

        // Join requests: Jun's photo opens Jun; Approve still approves.
        let asks = openMorningPages("circleRequests")
        let approve = asks.buttons["Approve Jun Park"]
        reveal(asks, approve)
        XCTAssertTrue(approve.exists, "the queue shows Jun")
        let junPhoto = asks.buttons.matching(identifier: "joinRequest.open.Jun Park").firstMatch
        junPhoto.waitToAppear(8).tap()
        waitForHub(asks)
        closeHub(asks)
        reveal(asks, approve)
        XCTAssertTrue(approve.waitForExistence(timeout: 8), "back at the queue")
        approve.tap()
        approve.waitToVanish(10)
    }

    // MARK: REQ-258

    /// A circle member who isn't a friend opens a limited profile: name,
    /// @handle, the circles in common and Add friend.
    @MainActor
    func testLimitedProfile() throws {
        let app = launch("tappableStranger")
        openFromFriends(app, "Morning Pages")

        // The circle's members list (+N) reaches her.
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show all'")).firstMatch
        more.waitToAppear(10).tap()
        app.staticTexts["MEMBERS"].waitToAppear(8)
        app.swipeUp()   // the sheet opens half-height; pull it up to see everyone
        onScreen(app, "Open Wren Ashby's profile").tap()
        waitForLimited(app, name: "Wren Ashby", handle: "@wren")
        XCTAssertTrue(app.staticTexts["Circle in common: Morning Pages"].exists
                      || app.anyElement(containing: "Circle in common: Morning Pages").exists,
                      "the circle we share")
        XCTAssertFalse(app.buttons["Back to Friends"].exists, "a limited profile is not a friend's hub")

        // Add friend sends a request, and the profile says so.
        let add = app.buttons["limitedProfile.add"].firstMatch.waitToAppear(8)
        add.tap()
        XCTAssertTrue(app.buttons["Request sent"].firstMatch.waitForExistence(timeout: 10), "the request went out")
        XCTAssertFalse(app.buttons["limitedProfile.add"].exists, "no second Add")
        closeLimited(app)

        // Closing returns to the circle; her row there opens the same profile.
        XCTAssertTrue(app.buttons["Back to Circles"].firstMatch.waitForExistence(timeout: 8), "back in the circle")
        let row = button(app, containing: "Wren Ashby, ")
        reveal(app, row)
        row.waitToAppear(10).tap()
        waitForLimited(app, name: "Wren Ashby", handle: "@wren")
        XCTAssertTrue(app.buttons["Request sent"].firstMatch.exists, "still pending")
        closeLimited(app)
    }

    // MARK: REQ-259

    /// Surfaces that show me: my own initial (never a hard-coded one), and
    /// a tap opens My profile.
    @MainActor
    func testOwnAvatar() throws {
        let app = launch("tappableCrowd")
        openFromFriends(app, "Morning Pages")
        let mine = button(app, containing: "You, ")
        reveal(app, mine)
        mine.waitToAppear(10)
        XCTAssertEqual(mine.value as? String, "RH", "my initials, not a fixed letter: \(mine.value ?? "nil")")
        mine.tap()
        waitForMyProfile(app)
        closeMyProfile(app)
        app.terminate()

        // The pact card's "you" disc.
        let pacts = launch("pacts")
        pacts.buttons["nav.friends"].firstMatch.waitToAppear(25).tap()
        let card = pacts.buttons["Pact: Morning run"].firstMatch
        reveal(pacts, card)
        card.waitToAppear(10).tap()
        let you = pacts.buttons["Open your profile"].firstMatch.waitToAppear(10)
        XCTAssertEqual(you.value as? String, "RH", "my initials in the pact: \(you.value ?? "nil")")
        you.tap()
        waitForMyProfile(pacts)
        closeMyProfile(pacts)
    }

    // MARK: REQ-391

    private func goldenWall(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["golden.wall"].firstMatch
    }

    /// Wall tiles and the member slots: the person opens, the tile still
    /// opens full-screen and long-press still offers Report.
    @MainActor
    func testGoldenHourWall() throws {
        let app = launch("goldenLivePosted", extra: ["-FFPushTap", "route=golden&circleId=00000000-0000-4000-8000-0000000000c1"])
        goldenWall(app).waitToAppear(25)
        let tile = app.buttons["Maya Reyes's Golden Hour capture"].firstMatch.waitToAppear(10)

        // Maya's name on her tile opens her profile.
        openProfileButton(app, "Maya Reyes").waitToAppear(8).tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(goldenWall(app).waitForExistence(timeout: 8), "back on the wall")
        XCTAssertFalse(app.buttons["Close"].exists, "the profile did not open the capture")

        // Jun hasn't posted yet: her slot opens her profile.
        openProfileButton(app, "Jun Park").waitToAppear(8).tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(goldenWall(app).waitForExistence(timeout: 8), "back on the wall")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES 'Jun Park still has [0-9]:[0-9]{2}'")).firstMatch.exists,
                      "Jun's slot still shows her time")

        // My tile opens My profile.
        app.buttons["Open your profile"].firstMatch.waitToAppear(8).tap()
        waitForMyProfile(app)
        closeMyProfile(app)

        // The tile itself still opens the capture full-screen...
        tile.tap()
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 8), "the capture opens full-screen")
        close.tap()
        close.waitToVanish()

        // ...and a long press still offers Report, Hide and Block.
        tile.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Report"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Hide this capture"].exists)
        XCTAssertTrue(app.buttons["Block Maya Reyes"].exists)
    }

    /// A grove: each tree's name opens that person; the grove carries on.
    @MainActor
    func testGroveTrees() throws {
        let app = launch("focus")
        app.buttons["nav.home"].waitToAppear(25)
        app.buttons["rail.work"].waitToAppear().tap()
        app.buttons["Start focus session"].waitToAppear().tap()
        app.buttons["Custom"].waitToAppear()
        app.buttons["60m"].tap()
        app.buttons["25m"].tap()
        let maya = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Maya Reyes'")).firstMatch
        let sheet = app.scrollViews["focusStartScroll"]
        var tries = 0
        while !maya.isHittable && tries < 8 { sheet.swipeUp(velocity: .slow); tries += 1 }
        maya.tap()
        let begin = app.buttons["Start the grove"]
        begin.waitToAppear(10)
        tries = 0
        while !begin.isHittable && tries < 8 { sheet.swipeUp(velocity: .slow); tries += 1 }
        begin.tap()

        app.staticTexts["TOGETHER"].waitToAppear(10)
        openProfileButton(app, "Maya Reyes").waitToAppear(8).tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(app.staticTexts["TOGETHER"].waitForExistence(timeout: 8), "back in the grove")
        XCTAssertTrue(app.staticTexts["of 25 minutes · together"].exists)

        app.buttons["Open your profile"].firstMatch.waitToAppear(8).tap()
        waitForMyProfile(app)
        closeMyProfile(app)
        XCTAssertTrue(app.staticTexts["TOGETHER"].waitForExistence(timeout: 8), "back in the grove")
        app.buttons["End grove"].tap()
    }

    // MARK: REQ-392

    /// Discover rows, the full Discover list and username search: the photo
    /// or name opens the profile (the preview for someone new, the hub for a
    /// friend), and Add still adds.
    @MainActor
    func testDiscoverAndSearchRows() throws {
        let app = launch("friends")
        openFriendsPage(app)

        // A Discover row opens the preview; Add friend is in it.
        let sky = openProfileButton(app, "Sky Moss")
        reveal(app, sky)
        sky.waitToAppear(15).tap()
        let addInPreview = app.buttons["Add friend"].firstMatch.waitToAppear(10)
        XCTAssertTrue(addInPreview.exists, "the preview offers Add friend")
        onScreen(app, "Close").tap()
        addInPreview.waitToVanish(10)

        // The row's own Add still adds.
        let addSky = app.buttons["Add Sky Moss"].firstMatch
        reveal(app, addSky)
        addSky.waitToAppear(10).tap()
        XCTAssertTrue(app.staticTexts["Pending"].firstMatch.waitForExistence(timeout: 10), "Add sent the request")

        // Username search: a stranger opens the preview; Add still adds.
        let field = app.textFields["friends.search"]
        var up = 0
        while !(field.exists && field.isHittable) && up < 10 { app.swipeDown(); up += 1 }
        field.tap()
        field.typeText("@theo")
        let theo = app.buttons.matching(NSPredicate(format: "label == %@", "Open Theo Lane's profile")).firstMatch
        theo.waitToAppear(10).tap()
        XCTAssertTrue(app.buttons["Add friend"].firstMatch.waitForExistence(timeout: 10), "the preview opened")
        onScreen(app, "Close").tap()
        app.buttons["Add friend"].firstMatch.waitToVanish(10)
        let addTheo = app.buttons.matching(identifier: "friends.searchResult.add")
            .matching(NSPredicate(format: "label == %@", "Add Theo Lane")).firstMatch
        addTheo.waitToAppear(10).tap()
        XCTAssertTrue(app.buttons["Cancel the request to Theo Lane"].waitForExistence(timeout: 10), "Add sent the request")

        // A friend in the results opens their hub.
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6))
        field.typeText("Maya")
        let maya = app.buttons.matching(NSPredicate(format: "label == %@", "Open Maya Reyes's profile")).firstMatch
        maya.waitToAppear(10).tap()
        waitForHub(app)
        closeHub(app)
        app.terminate()

        // The full Discover list.
        let all = launch("friends")
        openFriendsPage(all)
        let seeAll = all.buttons["See all suggestions"]
        reveal(all, seeAll)
        seeAll.tap()
        all.navigationBars["Discover people"].waitToAppear(10)
        let nia = openProfileButton(all, "Nia Cole")
        reveal(all, nia)
        nia.waitToAppear(10).tap()
        XCTAssertTrue(all.buttons["Add friend"].firstMatch.waitForExistence(timeout: 10), "the preview opened")
        onScreen(all, "Close").tap()
        all.buttons["Add friend"].firstMatch.waitToVanish(10)
        let addNia = all.buttons["Add Nia Cole"].firstMatch
        reveal(all, addNia)
        addNia.tap()
        XCTAssertTrue(all.staticTexts["Pending"].firstMatch.waitForExistence(timeout: 10), "Add sent the request")
    }

    /// Contact matches: the person opens the preview; Add still adds.
    @MainActor
    func testContactRows() throws {
        let app = launch("friends", extra: ["-FFContacts", "some"])
        openFriendsPage(app)
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Invite friends'")).firstMatch.waitToAppear().tap()
        app.navigationBars["Invite friends"].waitToAppear()
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Find friends from contacts'")).firstMatch
        reveal(app, entry)
        entry.tap()
        app.navigationBars["Friends from contacts"].waitToAppear()

        openProfileButton(app, "Theo Lane").waitToAppear(10).tap()
        XCTAssertTrue(app.buttons["Add friend"].firstMatch.waitForExistence(timeout: 10), "the preview opened")
        onScreen(app, "Close").tap()
        app.buttons["Add friend"].firstMatch.waitToVanish(10)
        XCTAssertTrue(app.navigationBars["Friends from contacts"].exists, "back on the contact matches")

        app.buttons["Add Theo Lane"].waitToAppear(10).tap()
        XCTAssertTrue(app.staticTexts["Pending"].firstMatch.waitForExistence(timeout: 10), "Add sent the request")
        // The other match opens too.
        openProfileButton(app, "Nia Cole").waitToAppear(10).tap()
        XCTAssertTrue(app.buttons["Add friend"].firstMatch.waitForExistence(timeout: 10), "Nia's preview opened")
    }

    // MARK: REQ-393

    /// Recent activity: the photo opens the person; the row still opens the
    /// story or the cheers. Then the Home cheer card.
    @MainActor
    func testRecentActivityAndCheers() throws {
        let app = launch("activity")
        app.buttons["nav.home"].waitToAppear(25)
        answerPrime(app)
        let glance = app.buttons["home.activityGlance"].waitToAppear(20)
        let counted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH '4 new for you.'"), object: glance)
        XCTAssertEqual(XCTWaiter().wait(for: [counted], timeout: 20), .completed, "four new things")
        glance.tap()
        app.navigationBars["Recent activity"].waitToAppear()

        // A like: the photo opens Maya, and closing returns to the list.
        let mayaLike = app.buttons["Maya Reyes liked your story"].waitToAppear(8)
        _ = onScreen(app, "Open Jun Park's profile")
        onScreen(app, "Open Maya Reyes's profile").tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(app.navigationBars["Recent activity"].waitForExistence(timeout: 8), "back in Recent activity")

        // The row itself still opens my story.
        mayaLike.tap()
        let closeStory = app.buttons["Close story"]
        XCTAssertTrue(closeStory.waitForExistence(timeout: 10), "the story opened, not a profile")
        XCTAssertFalse(app.buttons["Back to Friends"].exists)
        closeStory.tap()
        closeStory.waitToVanish(10)
        if !app.navigationBars["Recent activity"].exists { glance.tap(); app.navigationBars["Recent activity"].waitToAppear() }

        // A comment: Ola's photo opens Ola.
        onScreen(app, "Open Ola Bello's profile").tap()
        waitForHub(app)
        closeHub(app)

        // A cheer: the row opens the cheers, where Maya's photo opens her.
        app.buttons["Maya Reyes cheered you on"].waitToAppear(8).tap()
        XCTAssertTrue(app.staticTexts["Every word that found you"].waitForExistence(timeout: 8), "the cheers open")
        onScreen(app, "Open Maya Reyes's profile").tap()
        waitForHub(app)
        closeHub(app)
        XCTAssertTrue(app.staticTexts["Every word that found you"].waitForExistence(timeout: 8), "back in the cheers")
        app.terminate()

        // The Home card: a cheer's photo opens the sender; the rest of the row
        // still unfolds the reactions.
        let home = launch("cheers")
        home.buttons["nav.home"].waitToAppear(25)
        answerPrime(home)
        let react = home.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cheer from Maya Reyes'")).firstMatch
        reveal(home, react)
        react.waitToAppear(20)
        let photo = openProfileButton(home, "Maya Reyes")
        reveal(home, photo)
        photo.waitToAppear(8).tap()
        waitForHub(home)
        closeHub(home)
        XCTAssertTrue(react.waitForExistence(timeout: 8), "back on Home with the card")
        react.tap()
        XCTAssertTrue(home.buttons["Send Maya Reyes a cheer back"].waitForExistence(timeout: 8), "the row still unfolds its actions")
        XCTAssertFalse(home.buttons["Back to Friends"].exists)
    }
}
