//
//  DataSafetyTests.swift
//  FrisFocusTests
//
//  REQ-275 (VISION §28): corrupt or unreadable local data is said out
//  loud ("Some of your history didn't load. It's still saved, don't
//  re-enter it yet.") and never overwrites the cloud copy. A slice that
//  would not read stays held back from every sync service until the
//  account's copy has been pulled back, so a partial or empty stand-in
//  can't go up over the only good copy.
//

import XCTest
@testable import FrisFocus

@MainActor
final class DataSafetyTests: StubTestCase {
    private nonisolated var me: String { TestHarness.meId }

    override func setUp() {
        super.setUp()
        let d = UserDefaults.standard
        for key in d.dictionaryRepresentation().keys
        where ["seasonSync.", "notesSync.", "proofLibrarySync.", "recovery."].contains(where: key.hasPrefix) {
            d.removeObject(forKey: key)
        }
        d.removeObject(forKey: "store.decodeFailures.v1")
        d.removeObject(forKey: "store.syncHold.v1")
        HarnessFixtures.seedMe(backend)
    }

    override func tearDown() {
        let d = UserDefaults.standard
        d.removeObject(forKey: "store.decodeFailures.v1")
        d.removeObject(forKey: "store.syncHold.v1")
        super.tearDown()
    }

