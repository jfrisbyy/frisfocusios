//
//  PactTests.swift
//  FrisFocusTests
//
//  VISION §18 Pacts: the lifecycle (accept / decline / end / the window
//  running out / leave), the accept push, and the closing. Each test acts
//  on one phone (a Store + SocialSyncService signed in as one person),
//  then loads the other person's phone from the stub server the way their
//  own app would, so "for both" is checked on both sides.
//
//  People: me (Robin) and Maya, friends (HarnessFixtures).
//

import XCTest
@testable import FrisFocus

@MainActor
final class PactTests: StubTestCase {

    private var maya: String { HarnessFixtures.maya.id }
    private var live: [SocialSyncService] = []

    override func tearDown() {
        for s in live { s.stop() }
        live = []
        super.tearDown()
    }

    /// One person's phone, synced from the server.
    private func phone(_ userId: String) async -> Store {
        signIn(userId)
        let store = FocusFixture.store()
        store.friends = []
        store.pacts = []
        store.pactCompletions = []
        store.seenPactClosings = []
        let social = SocialSyncService()
        live.append(social)
        await social.start(myUserId: userId, store: store)
        await waitFor("friends load") { !store.friends.isEmpty }
        return store
    }

    private func seedPeople() {
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
    }

    /// The server's copy of a pact.
    private func serverPact(_ id: UUID) -> [String: Any]? {
        backend.rows("pacts").first { ($0["id"] as? String)?.lowercased() == id.uuidString.lowercased() }
    }

    private func serverStatus(_ id: UUID) -> String? { serverPact(id)?["status"] as? String }

    private func pushes(type: String, to id: String) -> [[String: Any]] {
        requests(to: "/functions/v1/send-push", method: "POST")
            .compactMap { $0.bodyJSON as? [String: Any] }
            .filter { $0["type"] as? String == type && $0["recipientId"] as? String == id }
    }

    /// I propose a pact to Maya from my phone; returns my phone and the pact.
    private func proposeToMaya(title: String = "Stretch daily", days: Int = 7) async throws -> (Store, Pact) {
        seedPeople()
        let mine = await phone(TestHarness.meId)
        let mayaFriend = try XCTUnwrap(mine.friends.first { $0.displayName == HarnessFixtures.maya.name })
        let pact = mine.proposePact(
            title: title, partner: mayaFriend,
            tasks: [PactTask(name: "Stretch ten minutes"), PactTask(name: "Walk")],
            durationDays: days)
        await waitFor("the pact and its tasks reach the server") {
            self.serverStatus(pact.id) == "pending" && self.backend.rows("pact_tasks").count == 2
        }
        return (mine, pact)
    }

    /// Maya's phone, with the pact loaded.
    private func mayaPhone(seeing pactId: UUID) async throws -> Store {
        let store = await phone(maya)
        await waitFor("Maya's phone has the pact") { store.pact(by: pactId) != nil }
        return store
    }

    private func refreshedMine() async -> Store { await phone(TestHarness.meId) }

    // MARK: REQ-210

    func testAccept() async throws {
        let (_, pact) = try await proposeToMaya(days: 7)

        let hers = try await mayaPhone(seeing: pact.id)
        let pending = try XCTUnwrap(hers.pact(by: pact.id))
        XCTAssertEqual(pending.status, .pending)
        XCTAssertEqual(pending.partnerId, hers.currentUserId, "Maya is the one invited")
        XCTAssertEqual(pending.tasks.map(\.name), ["Stretch ten minutes", "Walk"])

        hers.acceptPact(pact.id)
        await waitFor("accepted on the server") { self.serverStatus(pact.id) == "active" }
        let today = Calendar.current.startOfDay(for: Date())
        let row = try XCTUnwrap(serverPact(pact.id))
        XCTAssertEqual(row["start_date"] as? String, SyncDates.dayKey(today))
        XCTAssertEqual(row["end_date"] as? String,
                       SyncDates.dayKey(Calendar.current.date(byAdding: .day, value: 7, to: today)!))

        // Both windows start together: my phone reads the same dates.
        let mine = await refreshedMine()
        await waitFor("my phone sees it active") { mine.pact(by: pact.id)?.status == .active }
        let a = try XCTUnwrap(mine.pact(by: pact.id)), b = try XCTUnwrap(hers.pact(by: pact.id))
        XCTAssertEqual(a.startDate, b.startDate)
        XCTAssertEqual(a.endDate, b.endDate)
        XCTAssertEqual(mine.pactDaysLeft(pact: a), 7)
        XCTAssertEqual(hers.pactDaysLeft(pact: b), 7)
    }

