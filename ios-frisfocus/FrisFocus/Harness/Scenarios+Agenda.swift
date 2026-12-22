//
//  Scenarios+Agenda.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the empty plan, the agenda, the week
//  schedule and the scoring-rule (boosters / reduce / trains) tests.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let agenda: [HarnessScenario] = [
        // A season whose library holds tasks, none of them pinned today.
        HarnessScenario(
            name: "emptyPlan",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedEmptyPlan() }
        ),
        // One soft task in each agenda band and one in the Anytime tray.
        HarnessScenario(
            name: "agenda",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedAgenda() }
        ),
        // Tasks spread across the week, some timed.
        HarnessScenario(
            name: "week",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedWeek() }
        ),
        // An area booster and a habit train one completion from paying.
        HarnessScenario(
            name: "scoring",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedScoring() }
        ),
    ]
}

extension HarnessFixtures {
    // Agenda
    static let agendaMorning = "Morning pages"
    static let agendaAfternoon = "Long walk"
    static let agendaEvening = "Call Mum"
    static let agendaAnytime = "Water plants"

    // Week
    static let weekEarly = "Early pages"
    static let weekLate = "Evening swim"
    static let weekLift = "Lift weights"
    static let weekMarket = "Saturday market"

    // Scoring
    static let scoringLift = "Lift"
    static let scoringRun = "Run"
    static let scoringSwim = "Swim"
    static let scoringWater = "Glass of water"
    static let scoringStretch = "Stretch"
    static let scoringBooster = "Strong week"
    static let scoringTrain = "Morning train"

    /// The plan's one-time lessons already learned, so the screens under
    /// test open on their content.
    private static func markPlanLessonsSeen() {
        let d = UserDefaults.standard
        d.set(true, forKey: "hasSeenPlanSwipeHint")
        d.set(true, forKey: "agenda.introSeen.v1")
    }

    @MainActor
    private static func blankPlan(_ store: Store) {
        store.todos = []
        store.logEntries = []
        store.buckets = []
        store.boosters = []
        store.habitTrains = []
        store.avoidanceItems = []
        store.avoidanceOccurrences = []
        store.dayTemplates = []
        store.weekTemplateAssignments = []
        store.daySwaps = []
        store.cadenceLinks = []
    }

    @MainActor
    static func seedEmptyPlan() {
        seedHome()
        let store = Store()
        store.tasks = Store.seedTasks().map { task in
            var t = task
            t.pinSchedule = .none
            t.oneOffPinDate = nil
            return t
        }
        blankPlan(store)
        store.flushPendingSaves()
        markPlanLessonsSeen()
    }

    @MainActor
    static func seedAgenda() {
        seedHome()
        let store = Store()
        store.tasks = [
            FFTask(title: agendaMorning, category: .creative, pointValue: 6, pinSchedule: .daily, partOfDay: .morning),
            FFTask(title: agendaAfternoon, category: .health, pointValue: 4, pinSchedule: .daily, partOfDay: .afternoon),
            FFTask(title: agendaEvening, category: .people, pointValue: 5, pinSchedule: .daily, partOfDay: .evening),
            FFTask(title: agendaAnytime, category: .apartment, pointValue: 2, pinSchedule: .daily, partOfDay: .anytime),
        ]
        blankPlan(store)
        store.agendaIsDefaultDayView = false
        store.flushPendingSaves()
        markPlanLessonsSeen()
    }

    @MainActor
    static func seedWeek() {
        seedHome()
        let store = Store()
        // Listed late-first so the default order and the time order differ.
        store.tasks = [
            FFTask(title: weekLate, category: .fitness, pointValue: 5, pinSchedule: .daily,
                   timeWindow: TimeWindow(startMinutes: 18 * 60, endMinutes: 19 * 60)),
            FFTask(title: weekLift, category: .fitness, pointValue: 6, pinSchedule: .daysOfWeek([2, 4])),
            FFTask(title: weekEarly, category: .creative, pointValue: 6, pinSchedule: .daily,
                   timeWindow: TimeWindow(startMinutes: 7 * 60, endMinutes: 8 * 60)),
            FFTask(title: weekMarket, category: .apartment, pointValue: 3, pinSchedule: .daysOfWeek([7]),
                   timeWindow: TimeWindow(startMinutes: 10 * 60, endMinutes: 11 * 60)),
        ]
        blankPlan(store)
        store.flushPendingSaves()
        markPlanLessonsSeen()
    }

    @MainActor
    static func seedScoring() {
        seedHome()
        let store = Store()
        let water = FFTask(title: scoringWater, category: .health, pointValue: 2, pinSchedule: .daily)
        let stretch = FFTask(title: scoringStretch, category: .health, pointValue: 3, pinSchedule: .daily)
        store.tasks = [
            FFTask(title: scoringLift, category: .fitness, pointValue: 5, pinSchedule: .daily),
            FFTask(title: scoringRun, category: .fitness, pointValue: 5, pinSchedule: .daily),
            FFTask(title: scoringSwim, category: .fitness, pointValue: 5, pinSchedule: .daily),
            water,
            stretch,
        ]
        blankPlan(store)
        store.boosters = [
            WeeklyBooster(seasonId: store.currentSeason.id, name: scoringBooster,
                          reference: .category(.fitness), threshold: 2, period: .week, bonusPoints: 12),
        ]
        store.habitTrains = [
            HabitTrain(name: scoringTrain, bonusPoints: 9, seasonId: store.currentSeason.id, steps: [
                HabitTrainStep(orderIndex: 0, type: .task, taskId: water.id),
                HabitTrainStep(orderIndex: 1, type: .note, noteText: "Open the curtains"),
                HabitTrainStep(orderIndex: 2, type: .task, taskId: stretch.id),
            ]),
        ]
        store.flushPendingSaves()
        markPlanLessonsSeen()
    }
}
#endif
