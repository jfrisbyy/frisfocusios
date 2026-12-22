//
//  Scenarios+Season.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the season view tests (VISION §12):
//  stats with a logged fortnight, a quiet season, a date-ending season on
//  its last day, past seasons (one restorable, one summary-only), the
//  Tasks tab with a Cadence credit, and a provisional season whose
//  invitation is about one task.
//
//  The board ("Harvest Season", begun 13 days ago, daily goal 20):
//    Strength  · Lift 10 (daily, logged every day incl. today, today's
//                carries a proof photo) · Stretch 3
//    Creative  · Write a verse 8 (daily, logged on even days back)
//    To-do     · Restring the guitar (due today)
//

#if DEBUG
import Foundation
import UIKit

extension HarnessExtraScenarios {
    static let season: [HarnessScenario] = [
        HarnessScenario(
            name: "seasonBoard",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedSeasonBoard() }
        ),
        // The same board with nothing logged.
        HarnessScenario(
            name: "seasonQuiet",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedSeasonBoard(logged: false) }
        ),
        // A thirty-day season whose last day is today.
        HarnessScenario(
            name: "seasonDateEnding",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedDateEnding() }
        ),
        // The board plus two past seasons: "Spring Strength" (a full
        // archive) and "Old Winter" (summary only).
        HarnessScenario(
            name: "seasonPast",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: {
                HarnessFixtures.seedSeasonBoard()
                HarnessFixtures.seedPastSeasons()
            }
        ),
        // A provisional season where "Evening walk" has run three days.
        HarnessScenario(
            name: "seasonInvitationTask",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedInvitationRun() },
            installHandlers: { b in
                HarnessFixtures.installSeasonSetupHandlers(b)
                HarnessFixtures.installFlakyTaskTune(b)
            }
        ),
    ]
}

extension HarnessFixtures {
    static let boardSeasonName = "Harvest Season"
    static let pastSeasonName = "Spring Strength"
    static let legacySeasonName = "Old Winter"
    static let proofFilename = "harness-season-proof.jpg"

    @MainActor
    static func seedSeasonBoard(logged: Bool = true) {
        seedHome()
        let store = Store()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var season = Store.seedSeason()
        season.name = boardSeasonName
        season.startDate = cal.date(byAdding: .day, value: -13, to: today)!
        season.startedAt = season.startDate
        // Sixty days, ending on a date: today is day 14 of 60, 47 left.
        season.endMode = .date
        season.lengthDays = 60
        season.endDate = cal.date(byAdding: .day, value: 59, to: season.startDate)
        season.dailyGoal = 20
        season.weeklyGoal = 120
        season.categories = [
            SeasonCategory(category: .fitness, tier: .primary, customName: "Strength"),
            SeasonCategory(category: .creative, tier: .support),
        ]
        store.currentSeason = season
        let lift = FFTask(title: "Lift", category: .fitness, pointValue: 10, pinSchedule: .daily)
        let stretch = FFTask(title: "Stretch", category: .fitness, pointValue: 3)
        let verse = FFTask(title: "Write a verse", category: .creative, pointValue: 8, pinSchedule: .daily)
        store.tasks = [lift, stretch, verse]
        store.todos = [Todo(title: "Restring the guitar", dueDate: today, pointValue: 2)]
        store.boosters = []
        store.habitTrains = []
        store.avoidanceItems = []
        store.pastSeasons = []
        store.archivedSeasons = []
        var entries: [LogEntry] = []
        if logged {
            for back in 0...13 {
                let noon = cal.date(byAdding: .hour, value: 12, to: cal.date(byAdding: .day, value: -back, to: today)!)!
                entries.append(LogEntry(date: noon, taskId: lift.id, pointsEarned: 10, entryType: .completed, title: lift.title))
                if back % 2 == 0, back > 0 {
                    entries.append(LogEntry(date: noon, taskId: verse.id, pointsEarned: 8, entryType: .completed, title: verse.title))
                }
            }
            // Today's lift has a proof photo pinned.
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            try? HarnessMedia.still(size: CGSize(width: 540, height: 960)).jpegData(compressionQuality: 0.7)?
                .write(to: docs.appendingPathComponent(proofFilename))
            store.proofPins = [ProofPin(date: today, taskId: lift.id, todoId: nil, filename: proofFilename)]
        } else {
            store.proofPins = []
        }
        store.logEntries = entries
        // Cadence is connected and one passive outcome scores this season.
        store.cadenceConnected = true
        store.cadenceLinks = [CadenceLink(
            accountId: "harness-cadence", type: .passiveOutcome,
            outcomeKind: .sleepDuration, threshold: 7, points: 5, seasonId: season.id
        )]
        store.flushPendingSaves()
        quietHome()
    }

