//
//  DirectSendTests.swift
//  FrisFocusTests
//
//  VISION §22: sending a share or capture to chosen friends must actually
//  deliver it, as a proof in each friend's inbox (`direct_messages`),
//  through the same MessageGraphService the Proofs inbox uses. "Sent to…"
//  is only said after it landed; what didn't go through is kept, with its
//  retry, in that friend's thread.
//
//  Fixture: me (Robin) with friends Maya, Jun and Ola on the stub server.
//

import XCTest
@testable import FrisFocus

@MainActor
final class DirectSendTests: StubTestCase {
    private let f = HarnessFixtures.self
    private var me: String { TestHarness.meId }
    private var live: [SocialSyncService] = []

    override func setUp() {
        super.setUp()
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
        clearFailedSends()
    }

    override func tearDown() {
        for s in live { s.stop() }
        live = []
        clearFailedSends()
        super.tearDown()
    }

    nonisolated private func clearFailedSends() {
        for (record, _) in FailedSendStore.loadAll(userId: TestHarness.meId) {
            FailedSendStore.remove(record.id)
        }
    }

    // MARK: Helpers

    private func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }
    private func photoBytes() -> Data { HarnessMedia.still(size: CGSize(width: 120, height: 200)).jpegData(compressionQuality: 0.8)! }

    /// My phone, synced: a Store whose friends are the real three.
    private func myPhone() async -> (Store, SocialSyncService, MessageGraphService) {
        signIn()
        let store = FocusFixture.store()
        store.friends = []
        store.directShares = []
        let social = SocialSyncService()
        live.append(social)
        await social.start(myUserId: me, store: store)
        await waitFor("friends load") { store.friends.count == 3 }
        let messages = MessageGraphService()
        await messages.load(myUserId: me)
        return (store, social, messages)
    }

    private func friend(_ store: Store, _ person: (id: String, name: String, handle: String)) throws -> Friend {
        try XCTUnwrap(store.friends.first { $0.displayName == person.name }, "\(person.name) is a friend")
    }

    private func proofRows(to recipient: String) -> [[String: Any]] {
        backend.rows("direct_messages").filter { s($0["recipient_id"]) == recipient && $0["kind"] as? String == "proof" }
    }

    private func send(_ data: Data, to friends: [Friend], store: Store, social: SocialSyncService,
                      messages: MessageGraphService) async -> DirectSendReport {
        await DirectSendService.send(
            data: data, type: .photo, durationSeconds: nil, caption: nil,
            friendIds: friends.map(\.id), store: store, social: social, messages: messages, myUserId: me)
    }

    // MARK: REQ-241

    /// Each chosen friend receives the card as a proof row with its media
    /// in the pair's private folder, is pushed, and sees it in their inbox.
    func testSendToFriendsUsesMessageGraph() async throws {
        let (store, social, messages) = await myPhone()
        let maya = try friend(store, f.maya), jun = try friend(store, f.jun)
        let bytes = photoBytes()

        let report = await send(bytes, to: [maya, jun], store: store, social: social, messages: messages)
        XCTAssertEqual(Set(report.delivered), [maya.id, jun.id])
        XCTAssertTrue(report.notDelivered.isEmpty)
        XCTAssertTrue(report.allDelivered)

        for person in [f.maya, f.jun] {
            let rows = proofRows(to: person.id)
            XCTAssertEqual(rows.count, 1, "\(person.name) has the proof")
            let row = try XCTUnwrap(rows.first)
            XCTAssertEqual(s(row["sender_id"]), me)
            XCTAssertEqual(row["media_kind"] as? String, "photo")
            let path = try XCTUnwrap(row["media_path"] as? String)
            XCTAssertTrue(path.hasPrefix("\(min(me, person.id))/\(max(me, person.id))/"), "the pair's private folder: \(path)")
            XCTAssertEqual(backend.blob("proofs", path), bytes, "the card's bytes landed in the proofs bucket")
        }
        XCTAssertTrue(proofRows(to: f.ola.id).isEmpty, "a friend who wasn't chosen gets nothing")

        // Each is pushed.
        let pushes = requests(to: "/functions/v1/send-push", method: "POST").compactMap { $0.bodyJSON as? [String: Any] }
        for person in [f.maya, f.jun] {
            XCTAssertTrue(pushes.contains { s($0["recipientId"]) == person.id && $0["type"] as? String == "proof" },
                          "\(person.name) was told")
        }

        // And it is in Maya's own inbox, from me, unread.
        signIn(f.maya.id)
        let hers = MessageGraphService()
        await hers.load(myUserId: f.maya.id)
        let convo = try XCTUnwrap(hers.conversations(myUserId: f.maya.id).first { $0.friend.id == me })
        XCTAssertTrue(convo.latest.isProof)
        XCTAssertEqual(convo.unreadCount, 1)

        // The friend's page counts what really went out, once each.
        XCTAssertEqual(store.directShares.filter { $0.recipientFriendId == maya.id }.count, 1)
        XCTAssertEqual(store.directShares.filter { $0.recipientFriendId == jun.id }.count, 1)
    }

    /// "Sent to…" is composed only from what landed: not while the upload
    /// is still running, not when it failed; failures are kept for retry.
    func testToastOnlyAfterSuccess() async throws {
        let (store, social, messages) = await myPhone()
        let maya = try friend(store, f.maya), jun = try friend(store, f.jun)
        let bytes = photoBytes()
        let names: (UUID) -> String = { store.friend(by: $0)?.displayName ?? "?" }
        let summary: ([String]) -> String = { $0.joined(separator: " + ") }

        // 1. While the upload runs there is nothing to announce yet.
        backend.delay("storage:proofs", seconds: 1.0)
        let sending = Task { await self.send(bytes, to: [maya], store: store, social: social, messages: messages) }
        await waitFor("the upload to be in flight") { messages.uploadProgress != nil || messages.isWorking }
        XCTAssertTrue(proofRows(to: f.maya.id).isEmpty, "nothing has landed mid-upload")
        let landed = await sending.value
        XCTAssertEqual(DirectSendService.toast(for: landed, names: names, summary: summary), "Sent to \(maya.displayName)")
        XCTAssertEqual(proofRows(to: f.maya.id).count, 1, "and the line only came once it had")

        // 2. A send that fails: no "Sent to", the thread holds it with its retry.
        backend.delay("storage:proofs", seconds: 0)
        backend.fail("direct_messages")
        let failed = await send(bytes, to: [jun], store: store, social: social, messages: messages)
        backend.unfail("direct_messages")
        XCTAssertEqual(failed.notDelivered, [jun.id])
        XCTAssertTrue(failed.delivered.isEmpty)
        let line = try XCTUnwrap(DirectSendService.toast(for: failed, names: names, summary: summary))
        XCTAssertFalse(line.contains("Sent to"), line)
        XCTAssertTrue(line.contains(jun.displayName) && line.contains("retry"), line)
        XCTAssertTrue(proofRows(to: f.jun.id).isEmpty, "the server has nothing for Jun yet")
        XCTAssertTrue(store.directShares.filter { $0.recipientFriendId == jun.id }.isEmpty,
                      "an undelivered send is not counted as exchanged")

        let pill = try XCTUnwrap(messages.thread(withFriendId: f.jun.id, myUserId: me).first)
        XCTAssertEqual(messages.sendState(pill.id), .failed)
        XCTAssertEqual(DirectMessageSendState.failedLine, "Not sent \u{00B7} Tap to retry")
        await waitFor("the failed send on disk") { FailedSendStore.loadAll(userId: self.me).count == 1 }

        // 3. A mixed send names both, in that order of truth.
        backend.fail("direct_messages")
        let mixedFail = await send(bytes, to: [jun], store: store, social: social, messages: messages)
        backend.unfail("direct_messages")
        var mixed = DirectSendReport()
        mixed.delivered = landed.delivered
        mixed.notDelivered = mixedFail.notDelivered
        let mixedLine = try XCTUnwrap(DirectSendService.toast(for: mixed, names: names, summary: summary))
        XCTAssertTrue(mixedLine.hasPrefix("Sent to \(maya.displayName)"), mixedLine)
        XCTAssertTrue(mixedLine.contains(jun.displayName), mixedLine)

        // 4. Retry from the thread delivers it for real.
        let retryId = try XCTUnwrap(messages.thread(withFriendId: f.jun.id, myUserId: me).first { messages.sendState($0.id) == .failed }).id
        await messages.retrySend(retryId, myUserId: me)
        XCTAssertEqual(proofRows(to: f.jun.id).count, 1, "the retry reached Jun")
    }
}
