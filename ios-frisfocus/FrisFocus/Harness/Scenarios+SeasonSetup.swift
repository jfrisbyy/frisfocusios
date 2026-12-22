//
//  Scenarios+SeasonSetup.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the season-setup tests (VISION §12):
//  the guided conversation from each of its doors, a saved conversation,
//  signed out, and the service failing in each of the ways it can.
//
//  `season-setup` answers in its real response shape (`{reply, raw}`, the
//  same object the edge function builds): the opener asks one question
//  with a teaching note and two answer pills; the reply to the first
//  answer recognizes nine areas (the app shows at most eight) and asks a
//  yes/no; the reply to the second answer is the finished season.
//
//  `-FFSetupFail offline,429,503,502` makes the replies to the person's
//  answers fail in that order, one failure per send, before the script
//  answers normally again (the opener always answers).
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let seasonSetup: [HarnessScenario] = [
        // The fork, signed in, no season: "Talk it through" opens setup inline.
        HarnessScenario(
            name: "seasonSetup",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedOnboardedNoSeason() },
            installHandlers: HarnessFixtures.installSeasonSetupHandlers
        ),
        // The fork with a conversation put down three days ago.
        HarnessScenario(
            name: "seasonSetupSaved",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: {
                HarnessFixtures.seedOnboardedNoSeason()
                SeasonSetupResumeStore.save(HarnessFixtures.savedSetupSnapshot(daysAgo: 3))
            },
            installHandlers: HarnessFixtures.installSeasonSetupHandlers
        ),
        // Home with a live season ("Album Season"): season detail's Next
        // season, Scoring settings → New season. Setup opens as a sheet.
        HarnessScenario(
            name: "seasonSetupHome",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: {
                HarnessFixtures.seedHome()
                HarnessFixtures.quietHome()
            },
            installHandlers: HarnessFixtures.installSeasonSetupHandlers
        ),
        // That home with a conversation put down three days ago.
        HarnessScenario(
            name: "seasonSetupHomeSaved",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: {
                HarnessFixtures.seedHome()
                HarnessFixtures.quietHome()
                SeasonSetupResumeStore.save(HarnessFixtures.savedSetupSnapshot(daysAgo: 3))
            },
            installHandlers: HarnessFixtures.installSeasonSetupHandlers
        ),
        // The same home, signed out.
        HarnessScenario(
            name: "seasonSetupSignedOut",
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: {
                HarnessFixtures.seedHome()
                HarnessFixtures.quietHome()
            },
            installHandlers: HarnessFixtures.installSeasonSetupHandlers
        ),
        // A provisional season begun today with two of the person's own
        // tasks: Home invites them into the full season conversation.
        HarnessScenario(
            name: "seasonSetupInvitation",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedSetupInvitation() },
            installHandlers: HarnessFixtures.installSeasonSetupHandlers
        ),
        // A season that ends when its milestones land, one left to go
        // (`setupLastMilestoneId`).
        HarnessScenario(
            name: "seasonSetupLastMilestone",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedLastMilestone() },
            installHandlers: HarnessFixtures.installSeasonSetupHandlers
        ),
    ]
}

extension HarnessFixtures {
    static let setupOpener = "Let's start with what matters most. What are you working toward this season?"
    static let setupTeaching = "There are no wrong answers here. Say it the way you'd say it to a friend."
    static let setupOpenerOptions = ["Getting stronger", "Finishing my album"]
    static let setupSecondQuestion = "Strength and music, then. Should mornings carry the training?"
    static let setupThreads = ["Strength", "Music", "Sleep", "Friends", "Reading", "Money", "Home", "Faith", "Garden"]
    static let setupSuggestedName = "Strong & Sounding"
    static let setupLastMilestoneId = "00000000-0000-4000-8000-0000000000f1"

    /// The closing turn: it explains the mechanics and waits.
    static let setupReveal = """
    Here's your season. A strong day lands near 14 points — not everything, just a good day. \
    The week asks for 100, which is more than seven strong days, because the end-of-week bonuses make up \
    the difference: three lifting days earns 10 more. The heaviest values sit on the hardest things, the \
    studio sessions, because that is where the season is really won. Take a look and change anything that's wrong.
    """

