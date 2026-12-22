//
//  CircleBlockTests.swift
//  FrisFocusTests
//
//  REQ-191, VISION §15 Decision: two members who block each other both
//  stay in the circle, but neither sees the other's presence or progress
//  there (clips are filtered by the server's story rules). Everyone
//  else's stays visible.
//

import XCTest
@testable import FrisFocus

@MainActor
final class CircleBlockTests: StubTestCase {

    func testBlockedHiddenInCircle() async throws {
        signIn()
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
        HarnessFixtures.seedCircle(backend)
        let me = TestHarness.meId, maya = HarnessFixtures.maya.id, jun = HarnessFixtures.jun.id
        let cid = HarnessFixtures.circleId
        backend.insert("circle_members", [["circle_id": cid, "user_id": jun, "role": "member"]])
        let task = try XCTUnwrap(backend.rows("circle_tasks").first?["id"] as? String)
        let today = CircleGraphService.dayKey()
        backend.insert("circle_task_completions", [me, maya, jun].map {
            ["circle_id": cid, "task_id": task, "user_id": $0, "completed_on": today]
        })
        backend.insert("circle_contributions", [me, maya, jun].map {
            ["circle_id": cid, "user_id": $0, "amount": 2]
        })
        // Maya and I are on opposite sides of a block: the server's
        // filter_not_blocked leaves her out for me, and me out for her.
        let blockedPair: Set<String> = [me, maya]
        backend.onRPC("filter_not_blocked") { args, userId, _ in
            let ids = (args["candidate_ids"] as? [String]) ?? []
            guard let userId, blockedPair.contains(userId) else { return .json(ids) }
            return .json(ids.filter { !blockedPair.contains($0) })
        }

        for (viewer, other) in [(me, maya), (maya, me)] {
            signIn(viewer)
            let service = CircleGraphService()
            await service.load(myUserId: viewer)
            let circle = try XCTUnwrap(service.circles.first { $0.id.uuidString.lowercased() == cid },
                                       "\(viewer) is still in the circle")
            XCTAssertTrue(circle.members.contains { $0.id == other }, "both stay members")
            XCTAssertEqual(circle.hiddenMemberIds, [other])
            XCTAssertFalse(circle.visibleMembers.contains { $0.id == other }, "no presence across the block")
            XCTAssertTrue(circle.visibleMembers.contains { $0.id == jun })
            XCTAssertEqual(Set(circle.completions.map(\.userId)), [viewer, jun], "no check-offs across the block")
            XCTAssertEqual(Set(circle.contributions.map(\.userId)), [viewer, jun], "no contributions across the block")
            XCTAssertEqual(circle.todayCount(userId: other, on: today), 0)
            XCTAssertEqual(circle.contributionTotal, 4)
        }

        // Jun, outside the block, still sees all three.
        signIn(jun)
        let junService = CircleGraphService()
        await junService.load(myUserId: jun)
        let junView = try XCTUnwrap(junService.circles.first)
        XCTAssertTrue(junView.hiddenMemberIds.isEmpty)
        XCTAssertEqual(Set(junView.completions.map(\.userId)), [me, maya, jun])
        XCTAssertEqual(junView.contributionTotal, 6)
    }
}
