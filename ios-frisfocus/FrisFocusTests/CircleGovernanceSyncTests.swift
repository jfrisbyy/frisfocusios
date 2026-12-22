//
//  CircleGovernanceSyncTests.swift
//  FrisFocus
//
//  REQ-187 / REQ-357, VISION §15 "governance must sync": what the owner
//  (or an admin) changes on one device is what every other member's
//  device shows after it refreshes. Each test acts as the owner on one
//  CircleGraphService, then signs in as Maya (a plain member) on a fresh
//  one, the way her own phone would load.
//
//  Fixture: "Morning Pages" (me = owner, Maya = member, two tasks).
//

import XCTest
@testable import FrisFocus

@MainActor
final class CircleGovernanceSyncTests: StubTestCase {

    private let circleId = UUID(uuidString: HarnessFixtures.circleId)!
    private var maya: String { HarnessFixtures.maya.id }
    private var jun: String { HarnessFixtures.jun.id }

    private func ownerDevice() async -> CircleGraphService {
        signIn()
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
        HarnessFixtures.seedCircle(backend)
        let s = CircleGraphService()
        await s.load(myUserId: TestHarness.meId)
        XCTAssertNotNil(s.circles.first { $0.id == circleId }, "owner loads the circle")
        return s
    }

    /// Maya's phone, freshly loaded from the server.
    private func memberDevice(_ who: String? = nil) async -> SharedCircle? {
        let id = who ?? maya
        signIn(id)
        let s = CircleGraphService()
        await s.load(myUserId: id)
        return s.circles.first { $0.id == circleId }
    }

    private func requireMember(_ who: String? = nil, file: StaticString = #filePath, line: UInt = #line) async throws -> SharedCircle {
        let seen = await memberDevice(who)
        return try XCTUnwrap(seen, "the member's device loads the circle", file: file, line: line)
    }

    func testProposalsSetting() async throws {
        let owner = await ownerDevice()
        let before = await memberDevice()
        XCTAssertEqual(before?.membersCanPropose, false)

        signIn()
        await owner.setMembersCanPropose(circleId: circleId, true, myUserId: TestHarness.meId)
        XCTAssertFalse(owner.showError, owner.errorMessage ?? "")
        let after = await memberDevice()
        XCTAssertEqual(after?.membersCanPropose, true, "Maya's device shows proposals turned on")

        // A member can't flip it (refused before the network).
        signIn(maya)
        let mayaService = CircleGraphService()
        await mayaService.load(myUserId: maya)
        backend.clearRequests()
        await mayaService.setMembersCanPropose(circleId: circleId, false, myUserId: maya)
        XCTAssertTrue(mayaService.showError)
        XCTAssertTrue(requests(to: "/rest/v1/circles", method: "PATCH").isEmpty)
        let still = await memberDevice()
        XCTAssertEqual(still?.membersCanPropose, true)
    }

