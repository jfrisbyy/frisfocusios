//
//  MessageGraphTests.swift
//  FrisFocusTests
//
//  VISION §19, proofs and messages, through the real MessageGraphService
//  against the stub server. Two people are two service instances, each
//  signed in as itself. Realtime websockets can't reach the stub, so
//  live delivery is driven through `receiveRealtime(_:)`, the one
//  handler the realtime feed calls for every insert, update and delete,
//  fed the row exactly as the server now holds it. Who may read, write
//  and delete a row is proven by SQL tests (direct_messages.sql,
//  direct_messages_unsend.sql).
//

import XCTest
import UIKit
@testable import FrisFocus

@MainActor
final class MessageGraphTests: StubTestCase {
    private let f = HarnessFixtures.self
    private var me: String { TestHarness.meId }
    private var maya: String { f.maya.id }

    override func setUp() {
        super.setUp()
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
        clearFailedSends()
    }

    override func tearDown() {
        clearFailedSends()
        UserDefaults.standard.removeObject(forKey: "moderation.hiddenProofs.\(TestHarness.meId)")
        super.tearDown()
    }

    nonisolated private func clearFailedSends() {
        for (record, _) in FailedSendStore.loadAll(userId: TestHarness.meId) {
            FailedSendStore.remove(record.id)
        }
    }

    // MARK: Helpers

    private func photoBytes() -> Data { HarnessMedia.still(size: CGSize(width: 120, height: 200)).jpegData(compressionQuality: 0.8)! }

