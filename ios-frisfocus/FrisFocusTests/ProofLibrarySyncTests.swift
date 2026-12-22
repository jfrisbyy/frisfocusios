//
//  ProofLibrarySyncTests.swift
//  FrisFocusTests
//
//  REQ-224 (VISION §20): the library's row syncs on any connection; its
//  media waits for an unmetered one.
//

import XCTest
@testable import FrisFocus

@MainActor
final class ProofLibrarySyncTests: StubTestCase {

    private func waitUntil(_ timeout: TimeInterval = 8, _ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(for: .milliseconds(100)) }
    }

    /// Let the sync's own queueing hop (a recorded proof reaches its queue on the main actor) land.
    private func queued() async { try? await Task.sleep(for: .milliseconds(200)) }

    private func libraryObjects() -> [String] { backend.blobPaths("proof-library") }
    private func libraryUploads() -> [StubRequestRecord] {
        backend.requests.filter { $0.path.contains("/storage/v1/object/proof-library/") && ($0.method == "POST" || $0.method == "PUT") }
    }

    func testMediaWaitsForUnmetered() async throws {
        signIn()
        let store = Store()
        store.appMode = .clean
        store.proofLibrary = []
        UserDefaults.standard.removeObject(forKey: "proofLibrarySync.pendingRows")
        UserDefaults.standard.removeObject(forKey: "proofLibrarySync.pendingMedia")
        UserDefaults.standard.removeObject(forKey: "proofLibrarySync.initialPush.\(TestHarness.meId)")

        // Cellular.
        let connection = FakeConnection(unmetered: false)
        let sync = ProofLibrarySyncService(connection: { connection })
        await sync.start(myUserId: TestHarness.meId, store: store)

        let data = Data(repeating: 9, count: 4_096) + Data([0xFF, 0xD9])
        let id = try XCTUnwrap(store.recordProofToLibrary(.photo(data), source: .saved))
        await queued()
        await sync.flushNow()

        // The row went up; the bytes did not.
        func row() -> [String: Any]? {
            backend.rows("proof_library").first { StubBackend.str($0["id"])?.lowercased() == id.uuidString.lowercased() }
        }
        XCTAssertNotNil(row(), "the row syncs on any connection")
        XCTAssertEqual(row()?["user_id"] as? String, TestHarness.meId)
        XCTAssertNil(row()?["media_path"] as? String, "no media path until the media lands")
        XCTAssertTrue(libraryUploads().isEmpty, "no bytes over a metered connection")
        XCTAssertTrue(libraryObjects().isEmpty, "nothing in the bucket")
        XCTAssertNil(store.proofLibrary.first { $0.id == id }?.mediaPath)

        // Wi-Fi: the waiting media uploads and the row is patched to point at it.
        connection.set(unmetered: true)
        await waitUntil { store.proofLibrary.first { $0.id == id }?.mediaPath != nil }
        let path = try XCTUnwrap(store.proofLibrary.first { $0.id == id }?.mediaPath, "uploaded once on Wi-Fi")
        XCTAssertTrue(path.hasPrefix(TestHarness.meId + "/"), "stored under my folder: \(path)")
        XCTAssertEqual(backend.blob("proof-library", path), data, "the exact bytes reached the library bucket")
        XCTAssertEqual(row()?["media_path"] as? String, path)
        XCTAssertEqual(libraryUploads().count, 1)

        // Back on cellular a second proof's row still goes; its media waits again.
        connection.set(unmetered: false)
        await Task.yield()
        let second = try XCTUnwrap(store.recordProofToLibrary(.photo(data + Data([1])), source: .saved))
        await queued()
        await sync.flushNow()
        XCTAssertTrue(backend.rows("proof_library").contains { StubBackend.str($0["id"])?.lowercased() == second.uuidString.lowercased() },
                      "the second row syncs on cellular")
        XCTAssertEqual(libraryUploads().count, 1, "still only the first upload")
        sync.stop()
    }
}
