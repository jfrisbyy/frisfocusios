//
//  GroveTests.swift
//  FrisFocusTests
//
//  Groves (VISION §9): up to four people focusing together, live through
//  focus_blocks / focus_participants. Friends' trees show only a coarse
//  tier; invites reach friends mid-session; cheers, streak and history.
//

import XCTest
import SwiftUI
@testable import FrisFocus

@MainActor
final class GroveTests: StubTestCase {

    private var maya: UUID { RemoteIDMapper.localUUID(forRemoteId: HarnessFixtures.maya.id) }
    private var jun: UUID { RemoteIDMapper.localUUID(forRemoteId: HarnessFixtures.jun.id) }
    private var ola: UUID { RemoteIDMapper.localUUID(forRemoteId: HarnessFixtures.ola.id) }

    /// Signed in with Maya, Jun and Ola as friends, the sync running.
    private func signedInStore() async -> (Store, SocialSyncService) {
        signIn()
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
        let store = FocusFixture.store()
        store.friends = []
        store.cheers = []
        let social = SocialSyncService()
        await social.start(myUserId: TestHarness.meId, store: store)
        await waitFor("friends") { store.friends.count == 3 }
        backend.clearRequests()
        return (store, social)
    }

    private func controller(_ store: Store, _ name: String = #function) -> FocusSessionController {
        FocusSessionController(
            store: store,
            blocking: FocusBlockingService(backend: FakeScreenTime(status: .unavailable), defaults: FocusFixture.defaults(name)),
            activity: FocusActivityManager(publisher: RecordingActivityPublisher()),
            canopyTotal: 26
        )
    }

    /// Sets a participant's row the way their own device would.
    private func setPresence(_ remoteId: String, state: String, tier: String) {
        let rows = backend.rows("focus_participants").map { row -> [String: Any] in
            guard row["user_id"] as? String == remoteId else { return row }
            var r = row
            r["state"] = state
            r["leaf_tier"] = tier
            r["updated_at"] = StubBackend.iso(Date())
            return r
        }
        backend.setRows("focus_participants", rows)
    }

    private func pushes(to remoteId: String) -> [[String: Any]] {
        requests(to: "/functions/v1/send-push", method: "POST")
            .compactMap { $0.bodyJSON as? [String: Any] }
            .filter { $0["recipientId"] as? String == remoteId }
    }

    // MARK: REQ-110

    /// A grove of up to four: friends' trees render full / thinning /
    /// sparse from their published tier, never a leaf count — and my own
    /// device publishes only the tier.
    func testCoarseTierOnly() async throws {
        let (store, social) = await signedInStore()
        let c = controller(store)
        c.begin(plannedDuration: 25 * 60, label: nil, attachments: [])
        // A fourth friend id is dropped: four trees at most.
        store.startSharedFocusBlock(friendIds: [maya, jun, ola, UUID()], plannedDuration: 25 * 60)
        XCTAssertEqual(store.activeSharedFocusBlock?.participantIds.count, 4, "me plus three friends")
        await waitFor("participant rows") { self.backend.rows("focus_participants").count == 4 }

        // Each friend's device publishes its own coarse state.
        setPresence(HarnessFixtures.maya.id, state: "inBlock", tier: "full")
        setPresence(HarnessFixtures.jun.id, state: "inBlock", tier: "thinning")
        setPresence(HarnessFixtures.ola.id, state: "steppedAway", tier: "sparse")
        await social.refreshGrove()

        let roster = store.groveRoster(myFallenLeafIDs: [0, 1, 2, 3, 4, 5], friendIds: [maya, jun, ola])
        XCTAssertEqual(roster.count, 4)
        XCTAssertEqual(roster[0].fallenLeafIDs.count, 6, "my own tree keeps its exact leaves locally")
        let friends = Dictionary(uniqueKeysWithValues: roster.dropFirst().map { ($0.id, $0) })
        XCTAssertEqual(friends[maya]?.tier, .full)
        XCTAssertEqual(friends[jun]?.tier, .thinning)
        XCTAssertEqual(friends[ola]?.tier, .sparse)
        XCTAssertEqual(friends[ola]?.isSteppedAway, true)
        for p in roster.dropFirst() {
            XCTAssertTrue(p.fallenLeafIDs.isEmpty, "\(p.name)'s tree draws no individual leaves")
            XCTAssertNil(p.stateCaption.rangeOfCharacter(from: .decimalDigits), "\(p.name)'s caption has no count: \(p.stateCaption)")
        }

        // What my device sends after leaves fall: a tier, never a count.
        backend.clearRequests()
        for _ in 0..<5 {
            _ = c.handleScenePhase(.background)
            _ = c.handleScenePhase(.active)
        }
        await waitFor("presence updates") { self.requests(to: "/rest/v1/focus_participants", method: "PATCH").count >= 10 }
        let bodies = requests(to: "/rest/v1/focus_participants", method: "PATCH").compactMap { $0.bodyJSON as? [String: Any] }
        for body in bodies {
            XCTAssertEqual(Set(body.keys), ["state", "leaf_tier", "updated_at"], "only coarse presence leaves the phone")
            XCTAssertTrue(["full", "thinning", "sparse"].contains(body["leaf_tier"] as? String ?? ""))
        }
        XCTAssertEqual(bodies.last?["leaf_tier"] as? String, "thinning", "five of 26 leaves reads as thinning")

        // The tier boundaries.
        XCTAssertEqual(LeafTier.bucket(leavesFallen: 4, of: 26), .full)
        XCTAssertEqual(LeafTier.bucket(leavesFallen: 5, of: 26), .thinning)
        XCTAssertEqual(LeafTier.bucket(leavesFallen: 12, of: 26), .sparse)
        c.finish()
    }

