//
//  NotesSyncTests.swift
//  FrisFocusTests
//
//  REQ-120: notes sync offline-first (VISION §10, §28). Edits made with
//  no connection queue on the phone and upload when it comes back; when
//  two phones edited the same note, the later edit wins on both; the
//  first sync after a sign-in pushes every note already on the phone.
//
//  The second phone is the stub server's `notes` row it would have
//  written (same table, same columns, same stamp), so the test reads
//  what this phone does with it.
//

import XCTest
@testable import FrisFocus

@MainActor
final class NotesSyncTests: StubTestCase {

    private let queueKeys = [
        "notesSync.pendingNotes", "notesSync.pendingNoteDeletes", "notesSync.pendingFolders",
        "notesSync.pendingFolderDeletes", "notesSync.uploadedMedia",
    ]

    override func setUp() {
        super.setUp()
        let d = UserDefaults.standard
        queueKeys.forEach { d.removeObject(forKey: $0) }
        d.removeObject(forKey: "notesSync.initialPush.\(TestHarness.meId)")
    }

    private func emptyStore() -> Store {
        let store = Store()
        store.wipeForAccountChange()
        store.appMode = .clean
        store.notes = []
        store.folders = []
        return store
    }

    private func remoteNote(_ id: UUID) -> [String: Any]? {
        backend.rows("notes").first { ($0["id"] as? String)?.lowercased() == id.uuidString.lowercased() }
    }

    private func remoteBody(_ id: UUID) -> String? { remoteNote(id)?["body"] as? String }

    /// Let the Store's fire-and-forget sync hooks land.
    private func settle() async throws { try await Task.sleep(for: .milliseconds(100)) }

    private func row(_ id: UUID, body: String, updated: Date, created: Date) -> [String: Any] {
        [
            "id": id.uuidString, "user_id": TestHarness.meId, "body": body, "label": NSNull(),
            "folder_id": NSNull(), "is_pinned": false, "tags": [String](), "voice_memos": [Any](),
            "photos": [Any](), "created_at": StubBackend.iso(created), "updated_at": StubBackend.iso(updated),
        ]
    }

    func testOfflineQueue() async throws {
        signIn()
        let store = emptyStore()
        let sync = NotesSyncService()
        await sync.start(myUserId: TestHarness.meId, store: store)

        // No connection: the note is written and edited on the phone.
        backend.setOffline(true)
        let note = Note(body: "Written on the train")
        store.addNote(note)
        var edited = store.notes.first { $0.id == note.id }!
        edited.body = "Written on the train, then a second line"
        store.updateNote(edited)
        let folder = store.addFolder(name: "Trips", colorKey: .blue)
        try await settle()
        await sync.flushNow()
        XCTAssertNil(remoteNote(note.id), "nothing reached the server while offline")
        XCTAssertTrue(store.notes.contains { $0.id == note.id }, "the note is kept on the phone")

        // The queue survives the app going away.
        let pending = try JSONDecoder().decode([UUID].self,
                                               from: XCTUnwrap(UserDefaults.standard.data(forKey: "notesSync.pendingNotes")))
        XCTAssertTrue(pending.contains(note.id), "the edit is queued on disk")

        // A later launch with the connection back sends the queued work.
        backend.setOffline(false)
        let relaunched = NotesSyncService()
        await relaunched.start(myUserId: TestHarness.meId, store: store)
        XCTAssertEqual(remoteBody(note.id), "Written on the train, then a second line")
        XCTAssertTrue(backend.rows("note_folders").contains { ($0["name"] as? String) == "Trips" },
                      "the queued folder uploaded too")
        XCTAssertEqual(backend.rows("note_folders").count, 1)
        XCTAssertNotNil(folder)
        let after = try JSONDecoder().decode([UUID].self,
                                             from: XCTUnwrap(UserDefaults.standard.data(forKey: "notesSync.pendingNotes")))
        XCTAssertTrue(after.isEmpty, "the queue empties once the upload lands")
    }

