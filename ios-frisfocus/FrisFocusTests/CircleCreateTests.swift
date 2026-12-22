//
//  CircleCreateTests.swift
//  FrisFocusTests
//
//  REQ-175, VISION §15 Decision "invite-and-accept everywhere": a circle
//  created with friends seats only its creator; each friend gets a
//  pending invitation and joins when they accept. Both create paths are
//  covered: the synced create flow (CircleGraphService) and the local
//  Store mirror's up-sync (SocialSyncService).
//

import XCTest
@testable import FrisFocus

@MainActor
final class CircleCreateTests: StubTestCase {

    private func memberRows(_ circleId: String) -> [[String: Any]] {
        backend.rows("circle_members").filter { StubBackend.norm(StubBackend.str($0["circle_id"])) == circleId.lowercased() }
    }

    private func invitationRows(_ circleId: String) -> [[String: Any]] {
        backend.rows("circle_invitations").filter { StubBackend.norm(StubBackend.str($0["circle_id"])) == circleId.lowercased() }
    }

    func testCreateInvitesNotEnrolls() async throws {
        signIn()
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
        let maya = HarnessFixtures.maya.id, jun = HarnessFixtures.jun.id

        // The create flow.
        let service = CircleGraphService()
        let ok = await service.createCircle(
            name: "Morning run", kind: .parallel, isOngoing: true, endDate: nil,
            taskTitles: ["Run a mile"], collectiveUnit: nil, collectiveTarget: nil,
            memberIds: [maya, jun], myUserId: TestHarness.meId
        )
        XCTAssertTrue(ok, service.errorMessage ?? "create failed")
        let created = try XCTUnwrap(service.lastCreatedCircleId).uuidString
        XCTAssertEqual(memberRows(created).map { StubBackend.str($0["user_id"]) }, [TestHarness.meId],
                       "only the creator is a member")
        XCTAssertEqual(memberRows(created).first?["role"] as? String, "owner")
        XCTAssertEqual(Set(invitationRows(created).map { StubBackend.str($0["invitee_id"]) ?? "" }), [maya, jun],
                       "each friend gets an invitation")
        XCTAssertTrue(invitationRows(created).allSatisfy { $0["status"] as? String == "pending" })
        XCTAssertFalse(requests(to: "/rest/v1/circle_members", method: "POST").contains { req in
            let rows = (req.bodyJSON as? [[String: Any]]) ?? [(req.bodyJSON as? [String: Any]) ?? [:]]
            return rows.contains { ($0["user_id"] as? String) != TestHarness.meId }
        }, "no membership row is ever written for a friend")

        // The friend sees an invitation, not a circle, until they accept.
        signIn(maya)
        let mayaDevice = CircleGraphService()
        await mayaDevice.load(myUserId: maya)
        XCTAssertFalse(mayaDevice.circles.contains { $0.id.uuidString == created })
        let invite = try XCTUnwrap(mayaDevice.invitations.first { $0.circleId.uuidString == created })
        await mayaDevice.acceptInvitation(invite, myUserId: maya)
        XCTAssertTrue(mayaDevice.circles.contains { $0.id.uuidString == created }, "accepting joins")

        // The local mirror's up-sync invites the same way.
        signIn()
        backend.clearRequests()
        let store = FocusFixture.store()
        let social = SocialSyncService()
        await social.start(myUserId: TestHarness.meId, store: store)
        await waitFor("friends") { store.friends.count == 3 }
        let mayaLocal = social.localId(forRemote: maya)
        let local = store.createCircle(name: "Pages", type: .parallel, memberFriendIds: [mayaLocal],
                                       timeframe: .ongoing, taskTitles: ["Write"])
        let localId = local.id.uuidString
        await waitFor("invitation up-synced") { !self.invitationRows(localId).isEmpty }
        XCTAssertEqual(memberRows(localId).map { StubBackend.str($0["user_id"]) }, [TestHarness.meId])
        XCTAssertEqual(invitationRows(localId).map { StubBackend.str($0["invitee_id"]) }, [maya])
    }
}