    private func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }

    private func cloudPayload(_ slice: String) -> String? {
        backend.rows("season_sync").first { ($0["slice_key"] as? String) == slice }?["payload"] as? String
    }

    /// A phone with a real season, board and journal, fully synced.
    private func healthySyncedPhone() async throws -> (season: Season, tasks: [FFTask], notes: [Note]) {
        let store = Store()
        store.wipeForAccountChange()
        // The wipe drops the model-version stamp; a throwaway Store puts it
        // back so a later Store() reads what the test wrote.
        _ = Store()
        store.appMode = .clean
        var season = Store.seedSeason()
        season.name = "The Season That Must Survive"
        store.currentSeason = season
        store.tasks = Store.seedTasks()
        store.logEntries = []
        store.notes = []
        store.folders = []
        store.flushPendingSaves()
        let notes = [Note(body: "First entry"), Note(body: "Second entry")]
        let seasonSync = SeasonSyncService()
        let notesSync = NotesSyncService()
        await seasonSync.start(myUserId: me, store: store)
        await notesSync.start(myUserId: me, store: store)
        for note in notes { store.addNote(note) }
        try await Task.sleep(for: .milliseconds(200))
        await notesSync.flushNow()
        seasonSync.stop()
        notesSync.stop()
        XCTAssertNotNil(cloudPayload("season"), "the first, healthy session reached the cloud")
        XCTAssertEqual(backend.rows("notes").count, 2)
        return (season, Store.seedTasks(), notes)
    }

    /// The bytes on disk go bad, the way a bad write or a model change would.
    private func corruptLocalData(keepingOneTask tasks: [FFTask]) throws {
        let d = UserDefaults.standard
        d.set(Data("{not a season".utf8), forKey: "currentSeason")
        let valid = try JSONSerialization.jsonObject(with: JSONEncoder().encode([tasks[0]]))
        let mixed = try JSONSerialization.data(withJSONObject: (valid as! [Any]) + ["not a task"])
        d.set(mixed, forKey: "tasks")
        d.set(Data("[{broken".utf8), forKey: "notes")
        d.removeObject(forKey: "store.decodeFailures.v1")
        d.removeObject(forKey: "store.syncHold.v1")
    }

    func testCorruptDataDoesNotOverwriteCloud() async throws {
        signIn()
        let healthy = try await healthySyncedPhone()
        let cloudSeason = cloudPayload("season")
        let cloudTasks = cloudPayload("tasks")
        let cloudNotes = backend.rows("notes").map { s($0["body"]) }.sorted()
        XCTAssertEqual(cloudNotes, ["First entry", "Second entry"])

        try corruptLocalData(keepingOneTask: healthy.tasks)

        // The app launches on the damaged data and says so.
        let relaunched = Store()
        XCTAssertEqual(Store.unreadableDataMessage,
                       "Some of your history didn't load. It's still saved \u{2014} don't re-enter it yet.")
        XCTAssertTrue(["currentSeason", "tasks", "notes"].allSatisfy { relaunched.unreadableDataKeys.contains($0) },
                      "the warning names what didn't load: \(relaunched.unreadableDataKeys)")
        XCTAssertNotNil(UserDefaults.standard.data(forKey: "recovery.currentSeason"), "the unreadable bytes are kept")
        XCTAssertNotNil(UserDefaults.standard.data(forKey: "recovery.notes"))
        XCTAssertEqual(relaunched.tasks.count, 1, "only the one readable task came back from disk")
        XCTAssertTrue(relaunched.syncIsHeld(.tasks))

        // Dismissing the warning does not lift the protection.
        relaunched.acknowledgeUnreadableData()
        XCTAssertTrue(relaunched.unreadableDataKeys.isEmpty)
        XCTAssertTrue(relaunched.syncIsHeld(.tasks), "the cloud stays protected after the warning is dismissed")

        // Sync starts on the damaged phone.
        backend.clearRequests()
        let seasonSync = SeasonSyncService()
        let notesSync = NotesSyncService()
        await seasonSync.start(myUserId: me, store: relaunched)
        await notesSync.start(myUserId: me, store: relaunched)
        await seasonSync.flushNow()
        await notesSync.flushNow()

        // Whatever went up, the unreadable stand-in did not: the cloud still
        // holds the whole record, and every write carries all of it.
        for table in ["note_folders"] {
            for method in ["POST", "PATCH", "DELETE"] {
                XCTAssertTrue(requests(to: "/rest/v1/\(table)", method: method).isEmpty, "\(table) saw a \(method)")
            }
        }
        XCTAssertTrue(requests(to: "/rest/v1/notes", method: "POST").isEmpty, "the journal was written to")
        XCTAssertTrue(requests(to: "/rest/v1/notes", method: "DELETE").isEmpty)
        XCTAssertEqual(backend.rows("notes").map { s($0["body"]) }.sorted(), cloudNotes, "the cloud journal is untouched")
        func cloudTaskTitles() throws -> Set<String> {
            Set(try JSONDecoder().decode([FFTask].self, from: Data((cloudPayload("tasks") ?? "").utf8)).map(\.title))
        }
        XCTAssertEqual(try cloudTaskTitles(), Set(healthy.tasks.map(\.title)), "the cloud board is whole")
        XCTAssertTrue((cloudPayload("season") ?? "").contains(healthy.season.name), "the cloud season is whole")
        for post in requests(to: "/rest/v1/season_sync", method: "POST") {
            let body = post.bodyJSON as? [String: Any]
            if body?["slice_key"] as? String == "tasks" {
                let sent = try JSONDecoder().decode([FFTask].self, from: Data((body?["payload"] as? String ?? "").utf8))
                XCTAssertEqual(Set(sent.map(\.title)), Set(healthy.tasks.map(\.title)), "a write never carries a partial board")
            }
            if body?["slice_key"] as? String == "season" {
                XCTAssertTrue((body?["payload"] as? String ?? "").contains(healthy.season.name), "a write never carries an empty season")
            }
        }
        for post in requests(to: "/rest/v1/season_cards", method: "POST") {
            XCTAssertTrue(String(decoding: post.body ?? Data(), as: UTF8.self).contains(healthy.season.name),
                          "the published card is never an empty one")
        }

        // And the cloud copy came home instead.
        XCTAssertEqual(relaunched.currentSeason.name, healthy.season.name)
        XCTAssertEqual(Set(relaunched.tasks.map(\.title)), Set(healthy.tasks.map(\.title)))
        XCTAssertEqual(Set(relaunched.notes.map(\.body)), Set(healthy.notes.map(\.body)))
        XCTAssertFalse(relaunched.syncIsHeld(.tasks), "once the cloud copy is back, sync is free again")

        seasonSync.stop()
        notesSync.stop()
    }

    /// The cloud copy can't be read by this build either (a newer build
    /// wrote it). Whatever the person does meanwhile, the phone's partial
    /// stand-in does not replace it.
    func testHeldSliceNeverUploads() async throws {
        signIn()
        let tasks = Store.seedTasks()
        let future = "[{\"someFutureShape\":true}]"
        backend.insert("season_sync", [[
            "user_id": me, "slice_key": "tasks", "payload": future,
            "updated_at": StubBackend.iso(Date().addingTimeInterval(-3600)),
        ]])
        _ = Store()   // stamps the model version so the next Store() keeps what is written below
        let d = UserDefaults.standard
        let valid = try JSONSerialization.jsonObject(with: JSONEncoder().encode([tasks[0]]))
        d.set(try JSONSerialization.data(withJSONObject: (valid as! [Any]) + ["not a task"]), forKey: "tasks")
        d.removeObject(forKey: "currentSeason")

        let store = Store()
        XCTAssertTrue(store.syncIsHeld(.tasks))
        let sync = SeasonSyncService()
        await sync.start(myUserId: me, store: store)
        XCTAssertTrue(sync.hasAttemptedRestore)

        // The person checks something off: the slice is queued and flushed.
        var edited = store.tasks
        edited[0].title = "Edited while the cloud copy is out of reach"
        store.tasks = edited
        store.flushPendingSaves()
        await sync.flushNow()

        XCTAssertTrue(requests(to: "/rest/v1/season_sync", method: "POST").isEmpty, "no upload while the slice is held")
        XCTAssertEqual(cloudPayload("tasks"), future, "the cloud copy is untouched")
        XCTAssertTrue(store.syncIsHeld(.tasks), "the hold stays until the cloud copy can be read")
        sync.stop()
    }
}
