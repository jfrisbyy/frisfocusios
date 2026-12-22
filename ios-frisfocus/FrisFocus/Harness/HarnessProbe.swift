//
//  HarnessProbe.swift
//  FrisFocus
//
//  DEBUG ONLY. A UI test can't reach into the app process, so under the
//  UI harness the home carries one invisible accessibility element
//  ("harnessProbe") whose value is a JSON snapshot of what the Store
//  holds: the season, its tasks and Today's Plan. Tests read it after the
//  flow under test lands on the home, to prove the data and not only the
//  pixels. Absent outside UI tests and in Release builds.
//

#if DEBUG
import SwiftUI

struct HarnessProbeModifier: ViewModifier {
    var identifier: String = "harnessProbe"
    @Environment(Store.self) private var store
    @Environment(AuthManager.self) private var auth
    @Environment(ProfileStore.self) private var profileStore

    func body(content: Content) -> some View {
        if TestHarness.isUITest {
            content.overlay(alignment: .bottomLeading) {
                Text(" ")
                    .font(.system(size: 1))
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
                    .accessibilityElement()
                    .accessibilityLabel("harness probe")
                    .accessibilityValue(HarnessProbe.snapshot(store, auth: auth, profileStore: profileStore))
                    .accessibilityIdentifier(identifier)
            }
        } else {
            content
        }
    }
}

enum HarnessProbe {
    @MainActor
    static func snapshot(_ store: Store, auth: AuthManager? = nil, profileStore: ProfileStore? = nil) -> String {
        let season = store.currentSeason
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate]
        // The person's calendar day, not UTC's: a date chosen in the
        // evening must not read as tomorrow.
        iso.timeZone = .current
        let endMode: String = season.endMode?.rawValue ?? "none"
        var obj: [String: Any] = [
            "appMode": store.appMode.rawValue,
            "season": [
                "name": season.name,
                "isProvisional": season.isProvisional,
                "endMode": endMode,
                "endDate": season.endDate.map { iso.string(from: $0) } ?? NSNull(),
                "dailyGoal": season.dailyGoal,
                "milestones": season.milestones.map(\.title),
                "categories": season.categories.map { c -> [String: Any] in
                    ["category": c.category.rawValue, "name": c.customName ?? c.category.displayName]
                },
            ] as [String: Any],
            "tasks": store.tasks.map { t -> [String: Any] in
                [
                    "title": t.title,
                    "category": t.category.rawValue,
                    "value": t.pointValue,
                    "pinned": t.pinSchedule != .none,
                    "partOfDay": t.partOfDay.rawValue,
                ]
            },
            "todaysPlanCount": store.todaysPlan.count,
            // Needs You as the Store ranks it, what's been logged today,
            // and what the cards handed to other apps.
            "needsYou": [
                "cards": store.rankedNeedsYou.map(\.title),
                "loggedToday": store.tasks.filter { store.hasLogEntryToday(forTaskId: $0.id) }.map(\.title),
                "openedURLs": HarnessRecorder.shared.openedURLs,
                "readRecalls": store.needsYou.read(for: store.needsYouNow)?.recallCount ?? 0,
            ] as [String: Any],
            // The signed-in person's profile: what the app holds, and the
            // row the stub server saved (read on every render, and the
            // app's copy changing after a save is what re-renders it).
            "profile": profileStore?.myProfile.map { p -> [String: Any] in
                ["username": p.username ?? NSNull(), "avatarUrl": p.avatarUrl ?? NSNull()]
            } ?? NSNull(),
            "serverProfile": serverProfile(auth?.user?.id) ?? NSNull(),
            "todayScore": store.todayScore,
            "agendaIsDefault": store.agendaIsDefaultDayView,
            "boosters": store.boosters.map { b -> [String: Any] in
                ["name": b.name, "threshold": b.threshold, "bonus": b.bonusPoints]
            },
            "avoidance": store.avoidanceItems.map { a -> [String: Any] in
                ["name": a.name, "points": a.pointsPerOccurrence, "count": store.avoidanceCountInWindow(for: a)]
            },
            "trains": store.habitTrains.map { t -> [String: Any] in
                ["name": t.name, "bonus": t.bonusPoints, "steps": t.steps.count]
            },
        ]
        obj.merge(HarnessNotesProbe.extras(store)) { current, _ in current }
        obj.merge(HarnessMilestonesProbe.extras(store)) { current, _ in current }
        obj.merge(HarnessSeasonSetupProbe.extras(store)) { current, _ in current }
        obj.merge(HarnessSeasonProbe.extras(store)) { current, _ in current }
        obj.merge(HarnessProfileProbe.extras()) { current, _ in current }
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func serverProfile(_ userId: String?) -> [String: Any]? {
        guard let userId,
              let row = StubBackend.shared.rows("profiles").first(where: {
                  StubBackend.norm(StubBackend.str($0["id"])) == StubBackend.norm(userId)
              }) else { return nil }
        return ["username": row["username"] ?? NSNull(), "avatarUrl": row["avatar_url"] ?? NSNull()]
    }
}

extension View {
    func harnessProbe(_ identifier: String = "harnessProbe") -> some View {
        modifier(HarnessProbeModifier(identifier: identifier))
    }
}
#endif