    func testDecline() async throws {
        let (_, pact) = try await proposeToMaya()
        let hers = try await mayaPhone(seeing: pact.id)
        hers.declinePact(pact.id)
        XCTAssertEqual(hers.pact(by: pact.id)?.status, .declined)
        await waitFor("declined on the server") { self.serverStatus(pact.id) == "declined" }
        XCTAssertNil(serverPact(pact.id)?["start_date"] as? String, "no window opens")

        let mine = await refreshedMine()
        await waitFor("my phone sees the decline") { mine.pact(by: pact.id)?.status == .declined }
        // Declined is terminal on the phone too.
        mine.acceptPact(pact.id)
        mine.endPact(pact.id)
        XCTAssertEqual(mine.pact(by: pact.id)?.status, .declined)
        XCTAssertTrue(pushes(type: "pact_accept", to: TestHarness.meId).isEmpty, "a decline sends no accept push")
    }

    func testEnd() async throws {
        let (_, pact) = try await proposeToMaya(days: 30)
        let hers = try await mayaPhone(seeing: pact.id)
        hers.acceptPact(pact.id)
        await waitFor("accepted") { self.serverStatus(pact.id) == "active" }

        // I end it by hand, ten days early or not.
        let mine = await refreshedMine()
        await waitFor("active on my phone") { mine.pact(by: pact.id)?.status == .active }
        mine.endPact(pact.id)
        XCTAssertEqual(mine.pact(by: pact.id)?.status, .completed)
        await waitFor("completed on the server") { self.serverStatus(pact.id) == "completed" }

        let hersAgain = try await mayaPhone(seeing: pact.id)
        XCTAssertEqual(hersAgain.pact(by: pact.id)?.status, .completed, "ended for Maya too")
        XCTAssertNotNil(hersAgain.pactAwaitingClosing, "and her closing is waiting")
    }

    func testAutoComplete() async throws {
        seedPeople()
        // An active pact whose 7-day window ended yesterday.
        let id = UUID()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        backend.insert("pacts", [[
            "id": id.uuidString.lowercased(), "proposer_id": TestHarness.meId, "partner_id": maya,
            "title": "Run", "duration_days": 7, "status": "active",
            "start_date": SyncDates.dayKey(cal.date(byAdding: .day, value: -8, to: today)!),
            "end_date": SyncDates.dayKey(cal.date(byAdding: .day, value: -1, to: today)!),
        ]])
        backend.insert("pact_tasks", [["pact_id": id.uuidString.lowercased(), "title": "Run 2k", "position": 0]])

        let mine = await phone(TestHarness.meId)
        await waitFor("my phone has it") { mine.pact(by: id) != nil }
        XCTAssertEqual(mine.pact(by: id)?.status, .active)
        // Nothing to settle while the window is open...
        XCTAssertTrue(mine.settleExpiredPacts(now: cal.date(byAdding: .day, value: -3, to: today)!).isEmpty)
        // ...and the app opening after it closed completes it.
        let settled = mine.settleExpiredPacts()
        XCTAssertEqual(settled.map(\.id), [id])
        XCTAssertEqual(mine.pact(by: id)?.status, .completed)
        await waitFor("completed on the server") { self.serverStatus(id) == "completed" }
        XCTAssertTrue(mine.settleExpiredPacts().isEmpty, "settles once")

        let hers = try await mayaPhone(seeing: id)
        XCTAssertEqual(hers.pact(by: id)?.status, .completed, "completed for Maya too")
    }

    func testLeaveDeletesForBoth() async throws {
        let (_, pact) = try await proposeToMaya()
        let hers = try await mayaPhone(seeing: pact.id)
        hers.acceptPact(pact.id)
        await waitFor("accepted") { self.serverStatus(pact.id) == "active" }
        let task = try XCTUnwrap(hers.pact(by: pact.id)?.tasks.first)
        hers.togglePactTaskCompletion(pactId: pact.id, task: task)
        await waitFor("her day reaches the server") { self.backend.rows("pact_completions").count == 1 }

        let mine = await refreshedMine()
        await waitFor("my phone sees her day") { mine.pactCompletions.count == 1 }
        mine.togglePactTaskCompletion(pactId: pact.id, task: task)
        await waitFor("my day reaches the server") { self.backend.rows("pact_completions").count == 2 }

        // Maya walks away.
        let hersAgain = try await mayaPhone(seeing: pact.id)
        hersAgain.leavePact(pact.id)
        XCTAssertNil(hersAgain.pact(by: pact.id))
        XCTAssertTrue(hersAgain.pactCompletions.isEmpty, "no record kept on her phone")
        await waitFor("gone from the server") { self.serverPact(pact.id) == nil }
        XCTAssertEqual(requests(to: "/rest/v1/pacts", method: "DELETE").count, 1)

        // My phone: gone, with its progress.
        let mineAgain = await refreshedMine()
        await waitFor("gone from my phone") { mineAgain.pact(by: pact.id) == nil }
        XCTAssertTrue(mineAgain.pactCompletions.filter { $0.pactId == pact.id }.isEmpty, "no record kept on mine")
        XCTAssertTrue(mineAgain.sharedPacts(withFriendId: try XCTUnwrap(mineAgain.friends.first { $0.displayName == HarnessFixtures.maya.name }).id).isEmpty)
    }

    // MARK: REQ-362