    func testTaskRequestQueue() async throws {
        let owner = await ownerDevice()
        await owner.setMembersCanPropose(circleId: circleId, true, myUserId: TestHarness.meId)

        // Maya proposes two from her phone.
        signIn(maya)
        let mayaService = CircleGraphService()
        await mayaService.load(myUserId: maya)
        let sent1 = await mayaService.proposeTask(circleId: circleId, title: "Stretch", myUserId: maya)
        let sent2 = await mayaService.proposeTask(circleId: circleId, title: "Cold shower", myUserId: maya)
        XCTAssertTrue(sent1 && sent2, mayaService.errorMessage ?? "")

        // The owner's device sees the queue after a refresh.
        signIn()
        await owner.load(myUserId: TestHarness.meId)
        let queue = try XCTUnwrap(owner.circles.first { $0.id == circleId }?.taskRequests)
        XCTAssertEqual(queue.map(\.title), ["Stretch", "Cold shower"])
        XCTAssertEqual(queue.first?.requesterId, maya)

        await owner.approveTaskRequest(queue[0], myUserId: TestHarness.meId)
        await owner.rejectTaskRequest(queue[1], myUserId: TestHarness.meId)

        // Maya's device: the approved one is on the shared list, the queue is empty.
        let after = try await requireMember()
        XCTAssertTrue(after.tasks.map(\.title).contains("Stretch"), "approved idea joins the list for everyone")
        XCTAssertFalse(after.tasks.map(\.title).contains("Cold shower"))
        XCTAssertTrue(after.taskRequests.isEmpty, "answered requests leave the queue")
        let stored = backend.rows("circle_task_requests").map { ($0["title"] as? String ?? "", $0["status"] as? String ?? "") }
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: stored), ["Stretch": "approved", "Cold shower": "rejected"],
                       "requests are answered, never deleted")

        // With proposals off, a member's idea is refused.
        signIn()
        await owner.setMembersCanPropose(circleId: circleId, false, myUserId: TestHarness.meId)
        signIn(maya)
        await mayaService.load(myUserId: maya)
        let refused = await mayaService.proposeTask(circleId: circleId, title: "Late", myUserId: maya)
        XCTAssertFalse(refused)
    }

    func testLayerChange() async throws {
        let owner = await ownerDevice()
        // Add a shared number: parallel → hybrid.
        await owner.setCircleKind(circleId: circleId, kind: .hybrid, unit: "pages", target: 300, myUserId: TestHarness.meId)
        XCTAssertFalse(owner.showError, owner.errorMessage ?? "")
        var seen = try await requireMember()
        XCTAssertEqual(seen.kind, .hybrid, "Maya's device shows the added layer")
        XCTAssertEqual(seen.collectiveTarget, 300)
        XCTAssertEqual(seen.collectiveUnit, "pages")

        // Set the list aside: hybrid → collective. Tasks sleep, not vanish.
        signIn()
        await owner.load(myUserId: TestHarness.meId)
        await owner.setCircleKind(circleId: circleId, kind: .collective, myUserId: TestHarness.meId)
        seen = try await requireMember()
        XCTAssertEqual(seen.kind, .collective, "Maya's device shows the layer set aside")
        XCTAssertEqual(seen.tasks.count, 2, "a set-aside list keeps its tasks")
    }

    func testChapters() async throws {
        let owner = await ownerDevice()
        await owner.setCircleKind(circleId: circleId, kind: .hybrid, unit: "pages", target: 300, myUserId: TestHarness.meId)
        signIn()
        await owner.load(myUserId: TestHarness.meId)
        await owner.setCircleKind(circleId: circleId, kind: .witness, myUserId: TestHarness.meId)
        signIn()
        await owner.load(myUserId: TestHarness.meId)
        await owner.setCircleKind(circleId: circleId, kind: .parallel, myUserId: TestHarness.meId)

        let seen = try await requireMember()
        XCTAssertEqual(seen.chapters.map(\.title), ["Shared list", "Two goals", "Just present", "Shared list"],
                       "Maya's device shows the same timeline")
        XCTAssertEqual(seen.chapters.map(\.outcome), [.setAside, .setAside, .returned, .ongoing])
        XCTAssertEqual(seen.chapters.filter(\.isCurrent).count, 1, "exactly one current chapter")
        XCTAssertEqual(backend.rows("circle_chapters").count, 4, "chapters are recorded on the server")

        // Maya's own service, not just a snapshot, carries the same story.
        signIn(maya)
        let mayaService = CircleGraphService()
        await mayaService.load(myUserId: maya)
        XCTAssertEqual(mayaService.circles.first?.chapters.count, 4)
    }

    func testRolesAndSettingsSync() async throws {
        let owner = await ownerDevice()
        // Jun joins so there's someone to promote and a member to watch.
        backend.insert("circle_members", [["circle_id": HarnessFixtures.circleId, "user_id": jun, "role": "member"]])
        await owner.load(myUserId: TestHarness.meId)

        await owner.setRole(circleId: circleId, userId: maya, role: .admin, myUserId: TestHarness.meId)
        await owner.updateCircleSharing(circleId: circleId, visibility: "public", joinRule: "approval",
                                        description: "Three pages a day", myUserId: TestHarness.meId)
        await owner.setHeaderPhoto(circleId: circleId, url: "https://example.test/h.jpg", myUserId: TestHarness.meId)
        XCTAssertFalse(owner.showError, owner.errorMessage ?? "")

        // Jun's device shows all of it.
        let junSees = try await requireMember(jun)
        XCTAssertEqual(junSees.role(of: maya), "admin", "promotion syncs")
        XCTAssertEqual(junSees.visibility, "public")
        XCTAssertEqual(junSees.joinRule, "approval")
        XCTAssertEqual(junSees.descriptionText, "Three pages a day")
        XCTAssertEqual(junSees.headerUrl, "https://example.test/h.jpg")

        // A plain member is refused every one of them before the network.
        signIn(jun)
        let junService = CircleGraphService()
        await junService.load(myUserId: jun)
        backend.clearRequests()
        await junService.setRole(circleId: circleId, userId: maya, role: .member, myUserId: jun)
        XCTAssertTrue(junService.showError); junService.showError = false
        await junService.setHeaderPhoto(circleId: circleId, url: nil, myUserId: jun)
        XCTAssertTrue(junService.showError); junService.showError = false
        await junService.setMembersCanPropose(circleId: circleId, true, myUserId: jun)
        XCTAssertTrue(junService.showError)
        XCTAssertTrue(requests(to: "/rest/v1/circle_members", method: "PATCH").isEmpty)
        XCTAssertTrue(requests(to: "/rest/v1/circles", method: "PATCH").isEmpty)

        // The admin (Maya) can change the header; demotion by the owner syncs back.
        signIn(maya)
        let mayaService = CircleGraphService()
        await mayaService.load(myUserId: maya)
        await mayaService.setHeaderPhoto(circleId: circleId, url: "https://example.test/h2.jpg", myUserId: maya)
        XCTAssertFalse(mayaService.showError, mayaService.errorMessage ?? "")
        signIn()
        await owner.load(myUserId: TestHarness.meId)
        await owner.setRole(circleId: circleId, userId: maya, role: .member, myUserId: TestHarness.meId)
        let final = try await requireMember(jun)
        XCTAssertEqual(final.headerUrl, "https://example.test/h2.jpg", "the admin's photo syncs")
        XCTAssertEqual(final.role(of: maya), "member", "demotion syncs")
    }
}
