//
//  Scenarios+Plan.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the Today's Plan / tasks tests.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let plan: [HarnessScenario] = [
        // Home with a short, known plan: two flat daily tasks, a tiered
        // and a quantity task, and no to-dos.
        HarnessScenario(
            name: "plan",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedPlan() }
        ),
        // Home, last opened yesterday, with one of yesterday's to-dos
        // still open: the launch is the first open of a new day.
        HarnessScenario(
            name: "carryForward",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedCarryForward() }
        ),
    ]
}

extension HarnessFixtures {
    static let planDoneTask = "Stretch for ten"
    static let planLeaveTask = "Inbox to zero"
    static let planTieredTask = "Sleep"
    static let planQuantityTask = "Pushups"
    static let carryForwardTodo = "Return the library book"

    @MainActor
    static func seedPlan() {
        seedHome()
        let store = Store()
        var sleep = FFTask(title: planTieredTask, category: .health, pointValue: 4, pinSchedule: .daily)
        sleep.scoring = ScoringConfig(type: .tiered, unit: "hours",
                                      tiers: [ScoreTier(threshold: 6, points: 2), ScoreTier(threshold: 8, points: 4)])
        var pushups = FFTask(title: planQuantityTask, category: .fitness, pointValue: 3, pinSchedule: .daily)
        pushups.scoring = ScoringConfig(type: .quantity, unit: "pushups",
                                        baseThreshold: 20, basePoints: 3, unitSize: 10, pointsPerUnit: 1)
        store.tasks = [
            FFTask(title: planDoneTask, category: .fitness, pointValue: 5, pinSchedule: .daily),
            FFTask(title: planLeaveTask, category: .work, pointValue: 3, pinSchedule: .daily),
            sleep,
            pushups,
        ]
        store.todos = []
        store.logEntries = []
        store.flushPendingSaves()
        // The swipe lesson is already learned.
        UserDefaults.standard.set(true, forKey: "hasSeenPlanSwipeHint")
    }

    @MainActor
    static func seedCarryForward() {
        seedHome()
        let store = Store()
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date()))!
        store.todos = [
            Todo(title: carryForwardTodo, dueDate: cal.date(bySettingHour: 17, minute: 0, second: 0, of: yesterday),
                 pointValue: 3),
        ]
        store.flushPendingSaves()
        UserDefaults.standard.set(yesterday, forKey: "lastRolloverDate")
    }
}
#endif
