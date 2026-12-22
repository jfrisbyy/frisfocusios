//
//  SeasonCardTests.swift
//  FrisFocusTests
//
//  The season card friends read (VISION §12): every season change is
//  republished to `season_cards`.
//

import XCTest
@testable import FrisFocus

@MainActor
final class SeasonCardTests: StubTestCase {

    private func clearSyncState() {
        let d = UserDefaults.standard
        for key in d.dictionaryRepresentation().keys where key.hasPrefix("seasonSync.") {
            d.removeObject(forKey: key)
        }
    }

    /// Every card this phone has published, oldest first.
    private func publishedCards() -> [SeasonCard] {
        requests(to: "/rest/v1/season_cards", method: "POST").compactMap { record in
            let body = (record.bodyJSON as? [String: Any]) ?? ((record.bodyJSON as? [[String: Any]])?.first ?? [:])
            return SeasonCard.decode(fromJSON: body["card"] as? String)
        }
    }

    /// Wait for a newly published card that satisfies `matches`.
    private func waitForCard(_ what: String, _ matches: (SeasonCard) -> Bool) async throws {
        let end = Date().addingTimeInterval(5)
        while Date() < end {
            if publishedCards().contains(where: matches) { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("no season card was republished after the \(what)")
    }

    func testPublishedOnChange() async throws {
        signIn()
        clearSyncState()
        let store = Store()
        store.wipeForAccountChange()
        store.appMode = .clean
        store.currentSeason = Store.seedSeason()
        store.tasks = Store.seedTasks()
        store.flushPendingSaves()
        let sync = SeasonSyncService()
        await sync.start(myUserId: TestHarness.meId, store: store)
        try await Task.sleep(for: .seconds(1.2))

        // Commit: a new season replaces the old one.
        backend.clearRequests()
        store.commitColdStart(ColdStartResult(
            board: [ColdStartFinalTask(label: "Morning walk", blurb: "", lifeArea: .body, band: .normal,
                                       bandRank: 0, value: 10, isCustom: true, subDirection: nil)],
            directionTitles: ["Health & Fitness"], milestones: ["Walk every day in January"],
            seasonName: "Second Wind", endMode: .openEnded, endDate: nil, dailyTarget: 10
        ))
        try await waitForCard("commit") { $0.seasonName == "Second Wind" && $0.milestonesTotal == 1 }

        // Rename.
        backend.clearRequests()
        store.renameSeason("Second Wind, Steady")
        try await waitForCard("rename") { $0.seasonName == "Second Wind, Steady" }

        // Cover.
        backend.clearRequests()
        store.setSeasonCover(coverId: "dusk")
        try await waitForCard("cover change") { $0.coverId == "dusk" }

        // Intention.
        backend.clearRequests()
        store.setSeasonAccentAndIntention(accentHex: "#7F77DD", intention: "Walk into the new year")
        try await waitForCard("intention change") { $0.intention == "Walk into the new year" && $0.accentHex == "#7F77DD" }

        // Milestone.
        backend.clearRequests()
        store.addMilestone(title: "Walk 100 miles", pointValue: 40)
        try await waitForCard("new milestone") { card in
            card.milestonesTotal == 2 && card.milestones.contains { $0.title == "Walk 100 miles" }
        }

        // And the stored card is the latest one.
        let row = backend.rows("season_cards").first { StubBackend.norm(StubBackend.str($0["user_id"])) == StubBackend.norm(TestHarness.meId) }
        let stored = SeasonCard.decode(fromJSON: row?["card"] as? String)
        XCTAssertEqual(stored?.seasonName, "Second Wind, Steady")
        XCTAssertEqual(stored?.milestonesTotal, 2)
        sync.stop()
    }
}
