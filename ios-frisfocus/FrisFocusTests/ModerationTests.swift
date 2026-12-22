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
}
