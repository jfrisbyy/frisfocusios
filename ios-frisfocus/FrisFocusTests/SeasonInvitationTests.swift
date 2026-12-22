//
//  SeasonInvitationTests.swift
//  FrisFocusTests
//
//  The Home season invitation card (VISION §12): local, template-only,
//  for a provisional season with something specific to say. "Not now"
//  quiets that observation for good; the card retires after three
//  dismissals or thirty days.
//

import XCTest
@testable import FrisFocus

@MainActor
final class SeasonInvitationTests: XCTestCase {

    /// A provisional season begun `daysAgo` days ago with a north star,
    /// two of the person's own tasks (one done three days running) and
    /// one area nobody has touched.
    private func provisionalStore(daysAgo: Int = 4) -> Store {
        let store = Store()
        store.wipeForAccountChange()
        store.appMode = .clean
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: Date()))!
        var season = Store.seedSeason()
        season.isProvisional = true
        season.startDate = start
        season.startedAt = start
        season.endMode = .openEnded
        season.categories = [
            SeasonCategory(category: .health, tier: .primary),
            SeasonCategory(category: .creative, tier: .primary),
        ]
        season.milestones = [Milestone(seasonId: season.id, weekNumber: 1, title: "Run a 10k", status: .upcoming, pointValue: 40)]
        store.currentSeason = season
        var walk = FFTask(title: "Evening walk", category: .health, pointValue: 4, pinSchedule: .daily)
        walk.isCustom = true
        var pages = FFTask(title: "Morning pages", category: .creative, pointValue: 5, pinSchedule: .daily)
        pages.isCustom = true
        store.tasks = [walk, pages]
        store.todos = []
        store.logEntries = (0..<3).map { back in
            LogEntry(date: cal.date(byAdding: .day, value: -back, to: Date())!, taskId: walk.id, pointsEarned: 4)
        }
        store.flushPendingSaves()
        return store
    }

    func testRules() {
        let store = provisionalStore()
        let seasonId = store.currentSeason.id
        UserDefaults.standard.removeObject(forKey: "seasonInvitation.dismissed.\(seasonId.uuidString)")
        defer { UserDefaults.standard.removeObject(forKey: "seasonInvitation.dismissed.\(seasonId.uuidString)") }
        func current() -> SeasonInvitation? {
            store.seasonInvitation(excluding: SeasonInvitationStore.dismissedKinds(for: seasonId))
        }

        // A qualifying observation: the card appears, north star first.
        let first = current()
        XCTAssertEqual(first?.kind, .northStar)
        XCTAssertEqual(first?.headline, "You said Run a 10k is the goal — want to build the season that gets you there?")

        // "Not now" quiets that observation for good — the next one may surface.
        SeasonInvitationStore.dismiss(.northStar, for: seasonId)
        let second = current()
        XCTAssertEqual(second?.kind, .consistency)
        XCTAssertEqual(second?.headline, "You've hit Evening walk 3 days running — want to build a real season around that?")
        XCTAssertNotEqual(second?.kind, .northStar)
        SeasonInvitationStore.dismiss(.northStar, for: seasonId)
        XCTAssertNotEqual(current()?.kind, .northStar, "a quieted observation never returns")

        // Gap: from day 3, an untouched area.
        SeasonInvitationStore.dismiss(.consistency, for: seasonId)
        XCTAssertEqual(current()?.kind, .gap)
        XCTAssertEqual(current()?.headline, "5 days in, and Creative hasn't been touched — want to talk through what actually fits?")

        // Third dismissal: the card retires, even though "2+ custom
        // tasks" would still have something to say.
        XCTAssertNotNil(store.seasonInvitation(excluding: [.northStar, .consistency]))
        SeasonInvitationStore.dismiss(.gap, for: seasonId)
        XCTAssertEqual(SeasonInvitationStore.dismissedKinds(for: seasonId).count, 3)
        XCTAssertNil(current(), "the card retires after three dismissals")
        XCTAssertEqual(store.seasonInvitation(excluding: [.northStar])?.kind, .consistency)

        // Thirty days in, it retires on its own.
        let old = provisionalStore(daysAgo: 29)
        XCTAssertNotNil(old.seasonInvitation(excluding: []), "day 30 still shows")
        let retired = provisionalStore(daysAgo: 30)
        XCTAssertNil(retired.seasonInvitation(excluding: []), "the card retires after 30 days")

        // Only a provisional season gets the card.
        let committed = provisionalStore()
        committed.currentSeason.isProvisional = false
        XCTAssertNil(committed.seasonInvitation(excluding: []))

        // No qualifying observation: silent.
        let quiet = provisionalStore(daysAgo: 0)
        quiet.currentSeason.milestones = []
        quiet.logEntries = []
        quiet.tasks = quiet.tasks.map { var t = $0; t.isCustom = false; return t }
        XCTAssertNil(quiet.seasonInvitation(excluding: []))
    }
}
