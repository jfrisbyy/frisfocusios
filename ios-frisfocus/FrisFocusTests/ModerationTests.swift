//
//  ModerationTests.swift
//  FrisFocusTests
//
//  VISION §23: block severs the relationship, and what a person hides
//  stays hidden through every sync. The real services run against the
//  stub server; the database rules behind block are proven by
//  backend/tests/sql/block_effects.sql.
//

import XCTest
@testable import FrisFocus

@MainActor
final class ModerationTests: StubTestCase {
    private let f = HarnessFixtures.self

    private func pair(_ other: String) -> (a: String, b: String) {
        (min(TestHarness.meId, other), max(TestHarness.meId, other))
    }

    override func tearDown() {
        for key in ["hiddenStories", "hiddenProofs", "hiddenGoldenHour"] {
            UserDefaults.standard.removeObject(forKey: "moderation.\(key).\(TestHarness.meId)")
        }
        super.tearDown()
    }

    // MARK: REQ-244

    /// Blocking Maya records the block, removes my friendship with her and
    /// every request between us in both directions, and leaves everyone
    /// else (Jun's friendship, Jun's pending request) alone.
    func testBlockSideEffects() async throws {
        signIn()
        f.seedMe(backend)
        f.seedFriends(backend)
        backend.insert("friend_requests", [
            ["requester_id": f.maya.id, "addressee_id": TestHarness.meId, "status": "pending"],
            ["requester_id": TestHarness.meId, "addressee_id": f.maya.id, "status": "pending"],
            ["requester_id": f.jun.id, "addressee_id": TestHarness.meId, "status": "pending"],
        ])
        XCTAssertEqual(backend.rows("friendships").count, 3)

        let moderation = ModerationService()
        await moderation.block(f.maya.id, myUserId: TestHarness.meId)

        XCTAssertFalse(moderation.showError, moderation.errorMessage ?? "")
        XCTAssertTrue(moderation.isBlocked(f.maya.id))
        let blocks = backend.rows("blocks")
        XCTAssertEqual(blocks.count, 1)
        XCTAssertEqual(blocks.first?["blocker_id"] as? String, TestHarness.meId)
        XCTAssertEqual(blocks.first?["blocked_id"] as? String, f.maya.id)

        let mayaPair = pair(f.maya.id)
        let friendships = backend.rows("friendships").map { ($0["user_a"] as? String ?? "", $0["user_b"] as? String ?? "") }
        XCTAssertFalse(friendships.contains { $0 == (mayaPair.a, mayaPair.b) }, "the friendship with the blocked person survived")
        XCTAssertEqual(friendships.count, 2, "blocking Maya must leave Jun and Ola as friends")

        let requests = backend.rows("friend_requests")
        XCTAssertFalse(requests.contains { ($0["requester_id"] as? String) == f.maya.id || ($0["addressee_id"] as? String) == f.maya.id },
                       "a request with the blocked person survived")
        XCTAssertEqual(requests.count, 1, "Jun's request must survive")
        XCTAssertEqual(requests.first?["requester_id"] as? String, f.jun.id)

        // Undoing it removes only the block; the friendship is not restored.
        await moderation.unblock(f.maya.id, myUserId: TestHarness.meId)
        XCTAssertFalse(moderation.isBlocked(f.maya.id))
        XCTAssertTrue(backend.rows("blocks").isEmpty)
        XCTAssertEqual(backend.rows("friendships").count, 2)
    }

    // MARK: REQ-247

    /// A hidden story, proof and Golden Hour post stay hidden when each
    /// service pulls from the server again, while their un-hidden
    /// neighbours keep showing.
    func testHideSurvivesSync() async throws {
        signIn()
        let me = TestHarness.meId
        f.seedMe(backend)
        f.seedFriends(backend)
        f.seedCircle(backend)
        let now = Date()
        func at(_ minutesAgo: Double) -> String { StubBackend.iso(now.addingTimeInterval(-minutesAgo * 60)) }

        // Two stories from Maya, two proofs from Maya, two Golden Hour captures.
        let storyHidden = UUID(), storyShown = UUID()
        backend.insert("story_posts", [
            ["id": storyHidden.uuidString.lowercased(), "author_id": f.maya.id, "caption": "hide me", "created_at": at(20)],
            ["id": storyShown.uuidString.lowercased(), "author_id": f.maya.id, "caption": "keep me", "created_at": at(10)],
        ])
        let proofHidden = UUID(), proofShown = UUID()
        backend.insert("direct_messages", [
            ["id": proofHidden.uuidString.lowercased(), "sender_id": f.maya.id, "recipient_id": me, "kind": "proof",
             "media_path": "maya/hide.jpg", "media_kind": "photo", "body": "hide me", "created_at": at(20)],
            ["id": proofShown.uuidString.lowercased(), "sender_id": f.maya.id, "recipient_id": me, "kind": "proof",
             "media_path": "maya/keep.jpg", "media_kind": "photo", "body": "keep me", "created_at": at(10)],
        ])
        let postHidden = UUID(), postShown = UUID()
        let day = SyncDates.dayKey(now)
        backend.insert("golden_hour_settings", [[
            "circle_id": HarnessFixtures.circleId, "enabled": true, "mode": "surprise",
            "fire_minute": 600, "time_zone": TimeZone.current.identifier,
        ]])
        backend.insert("golden_hour_posts", [
            ["id": postHidden.uuidString.lowercased(), "circle_id": HarnessFixtures.circleId, "day": day, "user_id": f.maya.id,
             "media_kind": "photo", "fired_at": at(30), "posted_at": at(20)],
            ["id": postShown.uuidString.lowercased(), "circle_id": HarnessFixtures.circleId, "day": day, "user_id": me,
             "media_kind": "photo", "fired_at": at(30), "posted_at": at(10)],
        ])

        let store = FocusFixture.store()
        store.friends = []
        store.storyPosts = []
        let social = SocialSyncService()
        let messages = MessageGraphService()
        let golden = GoldenHourService()
        let moderation = ModerationService()
        await moderation.loadBlocks(myUserId: me)

        await social.start(myUserId: me, store: store)
        await messages.load(myUserId: me)
        await golden.load(myUserId: me)

        // Before hiding, everything shows.
        XCTAssertEqual(Set(store.storyPosts.map(\.id)), [storyHidden, storyShown])
        XCTAssertEqual(Set(messages.messages.map(\.id)), [proofHidden, proofShown])
        XCTAssertEqual(Set(golden.posts.map(\.id)), [postHidden, postShown])

        moderation.hideStory(storyHidden)
        moderation.hideProof(proofHidden)
        moderation.hideGoldenHourPost(postHidden)

        // A fresh sync, as a launch or foreground pull would run.
        await social.refreshStories()
        await messages.load(myUserId: me)
        await golden.load(myUserId: me)
        XCTAssertEqual(Set(store.storyPosts.map(\.id)), [storyShown], "a hidden story came back on sync")
        XCTAssertEqual(Set(messages.messages.map(\.id)), [proofShown], "a hidden proof came back on sync")
        XCTAssertEqual(Set(golden.posts.map(\.id)), [postShown], "a hidden Golden Hour post came back on sync")

        // And on a different launch: brand-new services, same account.
        let store2 = FocusFixture.store()
        store2.friends = []
        store2.storyPosts = []
        let social2 = SocialSyncService()
        let messages2 = MessageGraphService()
        let golden2 = GoldenHourService()
        await social2.start(myUserId: me, store: store2)
        await messages2.load(myUserId: me)
        await golden2.load(myUserId: me)
        XCTAssertEqual(Set(store2.storyPosts.map(\.id)), [storyShown])
        XCTAssertEqual(Set(messages2.messages.map(\.id)), [proofShown])
        XCTAssertEqual(Set(golden2.posts.map(\.id)), [postShown])

        // Another account on this phone is not affected by my hides.
        XCTAssertTrue(ModerationService.persistedHiddenStories(userId: f.jun.id).isEmpty)
        social.stop()
        social2.stop()
    }