    /// The finished season, in the wire shape the server validates.
    static var setupRubric: [String: Any] {
        [
            "daily_target": 14,
            "weekly_target": 100,
            "categories": [
                ["name": "Strength", "color_hint": "#D85A30", "tasks": [
                    ["name": "Lift", "scoring_type": "flat", "value": 6, "est_minutes": 60],
                ]],
                ["name": "Music", "color_hint": "#7F77DD", "tasks": [
                    ["name": "Studio session", "scoring_type": "flat", "value": 8, "est_minutes": 180],
                    ["name": "Practice scales", "scoring_type": "flat", "value": 3, "est_minutes": 20],
                ]],
            ],
            "negatives": [
                ["name": "Doomscrolling", "negative_type": "per_instance", "value": 2],
            ],
            "weekly_boosters": [
                ["name": "Three lifting days", "references": "Lift", "metric": "days", "threshold": 3, "value": 10],
            ],
            "weekly_penalties": [],
            "milestones": [
                ["name": "Release the EP", "value": 60, "steps": [["name": "Mix the songs", "value": 10]]],
            ],
        ]
    }

    /// The `reply` object for the turn after `userTurns` answers.
    static func setupReply(userTurns: Int) -> [String: Any] {
        func color(_ i: Int) -> String { ["#D85A30", "#7F77DD", "#1D9E75", "#C2922F"][i % 4] }
        switch userTurns {
        case 0:
            return [
                "message": setupOpener, "threads": [], "teaching": setupTeaching,
                "answer_options": setupOpenerOptions, "done": false,
                "suggested_name": NSNull(), "suggested_length_days": NSNull(),
                "suggested_end_date": NSNull(), "suggested_open_ended": false, "rubric": NSNull(),
            ]
        case 1:
            return [
                "message": setupSecondQuestion,
                "threads": setupThreads.enumerated().map { ["name": $1, "color_hint": color($0)] },
                "teaching": NSNull(), "answer_options": ["Yes", "No"], "done": false,
                "suggested_name": NSNull(), "suggested_length_days": NSNull(),
                "suggested_end_date": NSNull(), "suggested_open_ended": false, "rubric": NSNull(),
            ]
        default:
            return [
                "message": setupReveal,
                "threads": setupThreads.prefix(2).enumerated().map { ["name": $1, "color_hint": color($0)] },
                "teaching": NSNull(), "answer_options": NSNull(), "done": true,
                "suggested_name": setupSuggestedName, "suggested_length_days": 60,
                "suggested_end_date": NSNull(), "suggested_open_ended": false,
                "rubric": setupRubric,
            ]
        }
    }

    /// The edge function's envelope: the clean reply, and `raw`, the
    /// same object as a string, replayed as history next time.
    static func setupEnvelope(_ reply: [String: Any]) -> [String: Any] {
        let data = (try? JSONSerialization.data(withJSONObject: reply, options: [.sortedKeys])) ?? Data()
        return ["reply": reply, "raw": String(decoding: data, as: UTF8.self)]
    }

    /// How many of the request's messages the person wrote.
    static func setupUserTurns(_ body: Any?) -> Int {
        let messages = ((body as? [String: Any])?["messages"] as? [[String: Any]]) ?? []
        return messages.filter { $0["role"] as? String == "user" }.count
    }

    /// What the server answers for each failure kind.
    static func setupFailure(_ kind: String) -> StubResponse {
        switch kind {
        case "offline": return StubResponse(status: -1, body: Data())
        case "429": return .json(["error": "You've used today's season conversations. Try again tomorrow."], status: 429)
        case "503": return .json(["error": "Season setup AI is not configured yet (missing OPENROUTER_API_KEY secret)"], status: 503)
        default: return .json(["error": "The AI returned an unreadable reply. Try again."], status: 502)
        }
    }

    static func installSeasonSetupHandlers(_ b: StubBackend) {
        installDefaultHandlers(b)
        let failures = (TestHarness.argument(after: "-FFSetupFail") ?? "")
            .split(separator: ",").map(String.init)
        installSeasonSetupScript(b, failures: failures)
    }

