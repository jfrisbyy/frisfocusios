//
//  PlanTests.swift
//  FrisFocusTests
//
//  REQ-075: Today's Plan is pinned tasks + buckets + today's linked
//  Cadence routines + due to-dos, and completed items stay on it.
//

import XCTest
@testable import FrisFocus

@MainActor
final class PlanTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    func testPlanComposition() {
        let store = Store()
        store.viewingDay = nil
        store.logEntries = []
        store.today = cal.startOfDay(for: Date())
        let now = Date()

        let pinned = FFTask(title: "Morning pages", category: .creative, pointValue: 10, pinSchedule: .daily)
        let doneTask = FFTask(title: "Stretch", category: .fitness, pointValue: 4, pinSchedule: .today)
        let notToday = FFTask(title: "Library", category: .learning, pointValue: 3, pinSchedule: .none)
        store.tasks = [pinned, doneTask, notToday]

        let block = Bucket(title: "Deep work", category: .work, pointValue: 6, pinSchedule: .daily)
        let offBlock = Bucket(title: "Weekend errands", category: .apartment, pinSchedule: .none)
        store.buckets = [block, offBlock]

        let routine = CadenceLink(accountId: "acct", type: .launchRun, routineId: UUID(),
                                  routineName: "Wind down", recurrence: .daily)
        let outcome = CadenceLink(accountId: "acct", type: .passiveOutcome, outcomeKind: .sleepDuration, threshold: 7)
        store.cadenceLinks = [routine, outcome]
        store.cadenceConnected = true

        let dueTodo = Todo(title: "Call the bank", dueDate: now, pointValue: 3)
        let doneTodo = Todo(title: "Post the letter", dueDate: now, pointValue: 2)
        let listItem = Todo(title: "Someday: learn chess", dueDate: nil, pointValue: nil)
        store.todos = [dueTodo, doneTodo, listItem]

        // Complete one task and one to-do; both must stay on the plan.
        store.completeTask(doneTask)
        store.toggleTodo(doneTodo)

        let ids = store.todaysPlan.map(\.id)
        XCTAssertEqual(Set(ids), [pinned.id, doneTask.id, block.id, routine.id, dueTodo.id, doneTodo.id])
        XCTAssertEqual(ids.count, 6, "nothing listed twice")

        let kinds = store.todaysPlan.map { item -> String in
            switch item {
            case .task: return "task"
            case .bucket: return "bucket"
            case .cadenceLink: return "cadence"
            case .todo: return "todo"
            }
        }
        XCTAssertEqual(kinds, ["task", "task", "bucket", "cadence", "todo", "todo"])

        XCTAssertTrue(store.hasLogEntryToday(forTaskId: doneTask.id), "completed task shows done")
        XCTAssertTrue(store.todos.first { $0.id == doneTodo.id }?.isCompleted ?? false)

        // Clearing today's plan sweeps the open items but keeps the record of what got done.
        store.clearTodaysPlan()
        let afterClear = Set(store.todaysPlan.map(\.id))
        XCTAssertTrue(afterClear.contains(doneTask.id), "a completed task stays visible")
        XCTAssertTrue(afterClear.contains(doneTodo.id), "a completed to-do stays visible")
        XCTAssertFalse(afterClear.contains(pinned.id), "recurring item skipped for today")
        XCTAssertEqual(store.tasks.first { $0.id == pinned.id }?.pinSchedule, .daily, "its schedule is untouched")

        // The agenda groups exactly the same items.
        XCTAssertEqual(Set(store.todaysPlanByBand.flatMap(\.items).map(\.id)), afterClear)
    }
}