    private func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }

    private func serverRow(_ id: UUID) -> [String: Any]? {
        backend.rows("direct_messages").first { s($0["id"]) == id.uuidString.lowercased() }
    }

    /// The row as the realtime feed would carry it.
    private func realtimeData(_ row: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: row)
    }

    private func waitUntil(_ what: String, timeout: TimeInterval = 8, _ condition: () -> Bool) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition(), Date() < end {
            try? await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertTrue(condition(), "timed out waiting for \(what)")
    }

    private func pushes(to recipient: String) -> [[String: Any]] {
        requests(to: "/functions/v1/send-push", method: "POST")
            .compactMap { $0.bodyJSON as? [String: Any] }
            .filter { s($0["recipientId"]) == recipient }
    }

    /// Maya sends me a photo proof, written straight to the server.
    @discardableResult
    private func mayaSendsProof(minutesAgo: Double = 5) -> UUID {
        let id = UUID()
        let a = min(me, maya), b = max(me, maya)
        let path = "\(a)/\(b)/\(id.uuidString).jpg"
        backend.putBlob("proofs", path, photoBytes())
        backend.insert("direct_messages", [[
            "id": id.uuidString.lowercased(), "sender_id": maya, "recipient_id": me, "kind": "proof",
            "media_path": path, "media_kind": "photo", "body": "First light",
            "created_at": StubBackend.iso(Date().addingTimeInterval(-minutesAgo * 60)),
        ]])
        return id
    }

    // MARK: REQ-214

    /// A photo proof sent from a thread uploads with progress showing on
    /// its pill, writes one proof row to Maya with its media in the
    /// pair's private folder, pings her, and reaches her both on her next
    /// load and live through the realtime handler.
    func testSendProofWritesMessage() async throws {
        signIn()
        let service = MessageGraphService()
        await service.load(myUserId: me)
        let bytes = photoBytes()
        backend.delay("storage:proofs", seconds: 1.0)

        let send = Task { await service.sendProof(to: maya, data: bytes, mediaKind: .photo, durationSeconds: nil, caption: "  Made the 6am class ", myUserId: me) }

        // While the bytes upload: the pill is in the thread, pending, with progress.
        await waitUntil("the optimistic pill with upload progress") {
            service.uploadProgress != nil && service.thread(withFriendId: maya, myUserId: me).count == 1
        }
        let pill = try XCTUnwrap(service.thread(withFriendId: maya, myUserId: me).first)
        XCTAssertTrue(pill.isProof)
        XCTAssertEqual(service.sendState(pill.id), .sending, "the pill reads as sending while it uploads")
        XCTAssertNotNil(service.uploadProgress, "upload progress is showing")
        XCTAssertTrue(backend.rows("direct_messages").isEmpty, "no row before the media lands")

        let handedOff = await send.value
        XCTAssertTrue(handedOff)
        XCTAssertNil(service.uploadProgress, "progress clears once the upload is done")
        XCTAssertFalse(service.showError, service.errorMessage ?? "")

        // The server holds exactly one proof row, addressed to Maya.
        let rows = backend.rows("direct_messages")
        XCTAssertEqual(rows.count, 1)
        let row = try XCTUnwrap(rows.first)
        XCTAssertEqual(s(row["sender_id"]), me)
        XCTAssertEqual(s(row["recipient_id"]), maya)
        XCTAssertEqual(row["kind"] as? String, "proof")
        XCTAssertEqual(row["media_kind"] as? String, "photo")
        XCTAssertEqual(row["body"] as? String, "Made the 6am class", "the caption travels trimmed")
        let path = try XCTUnwrap(row["media_path"] as? String)
        XCTAssertTrue(path.hasPrefix("\(min(me, maya))/\(max(me, maya))/"), "media lives in the pair's folder: \(path)")
        XCTAssertEqual(backend.blob("proofs", path), bytes, "the exact bytes landed in the private proofs bucket")

        // My thread now shows the confirmed proof, delivered.
        let mine = try XCTUnwrap(service.thread(withFriendId: maya, myUserId: me).first)
        XCTAssertEqual(service.thread(withFriendId: maya, myUserId: me).count, 1, "the pill was swapped, not duplicated")
        XCTAssertEqual(mine.id.uuidString.lowercased(), s(row["id"]))
        XCTAssertEqual(service.sendState(mine.id), .delivered)
        XCTAssertEqual(mine.receiptLabel, "Sent")

        // Maya is told.
        await waitUntil("the proof push") { !pushes(to: maya).isEmpty }
        XCTAssertEqual(pushes(to: maya).first?["type"] as? String, "proof")

        // Maya receives it: live, through the realtime handler...
        TestHarness.signIn(userId: maya)
        let live = MessageGraphService()
        await live.receiveRealtime(.inserted(realtimeData(row)), myUserId: maya)
        let arrived = try XCTUnwrap(live.thread(withFriendId: me, myUserId: maya).first)
        XCTAssertTrue(arrived.isProof)
        XCTAssertEqual(arrived.mediaPath, path)
        XCTAssertEqual(live.unreadCount(fromFriendId: me, myUserId: maya), 1, "it arrives unread")

        // ...and on a fresh load, in her inbox under my name.
        let later = MessageGraphService()
        await later.load(myUserId: maya)
        let convo = try XCTUnwrap(later.conversations(myUserId: maya).first)
        XCTAssertEqual(convo.friend.id, me)
        XCTAssertTrue(convo.latest.isProof)
        XCTAssertEqual(convo.unreadCount, 1)
        let signed = await later.signedURL(forMediaPath: path)
        XCTAssertNotNil(signed, "she can mint a signed URL for the media")
    }

    // MARK: REQ-215

    /// A proof whose upload fails stays in the thread as "Not sent · Tap
    /// to retry", survives an app relaunch (a fresh service restores it
    /// from disk), and a retry sends it for real. Delete throws one away
    /// for good.
    func testFailedSendPersistsAndRetries() async throws {
        signIn()
        final class Switch: @unchecked Sendable { var uploadsFail = true }
        let uploads = Switch()
        backend.onRoute { req, _ in
            guard uploads.uploadsFail, req.method == "POST", req.path.hasPrefix("/storage/v1/object/proofs/") else { return nil }
            return .error("storage unavailable", status: 503)
        }

        let first = MessageGraphService()
        await first.load(myUserId: me)
        let bytes = photoBytes()
        let handedOff = await first.sendProof(to: maya, data: bytes, mediaKind: .photo, durationSeconds: nil, caption: "Long run", myUserId: me)
        XCTAssertTrue(handedOff, "a failed upload still leaves the proof in the thread")

        let failed = try XCTUnwrap(first.thread(withFriendId: maya, myUserId: me).first)
        XCTAssertEqual(first.sendState(failed.id), .failed)
        XCTAssertEqual(DirectMessageSendState.failedLine, "Not sent \u{00B7} Tap to retry")
        XCTAssertTrue(backend.rows("direct_messages").isEmpty, "nothing reached the server")
        XCTAssertFalse(first.showError, "the thread owns the retry; no second error is raised")

        // A note that fails too, to be deleted later.
        backend.fail("direct_messages")
        await first.sendNote(to: maya, text: "see you at six", myUserId: me)
        backend.unfail("direct_messages")
        let failedNote = try XCTUnwrap(first.thread(withFriendId: maya, myUserId: me).first { !$0.isProof })
        XCTAssertEqual(first.sendState(failedNote.id), .failed)

        // Relaunch: a brand-new service finds both on disk.
        await waitUntil("both failed sends on disk") { FailedSendStore.loadAll(userId: me).count == 2 }
        let relaunched = MessageGraphService()
        await relaunched.load(myUserId: me)
        let restored = relaunched.thread(withFriendId: maya, myUserId: me)
        XCTAssertEqual(Set(restored.map(\.id)), [failed.id, failedNote.id], "both failed sends survived the relaunch")
        XCTAssertEqual(relaunched.sendState(failed.id), .failed)
        XCTAssertEqual(relaunched.sendState(failedNote.id), .failed)
        XCTAssertEqual(relaunched.conversations(myUserId: me).first?.friend.id, maya, "the thread shows up in the inbox")

        // Delete: the note is gone from the thread and from disk.
        relaunched.discardFailed(failedNote.id)
        XCTAssertFalse(relaunched.thread(withFriendId: maya, myUserId: me).contains { $0.id == failedNote.id })
        await waitUntil("the deleted send off disk") { !FailedSendStore.loadAll(userId: me).contains { $0.record.id == failedNote.id } }

        // Retry, with storage back: the proof goes out for real.
        uploads.uploadsFail = false
        await relaunched.retrySend(failed.id, myUserId: me)
        let rows = backend.rows("direct_messages")
        XCTAssertEqual(rows.count, 1, "the retry sent exactly one message")
        let row = try XCTUnwrap(rows.first)
        XCTAssertEqual(row["kind"] as? String, "proof")
        XCTAssertEqual(row["body"] as? String, "Long run")
        XCTAssertEqual(s(row["recipient_id"]), maya)
        let path = try XCTUnwrap(row["media_path"] as? String)
        XCTAssertEqual(backend.blob("proofs", path), bytes, "the retried upload carried the original bytes")
        let thread = relaunched.thread(withFriendId: maya, myUserId: me)
        XCTAssertEqual(thread.count, 1)
        XCTAssertEqual(relaunched.sendState(thread[0].id), .delivered)
        XCTAssertTrue(relaunched.failedMessageIds.isEmpty)
        await waitUntil("nothing left on disk") { FailedSendStore.loadAll(userId: me).isEmpty }

        // And another relaunch brings back nothing stale.
        let again = MessageGraphService()
        await again.load(myUserId: me)
        XCTAssertEqual(again.thread(withFriendId: maya, myUserId: me).map(\.id), thread.map(\.id))
        XCTAssertTrue(again.failedMessageIds.isEmpty)
    }

    // MARK: REQ-216

    /// I unsend a note and a proof: both rows and the proof's media leave
    /// the server, so they disappear for me at once and for Maya both
    /// live and on her next load. Maya can't unsend what I sent.
    func testUnsend() async throws {
        signIn()
        let mine = MessageGraphService()
        await mine.load(myUserId: me)
        await mine.sendNote(to: maya, text: "wrong thread, sorry", myUserId: me)
        await mine.sendProof(to: maya, data: photoBytes(), mediaKind: .photo, durationSeconds: nil, caption: nil, myUserId: me)
        await mine.sendNote(to: maya, text: "this one stays", myUserId: me)
        let sent = mine.thread(withFriendId: maya, myUserId: me)
        XCTAssertEqual(sent.count, 3)
        let note = try XCTUnwrap(sent.first { $0.body == "wrong thread, sorry" })
        let proof = try XCTUnwrap(sent.first { $0.isProof })
        let path = try XCTUnwrap(proof.mediaPath)
        XCTAssertNotNil(backend.blob("proofs", path))

        // Maya has all three.
        TestHarness.signIn(userId: maya)
        let hers = MessageGraphService()
        await hers.load(myUserId: maya)
        XCTAssertEqual(hers.thread(withFriendId: me, myUserId: maya).count, 3)

        // Maya can't unsend my message: nothing leaves the server.
        await hers.unsend(note, myUserId: maya)
        XCTAssertEqual(backend.rows("direct_messages").count, 3, "the recipient removed the sender's message")
        XCTAssertTrue(hers.thread(withFriendId: me, myUserId: maya).contains { $0.id == note.id })

        // I unsend the note and the proof.
        signIn()
        await mine.unsend(note, myUserId: me)
        await mine.unsend(proof, myUserId: me)
        XCTAssertFalse(mine.showError, mine.errorMessage ?? "")
        XCTAssertEqual(mine.thread(withFriendId: maya, myUserId: me).map(\.body), ["this one stays"], "gone from my thread")
        XCTAssertNil(serverRow(note.id), "the note row left the server")
        XCTAssertNil(serverRow(proof.id), "the proof row left the server")
        XCTAssertNil(backend.blob("proofs", path), "the proof's media left the bucket")
        let deletes = requests(to: "/rest/v1/direct_messages", method: "DELETE")
        XCTAssertEqual(deletes.count, 2)
        XCTAssertTrue(deletes.allSatisfy { s($0.query["sender_id"]?.replacingOccurrences(of: "eq.", with: "")) == me },
                      "every unsend is scoped to my own sends")

        // Maya: live, the realtime handler drops them...
        await hers.receiveRealtime(.deleted(note.id), myUserId: maya)
        await hers.receiveRealtime(.deleted(proof.id), myUserId: maya)
        XCTAssertEqual(hers.thread(withFriendId: me, myUserId: maya).map(\.body), ["this one stays"])
        // ...and a fresh load never brings them back.
        TestHarness.signIn(userId: maya)
        let fresh = MessageGraphService()
        await fresh.load(myUserId: maya)
        XCTAssertEqual(fresh.thread(withFriendId: me, myUserId: maya).map(\.body), ["this one stays"], "gone for her too")
    }

    // MARK: REQ-220

    /// Opening Maya's proof stamps it watched on the server; my pill flips
    /// to "Reply with a proof" and Maya's receipt reads "Opened", live.
    func testOpenMarksWatched() async throws {
        signIn()
        let id = mayaSendsProof()
        let mine = MessageGraphService()
        await mine.load(myUserId: me)
        let proof = try XCTUnwrap(mine.thread(withFriendId: maya, myUserId: me).first)
        XCTAssertFalse(proof.isWatched, "it starts as Tap to view")

        // Maya is watching for the receipt.
        TestHarness.signIn(userId: maya)
        let hers = MessageGraphService()
        await hers.load(myUserId: maya)
        XCTAssertEqual(hers.thread(withFriendId: me, myUserId: maya).first?.receiptLabel, "Sent")

        // I open it (what the player does the moment it appears).
        signIn()
        await mine.markProofWatched(proof, myUserId: me)
        XCTAssertFalse(mine.showError, mine.errorMessage ?? "")
        XCTAssertTrue(try XCTUnwrap(mine.thread(withFriendId: maya, myUserId: me).first).isWatched, "my pill flips at once")
        let row = try XCTUnwrap(serverRow(id))
        XCTAssertNotNil(row["watched_at"] as? String, "watched_at is stamped on the server")
        let patches = requests(to: "/rest/v1/direct_messages", method: "PATCH")
        XCTAssertEqual(patches.count, 1)
        XCTAssertEqual(patches.first?.query["id"]?.lowercased(), "eq.\(id.uuidString.lowercased())", "only this proof is stamped")

        // Opening it again is a no-op.
        await mine.markProofWatched(try XCTUnwrap(mine.thread(withFriendId: maya, myUserId: me).first), myUserId: me)
        XCTAssertEqual(requests(to: "/rest/v1/direct_messages", method: "PATCH").count, 1)

        // Maya's receipt flips live.
        await hers.receiveRealtime(.updated(realtimeData(row)), myUserId: maya)
        XCTAssertEqual(hers.thread(withFriendId: me, myUserId: maya).first?.receiptLabel, "Opened")

        // A sender replaying her own proof never stamps it.
        TestHarness.signIn(userId: maya)
        backend.clearRequests()
        let own = try XCTUnwrap(hers.thread(withFriendId: me, myUserId: maya).first)
        var unwatched = own
        unwatched.watchedAt = nil
        await hers.markProofWatched(unwatched, myUserId: maya)
        XCTAssertTrue(requests(to: "/rest/v1/direct_messages", method: "PATCH").isEmpty)
    }

    /// A reaction from the player lands in the thread as a big-glyph note
    /// to the proof's sender and sends her a push; Hide drops the proof
    /// from this account for good; Report files against that exact proof.
    func testReactionSendsNoteAndPush() async throws {
        signIn()
        let proofId = mayaSendsProof(minutesAgo: 10)
        let otherId = mayaSendsProof(minutesAgo: 8)
        let mine = MessageGraphService()
        await mine.load(myUserId: me)
        let proof = try XCTUnwrap(mine.messages.first { $0.id == proofId })

        let flame = "\u{1F525}"
        await mine.sendReaction(flame, toProof: proof, myUserId: me)
        XCTAssertFalse(mine.showError, mine.errorMessage ?? "")
        let notes = backend.rows("direct_messages").filter { ($0["kind"] as? String) == "note" }
        XCTAssertEqual(notes.count, 1)
        let note = try XCTUnwrap(notes.first)
        XCTAssertEqual(s(note["sender_id"]), me)
        XCTAssertEqual(s(note["recipient_id"]), maya, "the reaction goes to the proof's sender")
        XCTAssertEqual(note["body"] as? String, flame)
        let landed = try XCTUnwrap(mine.thread(withFriendId: maya, myUserId: me).last)
        XCTAssertEqual(landed.body, flame)
        XCTAssertEqual(ProofReaction.match(landed.body)?.symbol, "flame.fill", "it renders as the big glyph, not a bubble")

        await waitUntil("the reaction push") { !pushes(to: maya).isEmpty }
        let push = try XCTUnwrap(pushes(to: maya).first)
        XCTAssertEqual(push["type"] as? String, "note")
        XCTAssertEqual(push["preview"] as? String, flame)

        // Only the player's five glyphs are reactions.
        await mine.sendReaction("lol", toProof: proof, myUserId: me)
        XCTAssertEqual(backend.rows("direct_messages").filter { ($0["kind"] as? String) == "note" }.count, 1)

        // Hide: gone now and after every later sync.
        let moderation = ModerationService()
        await moderation.loadBlocks(myUserId: me)
        let other = try XCTUnwrap(mine.messages.first { $0.id == otherId })
        mine.hideProof(other, moderation: moderation)
        XCTAssertFalse(mine.messages.contains { $0.id == otherId })
        await mine.load(myUserId: me)
        XCTAssertFalse(mine.messages.contains { $0.id == otherId }, "a hidden proof never comes back on reload")
        await mine.receiveRealtime(.updated(realtimeData(try XCTUnwrap(serverRow(otherId)))), myUserId: me)
        XCTAssertFalse(mine.messages.contains { $0.id == otherId }, "nor through the realtime feed")
        XCTAssertNotNil(serverRow(otherId), "hiding is mine alone; Maya's row is untouched")

        // Report: a row naming Maya and this exact proof.
        let filed = await moderation.report(reportedUserId: maya, messageId: proofId, reason: "spam", details: "  not a real moment ", myUserId: me)
        XCTAssertTrue(filed)
        let report = try XCTUnwrap(backend.rows("reports").first)
        XCTAssertEqual(s(report["reporter_id"]), me)
        XCTAssertEqual(s(report["reported_user_id"]), maya)
        XCTAssertEqual(s(report["message_id"]), proofId.uuidString.lowercased())
        XCTAssertEqual(report["details"] as? String, "not a real moment")
    }
}
