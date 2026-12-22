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

    /// REQ-078: "Clear today's plan" skips recurring items for today
    /// only; they are back on tomorrow's plan, schedule untouched.
    func testClearTodayOnly() throws {
        let d = UserDefaults.standard
        let store = Store()
        store.viewingDay = nil
        store.logEntries = []
        store.todos = []
        store.cadenceLinks = []
        store.weekTemplateAssignments = []
        store.daySwaps = []
        let todayStart = cal.startOfDay(for: Date())
        store.today = todayStart
        d.set(todayStart, forKey: "lastRolloverDate")
        let weekday = cal.component(.weekday, from: todayStart)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: todayStart)!
        let tomorrowWeekday = cal.component(.weekday, from: tomorrow)

        let daily = FFTask(title: "Morning pages", category: .creative, pointValue: 10, pinSchedule: .daily)
        let weekly = FFTask(title: "Long run", category: .fitness, pointValue: 8,
                            pinSchedule: .daysOfWeek([weekday, tomorrowWeekday]))
        let block = Bucket(title: "Deep work", category: .work, pointValue: 6, pinSchedule: .daily)
        store.tasks = [daily, weekly]
        store.buckets = [block]

        XCTAssertEqual(Set(store.todaysPlan.map(\.id)), [daily.id, weekly.id, block.id])

        store.clearTodaysPlan()

        XCTAssertTrue(store.todaysPlan.isEmpty, "every recurring item is off today's plan")
        XCTAssertEqual(store.tasks.first { $0.id == daily.id }?.pinSchedule, .daily)
        XCTAssertEqual(store.tasks.first { $0.id == weekly.id }?.pinSchedule, .daysOfWeek([weekday, tomorrowWeekday]))
        XCTAssertEqual(store.buckets.first { $0.id == block.id }?.pinSchedule, .daily)

        // Tomorrow's plan already holds them again…
        XCTAssertEqual(Set(store.planTasks(on: tomorrow, now: tomorrow).map(\.id)), [daily.id, weekly.id])
        XCTAssertEqual(store.bucketsPinned(on: tomorrow).map(\.id), [block.id])

        // …and once the day actually turns, today's plan is whole again.
        XCTAssertTrue(store.performDayRolloverIfNeeded(now: tomorrow.addingTimeInterval(8 * 3600)))
        XCTAssertNil(store.tasks.first { $0.id == daily.id }?.skipDate, "the one-day skip is swept")
        XCTAssertEqual(Set(store.planTasks(on: tomorrow, now: tomorrow).map(\.id)), [daily.id, weekly.id])
        d.set(todayStart, forKey: "lastRolloverDate")
    }
}
