//
//  HabitTrainTests.swift
//  FrisFocusTests
//
//  REQ-089: a habit train of task and note steps pays its bonus once on
//  the day every task step is done.
//

import XCTest
@testable import FrisFocus

@MainActor
final class HabitTrainTests: XCTestCase {

    func testTrainBonus() {
        let store = Store()
        store.viewingDay = nil
        store.today = Calendar.current.startOfDay(for: Date())
        store.currentSeason = Store.seedSeason()
        store.logEntries = []
        store.boosters = []
        store.habitTrains = []
        store.pendingTrainAward = nil

        let water = FFTask(title: "Glass of water", category: .health, pointValue: 2, pinSchedule: .daily)
        let stretch = FFTask(title: "Stretch", category: .fitness, pointValue: 3, pinSchedule: .daily)
        let pages = FFTask(title: "Morning pages", category: .creative, pointValue: 5, pinSchedule: .daily)
        store.tasks = [water, stretch, pages]

        let train = store.createHabitTrain(
            name: "Morning train", description: nil, bonusPoints: 9,
            steps: [
                HabitTrainStep(orderIndex: 5, type: .task, taskId: water.id),
                HabitTrainStep(orderIndex: 1, type: .note, noteText: "Open the curtains"),
                HabitTrainStep(orderIndex: 0, type: .task, taskId: stretch.id),
                HabitTrainStep(orderIndex: 9, type: .task, taskId: pages.id),
            ],
            seasonId: store.currentSeason.id
        )
        XCTAssertEqual(train.steps.map(\.orderIndex), [0, 1, 2, 3], "steps keep the builder's order")
        XCTAssertEqual(store.trainTotalPoints(train), 2 + 3 + 5 + 9)

        func bonuses() -> [LogEntry] {
            store.logEntries.filter { $0.trainId == train.id && $0.entryType == .trainBonus }
        }
        let before = store.todayScore

        store.completeTask(water)
        store.completeTask(stretch)
        XCTAssertTrue(bonuses().isEmpty, "a note step never blocks, but an open task step does")
        XCTAssertEqual(store.trainStatus(train).done, 2)
        XCTAssertEqual(store.trainStatus(train).totalTaskSteps, 3)
        XCTAssertNil(store.pendingTrainAward)

        store.completeTask(pages)
        XCTAssertEqual(bonuses().map(\.pointsEarned), [9], "every task step done today: paid")
        XCTAssertEqual(store.pendingTrainAward?.trainName, "Morning train")
        XCTAssertEqual(store.todayScore, before + 10 + 9)
        XCTAssertTrue(store.trainStatus(train).awarded)

        // Once per day: re-evaluating pays nothing more.
        store.evaluateTrainsAfterTaskChange(taskId: pages.id)
        XCTAssertEqual(bonuses().count, 1)

        // Undo a step: the bonus goes back; redo: paid once again.
        store.uncompleteTask(stretch)
        XCTAssertTrue(bonuses().isEmpty)
        store.completeTask(stretch)
        XCTAssertEqual(bonuses().count, 1)
        XCTAssertEqual(store.todayScore, before + 10 + 9)

        // A train with no task steps never pays.
        let notesOnly = store.createHabitTrain(name: "Notes", description: nil, bonusPoints: 5,
                                               steps: [HabitTrainStep(orderIndex: 0, type: .note, noteText: "Breathe")])
        XCTAssertFalse(store.trainStatus(notesOnly).complete)
        XCTAssertFalse(store.logEntries.contains { $0.trainId == notesOnly.id })
    }
}