    func testLatestWins() async throws {
        signIn()
        let created = Date().addingTimeInterval(-3600)
        let older = Note(id: UUID(), createdAt: created, body: "first draft")
        let newer = Note(id: UUID(), createdAt: created, body: "first draft")
        backend.insert("notes", [
            row(older.id, body: "first draft", updated: created, created: created),
            row(newer.id, body: "first draft", updated: created, created: created),
        ])

        let store = emptyStore()
        let sync = NotesSyncService()
        await sync.start(myUserId: TestHarness.meId, store: store)
        XCTAssertEqual(store.notes.count, 2, "both notes restored")

        // Both phones go offline and edit both notes.
        backend.setOffline(true)
        // Note A: this phone edits first, the other phone later.
        var a = store.notes.first { $0.id == older.id }!
        a.body = "this phone, earlier"
        store.updateNote(a)
        // Note B: the other phone edits first, this phone later.
        let otherEarlier = Date().addingTimeInterval(-60)
        try await Task.sleep(for: .milliseconds(50))
        var b = store.notes.first { $0.id == newer.id }!
        b.body = "this phone, later"
        store.updateNote(b)
        try await settle()
        let otherLater = Date().addingTimeInterval(60)

        // The other phone reconnects first and uploads its edits.
        backend.setOffline(false)
        backend.setRows("notes", [
            row(older.id, body: "other phone, later", updated: otherLater, created: created),
            row(newer.id, body: "other phone, earlier", updated: otherEarlier, created: created),
        ])

        // This phone reconnects (foreground: pull, then flush).
        _ = await sync.pullRemote()
        await sync.flushNow()

        XCTAssertEqual(store.notes.first { $0.id == older.id }?.body, "other phone, later",
                       "the other phone's later edit wins on this phone")
        XCTAssertEqual(remoteBody(older.id), "other phone, later",
                       "this phone's earlier queued edit did not overwrite the later one")
        XCTAssertEqual(store.notes.first { $0.id == newer.id }?.body, "this phone, later")
        XCTAssertEqual(remoteBody(newer.id), "this phone, later",
                       "this phone's later edit replaces the other phone's earlier one")

        // A second pull settles nothing back the wrong way.
        _ = await sync.pullRemote()
        XCTAssertEqual(store.notes.first { $0.id == older.id }?.body, "other phone, later")
        XCTAssertEqual(store.notes.first { $0.id == newer.id }?.body, "this phone, later")
    }

    func testFirstSyncPushesAll() async throws {
        // Notes written before signing in.
        let store = emptyStore()
        let folder = store.addFolder(name: "Ideas", colorKey: .green)
        var inFolder = Note(body: "In a folder")
        inFolder.folderId = folder.id
        store.addNote(inFolder)
        store.addNote(Note(body: "Loose thought"))
        store.addNote(Note(body: "Another one"))
        try await settle()
        XCTAssertTrue(backend.rows("notes").isEmpty)

        signIn()
        let sync = NotesSyncService()
        await sync.start(myUserId: TestHarness.meId, store: store)

        let bodies = Set(backend.rows("notes").compactMap { $0["body"] as? String })
        XCTAssertEqual(bodies, ["In a folder", "Loose thought", "Another one"], "every local note went up")
        XCTAssertTrue(backend.rows("notes").allSatisfy { ($0["user_id"] as? String) == TestHarness.meId })
        XCTAssertEqual(backend.rows("note_folders").compactMap { $0["name"] as? String }, ["Ideas"])
        XCTAssertEqual((remoteNote(inFolder.id)?["folder_id"] as? String)?.lowercased(),
                       folder.id.uuidString.lowercased())

        // Only the first sync does the full push: a later start on the
        // same install doesn't resend untouched notes.
        backend.clearRequests()
        let again = NotesSyncService()
        await again.start(myUserId: TestHarness.meId, store: store)
        XCTAssertTrue(requests(to: "/rest/v1/notes", method: "POST").isEmpty)
    }
}
