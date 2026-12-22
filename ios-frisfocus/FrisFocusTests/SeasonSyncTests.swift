//
//  SeasonSyncTests.swift
//  FrisFocusTests
//
//  The cloud season restore after a sign-in (VISION §2.4, §28).
//

import XCTest
@testable import FrisFocus

@MainActor
final class SeasonSyncTests: StubTestCase {

    private func encode<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    /// A store with nothing on it, as a phone that just signed in.
    private func emptyStore() -> Store {
        let store = Store()
        store.wipeForAccountChange()
        // The wipe drops the model-version stamp; a throwaway Store puts it
        // back, so a later Store() reads what the test wrote instead of
        // clearing it as a stale DEBUG shape.
        _ = Store()
        store.appMode = .clean
        return store
    }

    /// REQ-314: the restore was slow, the person went on and built a
    /// season; when the account's old season finally arrives it must not
    /// replace what they made — even when its stamp reads newer (another
    /// phone's clock running ahead).
    func testLateRestoreDoesNotClobber() async throws {
        signIn()
        let ahead = StubBackend.iso(Date().addingTimeInterval(10 * 60))
        backend.insert("season_sync", [
            ["user_id": TestHarness.meId, "slice_key": "season", "payload": try encode(Store.seedSeason()), "updated_at": ahead],
            ["user_id": TestHarness.meId, "slice_key": "tasks", "payload": try encode(Store.seedTasks()), "updated_at": ahead],
        ])
        let cloudSeason = Store.seedSeason().name
        backend.delay("season_sync", seconds: 3)

        let store = emptyStore()
        let sync = SeasonSyncService()
        let started = Task { await sync.start(myUserId: TestHarness.meId, store: store) }

        // The restore is out and slow.
        let end = Date().addingTimeInterval(5)
        while !sync.isRestoring, Date() < end { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(sync.isRestoring, "the restore should be in flight")

        // Meanwhile the person builds a season through the quick path.
        store.commitColdStart(ColdStartResult(
            board: [ColdStartFinalTask(label: "Morning walk", blurb: "", lifeArea: .body, band: .normal,
                                       bandRank: 0, value: 10, isCustom: true, subDirection: nil)],
            directionTitles: ["Health & Fitness"], milestones: ["Walk every day in January"],
            seasonName: "Built While Waiting", endMode: .openEnded, endDate: nil, dailyTarget: 10
        ))
        XCTAssertEqual(store.currentSeason.name, "Built While Waiting")

        // The old season lands late.
        await started.value
        XCTAssertFalse(sync.isRestoring)
        XCTAssertTrue(sync.hasAttemptedRestore)
        XCTAssertNotEqual(cloudSeason, "Built While Waiting")

        XCTAssertEqual(store.currentSeason.name, "Built While Waiting", "the late restore replaced the season the person built")
        XCTAssertEqual(store.currentSeason.milestones.map(\.title), ["Walk every day in January"])
        XCTAssertEqual(store.tasks.map(\.title), ["Morning walk"], "the late restore replaced the person's board")

        // And what they built is what the account keeps.
        try await Task.sleep(for: .seconds(4))
        let rows = backend.rows("season_sync").filter { ($0["slice_key"] as? String) == "season" }
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue((rows.first?["payload"] as? String ?? "").contains("Built While Waiting"),
                      "the account should now hold the season the person built")
    }

    /// A restore that is merely slow, with nothing built meanwhile,
    /// still brings the account's season back.
    func testLateRestoreStillRestoresAnEmptyPhone() async throws {
        signIn()
        let stamp = StubBackend.iso(Date().addingTimeInterval(-3600))
        backend.insert("season_sync", [
            ["user_id": TestHarness.meId, "slice_key": "season", "payload": try encode(Store.seedSeason()), "updated_at": stamp],
            ["user_id": TestHarness.meId, "slice_key": "tasks", "payload": try encode(Store.seedTasks()), "updated_at": stamp],
        ])
        backend.delay("season_sync", seconds: 2)

        let store = emptyStore()
        let sync = SeasonSyncService()
        await sync.start(myUserId: TestHarness.meId, store: store)
        XCTAssertEqual(store.currentSeason.name, Store.seedSeason().name)
        XCTAssertEqual(Set(store.tasks.map(\.title)), Set(Store.seedTasks().map(\.title)))
    }

    // MARK: Offline-first upload (REQ-153, REQ-350)

    /// Forget this account's sync bookkeeping (queues, stamps, snapshots,
    /// tombstones) so each test starts from a phone that never synced.
    private func clearSyncState() {
        let d = UserDefaults.standard
        for key in d.dictionaryRepresentation().keys where key.hasPrefix("seasonSync.") {
            d.removeObject(forKey: key)
        }
    }

    /// A phone holding the seeded season, renamed so it can't be mistaken
    /// for any fallback.
    private func seededStore(name: String = "Kept On This Phone") -> Store {
        let store = emptyStore()
        var season = Store.seedSeason()
        season.name = name
        store.currentSeason = season
        store.tasks = Store.seedTasks()
        store.logEntries = []
        store.flushPendingSaves()
        return store
    }

    private func seasonUpserts() -> [StubRequestRecord] {
        requests(to: "/rest/v1/season_sync", method: "POST")
    }

    private func uploadedSlices() -> [String] {
        seasonUpserts().flatMap { record -> [String] in
            if let one = record.bodyJSON as? [String: Any] { return [one["slice_key"] as? String ?? ""] }
            return ((record.bodyJSON as? [[String: Any]]) ?? []).map { $0["slice_key"] as? String ?? "" }
        }
    }

    private func cloudPayload(_ slice: String) -> String? {
        backend.rows("season_sync").first { ($0["slice_key"] as? String) == slice }?["payload"] as? String
    }

    private func waitUntil(_ seconds: Double, _ condition: () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !condition(), Date() < end { try await Task.sleep(for: .milliseconds(50)) }
    }

    /// Edits made offline stay queued (persisted, so a relaunch keeps
    /// them) and upload when the phone is back online.
    func testPendingSlices() async throws {
        signIn()
        clearSyncState()
        let store = seededStore()
        let sync = SeasonSyncService()
        await sync.start(myUserId: TestHarness.meId, store: store)
        try await Task.sleep(for: .seconds(1.2))

        backend.setOffline(true)
        backend.clearRequests()
        var season = store.currentSeason
        season.name = "Renamed Offline"
        store.currentSeason = season
        store.flushPendingSaves()
        // The debounced push tries and fails while offline.
        try await waitUntil(4) { !seasonUpserts().isEmpty }
        XCTAssertFalse(seasonUpserts().isEmpty, "the push should have been tried")
        try await Task.sleep(for: .milliseconds(300))
        let pendingKey = "seasonSync.pendingSlices.\(TestHarness.meId)"
        let pending = UserDefaults.standard.data(forKey: pendingKey)
            .flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
        XCTAssertTrue(pending.contains("season"), "the offline edit should stay queued on disk, got \(pending)")
        XCTAssertFalse((cloudPayload("season") ?? "").contains("Renamed Offline"))

        // Back online, after a relaunch: the queued slice goes up.
        sync.stop()
        backend.setOffline(false)
        backend.clearRequests()
        let relaunched = Store()
        let again = SeasonSyncService()
        await again.start(myUserId: TestHarness.meId, store: relaunched)
        XCTAssertTrue(uploadedSlices().contains("season"), "the queued season should upload on relaunch; uploaded \(uploadedSlices()), season \(relaunched.currentSeason.name), mode \(relaunched.appMode)")
        XCTAssertTrue((cloudPayload("season") ?? "").contains("Renamed Offline"),
                      "the offline rename should reach the cloud once online")
        again.stop()
    }

    /// A deleted entry leaves a tombstone in the uploaded log, so other
    /// phones drop it instead of bringing it back.
    func testTombstones() async throws {
        signIn()
        clearSyncState()
        let store = seededStore()
        let task = store.tasks[0]
        let keep = LogEntry(date: Date(), taskId: task.id, pointsEarned: 5)
        let gone = LogEntry(date: Date().addingTimeInterval(1), taskId: task.id, pointsEarned: 7)
        store.logEntries = [keep, gone]
        store.flushPendingSaves()
        let sync = SeasonSyncService()
        await sync.start(myUserId: TestHarness.meId, store: store)
        try await Task.sleep(for: .seconds(1.2))

        backend.clearRequests()
        store.removeLogEntry(gone)
        try await waitUntil(4) { uploadedSlices().contains("logEntries") }
        let payload = try XCTUnwrap(cloudPayload("logEntries")?.data(using: .utf8))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        let ids = ((json["entries"] as? [[String: Any]]) ?? []).compactMap { $0["id"] as? String }
        let stones = (json["tombstones"] as? [String: Any]) ?? [:]
        XCTAssertEqual(ids, [keep.id.uuidString], "only the kept entry should travel")
        XCTAssertNotNil(stones[gone.id.uuidString], "the deleted entry should leave a tombstone")

        // Another phone that still holds the entry drops it on the merge.
        sync.stop()
        clearSyncState()
        let other = emptyStore()
        other.currentSeason = store.currentSeason
        other.tasks = store.tasks
        other.logEntries = [keep, gone]
        other.flushPendingSaves()
        let otherSync = SeasonSyncService()
        await otherSync.start(myUserId: TestHarness.meId, store: other)
        XCTAssertEqual(other.logEntries.map(\.id), [keep.id])
        otherSync.stop()
    }

    /// Nothing uploads until the cloud restore has been reached, even
    /// when edits are waiting and a flush is asked for.
    func testFlushWaitsForRestore() async throws {
        signIn()
        clearSyncState()
        backend.insert("season_sync", [[
            "user_id": TestHarness.meId, "slice_key": "season",
            "payload": try encode(Store.seedSeason()), "updated_at": StubBackend.iso(Date().addingTimeInterval(-3600)),
        ]])
        backend.fail("season_sync")
        let store = seededStore(name: "Waiting To Upload")
        let sync = SeasonSyncService()
        let started = Task { await sync.start(myUserId: TestHarness.meId, store: store) }

        try await waitUntil(5) { sync.isRestoring && !requests(to: "/rest/v1/season_sync", method: "GET").isEmpty }
        XCTAssertTrue(sync.isRestoring)
        // Edits keep arriving and a flush is asked for: still nothing goes up.
        var season = store.currentSeason
        season.intention = "Edited before the restore"
        store.currentSeason = season
        store.flushPendingSaves()
        await sync.flushNow()
        try await Task.sleep(for: .seconds(1.5))
        XCTAssertTrue(seasonUpserts().isEmpty, "a slice uploaded before the cloud restore was confirmed")

        // The cloud answers: the restore completes, and only then the upload.
        backend.unfail("season_sync")
        await started.value
        XCTAssertTrue(sync.hasAttemptedRestore)
        XCTAssertTrue(uploadedSlices().contains("season"))
        let log = backend.requests
        let firstUpsert = try XCTUnwrap(log.firstIndex { $0.method == "POST" && $0.path.hasSuffix("/season_sync") })
        let lastGet = try XCTUnwrap(log.lastIndex { $0.method == "GET" && $0.path.hasSuffix("/season_sync") })
        XCTAssertLessThan(lastGet, firstUpsert, "the upload should follow the successful restore")
        XCTAssertTrue((cloudPayload("season") ?? "").contains("Edited before the restore"))
        sync.stop()
    }

    /// The season on the phone can't be read and the cloud can't be
    /// reached: the newest on-device snapshot comes back, and nothing
    /// is written over the cloud copy.
    func testSnapshotFallback() async throws {
        signIn()
        clearSyncState()
        // A first, healthy session leaves snapshots behind.
        let store = seededStore(name: "Snapshot Season")
        let seasonId = store.currentSeason.id
        let taskTitles = Set(store.tasks.map(\.title))
        let sync = SeasonSyncService()
        await sync.start(myUserId: TestHarness.meId, store: store)
        sync.stop()
        let cloudSeason = cloudPayload("season")
        XCTAssertNotNil(cloudSeason)

        // The primary store is damaged and the cloud is out of reach.
        UserDefaults.standard.set(Data("{not a season".utf8), forKey: "currentSeason")
        UserDefaults.standard.set(Data("[{broken".utf8), forKey: "tasks")
        backend.setOffline(true)
        backend.clearRequests()

        let relaunched = Store()
        XCTAssertNotEqual(relaunched.currentSeason.id, seasonId)
        XCTAssertTrue(relaunched.currentSeason.categories.isEmpty,
                      "an unreadable season must not be replaced with the demo season: got \(relaunched.currentSeason.name)")
        let fallback = SeasonSyncService()
        await fallback.start(myUserId: TestHarness.meId, store: relaunched)

        XCTAssertEqual(relaunched.currentSeason.id, seasonId, "the snapshot's season should be loaded")
        XCTAssertEqual(relaunched.currentSeason.name, "Snapshot Season")
        XCTAssertEqual(Set(relaunched.tasks.map(\.title)), taskTitles)
        XCTAssertTrue(seasonUpserts().isEmpty, "nothing may upload while the cloud copy is unconfirmed: \(uploadedSlices())")
        XCTAssertTrue(requests(to: "/rest/v1/season_cards", method: "POST").isEmpty, "the season card must not publish from an unconfirmed state")
        backend.setOffline(false)
        XCTAssertEqual(cloudPayload("season"), cloudSeason, "the cloud copy should be untouched")
        fallback.stop()
    }
}
