//
//  CheerTests.swift
//  FrisFocusTests
//
//  VISION §22 cheers: up to 80 characters (or a quick phrase), lands on
//  the friend's Home today, fades after, can't be replied to, and the
//  friend's one-emoji reaction is visible to the sender. Each phone is a
//  Store + SocialSyncService signed in as one person, against the stub
//  server, the way the two people's own apps would run.
//
//  People: me (Robin) and Maya, friends (HarnessFixtures).
//

import XCTest
@testable import FrisFocus

@MainActor
final class CheerTests: StubTestCase {
    private let f = HarnessFixtures.self
    private var me: String { TestHarness.meId }
    private var maya: String { f.maya.id }
    private var live: [SocialSyncService] = []

    override func setUp() {
        super.setUp()
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
    }

    override func tearDown() {
        for s in live { s.stop() }
        live = []
        super.tearDown()
    }

    private func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }

    /// One person's phone, synced from the server.
    private func phone(_ userId: String) async -> (Store, SocialSyncService) {
        signIn(userId)
        let store = FocusFixture.store()
        store.friends = []
        store.cheers = []
        let social = SocialSyncService()
        live.append(social)
        await social.start(myUserId: userId, store: store)
        await waitFor("friends load") { !store.friends.isEmpty }
        return (store, social)
    }

    private func cheerRows() -> [[String: Any]] { backend.rows("cheers") }

    private func pushes(type: String, to id: String) -> [[String: Any]] {
        requests(to: "/functions/v1/send-push", method: "POST")
            .compactMap { $0.bodyJSON as? [String: Any] }
            .filter { $0["type"] as? String == type && $0["recipientId"] as? String == id }
    }

    // MARK: REQ-242

    func testCheerLifecycle() async throws {
        let (mine, _) = await phone(me)
        let mayaFriend = try XCTUnwrap(mine.friends.first { $0.displayName == f.maya.name })

        // A cheer is at most 80 characters, however long it was typed.
        XCTAssertEqual(Cheer.maxMessageLength, 80)
        let longText = String(repeating: "a", count: 120)
        mine.sendCheer(to: mayaFriend, message: longText)
        // A quick phrase goes as written.
        mine.sendCheer(to: mayaFriend, message: "proud of you")
        // Nothing, or only spaces, sends nothing.
        mine.sendCheer(to: mayaFriend, message: "   ")
        await waitFor("both cheers reach the server") { self.cheerRows().count == 2 }
        XCTAssertEqual(cheerRows().count, 2, "an empty cheer writes no row")
        let messages = Set(cheerRows().compactMap { $0["message"] as? String })
        XCTAssertEqual(messages, [String(longText.prefix(80)), "proud of you"])
        XCTAssertTrue(messages.allSatisfy { $0.count <= 80 })
        for row in cheerRows() {
            XCTAssertEqual(s(row["sender_id"]), me)
            XCTAssertEqual(s(row["recipient_id"]), maya)
        }
        await waitFor("Maya is pushed") { self.pushes(type: "cheer", to: self.maya).count == 2 }

        // No reply, no thread: a cheer opens no conversation, and has nowhere to hold one.
        XCTAssertTrue(backend.rows("direct_messages").isEmpty, "a cheer is not a message")
        let fields = Mirror(reflecting: try XCTUnwrap(mine.cheers.first)).children.compactMap(\.label)
        XCTAssertFalse(fields.contains { ["reply", "thread", "parent", "replyTo"].contains($0) }, "\(fields)")

        // Maya's phone: it lands on her Home today.
        let (hers, _) = await phone(maya)
        await waitFor("both cheers land") { hers.activeCheersToday.count == 2 }
        XCTAssertEqual(Set(hers.activeCheersToday.map(\.message)), messages)
        let landed = try XCTUnwrap(hers.activeCheersToday.first { $0.message == "proud of you" })
        XCTAssertEqual(landed.fromName, TestHarness.meName, "it says who it is from")
        XCTAssertTrue(landed.isActiveToday)
        XCTAssertNil(landed.reaction)

        // It fades: a cheer from yesterday is not on Home, but it is still in her history.
        let yesterday = Date().addingTimeInterval(-26 * 3_600)
        backend.insert("cheers", [[
            "id": UUID().uuidString, "sender_id": me, "recipient_id": maya, "message": "yesterday's word",
            "created_at": StubBackend.iso(yesterday),
        ]])
        let (herAgain, _) = await phone(maya)
        await waitFor("history includes yesterday") { herAgain.receivedCheers.count == 3 }
        XCTAssertEqual(Set(herAgain.activeCheersToday.map(\.message)), messages, "yesterday's cheer has faded from Home")
        XCTAssertTrue(herAgain.receivedCheers.contains { $0.message == "yesterday's word" })

        // She can swipe a cheer away; it stays in her history.
        herAgain.dismissCheer(landed.id)
        XCTAssertFalse(herAgain.activeCheersToday.contains { $0.id == landed.id })
        XCTAssertTrue(herAgain.receivedCheers.contains { $0.id == landed.id })

        // One emoji back, which the sender sees.
        XCTAssertNil(mine.sentCheers.first { $0.id == landed.id }?.reaction)
        let reacted = herAgain.reactToCheer(landed, emoji: "\u{1F525}")
        XCTAssertEqual(reacted.reaction, "\u{1F525}")
        await waitFor("the reaction reaches the server") {
            self.cheerRows().first { self.s($0["id"]) == landed.id.uuidString.lowercased() }?["reaction"] as? String == "\u{1F525}"
        }
        await waitFor("the sender is told") { !self.pushes(type: "cheer_reaction", to: self.me).isEmpty }

        // She changes her mind: still just one emoji.
        _ = herAgain.reactToCheer(reacted, emoji: "\u{2764}\u{FE0F}")
        await waitFor("the one emoji is replaced") {
            self.cheerRows().first { self.s($0["id"]) == landed.id.uuidString.lowercased() }?["reaction"] as? String == "\u{2764}\u{FE0F}"
        }

        // The sender's phone shows it on the cheer they sent.
        let (mineAgain, _) = await phone(me)
        await waitFor("my sent cheer carries her reaction") {
            mineAgain.sentCheers.first { $0.id == landed.id }?.reaction == "\u{2764}\u{FE0F}"
        }
        XCTAssertEqual(mineAgain.sentCheers.first { $0.id == landed.id }?.message, "proud of you")
    }
}