    // MARK: REQ-246

    /// Each kind of thing that can be reported lands as an open row that
    /// names it, with the reason and the (trimmed) note; a blank note is
    /// no note.
    func testReportTargets() async throws {
        signIn()
        f.seedMe(backend)
        f.seedFriends(backend)
        let me = TestHarness.meId
        let moderation = ModerationService()
        let message = UUID(), post = UUID(), comment = UUID(), golden = UUID(), circle = UUID()

        var ok = await moderation.report(reportedUserId: f.maya.id, messageId: nil, reason: "Harassment or bullying",
                                         details: "  keeps messaging me \n", myUserId: me)
        XCTAssertTrue(ok)
        ok = await moderation.report(reportedUserId: f.maya.id, messageId: message, reason: "Spam", details: "   ", myUserId: me)
        XCTAssertTrue(ok)
        ok = await moderation.report(reportedUserId: f.maya.id, messageId: nil, storyPostId: post,
                                     reason: "Inappropriate or explicit", details: nil, myUserId: me)
        XCTAssertTrue(ok)
        ok = await moderation.report(reportedUserId: f.maya.id, messageId: nil, storyPostId: post, storyCommentId: comment,
                                     reason: "Impersonation", details: nil, myUserId: me)
        XCTAssertTrue(ok)
        ok = await moderation.report(reportedUserId: f.maya.id, messageId: nil, goldenHourPostId: golden, circleId: circle,
                                     reason: "Something else", details: "off topic", myUserId: me)
        XCTAssertTrue(ok)
        ok = await moderation.report(reportedUserId: f.maya.id, messageId: nil, reason: "Spam",
                                     details: "Cheer: \"nope\"", myUserId: me)
        XCTAssertTrue(ok)

        let rows = backend.rows("reports")
        XCTAssertEqual(rows.count, 6)
        XCTAssertTrue(rows.allSatisfy { $0["status"] as? String == "open" }, "every report starts open")
        XCTAssertTrue(rows.allSatisfy { $0["reporter_id"] as? String == me && $0["reported_user_id"] as? String == f.maya.id })
        func row(_ reason: String, _ details: String? = nil) -> [String: Any]? {
            rows.first { $0["reason"] as? String == reason && (details == nil || $0["details"] as? String == details) }
        }
        XCTAssertEqual(row("Harassment or bullying")?["details"] as? String, "keeps messaging me")
        let proof = rows.first { ($0["message_id"] as? String)?.lowercased() == message.uuidString.lowercased() }
        XCTAssertNotNil(proof, "the proof report names the message")
        XCTAssertNil(proof?["details"] as? String, "a blank note is not stored")
        XCTAssertEqual((row("Inappropriate or explicit")?["story_post_id"] as? String)?.lowercased(), post.uuidString.lowercased())
        let commentRow = row("Impersonation")
        XCTAssertEqual((commentRow?["story_comment_id"] as? String)?.lowercased(), comment.uuidString.lowercased())
        let goldenRow = row("Something else")
        XCTAssertEqual((goldenRow?["golden_hour_post_id"] as? String)?.lowercased(), golden.uuidString.lowercased())
        XCTAssertEqual((goldenRow?["circle_id"] as? String)?.lowercased(), circle.uuidString.lowercased())
        XCTAssertEqual(goldenRow?["details"] as? String, "off topic")
        XCTAssertEqual(row("Spam", "Cheer: \"nope\"")?["details"] as? String, "Cheer: \"nope\"")
    }
}
