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
    @Environment(Store.self) private var store

    func body(content: Content) -> some View {
        if TestHarness.isUITest {
            content.overlay(alignment: .bottomLeading) {
                Text(" ")
                    .font(.system(size: 1))
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
                    .accessibilityElement()
                    .accessibilityLabel("harness probe")
                    .accessibilityValue(HarnessProbe.snapshot(store))
                    .accessibilityIdentifier("harnessProbe")
            }
        } else {
            content
        }
    }
}

enum HarnessProbe {
    @MainActor
    static func snapshot(_ store: Store) -> String {
        let season = store.currentSeason
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate]
        let endMode: String = season.endMode?.rawValue ?? "none"
        let obj: [String: Any] = [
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
                ]
            },
            "todaysPlanCount": store.todaysPlan.count,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}

extension View {
    func harnessProbe() -> some View { modifier(HarnessProbeModifier()) }
}
#endif