    @MainActor
    static func seedDateEnding() {
        seedSeasonBoard()
        let store = Store()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var season = store.currentSeason
        season.endMode = .date
        season.lengthDays = 30
        season.startDate = cal.date(byAdding: .day, value: -29, to: today)!
        season.startedAt = season.startDate
        season.endDate = today
        store.currentSeason = season
        store.flushPendingSaves()
    }

    @MainActor
    static func seedPastSeasons() {
        let store = Store()
        let cal = Calendar.current
        var past = Store.seedSeason()
        past.name = pastSeasonName
        past.intention = "Get strong again"
        past.coverId = SeasonCoverKind.firstLight.rawValue
        past.startDate = cal.date(byAdding: .day, value: -120, to: Date())!
        past.lengthDays = 60
        var landed = Milestone(seasonId: past.id, weekNumber: 2, title: "Squat bodyweight", status: .cleared, pointValue: 40)
        landed.completedDate = cal.date(byAdding: .day, value: -90, to: Date())
        let missed = Milestone(seasonId: past.id, weekNumber: 6, title: "Run a 10k", status: .inMotion, pointValue: 60)
        past.milestones = [landed, missed]
        let squat = FFTask(title: "Squat", category: .fitness, pointValue: 8, pinSchedule: .daily)
        let archive = SeasonArchive(
            id: past.id, season: past, tasks: [squat],
            todos: [Todo(title: "Buy a belt", dueDate: nil, pointValue: 2)],
            archivedAt: cal.date(byAdding: .day, value: -60, to: Date())!
        )
        let legacy = PastSeasonSummary(
            name: legacySeasonName,
            startDate: cal.date(byAdding: .day, value: -300, to: Date())!,
            endDate: cal.date(byAdding: .day, value: -240, to: Date())!,
            milestonesReached: 1, milestonesTotal: 2
        )
        store.archivedSeasons = [archive]
        store.pastSeasons = [archive.summary(endedAt: archive.archivedAt), legacy]
        store.flushPendingSaves()
    }

    /// A provisional season, begun four days ago, where "Evening walk"
    /// has been done three days running: the invitation is about it.
    @MainActor
    static func seedInvitationRun() {
        seedHome()
        let store = Store()
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: -4, to: cal.startOfDay(for: Date()))!
        var season = store.currentSeason
        season.isProvisional = true
        season.milestones = []
        season.startDate = start
        season.startedAt = start
        season.endMode = .openEnded
        season.categories = [SeasonCategory(category: .health, tier: .primary)]
        store.currentSeason = season
        let walk = FFTask(title: "Evening walk", category: .health, pointValue: 4, pinSchedule: .daily)
        store.tasks = [walk]
        store.todos = []
        store.logEntries = (1...3).map { back in
            LogEntry(date: cal.date(byAdding: .hour, value: -24 * back, to: Date())!, taskId: walk.id,
                     pointsEarned: 4, entryType: .completed, title: walk.title)
        }
        store.flushPendingSaves()
        quietHome()
    }
}

/// Extra probe fields for the season view tests.
enum HarnessSeasonProbe {
    @MainActor
    static func extras(_ store: Store) -> [String: Any] {
        let season = store.currentSeason
        // Read so the probe re-renders each time the card is published
        // (the stub server's rows aren't observable on their own).
        _ = store.seasonSync?.lastCardPublishedAt
        let card = StubBackend.shared.rows("season_cards")
            .first { StubBackend.norm(StubBackend.str($0["user_id"])) == StubBackend.norm(TestHarness.meId) }
            .flatMap { SeasonCard.decode(fromJSON: $0["card"] as? String) }
        return [
            "seasonView": [
                "id": season.id.uuidString,
                "name": season.name,
                "coverId": season.coverId ?? NSNull(),
                "accentHex": season.accentHex ?? NSNull(),
                "moodLine": season.moodLine ?? NSNull(),
                "intention": season.intention ?? NSNull(),
                "categories": season.categories.map { c -> [String: Any] in
                    ["category": c.category.rawValue,
                     "name": store.categoryDisplayName(c.category),
                     "colorHex": c.customColorHex ?? NSNull()]
                },
                "milestones": season.milestones.map { ["title": $0.title, "done": $0.isCompleted] },
                "todos": store.todos.map(\.title),
                "boosters": store.boosters.map(\.name),
                "archivedSeasons": store.archivedSeasons.map(\.season.name),
                "pastSeasons": store.pastSeasons.map(\.name),
                "logCount": store.logEntries.count,
                "showSeasonComplete": store.showSeasonCompletePrompt,
                "publishedCard": card.map { c -> [String: Any] in
                    ["coverId": c.coverId ?? NSNull(), "accentHex": c.accentHex ?? NSNull(),
                     "moodLine": c.moodLine ?? NSNull(), "seasonName": c.seasonName ?? NSNull()]
                } ?? NSNull(),
            ] as [String: Any],
        ]
    }
}
#endif
