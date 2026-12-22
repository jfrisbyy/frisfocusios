//
//  ProofLibraryTests.swift
//  FrisFocusTests
//
//  VISION §20. REQ-222: the library is what you made, never what you were
//  sent. REQ-225: deleting from the library removes only the library copy
//  (row, object and local file); the proof already sent stays with its
//  recipient.
//

import XCTest
@testable import FrisFocus

@MainActor
final class ProofLibraryTests: StubTestCase {

    private let maya = HarnessFixtures.maya.id

    private func freshStore() -> Store {
        for key in ["proofLibrarySync.pendingRows", "proofLibrarySync.pendingMedia", "proofLibrarySync.refusedMedia",
                    "proofLibrarySync.initialPush.\(TestHarness.meId)"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        let store = Store()
        store.appMode = .clean
        store.proofLibrary = []
        store.directShares = []
        store.storyPosts = []
        return store
    }

    private func photo(_ seed: UInt8) -> Data {
        Data(repeating: seed, count: 2_048) + Data([0xFF, 0xD9])
    }

    private func waitUntil(_ timeout: TimeInterval = 8, _ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(for: .milliseconds(100)) }
    }

    /// A message from Maya to me carrying a proof, in the private proofs bucket.
    private func receivedProof(id: String) -> [String: Any] {
        [
            "id": id, "sender_id": maya, "recipient_id": TestHarness.meId,
            "kind": "proof", "body": "from Maya",
            "media_path": "\(maya)/\(id).jpg", "media_kind": "photo",
            "created_at": StubBackend.iso(Date().addingTimeInterval(-600)),
        ]
    }

    // MARK: REQ-222

    func testOwnOnly() async throws {
        signIn()
        let store = freshStore()

        // Two proofs I made: one kept, one sent to a friend.
        let kept = try XCTUnwrap(store.recordProofToLibrary(.photo(photo(1)), source: .saved))
        let sent = try XCTUnwrap(store.recordProofToLibrary(
            .photo(photo(2)), source: .posted, context: ProofLibraryContext(sharedTo: [.friend])))

        // One I made on another phone: only its row is on the account.
        let elsewhere = UUID()
        backend.insert("proof_library", [[
            "id": elsewhere.uuidString.lowercased(), "user_id": TestHarness.meId,
            "captured_at": StubBackend.iso(Date().addingTimeInterval(-86_400)),
            "kind": "photo", "shared_to": [String](),
        ]])
        // Someone else's library row, and two proofs people sent me.
        let theirs = UUID()
        backend.insert("proof_library", [[
            "id": theirs.uuidString.lowercased(), "user_id": maya,
            "captured_at": StubBackend.iso(Date().addingTimeInterval(-3_600)),
            "kind": "photo", "shared_to": [String](),
        ]])
        backend.insert("direct_messages", [
            receivedProof(id: "00000000-0000-4000-8000-0000000000a1"),
            receivedProof(id: "00000000-0000-4000-8000-0000000000a2"),
        ])

        // The library loads: the sync restores my archive, and the messages arrive.
        let sync = ProofLibrarySyncService()
        await sync.start(myUserId: TestHarness.meId, store: store)
        let messages = MessageGraphService()
        await messages.load(myUserId: TestHarness.meId)
        XCTAssertEqual(messages.messages.filter { $0.mediaPath != nil }.count, 2, "control: the received proofs did arrive")
        await sync.refresh()
        await sync.flushNow()

        XCTAssertEqual(Set(store.proofLibrary.map(\.id)), [kept, sent, elsewhere],
                       "every proof I made, on this phone or another, and nothing else")
        XCTAssertFalse(store.proofLibrary.contains { $0.id == theirs }, "another person's row is not mine")
        XCTAssertFalse(store.proofLibrary.contains { $0.mediaPath?.hasPrefix(maya) == true },
                       "nothing points at a proof I received")

        // What went up under my name is only mine.
        let uploaded = Set(requests(to: "/rest/v1/proof_library", method: "POST").flatMap { record -> [String] in
            let rows = (record.bodyJSON as? [[String: Any]]) ?? (record.bodyJSON as? [String: Any]).map { [$0] } ?? []
            return rows.compactMap { $0["user_id"] as? String }
        })
        XCTAssertEqual(uploaded, [TestHarness.meId])
        sync.stop()
    }

    // MARK: REQ-225

    func testDeleteLibraryCopyOnly() async throws {
        signIn()
        let store = freshStore()
        let sync = ProofLibrarySyncService(connection: { AlwaysCheapConnection() })
        await sync.start(myUserId: TestHarness.meId, store: store)

        // A proof I made and sent: the message holds the recipient's copy.
        let id = try XCTUnwrap(store.recordProofToLibrary(
            .photo(photo(7)), source: .posted, context: ProofLibraryContext(sharedTo: [.friend])))
        let sentMessageId = "00000000-0000-4000-8000-0000000000b1"
        let sentPath = "\(TestHarness.meId)/\(sentMessageId).jpg"
        backend.insert("direct_messages", [[
            "id": sentMessageId, "sender_id": TestHarness.meId, "recipient_id": maya,
            "kind": "proof", "body": "", "media_path": sentPath, "media_kind": "photo",
            "created_at": StubBackend.iso(Date()),
        ]])
        backend.putBlob("proofs", sentPath, photo(7))

        // Also a second library proof that must survive.
        let other = try XCTUnwrap(store.recordProofToLibrary(.photo(photo(8)), source: .saved))
        try? await Task.sleep(for: .milliseconds(300))
        await sync.flushNow()
        let item = try XCTUnwrap(store.proofLibrary.first { $0.id == id })
        let objectPath = try XCTUnwrap(item.mediaPath, "the media reached the account's library bucket")
        let localFile = try XCTUnwrap(item.url)
        XCTAssertNotNil(backend.blob("proof-library", objectPath))
        XCTAssertTrue(FileManager.default.fileExists(atPath: localFile.path))
        XCTAssertTrue(backend.rows("proof_library").contains { StubBackend.str($0["id"])?.lowercased() == id.uuidString.lowercased() })

        // Delete from the library.
        store.deleteProofLibraryItem(id)
        await sync.deletionsSettled()

        XCTAssertFalse(store.proofLibrary.contains { $0.id == id })
        XCTAssertFalse(FileManager.default.fileExists(atPath: localFile.path), "the local copy is gone")
        XCTAssertFalse(backend.rows("proof_library").contains { StubBackend.str($0["id"])?.lowercased() == id.uuidString.lowercased() },
                       "the library row is gone")
        XCTAssertNil(backend.blob("proof-library", objectPath), "the library object is gone")

        // The recipient keeps theirs; so does everything else in the library.
        XCTAssertTrue(backend.rows("direct_messages").contains { StubBackend.str($0["id"]) == sentMessageId },
                      "the sent message is untouched")
        XCTAssertNotNil(backend.blob("proofs", sentPath), "the recipient's media is untouched")
        XCTAssertTrue(store.proofLibrary.contains { $0.id == other }, "other library proofs stay")
        XCTAssertTrue(backend.rows("proof_library").contains { StubBackend.str($0["id"])?.lowercased() == other.uuidString.lowercased() })
        XCTAssertTrue(ProofLibraryCopy.deleteConfirmMessage.contains("only your library copy"))
        XCTAssertTrue(ProofLibraryCopy.deleteConfirmMessage.contains("stay with the people who got them"))
        sync.stop()
    }
}