    /// The scripted conversation. `failures` are spent one per reply to
    /// something the person said.
    static func installSeasonSetupScript(_ b: StubBackend, failures: [String] = []) {
        var pending = failures
        b.onFunction("season-setup") { body, userId, _ in
            guard userId != nil else { return .json(["error": "Unauthorized"], status: 401) }
            let turns = setupUserTurns(body)
            if turns > 0, !pending.isEmpty {
                return setupFailure(pending.removeFirst())
            }
            return .json(setupEnvelope(setupReply(userTurns: turns)))
        }
    }

    /// A conversation put down after one answer, `daysAgo` days ago.
    static func savedSetupSnapshot(daysAgo: Int) -> SetupConversationSnapshot {
        let opener = setupEnvelope(setupReply(userTurns: 0))["raw"] as? String ?? ""
        let second = setupEnvelope(setupReply(userTurns: 1))["raw"] as? String ?? ""
        return SetupConversationSnapshot(
            history: [.assistant(opener), .user("Getting stronger"), .assistant(second)],
            currentMessage: setupSecondQuestion,
            lastAnswer: "Getting stronger",
            priorMessage: setupOpener,
            threads: [SetupThread(name: "Strength", colorHex: "#D85A30", arcPosition: 0.2)],
            teaching: nil,
            arcProgress: 0.3,
            userTurns: 1,
            savedAt: Date().addingTimeInterval(-Double(daysAgo) * 86_400 - 600)
        )
    }

    @MainActor
    static func seedSetupInvitation() {
        seedHome()
        let store = Store()
        var season = store.currentSeason
        season.isProvisional = true
        season.milestones = []
        season.startDate = Calendar.current.startOfDay(for: Date())
        season.startedAt = Date()
        store.currentSeason = season
        var walk = FFTask(title: "Evening walk", category: .health, pointValue: 4, pinSchedule: .daily)
        walk.isCustom = true
        var pages = FFTask(title: "Morning pages", category: .creative, pointValue: 5, pinSchedule: .daily)
        pages.isCustom = true
        store.tasks = [walk, pages]
        store.todos = []
        store.logEntries = []
        store.flushPendingSaves()
        quietHome()
    }

    @MainActor
    static func seedLastMilestone() {
        seedHome()
        let store = Store()
        var season = store.currentSeason
        season.endMode = .milestones
        var done = Milestone(seasonId: season.id, weekNumber: 1, title: "Write the songs", status: .cleared, pointValue: 20)
        done.completedDate = Date().addingTimeInterval(-86_400)
        var last = Milestone(seasonId: season.id, weekNumber: 2, title: "Finish the EP", status: .inMotion, pointValue: 20)
        last.id = UUID(uuidString: setupLastMilestoneId)!
        season.milestones = [done, last]
        store.currentSeason = season
        store.flushPendingSaves()
        quietHome()
    }
}

/// Extra probe fields for the season-setup tests: what the commit wrote
/// beyond the board itself.
enum HarnessSeasonSetupProbe {
    @MainActor
    static func extras(_ store: Store) -> [String: Any] {
        [
            "setup": [
                "intention": store.currentSeason.intention ?? NSNull(),
                "weeklyGoal": store.currentSeason.weeklyGoal,
                "seasonId": store.currentSeason.id.uuidString,
                "archivedSeasons": store.archivedSeasons.count,
                "todos": store.todos.count,
                "hasSavedConversation": SeasonSetupResumeStore.hasSaved,
                "buckets": store.buckets.map { bucket -> [String: Any] in
                    [
                        "title": bucket.title,
                        "start": bucket.timeWindow?.startMinutes ?? NSNull(),
                        "end": bucket.timeWindow?.endMinutes ?? NSNull(),
                    ]
                },
                "milestones": store.currentSeason.milestones.map { milestone -> [String: Any] in
                    ["title": milestone.title, "steps": milestone.steps.map(\.title)]
                },
            ] as [String: Any],
        ]
    }
}
#endif
