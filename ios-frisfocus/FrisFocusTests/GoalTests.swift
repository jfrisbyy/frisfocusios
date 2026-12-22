//
//  GoalTests.swift
//  FrisFocusTests
//
//  REQ-090: a new season's goals default to 50 a day / 350 a week, and a
//  provisional season recalibrates its daily goal to its strong day.
//  REQ-091: only items worth the reminder threshold (default 8) drive
//  reminders and Needs You.
//

import XCTest
@testable import FrisFocus

@MainActor
final class GoalTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    func testDefaults() throws {
        XCTAssertEqual(Season.defaultDailyGoal, 50)
        XCTAssertEqual(Season.defaultWeeklyGoal, 350)

        let empty = Store.emptySeason()
        XCTAssertEqual(empty.dailyGoal, 50)
        XCTAssertEqual(empty.weeklyGoal, 350)

        // A board with no targets of its own falls back to the same defaults.
        let draft = try JSONDecoder().decode(RubricDraft.self, from: Data("{}".utf8))
        XCTAssertEqual(draft.dailyTarget, 50)
        XCTAssertEqual(draft.weeklyTarget, 350)

        // A new season that carries no goals forward starts at 50/350,
        // whatever the old season's goals were.
        let store = Store()
        var old = Store.seedSeason()
        old.dailyGoal = 80
        old.weeklyGoal = 600
        store.currentSeason = old
        let fresh = store.startNewSeason(importing: .nothing, name: "Spring")
        XCTAssertEqual(fresh.dailyGoal, 50)
        XCTAssertEqual(fresh.weeklyGoal, 350)
        XCTAssertEqual(store.currentSeason.dailyGoal, 50)
    }

    func testProvisionalRecalibrates() {
        let store = Store()
        var season = Store.seedSeason()
        season.isProvisional = true
        season.dailyGoal = 50
        season.weeklyGoal = 350
        store.currentSeason = season

        let pages = FFTask(title: "Pages", category: .creative, pointValue: 10)
        let run = FFTask(title: "Run", category: .fitness, pointValue: 6)
        let call = FFTask(title: "Call", category: .people, pointValue: 4)
        store.tasks = [pages, run, call]

        // Giving things a rhythm makes the strong day the busiest weekday.
        store.setSchedule(.daily, timeWindow: nil, forTaskId: pages.id)
        XCTAssertEqual(store.currentSeason.dailyGoal, 10)
        XCTAssertEqual(store.currentSeason.weeklyGoal, 70)

        store.setSchedule(.daysOfWeek([2, 4]), timeWindow: nil, forTaskId: run.id)
        store.addWeekday(4, toTaskId: call.id)
        XCTAssertEqual(store.currentSeason.dailyGoal, 10 + 6 + 4, "Wednesday holds all three")
        XCTAssertEqual(store.currentSeason.weeklyGoal, 20 * 7)

        store.removeWeekday(4, fromTaskId: call.id)
        XCTAssertEqual(store.currentSeason.dailyGoal, 16)

        store.deleteTask(pages)
        XCTAssertEqual(store.currentSeason.dailyGoal, 6)

        // A graduated season keeps its deliberate goal.
        store.currentSeason.isProvisional = false
        store.currentSeason.dailyGoal = 42
        store.setSchedule(.daily, timeWindow: nil, forTaskId: call.id)
        XCTAssertEqual(store.currentSeason.dailyGoal, 42)
    }

    func testReminderThreshold() throws {
        UserDefaults.standard.removeObject(forKey: "reminderValueThreshold")
        let store = Store()
        XCTAssertEqual(store.reminderValueThreshold, 8, "default threshold")

        store.appMode = .clean
        store.viewingDay = nil
        store.today = cal.startOfDay(for: Date())
        store.currentSeason = Store.seedSeason()
        store.logEntries = []
        store.todos = []
        store.buckets = []
        store.cadenceLinks = []
        store.planReminderPrefs = PlanReminderPrefs()

        let morning = try XCTUnwrap(cal.date(bySettingHour: 0, minute: 5, second: 0, of: Date()))
        let elevenAM = try XCTUnwrap(cal.date(bySettingHour: 11, minute: 0, second: 0, of: Date()))
        let window = TimeWindow(startMinutes: 14 * 60, endMinutes: 15 * 60)
        let big = FFTask(title: "Studio session", category: .creative, pointValue: 12,
                         pinSchedule: .daily, timeWindow: window)
        let edge = FFTask(title: "Long run", category: .fitness, pointValue: 8,
                          pinSchedule: .daily, timeWindow: window)
        let small = FFTask(title: "Floss", category: .health, pointValue: 3,
                           pinSchedule: .daily, timeWindow: window, partOfDay: .evening)
        store.tasks = [big, edge, small]

        func remindedTitles() -> Set<String> {
            Set(store.plannedPlanReminders(now: morning).filter { $0.id.hasPrefix("plan-d0-task-") }.map(\.title))
        }
        func needsYouTitles() -> Set<String> {
            Set(store.rankNeedsYou(now: elevenAM).filter { $0.kind == .task }.map(\.title))
        }

        XCTAssertEqual(remindedTitles(), ["Studio session", "Long run"], "8+ remind, a 3 does not")
        XCTAssertEqual(needsYouTitles(), ["Studio session", "Long run"])
        let digest = try XCTUnwrap(store.plannedPlanReminders(now: morning).first { $0.id == "plan-d0-digest" })
        XCTAssertTrue(digest.body.hasPrefix("2 things"), "the morning count names only items worth reminding about")

        // Raise the bar: only the 12 is left.
        store.reminderValueThreshold = 10
        XCTAssertEqual(remindedTitles(), ["Studio session"])
        XCTAssertEqual(needsYouTitles(), ["Studio session"])

        // Lower it: everything drives reminders.
        store.reminderValueThreshold = 2
        XCTAssertEqual(remindedTitles(), ["Studio session", "Long run", "Floss"])
        XCTAssertEqual(needsYouTitles(), ["Studio session", "Long run", "Floss"])

        // The setting persists.
        store.persistAll()
        store.flushPendingSaves()
        XCTAssertEqual(Store().reminderValueThreshold, 2)
        UserDefaults.standard.removeObject(forKey: "reminderValueThreshold")
    }
}
