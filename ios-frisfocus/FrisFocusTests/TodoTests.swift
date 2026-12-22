//
//  TodoTests.swift
//  FrisFocusTests
//
//  REQ-072: only a pointed to-do due today enters Today's Plan, and
//  quick-add makes a 2-point to-do for today.
//

import XCTest
@testable import FrisFocus

@MainActor
final class TodoTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    /// Wednesday 11 March 2026 at `h`:00 local, offset by `days`.
    private func day(_ days: Int, _ h: Int = 12) -> Date {
        let wed = cal.date(from: DateComponents(year: 2026, month: 3, day: 11, hour: h))!
        return cal.date(byAdding: .day, value: days, to: wed)!
    }

    private func makeStore(today: Date, todos: [Todo]) -> Store {
        UserDefaults.standard.removeObject(forKey: "lastCarryForwardPromptDay")
        let store = Store()
        store.tasks = []
        store.buckets = []
        store.cadenceConnected = false
        store.logEntries = []
        store.todos = todos
        store.viewingDay = nil
        store.showCarryForwardPrompt = false
        store.carryForwardCandidates = []
        store.today = cal.startOfDay(for: today)
        return store
    }

    private func planTodoTitles(_ store: Store) -> [String] {
        store.todaysPlan.compactMap { item in
            if case .todo(let t) = item { return t.title } else { return nil }
        }
    }

    func testOnlyPointedDueTodayOnPlan() {
        let store = makeStore(today: day(0), todos: [
            Todo(title: "Pointed, due today", dueDate: day(0, 18), pointValue: 3),
            Todo(title: "Pointed, due early today", dueDate: day(0, 0), pointValue: 1),
            Todo(title: "Unpointed, due today", dueDate: day(0, 9), pointValue: nil),
            Todo(title: "Pointed, no date", dueDate: nil, pointValue: 5),
            Todo(title: "Unpointed, no date", dueDate: nil, pointValue: nil),
            Todo(title: "Pointed, due tomorrow", dueDate: day(1), pointValue: 4),
            Todo(title: "Pointed, due yesterday", dueDate: day(-1), pointValue: 4),
        ])
        XCTAssertEqual(Set(planTodoTitles(store)), ["Pointed, due today", "Pointed, due early today"])
        XCTAssertEqual(Set(store.dueTodosToday.map(\.title)), ["Pointed, due today", "Pointed, due early today"])

        // Tomorrow, tomorrow's pointed to-do is the one on the plan.
        store.today = cal.startOfDay(for: day(1))
        XCTAssertEqual(planTodoTitles(store), ["Pointed, due tomorrow"])
    }

    func testQuickAddIsTwoPoints() {
        let store = makeStore(today: Date(), todos: [])
        let added = store.quickAddTodoToToday(title: "  Buy stamps  ")
        XCTAssertEqual(added?.title, "Buy stamps")
        XCTAssertEqual(added?.pointValue, 2)
        XCTAssertFalse(added?.isCompleted ?? true)
        XCTAssertTrue(cal.isDate(added?.dueDate ?? .distantPast, inSameDayAs: store.today), "dated today")
        XCTAssertEqual(store.todos.map(\.title), ["Buy stamps"])
        XCTAssertEqual(planTodoTitles(store), ["Buy stamps"], "lands on Today's Plan at once")
        XCTAssertNil(store.quickAddTodoToToday(title: "   "), "a blank title adds nothing")
        XCTAssertEqual(store.todos.count, 1)
    }
}
