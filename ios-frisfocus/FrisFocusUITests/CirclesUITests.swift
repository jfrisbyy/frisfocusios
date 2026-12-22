//
//  CirclesUITests.swift
//  FrisFocusUITests
//
//  VISION §15 Circles: one synced circle surface from every entry,
//  create, invitations, Discover, the ask-to-join queue, inviting more,
//  leave / delete, the calm states, and a time-boxed circle's ending.
//  Scenarios: `social` and the `circle*` ones in
//  Harness/Scenarios+Circles.swift.
//

import XCTest

final class CirclesUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    static let me = "00000000-0000-4000-8000-000000000001"
    static let maya = "00000000-0000-4000-8000-0000000000a1"
    static let jun = "00000000-0000-4000-8000-0000000000a2"
    static let ola = "00000000-0000-4000-8000-0000000000a3"
    static let pages = "00000000-0000-4000-8000-0000000000c1"
    static let longRun = "00000000-0000-4000-8000-0000000000c2"
    static let bookClub = "00000000-0000-4000-8000-0000000000c3"
    static let walkers = "00000000-0000-4000-8000-0000000000c4"
    static let owls = "00000000-0000-4000-8000-0000000000c5"

    // MARK: Helpers

    func button(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func reveal(_ app: XCUIApplication, _ element: XCUIElement, maxSwipes: Int = 10) {
        var n = 0
        while !(element.exists && element.isHittable) && n < maxSwipes { app.swipeUp(); n += 1 }
    }

    func revealUp(_ app: XCUIApplication, _ element: XCUIElement, maxSwipes: Int = 10) {
        var n = 0
        while !(element.exists && element.isHittable) && n < maxSwipes { app.swipeDown(); n += 1 }
    }

    /// Friends page → "Your circles" → a circle.
    func openFromFriends(_ app: XCUIApplication, _ name: String) {
        app.buttons["nav.friends"].waitToAppear(25).tap()
        let card = button(app, containing: name)
        reveal(app, card)
        card.waitToAppear(15).tap()
        app.buttons["Back to Circles"].firstMatch.waitToAppear(15)
    }

    /// Profile → Account → Circles (the list).
    func openProfileCircles(_ app: XCUIApplication) {
        app.buttons["nav.profile"].firstMatch.waitToAppear(25).tap()
        app.buttons["quickcard.account"].waitToAppear().tap()
        let row = button(app, containing: "Shared goals you run with friends")
        reveal(app, row)
        row.waitToAppear(10).tap()
        app.navigationBars["Circles"].waitToAppear(10)
    }

    func server(_ app: XCUIApplication) -> [String: [String]] {
        let value = app.descendants(matching: .any)["harness.server"].firstMatch.value as? String ?? "{}"
        return (try? JSONSerialization.jsonObject(with: Data(value.utf8))) as? [String: [String]] ?? [:]
    }

    func waitForServer(_ app: XCUIApplication, _ key: String, _ entry: String, present: Bool = true, timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if (server(app)[key] ?? []).contains(where: { $0.hasPrefix(entry) }) == present { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return false
    }

    /// Waits for the closing card, answering the one-time cheer-note
    /// prompt if it comes up first.
    func waitForClosingCard(_ app: XCUIApplication, timeout: TimeInterval = 25) -> Bool {
        let card = app.descendants(matching: .any)["closingCard"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if card.exists, app.buttons["closingCard.close"].exists { return true }
            let noThanks = app.buttons["No thanks"]
            if noThanks.exists, noThanks.isHittable { noThanks.tap() }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        return false
    }

    /// The abilities every circle room carries, whichever way it opened.
    func assertFullRoom(_ app: XCUIApplication, _ via: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.anyElement(containing: "Morning Pages").waitForExistence(timeout: 10), "\(via): the circle", file: file, line: line)
        XCTAssertTrue(app.buttons["Our story"].firstMatch.exists, "\(via): Our story", file: file, line: line)
        XCTAssertTrue(app.anyElement(containing: "Write three pages").exists, "\(via): the shared list", file: file, line: line)
        let proposals = app.switches["circleRoom.proposals"]
        reveal(app, proposals)
        XCTAssertTrue(proposals.exists, "\(via): governance", file: file, line: line)
        let invite = app.buttons["Invite friends to this circle"]
        reveal(app, invite)
        XCTAssertTrue(invite.exists, "\(via): invite", file: file, line: line)
        XCTAssertTrue(app.buttons["Delete circle"].exists, "\(via): delete", file: file, line: line)
    }

    // MARK: REQ-173 — one circle surface

    @MainActor
    func testSingleSurfaceFromEveryEntry() throws {
        // Friends page.
        var app = XCUIApplication.harness("social")
        app.launch()
        openFromFriends(app, "Morning Pages")
        assertFullRoom(app, "Friends page")
        app.terminate()

        // Profile → Circles.
        app = XCUIApplication.harness("social")
        app.launch()
        openProfileCircles(app)
        let card = button(app, containing: "Morning Pages")
        card.waitToAppear(15).tap()
        app.buttons["Back to Circles"].firstMatch.waitToAppear(15)
        assertFullRoom(app, "Profile → Circles")
        app.terminate()

        // A tapped push.
        app = XCUIApplication.harness("social", extra: ["-FFPushTap", "route=circle&circleId=\(Self.pages)"])
        app.launch()
        app.buttons["Back to Circles"].firstMatch.waitToAppear(20)
        assertFullRoom(app, "push")
    }

    // MARK: REQ-176 — create a circle

    @MainActor
    func testCreateCircle() throws {
        let app = XCUIApplication.harness("social")
        app.launch()
        openProfileCircles(app)
        button(app, containing: "Start a circle").waitToAppear().tap()

        let name = app.textFields["createCircle.name"].waitToAppear(10)
        name.tap()
        name.typeText("Both Ways")
        app.buttons["createCircle.kind.hybrid"].tap()
        // Every shape is offered.
        for kind in ["witness", "parallel", "collective", "hybrid"] {
            XCTAssertTrue(app.buttons["createCircle.kind.\(kind)"].exists, "\(kind) offered")
        }
        let maya = app.buttons["Invite Maya Reyes"]
        reveal(app, maya)
        maya.tap()
        let task = app.textFields["createCircle.task"].firstMatch
        reveal(app, task)
        task.tap()
        task.typeText("Stretch")
        let target = app.textFields["createCircle.target"]
        reveal(app, target)
        target.tap()
        target.typeText("300")
        let unit = app.textFields["createCircle.unit"]
        unit.tap()
        unit.typeText("pages")
        let twoWeeks = app.buttons["2 weeks"]
        reveal(app, twoWeeks)
        twoWeeks.tap()
        let pub = button(app, containing: "Public")
        reveal(app, pub)
        pub.tap()
        let approval = app.buttons["Approval — ask first"]
        reveal(app, approval)
        approval.tap()
        let create = app.buttons["createCircle.create"]
        reveal(app, create)
        create.tap()

        XCTAssertTrue(app.anyElement(containing: "Both Ways").waitForExistence(timeout: 15), "the new circle is listed")
        let all = server(app)
        let mine = (all["circles"] ?? []).filter { !$0.hasPrefix(Self.pages) }
        XCTAssertEqual(mine.count, 1, "one new circle on the server: \(all)")
        let id = String(mine[0].split(separator: ":")[0])
        XCTAssertTrue(mine[0].contains(":hybrid:"), "shape saved: \(mine)")
        XCTAssertTrue((all["circleMembers"] ?? []).contains("\(id):\(Self.me):owner"), "creator is owner")
        XCTAssertFalse((all["circleMembers"] ?? []).contains { $0.hasPrefix("\(id):\(Self.maya)") }, "Maya isn't enrolled")
        XCTAssertTrue((all["circleInvites"] ?? []).contains("\(id):\(Self.maya):pending"), "Maya is invited")

        // The room shows what was set.
        button(app, containing: "Both Ways").tap()
        XCTAssertTrue(app.anyElement(containing: "Stretch").waitForExistence(timeout: 10), "the shared list")
        XCTAssertTrue(app.anyElement(containing: "300").exists, "the target")
        let sharing = button(app, containing: "Public circle")
        reveal(app, sharing)
        XCTAssertTrue(sharing.exists, "visibility saved")
        XCTAssertTrue(app.anyElement(containing: "requests come to you").exists, "join rule saved")
    }

    // MARK: REQ-177 — join by invitation

    @MainActor
    func testInvitationJoinDecline() throws {
        let app = XCUIApplication.harness("circleInvites")
        app.launch()
        openProfileCircles(app)
        XCTAssertTrue(app.anyElement(containing: "Jun Park invited you").waitForExistence(timeout: 10))
        XCTAssertTrue(app.anyElement(containing: "Ola Bello invited you").exists)

        let join = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Join circle'")).firstMatch
        let joinLongRun = app.buttons["Join Long Run"].exists ? app.buttons["Join Long Run"] : join
        joinLongRun.tap()
        XCTAssertTrue(waitForServer(app, "circleMembers", "\(Self.longRun):\(Self.me):member"), "joined on the server")
        XCTAssertTrue(waitForServer(app, "circleInvites", "\(Self.longRun):\(Self.me):accepted"), "invite stamped")
        XCTAssertTrue(button(app, containing: "Long Run").waitForExistence(timeout: 10), "Long Run is now my circle")

        let decline = app.buttons["Decline Book Club"].exists ? app.buttons["Decline Book Club"] : button(app, containing: "Decline")
        decline.tap()
        XCTAssertTrue(waitForServer(app, "circleInvites", "\(Self.bookClub):\(Self.me):declined"), "decline stamped")
        XCTAssertFalse(waitForServer(app, "circleMembers", "\(Self.bookClub):\(Self.me)", timeout: 2), "never a member")
        app.anyElement(containing: "Ola Bello invited you").waitToVanish()
        XCTAssertFalse(app.staticTexts["INVITATIONS"].exists, "no invitations left")
    }

    // MARK: REQ-178 — discover public circles

    @MainActor
    func testDiscoverJoin() throws {
        let app = XCUIApplication.harness("circleDiscover")
        app.launch()
        openProfileCircles(app)
        button(app, containing: "Discover public circles").tap()
        XCTAssertTrue(app.staticTexts["OPEN TO ANYONE"].waitForExistence(timeout: 10))
        let joinWalkers = app.buttons["Join City Walkers"].waitToAppear(10)
        let askOwls = app.buttons["Ask to join Night Owls"]
        XCTAssertTrue(askOwls.exists, "approval circle asks")
        XCTAssertFalse(app.anyElement(containing: "Tester Circle").exists, "test accounts' circles are hidden")
        XCTAssertFalse(app.anyElement(containing: "Ended Sprint").exists, "ended circles are hidden")

        askOwls.tap()
        XCTAssertTrue(app.anyElement(containing: "Requested").waitForExistence(timeout: 10), "Ask to join → Requested")
        XCTAssertTrue(waitForServer(app, "circleRequests", "\(Self.owls):\(Self.me):pending"))
        XCTAssertFalse(waitForServer(app, "circleMembers", "\(Self.owls):\(Self.me)", timeout: 2), "not a member yet")

        joinWalkers.tap()
        XCTAssertTrue(waitForServer(app, "circleMembers", "\(Self.walkers):\(Self.me):member"), "open circle joins instantly")
    }

    // MARK: REQ-179 — the ask-to-join queue

    @MainActor
    func testJoinRequestQueue() throws {
        let app = XCUIApplication.harness("circleRequests")
        app.launch()
        openFromFriends(app, "Morning Pages")
        let approveJun = app.buttons["Approve Jun Park"]
        reveal(app, approveJun)
        XCTAssertTrue(approveJun.exists, "the queue shows Jun")
        XCTAssertTrue(app.anyElement(containing: "Asked to join").exists)
        approveJun.tap()
        XCTAssertTrue(waitForServer(app, "circleMembers", "\(Self.pages):\(Self.jun):member"), "Jun is a member")
        XCTAssertTrue(waitForServer(app, "circleRequests", "\(Self.pages):\(Self.jun):approved"))

        let declineOla = app.buttons["Decline Ola Bello"]
        reveal(app, declineOla)
        declineOla.tap()
        XCTAssertTrue(waitForServer(app, "circleRequests", "\(Self.pages):\(Self.ola):declined"), "Ola is told no")
        XCTAssertFalse(waitForServer(app, "circleMembers", "\(Self.pages):\(Self.ola)", timeout: 2))
        declineOla.waitToVanish()
    }

    // MARK: REQ-180 — invite more friends

    @MainActor
    func testInviteMore() throws {
        let app = XCUIApplication.harness("social")
        app.launch()
        openFromFriends(app, "Morning Pages")
        let invite = app.buttons["Invite friends to this circle"]
        reveal(app, invite)
        invite.tap()
        XCTAssertTrue(app.buttons["Invite Jun Park"].waitForExistence(timeout: 10), "non-member friends listed")
        XCTAssertTrue(app.buttons["Invite Ola Bello"].exists)
        XCTAssertFalse(app.buttons["Invite Maya Reyes"].exists, "members aren't listed")
        app.buttons["Invite Jun Park"].tap()
        app.buttons["Invite Ola Bello"].tap()
        button(app, containing: "Send 2 invites").tap()
        XCTAssertTrue(waitForServer(app, "circleInvites", "\(Self.pages):\(Self.jun):pending"))
        XCTAssertTrue(waitForServer(app, "circleInvites", "\(Self.pages):\(Self.ola):pending"))
        XCTAssertFalse(waitForServer(app, "circleMembers", "\(Self.pages):\(Self.jun)", timeout: 2), "invited, not enrolled")
        app.terminate()

        // Every friend already in: nothing to pick.
        let full = XCUIApplication.harness("circleWitness")
        full.launch()
        openFromFriends(full, "Quiet Room")
        let inviteAll = full.buttons["Invite friends to this circle"]
        reveal(full, inviteAll)
        inviteAll.tap()
        XCTAssertTrue(full.staticTexts["Everyone's already here"].waitForExistence(timeout: 10))
        XCTAssertFalse(full.buttons["Invite Jun Park"].exists)
    }

    // MARK: REQ-188 — leave or delete

    @MainActor
    func testLeaveDelete() throws {
        let app = XCUIApplication.harness("circleInvites")
        app.launch()
        openProfileCircles(app)
        let join = app.buttons["Join Long Run"].exists ? app.buttons["Join Long Run"] : button(app, containing: "Join circle")
        join.waitToAppear(10).tap()
        XCTAssertTrue(waitForServer(app, "circleMembers", "\(Self.longRun):\(Self.me):member"))

        // Member: Leave circle, confirmed.
        button(app, containing: "Long Run").waitToAppear(10).tap()
        let leave = app.buttons["Leave circle"]
        reveal(app, leave)
        leave.tap()
        app.sheets.buttons["Leave circle"].firstMatch.waitToAppear().tap()
        XCTAssertTrue(waitForServer(app, "circleMembers", "\(Self.longRun):\(Self.me)", present: false), "I left")
        XCTAssertTrue(waitForServer(app, "circleMembers", "\(Self.longRun):\(Self.jun):owner"), "the circle goes on for Jun")

        // Owner: Delete circle, confirmed — gone for everyone.
        let pages = button(app, containing: "Morning Pages").waitToAppear(10)
        pages.tap()
        let delete = app.buttons["Delete circle"]
        reveal(app, delete)
        delete.tap()
        app.sheets.buttons["Delete circle"].firstMatch.waitToAppear().tap()
        XCTAssertTrue(waitForServer(app, "circles", Self.pages, present: false), "the circle is gone")
        // The circle row itself is gone, so no member loads it (the database
        // cascades its memberships; circle_governance.sql).
        XCTAssertFalse(button(app, containing: "Morning Pages").waitForExistence(timeout: 3), "no longer listed")
    }

    // MARK: REQ-189 — states

    @MainActor
    func testStates() throws {
        // No circles.
        var app = XCUIApplication.harness("circleNone")
        app.launch()
        app.buttons["nav.friends"].waitToAppear(25).tap()
        let empty = app.anyElement(containing: "No circles yet — start one with a friend")
        reveal(app, empty)
        XCTAssertTrue(empty.exists, "Friends page empty state")
        app.terminate()
        app = XCUIApplication.harness("circleNone")
        app.launch()
        openProfileCircles(app)
        XCTAssertTrue(app.anyElement(containing: "No circles yet — start one with a friend").waitForExistence(timeout: 10),
                      "Profile → Circles empty state")
        app.terminate()

        // A deleted circle.
        app = XCUIApplication.harness("social", extra: ["-FFPushTap", "route=circle&circleId=00000000-0000-4000-8000-00000000dead"])
        app.launch()
        XCTAssertTrue(app.staticTexts["This circle is no longer available"].waitForExistence(timeout: 20))
        app.buttons["circleRoom.backToCircles"].tap()
        app.staticTexts["This circle is no longer available"].waitToVanish()
        app.terminate()

        // A failed action: the invite can't be sent.
        app = XCUIApplication.harness("social", extra: ["-FFFail", "circle_invitations"])
        app.launch()
        openFromFriends(app, "Morning Pages")
        let invite = app.buttons["Invite friends to this circle"]
        reveal(app, invite)
        invite.tap()
        app.buttons["Invite Jun Park"].waitToAppear(10).tap()
        button(app, containing: "Send 1 invite").tap()
        XCTAssertTrue(app.alerts["Something went wrong"].waitForExistence(timeout: 10), "a failed action says so")
    }

    // MARK: REQ-389 — closing card

    @MainActor
    func testClosingCard() throws {
        let app = XCUIApplication.harness("circleClosed")
        app.launch()
        let card = app.descendants(matching: .any)["closingCard"]
        XCTAssertTrue(waitForClosingCard(app), "the closing card shows on open")
        let members = app.descendants(matching: .any).matching(identifier: "closingCard.member")
        XCTAssertEqual(members.count, 2, "each member, side by side")
        // Name order (Jordan-or-me vs Maya), never by count: labels carry days kept.
        let labels = (0..<members.count).map { members.element(boundBy: $0).label }
        XCTAssertTrue(labels.contains { $0.contains("Maya Reyes") && $0.contains("5 days kept") }, "\(labels)")
        XCTAssertTrue(labels.contains { $0.contains("3 days kept") }, "\(labels)")
        XCTAssertEqual(labels, labels.sorted(), "listed by name, not ranked")
        XCTAssertFalse(app.anyElement(containing: "winner").exists)
        app.buttons["closingCard.close"].tap()
        card.waitToVanish()

        // Once.
        app.relaunchKeepingState()
        XCTAssertTrue(app.buttons["nav.friends"].waitForExistence(timeout: 25))
        sleep(4)
        XCTAssertFalse(app.descendants(matching: .any)["closingCard"].exists, "shown once")
    }

    // MARK: REQ-390 — extend or restart

    @MainActor
    func testExtendRestart() throws {
        let app = XCUIApplication.harness("circleClosed")
        app.launch()
        if waitForClosingCard(app) { app.buttons["closingCard.close"].tap(); app.descendants(matching: .any)["closingCard"].waitToVanish() }
        openFromFriends(app, "Morning Pages")
        XCTAssertTrue(waitForServer(app, "circles", "\(Self.pages):parallel:closed"))
        let extend = app.buttons["circleRoom.extend"].waitToAppear(10)
        XCTAssertTrue(app.buttons["circleRoom.restart"].exists)
        extend.tap()
        XCTAssertTrue(waitForServer(app, "circles", "\(Self.pages):parallel:open"), "extended: open for everyone")
        app.buttons["circleRoom.extend"].waitToVanish()

        // Restart, on a fresh closed circle.
        app.terminate()
        let again = XCUIApplication.harness("circleClosed")
        again.launch()
        if waitForClosingCard(again) { again.buttons["closingCard.close"].tap(); again.descendants(matching: .any)["closingCard"].waitToVanish() }
        openFromFriends(again, "Morning Pages")
        again.buttons["circleRoom.restart"].waitToAppear(10).tap()
        XCTAssertTrue(waitForServer(again, "circles", "\(Self.pages):parallel:open"), "restarted: open for everyone")
        again.terminate()

        // A member sees the closed note but can't reopen it.
        let member = XCUIApplication.harness("circleClosedMember")
        member.launch()
        if waitForClosingCard(member) { member.buttons["closingCard.close"].tap(); member.descendants(matching: .any)["closingCard"].waitToVanish() }
        openFromFriends(member, "Long Run")
        XCTAssertTrue(member.descendants(matching: .any)["circleRoom.closed"].waitForExistence(timeout: 10))
        XCTAssertFalse(member.buttons["circleRoom.extend"].exists, "members can't extend")
        XCTAssertFalse(member.buttons["circleRoom.restart"].exists, "members can't restart")
        XCTAssertTrue(waitForServer(member, "circles", "\(Self.longRun):parallel:closed"))
    }
}
