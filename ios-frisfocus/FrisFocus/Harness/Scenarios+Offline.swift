//
//  Scenarios+Offline.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states and controls for offline behavior
//  (VISION §28).
//
//  `offline` is the social world (Maya, Jun and Ola are friends, one
//  circle) on a Home that has a season with milestones, tasks and
//  notes, all signed in. Tests launch it with `-FFOffline` so the phone
//  has no network from the first frame.
//
//  A UI test can't reach into the app, so the network is switched by a
//  Darwin notification the test posts:
//      com.frisfocus.harness.online    the network returns
//      com.frisfocus.harness.offline   the network goes away
//  and `harness.offline`, an invisible element on Home, carries what the
//  stub server holds (the cloud copy of the season, journal and log) so a
//  test can see what reached it after the network returned.
//

#if DEBUG
import SwiftUI

extension HarnessExtraScenarios {
    static let offline: [HarnessScenario] = [
        HarnessScenario(
            name: "offline",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
            },
            seedLocal: { HarnessFixtures.seedOfflineHome() }
        ),
    ]
}

extension HarnessFixtures {
    static let offlineTask = "Water the plants"

    /// Milestones and notes, with one plan task to complete.
    @MainActor
    static func seedOfflineHome() {
        seedMilestones()
        let store = Store()
        store.tasks = [FFTask(title: offlineTask, category: .health, pointValue: 3, pinSchedule: .daily)]
        store.todos = []
        store.logEntries = []
        store.flushPendingSaves()
        UserDefaults.standard.set(true, forKey: "hasSeenPlanSwipeHint")
    }
}

/// The network switch a UI test flips from outside the app.
enum HarnessConnectivity {
    static let online = "com.frisfocus.harness.online"
    static let offline = "com.frisfocus.harness.offline"

    @MainActor
    static func listen() {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        for name in [online, offline] {
            CFNotificationCenterAddObserver(center, nil, { _, _, name, _, _ in
                let goingOffline = (name?.rawValue as String?) == HarnessConnectivity.offline
                StubBackend.shared.setOffline(goingOffline)
            }, name as CFString, nil, .deliverImmediately)
        }
    }
}

/// What the stub server holds of the personal record.
struct HarnessOfflineProbe: ViewModifier {
    @MainActor
    static func snapshot() -> String {
        let b = StubBackend.shared
        func slice(_ key: String) -> String? {
            b.rows("season_sync").first { StubBackend.str($0["slice_key"]) == key }.flatMap { StubBackend.str($0["payload"]) }
        }
        let season = slice("season").flatMap { try? JSONDecoder().decode(Season.self, from: Data($0.utf8)) }
        let logged: Int = {
            guard let text = slice("logEntries"), let data = text.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) else { return 0 }
            if let array = obj as? [Any] { return array.count }
            return ((obj as? [String: Any])?["entries"] as? [Any])?.count ?? 0
        }()
        let obj: [String: Any] = [
            "offline": b.isOffline,
            "cloudSeasonName": season?.name ?? NSNull(),
            "cloudMilestones": season?.milestones.map(\.title) ?? [],
            "cloudNotes": b.rows("notes").compactMap { StubBackend.str($0["body"]) },
            "cloudLogEntries": logged,
        ]
        let data = (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    func body(content: Content) -> some View {
        if TestHarness.isUITest {
            content.overlay(alignment: .bottomLeading) {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    Text(" ")
                        .font(.system(size: 1))
                        .frame(width: 1, height: 1)
                        .allowsHitTesting(false)
                        .accessibilityElement()
                        .accessibilityLabel("harness offline")
                        .accessibilityValue(Self.snapshot())
                        .accessibilityIdentifier("harness.offline")
                }
            }
        } else {
            content
        }
    }
}

extension View {
    func harnessOfflineProbe() -> some View { modifier(HarnessOfflineProbe()) }
}
#endif