    // MARK: REQ-111

    /// Inviting a friend into a running solo session (it blossoms into a
    /// grove on the same timer) and into a live grove: the friend gets
    /// the invite push, shows as invited, then in-block once they join.
    func testInviteIntoRunningSession() async throws {
        let (store, social) = await signedInStore()
        let solo = controller(store, "solo")
        let t0 = Date()
        let session = solo.begin(plannedDuration: 45 * 60, label: "Thesis", attachments: [], now: t0)

        // Invite Maya mid-session: the grove picks up the running session.
        let grove = controller(store, "grove")
        let resumed = grove.begin(plannedDuration: 25 * 60, label: nil, attachments: [])
        XCTAssertEqual(resumed.id, session.id, "the same session keeps running")
        XCTAssertEqual(resumed.startedAt, session.startedAt, "the timer doesn't restart")
        store.startSharedFocusBlock(friendIds: [maya], plannedDuration: resumed.plannedDuration, label: resumed.label)
        let block = try XCTUnwrap(store.activeSharedFocusBlock)

        await waitFor("Maya's invite push") { !self.pushes(to: HarnessFixtures.maya.id).isEmpty }
        let push = try XCTUnwrap(pushes(to: HarnessFixtures.maya.id).first)
        XCTAssertEqual(push["type"] as? String, "focus_invite")
        XCTAssertEqual(push["preview"] as? String, "Thesis")
        let blockRow = try XCTUnwrap(backend.rows("focus_blocks").first)
        XCTAssertEqual(blockRow["id"] as? String, block.id.uuidString)
        XCTAssertEqual(blockRow["host_id"] as? String, TestHarness.meId)
        XCTAssertEqual(blockRow["planned_minutes"] as? Int, 45)

        // Maya shows as invited — a waiting tree.
        await waitFor("Maya invited") { store.focusPresences.contains { $0.userId == self.maya && $0.state == .invited } }
        XCTAssertEqual(store.groveRoster(myFallenLeafIDs: [], friendIds: [maya]).last?.isWaiting, true)

        // Maya's device joins.
        setPresence(HarnessFixtures.maya.id, state: "inBlock", tier: "full")
        await social.refreshGrove()
        XCTAssertEqual(store.focusPresences.first { $0.userId == maya }?.state, .inBlock)
        let joined = try XCTUnwrap(store.groveRoster(myFallenLeafIDs: [], friendIds: [maya]).last)
        XCTAssertFalse(joined.isWaiting, "in-block once she joins")
        XCTAssertEqual(joined.stateCaption, "STILL IN")

        // Inviting Jun into the live grove.
        XCTAssertTrue(store.groveInvitableFriends.contains { $0.id == jun })
        store.inviteFriendToActiveGrove(jun)
        XCTAssertEqual(store.activeSharedFocusBlock?.participantIds, [store.currentUserId, maya, jun])
        XCTAssertEqual(store.focusPresences.first { $0.userId == jun }?.state, .invited, "Jun's waiting tree appears at once")
        await waitFor("Jun's invite push") { !self.pushes(to: HarnessFixtures.jun.id).isEmpty }
        XCTAssertEqual(pushes(to: HarnessFixtures.jun.id).first?["type"] as? String, "focus_invite")
        let junRow = backend.rows("focus_participants").first { $0["user_id"] as? String == HarnessFixtures.jun.id }
        XCTAssertEqual(junRow?["state"] as? String, "invited")
        XCTAssertEqual(junRow?["block_id"] as? String, block.id.uuidString)
        setPresence(HarnessFixtures.jun.id, state: "inBlock", tier: "full")
        await social.refreshGrove()
        XCTAssertEqual(store.focusPresences.first { $0.userId == jun }?.state, .inBlock)

        // Already in: no second invite.
        let before = pushes(to: HarnessFixtures.maya.id).count
        store.inviteFriendToActiveGrove(maya)
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(pushes(to: HarnessFixtures.maya.id).count, before)
        grove.finish()
    }

