//
//  Scenarios+NeedsYou.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for Needs You, Today's Read and Task Tune.
//  Launch these with `-FFNow 14:00` so the 10 AM–10 PM window is open
//  whenever the suite runs.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let needsYou: [HarnessScenario] = [
        // Home with three high-value tasks pinned today (one with a skip
        // penalty) and a linked Cadence routine with a penalty.
        HarnessScenario(
            name: "needsYou",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedNeedsYou() },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                HarnessFixtures.installTodaysRead(b)
            }
        ),
        // Home where nothing needs attention: every task is low-value or done.
        HarnessScenario(
            name: "needsYouCalm",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedNeedsYouCalm() }
        ),
        // `needsYou`, signed out (the read asks to sign in).
        HarnessScenario(
            name: "needsYouSignedOut",
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedNeedsYou() },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                HarnessFixtures.installTodaysRead(b)
            }
        ),
        // A provisional season with a three-day run on one task, so the
        // home invites a scoped "talk it through" about it. The coach's
        // reply to the person's first message fails once.
        HarnessScenario(
            name: "taskTune",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedTaskTune() },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                HarnessFixtures.installFlakyTaskTune(b)
            }
        ),
    ]
}

extension HarnessFixtures {
    static let needsYouLead = "Mix the single"
    static let needsYouInbox = "Inbox to zero"
    static let needsYouLift = "Lift"
    static let needsYouRoutine = "Wind down"
    static let needsYouRoutineId = UUID(uuidString: "00000000-0000-4000-8000-0000000000e1")!
    static let todaysReadText = "The single has been waiting all week. One hour on the mix is the day."
    static let todaysReadCTA = "Start the mix"
    static let taskTuneTask = "Morning pages"
    static let taskTuneOpener = "Three mornings running. What would make the fourth easy?"
    static let taskTuneAnswer = "Then keep it short: ten minutes counts."

    /// Lessons already learned and the location explainer answered, so
    /// nothing floats over the Work zone.
    static func quietHome() {
        UserDefaults.standard.set(true, forKey: "hasSeenPlanSwipeHint")
        UserDefaults.standard.set(true, forKey: LocationExplainerCard.notNowKey)
    }

    @MainActor
    static func seedNeedsYou() {
        seedHome()
        let store = Store()
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.date(bySettingHour: 9, minute: 0, second: 0, of: Date())!)!
        let lead = FFTask(title: needsYouLead, category: .creative, pointValue: 10, skipPenalty: -6,
                          estimatedMinutes: 60, pinSchedule: .daily)
        let inbox = FFTask(title: needsYouInbox, category: .work, pointValue: 9, pinSchedule: .daily)
        let lift = FFTask(title: needsYouLift, category: .fitness, pointValue: 8, pinSchedule: .daily)
        store.tasks = [lead, inbox, lift]
        store.todos = []
        // Touched yesterday: no area has drifted.
        store.logEntries = [lead, lift].map {
            LogEntry(date: yesterday, taskId: $0.id, pointsEarned: 1, entryType: .completed, title: $0.title)
        }
        store.cadenceLinks = [
            CadenceLink(accountId: "harness", type: .launchRun, routineId: needsYouRoutineId,
                        routineName: needsYouRoutine, recurrence: .daily, skipPenalty: -4),
        ]
        store.cadenceConnected = true
        store.flushPendingSaves()
        quietHome()
    }

    @MainActor
    static func seedNeedsYouCalm() {
        seedHome()
        let store = Store()
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: cal.date(bySettingHour: 9, minute: 0, second: 0, of: Date())!)!
        let small = FFTask(title: "Water the plants", category: .health, pointValue: 2, pinSchedule: .daily)
        let big = FFTask(title: "Mix the single", category: .creative, pointValue: 10, pinSchedule: .none)
        let lift = FFTask(title: "Lift", category: .fitness, pointValue: 8, pinSchedule: .none)
        store.tasks = [small, big, lift]
        store.todos = []
        store.logEntries = [big, lift].map {
            LogEntry(date: yesterday, taskId: $0.id, pointsEarned: 1, entryType: .completed, title: $0.title)
        }
        store.cadenceLinks = []
        store.flushPendingSaves()
        quietHome()
    }

    /// A read in the shape `todays-read` returns, held two seconds so
    /// the thinking state is visible.
    static func installTodaysRead(_ b: StubBackend) {
        b.onFunction("todays-read") { _, _, _ in
            .json([
                "read": todaysReadText,
                "cta_label": todaysReadCTA,
                "cta_type": "start_focus",
                "cta_target_id": NSNull(),
                "tone": "focus",
            ])
        }
        b.delay("todays-read", seconds: 2)
    }

    @MainActor
    static func seedTaskTune() {
        seedHome()
        let store = Store()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var season = store.currentSeason
        season.isProvisional = true
        season.milestones = []
        season.startDate = cal.date(byAdding: .day, value: -6, to: today)!
        season.startedAt = season.startDate
        store.currentSeason = season
        let pages = FFTask(title: taskTuneTask, category: .creative, pointValue: 6, pinSchedule: .daily)
        store.tasks = [pages]
        store.todos = []
        store.logEntries = (1...3).map { back in
            let day = cal.date(byAdding: .day, value: -back, to: cal.date(bySettingHour: 8, minute: 0, second: 0, of: today)!)!
            return LogEntry(date: day, taskId: pages.id, pointsEarned: 6, entryType: .completed, title: pages.title)
        }
        store.flushPendingSaves()
        quietHome()
    }

    /// `task-tune` in its real reply shape. The opener answers; the first
    /// reply to something the person typed is a 500; the resend answers.
    static func installFlakyTaskTune(_ b: StubBackend) {
        var failedOnce = false
        b.onFunction("task-tune") { body, _, _ in
            let messages = ((body as? [String: Any])?["messages"] as? [[String: Any]]) ?? []
            if messages.isEmpty {
                return .json(["message": taskTuneOpener, "proposals": [], "done": false,
                              "raw": "{\"say\":\"\(taskTuneOpener)\"}"])
            }
            if !failedOnce {
                failedOnce = true
                return .json(["error": "Something went wrong"], status: 500)
            }
            return .json([
                "message": taskTuneAnswer,
                "proposals": [["label": "Shrink to 10 min", "detail": "Ten minutes still counts",
                               "change": ["action": "shrink", "est_minutes": 10]]],
                "done": false,
                "raw": "{\"say\":\"\(taskTuneAnswer)\"}",
            ])
        }
    }
}
#endif
