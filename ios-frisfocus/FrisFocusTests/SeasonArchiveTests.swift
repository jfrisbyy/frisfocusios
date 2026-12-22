//
//  SeasonArchiveTests.swift
//  FrisFocusTests
//
//  Past seasons (VISION §12): a full restorable archive can be made the
//  live season again, archiving the current one first; summary-only
//  legacy seasons say they can't be reopened.
//

import XCTest
@testable import FrisFocus

@MainActor
final class SeasonArchiveTests: XCTestCase {

    private func freshStore() -> Store {
        let store = Store()
        store.wipeForAccountChange()
        // The wipe drops the model-version stamp; a throwaway Store puts it
        // back, so a later Store() reads what the test wrote instead of
        // clearing it as a stale DEBUG shape.
        _ = Store()
        store.appMode = .clean
        return store
    }

    /// A past season with its whole graph, archived three weeks ago.
    private func pastArchive() -> SeasonArchive {
        let cal = Calendar.current
        var season = Store.seedSeason()
        season.name = "Spring Strength"
        season.intention = "Get strong again"
        season.startDate = cal.date(byAdding: .day, value: -80, to: Date())!
        let squat = FFTask(title: "Squat", category: .fitness, pointValue: 8, pinSchedule: .daily)
        let stretch = FFTask(title: "Stretch", category: .health, pointValue: 3, pinSchedule: .daily)
        let todo = Todo(title: "Buy a belt", dueDate: nil, pointValue: 2)
        let booster = WeeklyBooster(seasonId: season.id, name: "Three squat days", reference: .task(squat.id), threshold: 3, bonusPoints: 10)
        let train = HabitTrain(name: "Gym routine", bonusPoints: 5, seasonId: season.id,
                               steps: [HabitTrainStep(orderIndex: 0, type: .task, taskId: squat.id)])
        let avoid = AvoidanceItem(name: "Skipping warm-up", pointsPerOccurrence: 2, seasonId: season.id)
        return SeasonArchive(
            id: season.id, season: season, tasks: [squat, stretch], todos: [todo],
            boosters: [booster], habitTrains: [train], avoidanceItems: [avoid],
            archivedAt: cal.date(byAdding: .day, value: -21, to: Date())!
        )
    }

    func testRestore() {
        let store = freshStore()
        let past = pastArchive()
        store.archivedSeasons = [past]
        store.pastSeasons = [past.summary(endedAt: past.archivedAt)]

        // The season being lived now, with its own board.
        var current = Store.seedSeason()
        current.name = "Album Season Now"
        store.currentSeason = current
        store.tasks = [FFTask(title: "Write a song", category: .creative, pointValue: 10, pinSchedule: .daily)]
        store.todos = [Todo(title: "Book the studio", dueDate: nil, pointValue: 3)]
        store.boosters = []
        store.habitTrains = []
        store.avoidanceItems = []
        store.flushPendingSaves()

        XCTAssertTrue(store.canReactivateSeason(past.id))
        XCTAssertTrue(store.reactivatePastSeason(past.id))

        // The old season is back in full.
        XCTAssertEqual(store.currentSeason.id, past.id)
        XCTAssertEqual(store.currentSeason.name, "Spring Strength")
        XCTAssertEqual(store.currentSeason.intention, "Get strong again")
        XCTAssertEqual(store.currentSeason.milestones.map(\.title), past.season.milestones.map(\.title))
        XCTAssertEqual(store.tasks.map(\.title), ["Squat", "Stretch"])
        XCTAssertEqual(store.todos.map(\.title), ["Buy a belt"])
        XCTAssertEqual(store.boosters.map(\.name), ["Three squat days"])
        XCTAssertEqual(store.habitTrains.map(\.name), ["Gym routine"])
        XCTAssertEqual(store.avoidanceItems.map(\.name), ["Skipping warm-up"])
        XCTAssertFalse(store.pastSeasons.contains { $0.id == past.id }, "the live season is not a past chapter")

        // The season that was current is archived first, restorable in turn.
        let archived = store.archivedSeason(for: current.id)
        XCTAssertEqual(archived?.season.name, "Album Season Now")
        XCTAssertEqual(archived?.tasks.map(\.title), ["Write a song"])
        XCTAssertEqual(archived?.todos.map(\.title), ["Book the studio"])
        XCTAssertTrue(store.pastSeasons.contains { $0.id == current.id && $0.name == "Album Season Now" })

        // It survives a relaunch.
        let relaunched = Store()
        XCTAssertEqual(relaunched.currentSeason.id, past.id)
        XCTAssertEqual(relaunched.tasks.map(\.title), ["Squat", "Stretch"])

        // And hopping back works the same way.
        XCTAssertTrue(store.reactivatePastSeason(current.id))
        XCTAssertEqual(store.currentSeason.name, "Album Season Now")
        XCTAssertEqual(store.tasks.map(\.title), ["Write a song"])
        XCTAssertEqual(store.archivedSeason(for: past.id)?.tasks.map(\.title), ["Squat", "Stretch"])
    }

    func testSummaryOnly() {
        let store = freshStore()
        let legacy = PastSeasonSummary(
            name: "Old Winter", startDate: Date().addingTimeInterval(-200 * 86_400),
            endDate: Date().addingTimeInterval(-140 * 86_400), milestonesReached: 2, milestonesTotal: 3
        )
        store.pastSeasons = [legacy]
        store.archivedSeasons = []
        var current = Store.seedSeason()
        current.name = "Stays Put"
        store.currentSeason = current
        store.tasks = Store.seedTasks()
        store.flushPendingSaves()

        XCTAssertFalse(store.canReactivateSeason(legacy.id))
        XCTAssertNil(store.archivedSeason(for: legacy.id))
        XCTAssertFalse(store.reactivatePastSeason(legacy.id), "a summary-only season can't be reopened")
        XCTAssertEqual(store.currentSeason.id, current.id, "nothing about the current season changes")
        XCTAssertEqual(store.currentSeason.name, "Stays Put")
        XCTAssertEqual(store.tasks.count, Store.seedTasks().count)
        XCTAssertTrue(store.archivedSeasons.isEmpty, "the current season is not archived for nothing")
        XCTAssertEqual(store.pastSeasons.map(\.name), ["Old Winter"])

        // What the recap says in place of the restore action.
        XCTAssertTrue(PastSeasonRecapView.summaryOnlyNote.contains("can’t be reopened in full"))
    }
}
