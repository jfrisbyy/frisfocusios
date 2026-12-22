//
//  Scenarios+Milestones.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the Milestone zone and detail tests
//  (VISION §11).
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let milestones: [HarnessScenario] = [
        // Home, the season's first milestone already landed (so the next
        // one in motion is the second), the third with three steps to
        // reorder, and a journal note ready to link.
        HarnessScenario(
            name: "milestones",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedMilestones() }
        ),
        // Home with a season that has no milestones yet: the empty state.
        HarnessScenario(
            name: "milestonesEmpty",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedNoMilestones() }
        ),
    ]
}

extension HarnessFixtures {
    static let landedMilestone = "Finish 3 demos"
    static let nextMilestone = "Master the EP"
    static let stepsMilestone = "Release the single"
    static let milestoneSteps = ["Mix the single", "Shoot the cover", "Pitch to radio"]
    static let milestoneNote = "Studio notes: the low end needs room."

    @MainActor
    static func seedMilestones() {
        seedHome()
        let store = Store()
        var season = store.currentSeason
        if let i = season.milestones.firstIndex(where: { $0.title == landedMilestone }) {
            season.milestones[i].completedDate = Calendar.current.date(byAdding: .day, value: -2, to: Date())
            season.milestones[i].status = .cleared
        }
        if let i = season.milestones.firstIndex(where: { $0.title == stepsMilestone }) {
            season.milestones[i].steps = milestoneSteps.enumerated().map { MilestoneStep(title: $1, orderIndex: $0) }
        }
        store.currentSeason = season
        store.addNote(Note(createdAt: Date().addingTimeInterval(-3600), body: milestoneNote))
        store.flushPendingSaves()
    }

    @MainActor
    static func seedNoMilestones() {
        seedHome()
        let store = Store()
        store.currentSeason.milestones = []
        store.logEntries.removeAll { $0.milestoneId != nil }
        store.flushPendingSaves()
    }
}

/// What the milestone tests read off Home's probe: each milestone's
/// steps in order, its journey, and the same steps as the stub server
/// holds them in the synced season slice.
enum HarnessMilestonesProbe {
    static func extras(_ store: Store) -> [String: Any] {
        func steps(_ season: Season) -> [String: [String]] {
            Dictionary(season.milestones.map { ($0.title, $0.sortedSteps.map(\.title)) }, uniquingKeysWith: { a, _ in a })
        }
        let cloud = StubBackend.shared.rows("season_sync")
            .first { StubBackend.str($0["slice_key"]) == "season" }
            .flatMap { StubBackend.str($0["payload"]) }
            .flatMap { try? JSONDecoder().decode(Season.self, from: Data($0.utf8)) }
        return [
            "milestoneSteps": steps(store.currentSeason),
            "cloudMilestoneSteps": cloud.map(steps) ?? NSNull(),
            "milestoneJourney": Dictionary(store.currentSeason.milestones.map { m -> (String, [String: Any]) in
                (m.title, [
                    "steps": m.steps.count,
                    "photos": m.attachments.filter { $0.kind == .photo }.count,
                    "voiceMemos": m.attachments.filter { $0.kind == .voiceMemo }.count,
                    "notes": store.linkedNotes(for: m).compactMap(\.body),
                    "completed": m.isCompleted,
                ])
            }, uniquingKeysWith: { a, _ in a }),
        ]
    }
}
#endif
