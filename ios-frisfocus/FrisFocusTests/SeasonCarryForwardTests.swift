//
//  SeasonCarryForwardTests.swift
//  FrisFocusTests
//
//  "End season, keep what I choose" (VISION §12): the carry-forward
//  picker brings exactly the chosen items into the new season, and what
//  was left behind stays in the old season's archive.
//

import XCTest
@testable import FrisFocus

@MainActor
final class SeasonCarryForwardTests: XCTestCase {

    func testChosenItemsCarry() {
        let store = Store()
        store.wipeForAccountChange()
        store.appMode = .clean
        let cal = Calendar.current

        var season = Store.seedSeason()
        season.name = "Autumn Build"
        season.dailyGoal = 42
        season.weeklyGoal = 280
        season.categories = [
            SeasonCategory(category: .fitness, tier: .primary, customName: "Strength", customColorHex: "#D85A30"),
            SeasonCategory(category: .creative, tier: .support),
        ]
        var landed = Milestone(seasonId: season.id, weekNumber: 1, title: "Write ten songs", status: .cleared, pointValue: 30)
        landed.completedDate = Date()
        let open = Milestone(seasonId: season.id, weekNumber: 2, title: "Record the EP", status: .inMotion, pointValue: 60)
        let dropped = Milestone(seasonId: season.id, weekNumber: 3, title: "Tour the coast", status: .upcoming, pointValue: 80)
        season.milestones = [landed, open, dropped]
        store.currentSeason = season

        var lift = FFTask(title: "Lift", category: .fitness, pointValue: 10, pinSchedule: .daily)
        lift.partOfDay = .morning
        let scales = FFTask(title: "Scales", category: .creative, pointValue: 3, pinSchedule: .daily)
        let doodle = FFTask(title: "Doodle", category: .creative, pointValue: 2, pinSchedule: .daily)
        store.tasks = [lift, scales, doodle]
        let keepTodo = Todo(title: "Restring the guitar", dueDate: nil, pointValue: 2)
        let leaveTodo = Todo(title: "Return the amp", dueDate: nil, pointValue: 2)
        store.todos = [keepTodo, leaveTodo]
        let keepBooster = WeeklyBooster(seasonId: season.id, name: "Three lift days", reference: .task(lift.id), threshold: 3, bonusPoints: 10)
        let leaveBooster = WeeklyBooster(seasonId: season.id, name: "Doodle week", reference: .task(doodle.id), threshold: 3, bonusPoints: 5)
        store.boosters = [keepBooster, leaveBooster]
        let keepAvoid = AvoidanceItem(name: "Doomscrolling", pointsPerOccurrence: 2, seasonId: season.id)
        let leaveAvoid = AvoidanceItem(name: "Late snacks", pointsPerOccurrence: 1, seasonId: season.id)
        store.avoidanceItems = [keepAvoid, leaveAvoid]
        let keepTrain = HabitTrain(name: "Morning set", bonusPoints: 5, seasonId: season.id,
                                   steps: [HabitTrainStep(orderIndex: 0, type: .task, taskId: lift.id)])
        let leaveTrain = HabitTrain(name: "Evening music", bonusPoints: 5, seasonId: season.id,
                                    steps: [HabitTrainStep(orderIndex: 0, type: .task, taskId: scales.id)])
        store.habitTrains = [keepTrain, leaveTrain]
        store.logEntries = [LogEntry(date: cal.date(byAdding: .day, value: -1, to: Date())!, taskId: lift.id, pointsEarned: 10)]
        store.flushPendingSaves()

        // The picker's choices: some of each, areas and targets kept, schedule dropped.
        var plan = SeasonImportPlan.everything(from: store)
        XCTAssertEqual(plan.milestoneIds, [open.id, dropped.id], "the picker offers the unfinished milestones")
        XCTAssertEqual(plan.todoIds, [keepTodo.id, leaveTodo.id])
        plan.taskIds = [lift.id, scales.id]
        plan.todoIds = [keepTodo.id]
        plan.boosterIds = [keepBooster.id]
        plan.avoidanceIds = [keepAvoid.id]
        plan.habitTrainIds = [keepTrain.id]
        plan.milestoneIds = [open.id]
        plan.categories = true
        plan.goals = true
        plan.schedule = false

        let next = store.startNewSeason(importing: plan, name: "Winter Record")

        XCTAssertNotEqual(next.id, season.id)
        XCTAssertEqual(store.currentSeason.id, next.id)
        XCTAssertEqual(store.currentSeason.name, "Winter Record")
        XCTAssertEqual(Set(store.tasks.map(\.title)), ["Lift", "Scales"])
        XCTAssertEqual(store.todos.map(\.title), ["Restring the guitar"])
        XCTAssertEqual(store.boosters.map(\.name), ["Three lift days"])
        XCTAssertEqual(store.boosters.map(\.seasonId), [next.id])
        XCTAssertEqual(store.avoidanceItems.map(\.name), ["Doomscrolling"])
        XCTAssertEqual(store.habitTrains.map(\.name), ["Morning set"])
        XCTAssertEqual(store.currentSeason.milestones.map(\.title), ["Record the EP"])
        XCTAssertEqual(store.currentSeason.milestones.first?.seasonId, next.id)
        XCTAssertEqual(store.currentSeason.categories.map(\.category), [.fitness, .creative])
        XCTAssertEqual(store.currentSeason.categories.first?.customName, "Strength")
        XCTAssertEqual(store.currentSeason.categories.first?.customColorHex, "#D85A30")
        XCTAssertEqual(store.currentSeason.dailyGoal, 42)
        XCTAssertEqual(store.currentSeason.weeklyGoal, 280)
        // Schedule not carried: the tasks arrive unscheduled.
        XCTAssertTrue(store.tasks.allSatisfy { $0.pinSchedule == .none && $0.partOfDay == .anytime })
        // Logs are kept; the new season's score starts at zero.
        XCTAssertEqual(store.logEntries.count, 1)

        // What was left behind is kept in the old season's archive.
        let archive = store.archivedSeason(for: season.id)
        XCTAssertEqual(Set(archive?.tasks.map(\.title) ?? []), ["Lift", "Scales", "Doodle"])
        XCTAssertEqual(Set(archive?.todos.map(\.title) ?? []), ["Restring the guitar", "Return the amp"])
        XCTAssertEqual(archive?.season.milestones.count, 3)

        // A second plan that carries nothing but targets.
        var bare = SeasonImportPlan.nothing
        bare.goals = true
        store.startNewSeason(importing: bare, name: "Clean Slate")
        XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertTrue(store.todos.isEmpty)
        XCTAssertTrue(store.boosters.isEmpty)
        XCTAssertTrue(store.habitTrains.isEmpty)
        XCTAssertTrue(store.avoidanceItems.isEmpty)
        XCTAssertTrue(store.currentSeason.milestones.isEmpty)
        XCTAssertTrue(store.currentSeason.categories.isEmpty)
        XCTAssertEqual(store.currentSeason.dailyGoal, 42)
    }
}
