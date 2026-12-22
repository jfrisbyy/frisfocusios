//
//  TodoTests.swift
//  FrisFocusTests
//
//  REQ-072: only a pointed to-do due today enters Today's Plan, and
//  quick-add makes a 2-point to-do for today.
//  REQ-073: an overdue to-do follows one rule on every surface: not on
//  today, never red or "late", offered only by the carry-forward prompt.
//

import XCTest
import SwiftUI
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

    func testOverdueRuleConsistent() {
        let yesterday = Todo(title: "Return the library book", dueDate: day(-1, 17), pointValue: 3)
        let older = Todo(title: "Renew the passport", dueDate: day(-3), pointValue: 5)
        let upcoming = Todo(title: "Water the plants", dueDate: day(2), pointValue: 2)
        let store = makeStore(today: day(0), todos: [yesterday, older, upcoming])
        let today = store.today
        let overdue = [yesterday, older]

        for todo in overdue {
            // The rule itself.
            XCTAssertEqual(todo.standing(on: today), .passed)
            XCTAssertFalse(todo.isOnPlan(on: today), "\(todo.title): not on today")
            // Plan, agenda bands, quick-add "already on today" check.
            XCTAssertFalse(planTodoTitles(store).contains(todo.title), "plan")
            XCTAssertFalse(store.todaysPlanByBand.flatMap(\.items).contains { $0.id == todo.id }, "agenda")
            XCTAssertFalse(store.isTodoOnToday(todo), "quick-add sheet")
            // Needs You never raises it.
            XCTAssertFalse(store.rankedNeedsYou.contains { $0.title.contains(todo.title) }, "Needs You")
            // The card: never "late", never red, styled like any open to-do.
            let text = todo.dueText(now: day(0, 9))
            XCTAssertFalse(text.localizedCaseInsensitiveContains("late"), "card says \(text)")
            XCTAssertFalse(text.localizedCaseInsensitiveContains("overdue"), "card says \(text)")
            for onSky in [false, true] {
                let tint = TodoCardView.metadataColor(for: todo, today: today, onSky: onSky)
                XCTAssertEqual(tint, TodoCardView.metadataColor(for: upcoming, today: today, onSky: onSky),
                               "\(todo.title) is tinted like an upcoming to-do")
                XCTAssertNotEqual(tint, Theme.alertRed)
                XCTAssertNotEqual(tint, Color(hex: 0xFF9B8A))
                let stroke = TodoCardView.checkboxStroke(for: todo, today: today, onSky: onSky)
                XCTAssertEqual(stroke, TodoCardView.checkboxStroke(for: upcoming, today: today, onSky: onSky))
            }
        }
        XCTAssertEqual(yesterday.dueText(now: day(0, 9)), "from Tue")

        // Clearing today's plan leaves overdue dates alone: it only clears today.
        store.clearTodaysPlan()
        XCTAssertNotNil(store.todos.first { $0.id == yesterday.id }?.dueDate)

        // The one way back: the morning carry-forward prompt offers yesterday's leftover.
        store.evaluateCarryForwardPrompt(now: day(0, 8))
        XCTAssertTrue(store.showCarryForwardPrompt)
        XCTAssertEqual(store.carryForwardCandidates.map(\.id), [yesterday.id])
        store.carryTodosForward([yesterday.id])
        XCTAssertEqual(planTodoTitles(store), ["Return the library book"], "carried forward, it is on today")
        XCTAssertFalse(planTodoTitles(store).contains(older.title), "nothing else snuck in")
    }
}