    // MARK: REQ-369

    /// A thinning friend can be nudged back with a cheer; sessions
    /// together build the co-focus streak and the grove history.
    func testCheerStreakHistory() async throws {
        let (store, social) = await signedInStore()
        let c = controller(store)
        c.begin(plannedDuration: 25 * 60, label: "Reading", attachments: [])
        store.startSharedFocusBlock(friendIds: [maya, jun], plannedDuration: 25 * 60, label: "Reading")
        await waitFor("participant rows") { self.backend.rows("focus_participants").count == 3 }
        setPresence(HarnessFixtures.maya.id, state: "steppedAway", tier: "thinning")
        setPresence(HarnessFixtures.jun.id, state: "inBlock", tier: "full")
        await social.refreshGrove()

        // Maya's tree thins: she can be nudged back. Jun, full and in, isn't nudged.
        let roster = store.groveRoster(myFallenLeafIDs: [], friendIds: [maya, jun])
        let mayaTree = try XCTUnwrap(roster.first { $0.id == maya })
        let junTree = try XCTUnwrap(roster.first { $0.id == jun })
        XCTAssertTrue(mayaTree.canNudgeBack)
        XCTAssertFalse(junTree.canNudgeBack)
        let mayaFriend = try XCTUnwrap(store.friends.first { $0.id == maya })
        backend.clearRequests()
        store.sendCheer(to: mayaFriend, message: "Come back, the grove is still here")
        await waitFor("cheer sent") { !self.requests(to: "/rest/v1/cheers", method: "POST").isEmpty }
        let cheer = try XCTUnwrap(requests(to: "/rest/v1/cheers", method: "POST").first?.bodyJSON as? [String: Any])
        XCTAssertEqual(cheer["recipient_id"] as? String, HarnessFixtures.maya.id)
        XCTAssertEqual(cheer["message"] as? String, "Come back, the grove is still here")
        await waitFor("cheer push") { self.pushes(to: HarnessFixtures.maya.id).contains { $0["type"] as? String == "cheer" } }

        // End today's grove; add yesterday's and an older one with Maya.
        c.finish()
        XCTAssertNil(store.activeSharedFocusBlock)
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: Date())!
        let fourDaysAgo = cal.date(byAdding: .day, value: -4, to: Date())!
        store.sharedFocusBlocks += [
            SharedFocusBlock(hostId: maya, label: "Study hall", startedAt: yesterday, plannedDuration: 45 * 60,
                             participantIds: [maya, store.currentUserId], endedAt: yesterday.addingTimeInterval(2700)),
            SharedFocusBlock(hostId: store.currentUserId, label: "Old one", startedAt: fourDaysAgo, plannedDuration: 30 * 60,
                             participantIds: [store.currentUserId, maya], endedAt: fourDaysAgo.addingTimeInterval(1800)),
        ]

        // Streak: today and yesterday in a row (the gap breaks the older one off).
        XCTAssertEqual(store.coFocusStreak(with: maya), 2)
        XCTAssertEqual(store.coFocusStreak(with: jun), 1, "Jun only joined today")
        XCTAssertEqual(store.coFocusStreak(with: ola), 0, "never focused with Ola")

        // History: every grove, newest first, with the minutes summed.
        XCTAssertEqual(store.recentGroves.map(\.label), ["Reading", "Study hall", "Old one"])
        XCTAssertEqual(store.totalGroveMinutes, 25 + 45 + 30)
        XCTAssertEqual(store.mostRecentGroveFriendId(), maya)
    }
}