    func testAcceptSendsPush() async throws {
        let (_, pact) = try await proposeToMaya(title: "Read nightly")
        // Proposing invites Maya (only her).
        await waitFor("invite push") { !self.pushes(type: "pact_invite", to: self.maya).isEmpty }
        XCTAssertEqual(pushes(type: "pact_invite", to: maya).first?["preview"] as? String, "Read nightly")

        backend.clearRequests()
        let hers = try await mayaPhone(seeing: pact.id)
        XCTAssertTrue(pushes(type: "pact_accept", to: TestHarness.meId).isEmpty, "nothing before she answers")
        hers.acceptPact(pact.id)
        await waitFor("accept push to me") { !self.pushes(type: "pact_accept", to: TestHarness.meId).isEmpty }
        let push = try XCTUnwrap(pushes(type: "pact_accept", to: TestHarness.meId).first)
        XCTAssertEqual(push["preview"] as? String, "Read nightly")
        XCTAssertEqual((push["pactId"] as? String)?.lowercased(), pact.id.uuidString.lowercased())
        XCTAssertEqual(pushes(type: "pact_accept", to: TestHarness.meId).count, 1, "one accept push")
        XCTAssertTrue(pushes(type: "pact_accept", to: maya).isEmpty, "the acceptor isn't notified")

        // The tap (send-push's data: route "pacts" + the pact) opens that pact.
        let route = DeepLinkRoute(userInfo: ["route": "pacts", "pactId": pact.id.uuidString])
        XCTAssertEqual(route, .pact(pactId: pact.id.uuidString))
        XCTAssertEqual(DeepLinkRoute(userInfo: ["route": "pacts"]), .pacts, "an older push still opens the list")
    }

    // MARK: REQ-212

    func testClosingOrderAndLine() async throws {
        let store = FocusFixture.store()
        let partner = Friend(id: UUID(), displayName: "Maya Reyes", initials: "MR", accentColorHex: "#6B4D70")
        store.friends = [partner]
        store.pacts = []
        store.pactCompletions = []
        store.seenPactClosings = []
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: today)! }

        // Two active pacts whose windows both ran out while the app was shut:
        // "Swim" closed five days ago, "Run" yesterday. Neither person kept
        // a single day of Swim.
        let run = Pact(title: "Run", proposerId: store.currentUserId, partnerId: partner.id,
                       tasks: [PactTask(name: "Run 2k")], durationDays: 7,
                       startDate: day(-8), endDate: day(-1), status: .active, createdAt: day(-9))
        let swim = Pact(title: "Swim", proposerId: partner.id, partnerId: store.currentUserId,
                        tasks: [PactTask(name: "Swim laps")], durationDays: 7,
                        startDate: day(-12), endDate: day(-5), status: .active, createdAt: day(-13))
        store.pacts = [run, swim]
        store.pactCompletions = [
            PactCompletion(pactId: run.id, taskId: run.tasks[0].id, userId: store.currentUserId, date: day(-7)),
            PactCompletion(pactId: run.id, taskId: run.tasks[0].id, userId: store.currentUserId, date: day(-6)),
            PactCompletion(pactId: run.id, taskId: run.tasks[0].id, userId: partner.id, date: day(-6)),
        ]
        XCTAssertNil(store.pactAwaitingClosing, "nothing closes while the windows are live")

        // The app opens.
        XCTAssertEqual(Set(store.settleExpiredPacts().map(\.id)), [run.id, swim.id])

        // Oldest first: Swim, with both counts and an honest line though both fell off.
        let first = try XCTUnwrap(store.pactAwaitingClosing)
        XCTAssertEqual(first.id, swim.id)
        let s1 = store.pactClosingSummary(first)
        XCTAssertEqual(s1.mine, 0); XCTAssertEqual(s1.theirs, 0); XCTAssertEqual(s1.window, 7)
        let line1 = PactClosingView.closingLine(mine: s1.mine, theirs: s1.theirs, window: s1.window, partnerName: partner.displayName)
        XCTAssertTrue(line1.hasPrefix("Neither of you got to this one."), line1)
        for word in ["won", "lost", "failed", "late", "congrat"] {
            XCTAssertFalse(line1.lowercased().contains(word), "no verdict in \(line1)")
        }

        // Read and closed: the next one is Run, mine 2 and hers 1, side by side.
        store.acknowledgePactClosing(first.id)
        let second = try XCTUnwrap(store.pactAwaitingClosing)
        XCTAssertEqual(second.id, run.id)
        let s2 = store.pactClosingSummary(second)
        XCTAssertEqual(s2.mine, 2); XCTAssertEqual(s2.theirs, 1)
        XCTAssertEqual(PactClosingView.closingLine(mine: s2.mine, theirs: s2.theirs, window: s2.window, partnerName: "Maya Reyes"),
                       "You showed up 2 days, Maya Reyes 1. Neither of you did it alone.")

        store.acknowledgePactClosing(second.id)
        XCTAssertNil(store.pactAwaitingClosing, "each closing shows once")
        // Shown once, even across a relaunch.
        let reopened = Store()
        XCTAssertNil(reopened.pactAwaitingClosing)
    }
}
