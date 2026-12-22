//
//  BoosterTests.swift
//  FrisFocusTests
//
//  REQ-088: task, area and manual boosters with a days or sum
//  threshold pay their bonus once per period, and give it back if the
//  count drops below the threshold.
//

import XCTest
@testable import FrisFocus

@MainActor
final class BoosterTests: XCTestCase {

    private func freshStore() -> Store {
        let store = Store()
        store.viewingDay = nil
        store.today = Calendar.current.startOfDay(for: Date())
        store.currentSeason = Store.seedSeason()
        store.logEntries = []
        store.tasks = []
        store.boosters = []
        store.habitTrains = []
        store.pendingBoosterAward = nil
        return store
    }

    private func bonuses(_ s: Store, _ booster: WeeklyBooster) -> [LogEntry] {
        s.logEntries.filter { $0.boosterId == booster.id && $0.entryType == .boosterBonus }
    }

    func testPaysOnce() throws {
        let store = freshStore()
        let lift = FFTask(title: "Lift", category: .fitness, pointValue: 5, pinSchedule: .daily)
        let run = FFTask(title: "Run", category: .fitness, pointValue: 5, pinSchedule: .daily)
        let swim = FFTask(title: "Swim", category: .fitness, pointValue: 5, pinSchedule: .daily)
        let steps = FFTask(title: "Steps", category: .health, pointValue: 2,
                           scoring: ScoringConfig(type: .quantity, unit: "k steps", baseThreshold: 1, basePoints: 2))
        store.tasks = [lift, run, swim, steps]

        // Area booster: three fitness completions this week.
        store.addBooster(name: "Strong week", reference: .category(.fitness), threshold: 3, period: .week, bonusPoints: 12)
        // Task booster by sum: 20k steps this month.
        store.addBooster(name: "20k steps", reference: .task(steps.id), threshold: 20, period: .month, bonusPoints: 8)
        store.boosters[1].metric = .sum
        // Manual booster: ticked by the person.
        store.addBooster(name: "Clean flat", reference: .manual, threshold: 1, period: .week, bonusPoints: 6)
        let area = store.boosters[0], sum = store.boosters[1], manual = store.boosters[2]

        let before = store.todayScore
        store.completeTask(lift)
        store.completeTask(run)
        XCTAssertTrue(bonuses(store, area).isEmpty, "2 of 3: not yet")
        XCTAssertNil(store.pendingBoosterAward)
        store.completeTask(swim)
        XCTAssertEqual(bonuses(store, area).map(\.pointsEarned), [12], "threshold met: paid")
        XCTAssertEqual(store.pendingBoosterAward?.taskTitle, "Strong week")
        XCTAssertEqual(store.pendingBoosterAward?.bonusPoints, 12)
        XCTAssertEqual(store.todayScore, before + 15 + 12)

        // More completions in the same period never pay again.
        XCTAssertNil(store.evaluateBooster(area))
        XCTAssertEqual(bonuses(store, area).count, 1)
        XCTAssertEqual(store.boosterStatus(for: area).progress, 3)
        XCTAssertTrue(store.boosterStatus(for: area).earned)

        // Sum: 12k then (another logged entry earlier this month) 9k more.
        store.completeTask(steps, quantity: 12)
        XCTAssertTrue(bonuses(store, sum).isEmpty, "12 of 20")
        store.logEntries.append(LogEntry(date: Date().addingTimeInterval(-60), taskId: steps.id, todoId: nil,
                                         quantity: 9, pointsEarned: 0))
        XCTAssertNotNil(store.evaluateBooster(sum))
        XCTAssertNil(store.evaluateBooster(sum))
        XCTAssertEqual(bonuses(store, sum).map(\.pointsEarned), [8])

        // Manual: the tick is the award, once per period.
        XCTAssertTrue(store.toggleManualBooster(manual))
        XCTAssertEqual(bonuses(store, manual).map(\.pointsEarned), [6])
        XCTAssertNil(store.evaluateBooster(manual))
        XCTAssertEqual(bonuses(store, manual).count, 1)
        XCTAssertEqual(store.manualBoosters().first?.claimed, true)

        // A new period starts unpaid.
        let nextMonth = Calendar.current.date(byAdding: .month, value: 1, to: Date())!
        let nextInterval = store.boosterPeriodInterval(.month, reference: nextMonth)
        XCTAssertFalse(store.hasBoosterAward(boosterId: sum.id, within: nextInterval))
    }

    func testRevokedBelowThreshold() {
        let store = freshStore()
        let lift = FFTask(title: "Lift", category: .fitness, pointValue: 5, pinSchedule: .daily)
        let run = FFTask(title: "Run", category: .fitness, pointValue: 5, pinSchedule: .daily)
        store.tasks = [lift, run]
        store.addBooster(name: "Two a week", reference: .category(.fitness), threshold: 2, period: .week, bonusPoints: 10)
        store.addBooster(name: "Run club", reference: .task(run.id), threshold: 1, period: .week, bonusPoints: 4)
        let area = store.boosters[0], taskBooster = store.boosters[1]

        let before = store.todayScore
        store.completeTask(lift)
        store.completeTask(run)
        XCTAssertEqual(bonuses(store, area).count, 1)
        XCTAssertEqual(bonuses(store, taskBooster).count, 1)
        XCTAssertEqual(store.todayScore, before + 10 + 14)

        // Undo the run: both drop below their thresholds and give it back.
        store.uncompleteTask(run)
        XCTAssertTrue(bonuses(store, area).isEmpty)
        XCTAssertTrue(bonuses(store, taskBooster).isEmpty)
        XCTAssertEqual(store.todayScore, before + 5)
        XCTAssertFalse(store.boosterStatus(for: area).earned)

        // Redo it: paid again, still once.
        store.completeTask(run)
        XCTAssertEqual(bonuses(store, area).count, 1)
        XCTAssertEqual(bonuses(store, taskBooster).count, 1)
        XCTAssertEqual(store.todayScore, before + 10 + 14)

        // Manual untick revokes too.
        store.addBooster(name: "Clean flat", reference: .manual, threshold: 1, period: .week, bonusPoints: 6)
        let manual = store.boosters[2]
        XCTAssertTrue(store.toggleManualBooster(manual))
        XCTAssertFalse(store.toggleManualBooster(manual))
        XCTAssertTrue(bonuses(store, manual).isEmpty)
    }
}
