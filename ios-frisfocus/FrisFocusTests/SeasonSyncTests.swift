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
}
