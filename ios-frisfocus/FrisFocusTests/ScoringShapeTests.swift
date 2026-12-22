//
//  ScoringShapeTests.swift
//  FrisFocusTests
//
//  REQ-070: flat pays its value, tiered pays the level the amount
//  reaches, quantity pays a base at its floor plus more per unit beyond
//  it, logging 0 of anything never pays, and a past completion with no
//  amount pays the shape's baseline.
//

import XCTest
@testable import FrisFocus

@MainActor
final class ScoringShapeTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    /// Sleep: 6h → 2, 8h → 4 (tiers deliberately out of order).
    private var sleep: FFTask {
        var t = FFTask(title: "Sleep", category: .health, pointValue: 3)
        t.scoring = ScoringConfig(type: .tiered, unit: "hours",
                                  tiers: [ScoreTier(threshold: 8, points: 4), ScoreTier(threshold: 6, points: 2)])
        return t
    }

    /// Pushups: 200 → 3, then +1 for every 100 beyond.
    private var pushups: FFTask {
        var t = FFTask(title: "Pushups", category: .fitness, pointValue: 5)
        t.scoring = ScoringConfig(type: .quantity, unit: "pushups",
                                  baseThreshold: 200, basePoints: 3, unitSize: 100, pointsPerUnit: 1)
        return t
    }

    private func makeStore(_ tasks: [FFTask]) -> Store {
        let store = Store()
        var season = Store.seedSeason()
        season.startDate = cal.date(byAdding: .day, value: -30, to: cal.startOfDay(for: Date()))!
        season.startedAt = season.startDate
        store.currentSeason = season
        store.tasks = tasks
        store.logEntries = []
        store.todos = []
        return store
    }

    /// Completes `task` today with `amount` through the real Store and
    /// returns what the log entry paid.
    private func logToday(_ task: FFTask, _ amount: Double?) -> Int? {
        let store = makeStore([task])
        store.completeTask(task, quantity: amount)
        let entry = store.logEntries.first { $0.taskId == task.id && $0.entryType == .completed }
        if let amount { XCTAssertEqual(entry?.quantity, amount, "the amount is kept on the entry") }
        return entry?.pointsEarned
    }

    func testFlat() {
        let read = FFTask(title: "Read", category: .learning, pointValue: 7)
        XCTAssertEqual(read.scoring.type, .flat, "a task is flat unless told otherwise")
        XCTAssertEqual(read.scoring.points(forQuantity: nil, flatValue: 7), 7)
        XCTAssertEqual(logToday(read, nil), 7, "done pays the task's value")
        XCTAssertFalse(read.requiresQuantityLogging, "a flat task needs no amount")
    }

    func testTiered() {
        let task = sleep
        let price = { (q: Double) in task.scoring.points(forQuantity: q, flatValue: task.pointValue) }
        XCTAssertEqual(price(5.5), 0, "below the first level pays nothing")
        XCTAssertEqual(price(6), 2, "exactly the first level")
        XCTAssertEqual(price(7.5), 2, "between levels pays the lower one")
        XCTAssertEqual(price(8), 4)
        XCTAssertEqual(price(11), 4, "above the top level pays the top level")
        XCTAssertEqual(logToday(task, 7), 2, "the Store logs the matching level")
        XCTAssertTrue(task.requiresQuantityLogging)
    }

    func testQuantity() {
        let task = pushups
        let price = { (q: Double) in task.scoring.points(forQuantity: q, flatValue: task.pointValue) }
        XCTAssertEqual(price(199), 0, "short of the floor pays nothing")
        XCTAssertEqual(price(200), 3, "the floor pays the base")
        XCTAssertEqual(price(299), 3, "a partial unit pays nothing extra")
        XCTAssertEqual(price(300), 4, "base plus one unit")
        XCTAssertEqual(price(550), 6, "base plus three whole units")
        XCTAssertEqual(logToday(task, 420), 5, "the Store logs base plus per unit")
        XCTAssertTrue(task.requiresQuantityLogging)
    }

    func testZeroNeverPays() {
        // Shapes whose first payout sits at zero, where "any amount" could
        // be misread as "nothing".
        var anySleep = sleep
        anySleep.scoring.tiers.append(ScoreTier(threshold: 0, points: 1))
        var anySteps = pushups
        anySteps.scoring.baseThreshold = 0
        let read = FFTask(title: "Read", category: .learning, pointValue: 7)

        for task in [anySleep, anySteps, read] {
            XCTAssertEqual(task.scoring.points(forQuantity: 0, flatValue: task.pointValue), 0,
                           "\(task.title): logging 0 pays nothing")
            XCTAssertEqual(logToday(task, 0), 0, "\(task.title): the Store logs 0 for 0")
        }
        // Positive amounts still pay on those same shapes.
        XCTAssertEqual(anySleep.scoring.points(forQuantity: 0.5, flatValue: 3), 1)
        XCTAssertEqual(anySteps.scoring.points(forQuantity: 1, flatValue: 5), 3)
    }

    func testPastCompletionBaseline() {
        let read = FFTask(title: "Read", category: .learning, pointValue: 7)
        let store = makeStore([read, sleep, pushups])
        let past = cal.date(byAdding: .day, value: -4, to: cal.startOfDay(for: Date()))!

        for task in store.tasks { store.setTaskCompleted(task, completed: true, on: past) }

        let paid = { (id: UUID) in
            store.logEntries.first { $0.taskId == id && self.cal.isDate($0.date, inSameDayAs: past) }?.pointsEarned
        }
        XCTAssertEqual(paid(store.tasks[0].id), 7, "flat: its value")
        XCTAssertEqual(paid(store.tasks[1].id), 2, "tiered: the lowest level, not zero")
        XCTAssertEqual(paid(store.tasks[2].id), 3, "quantity: the base payout, not zero")
        XCTAssertTrue(store.logEntries.allSatisfy { $0.quantity == nil }, "no amount was invented")
        XCTAssertEqual(store.score(on: past), 12)
    }
}
