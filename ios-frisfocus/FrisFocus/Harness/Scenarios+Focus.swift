//
//  Scenarios+Focus.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the focus / grove UI tests, the
//  Screen Time stand-in they drive (Apple's authorization and picker
//  can't run in the simulator), and the focus probe the tests read.
//
//  `-FFScreenTime <notDetermined|approved|denied|unavailable>` installs
//  the stand-in. Asking Apple from `notDetermined` answers "approved".
//

#if DEBUG
import SwiftUI
import FamilyControls

extension HarnessExtraScenarios {
    static let focus: [HarnessScenario] = [
        // Home with three friends (Maya, Jun, Ola) and a known to-do.
        HarnessScenario(
            name: "focus",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
            },
            seedLocal: { HarnessFixtures.seedFocus() }
        ),
        // The same, plus two past groves with Maya (yesterday and today).
        HarnessScenario(
            name: "focusHistory",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
            },
            seedLocal: { HarnessFixtures.seedFocusHistory() }
        ),
    ]
}

extension HarnessFixtures {
    static let focusTodo = "Draft the intro"

    @MainActor
    static func seedFocus() {
        seedHome()
        let store = Store()
        store.todos.append(Todo(title: focusTodo, dueDate: Date()))
        store.flushPendingSaves()
    }

    @MainActor
    static func seedFocusHistory() {
        seedFocus()
        let store = Store()
        let mayaLocal = RemoteIDMapper.localUUID(forRemoteId: maya.id)
        let cal = Calendar.current
        let today = cal.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()
        let yesterday = cal.date(byAdding: .day, value: -1, to: today) ?? today
        store.sharedFocusBlocks = [
            SharedFocusBlock(hostId: store.currentUserId, label: "Study hall", startedAt: yesterday,
                             plannedDuration: 45 * 60, participantIds: [store.currentUserId, mayaLocal],
                             endedAt: yesterday.addingTimeInterval(45 * 60)),
            SharedFocusBlock(hostId: mayaLocal, label: "Morning pages", startedAt: today,
                             plannedDuration: 25 * 60, participantIds: [mayaLocal, store.currentUserId],
                             endedAt: today.addingTimeInterval(25 * 60)),
        ]
        store.flushPendingSaves()
    }
}

// MARK: - Screen Time stand-in

/// Answers for Apple's Screen Time stack under the UI harness.
@MainActor
final class HarnessScreenTime: ScreenTimeControlling {
    var status: FocusBlockingService.AuthStatus
    private(set) var authRequests = 0
    private(set) var shieldApplied = false
    /// How many apps the stand-in picker "chose".
    var pickedCount = 0

    init(status: FocusBlockingService.AuthStatus) {
        self.status = status
    }

    /// The stand-in, when a UI test asked for one.
    static func installedForUITest() -> HarnessScreenTime? {
        guard TestHarness.isUITest,
              let raw = TestHarness.argument(after: "-FFScreenTime"),
              let status = FocusBlockingService.AuthStatus(rawValue: raw) else { return nil }
        return HarnessScreenTime(status: status)
    }

    var authorizationStatus: FocusBlockingService.AuthStatus { status }

    func requestAuthorization() async throws {
        authRequests += 1
        if status == .notDetermined { status = .approved }
    }

    func itemCount(in selection: FamilyActivitySelection) -> Int { pickedCount }
    func applyShield(_ selection: FamilyActivitySelection) { shieldApplied = true }
    func clearShield() { shieldApplied = false }
}

/// Stands in for Apple's FamilyActivityPicker under the UI harness.
struct HarnessAppPicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(FocusBlockingService.self) private var blocking

    var body: some View {
        VStack(spacing: 20) {
            Text("Apple's app picker")
                .font(.serif(22))
                .accessibilityIdentifier("harnessAppPicker")
            Button("Pick three apps") {
                (blocking.backend as? HarnessScreenTime)?.pickedCount = 3
                blocking.refreshSelectionCount()
                dismiss()
            }
        }
        .padding(30)
        .focusHarnessProbe()
    }
}

// MARK: - Focus probe

/// An invisible element ("focusProbe") whose value is a JSON snapshot of
/// the focus state: Screen Time, the running session, the grove.
struct FocusHarnessProbeModifier: ViewModifier {
    @Environment(Store.self) private var store
    @Environment(FocusBlockingService.self) private var blocking

    func body(content: Content) -> some View {
        if TestHarness.isUITest {
            content.overlay(alignment: .bottomTrailing) {
                Text(" ")
                    .font(.system(size: 1))
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
                    .accessibilityElement()
                    .accessibilityLabel("focus probe")
                    .accessibilityValue(FocusHarnessProbe.snapshot(store, blocking))
                    .accessibilityIdentifier("focusProbe")
            }
        } else {
            content
        }
    }
}

enum FocusHarnessProbe {
    @MainActor
    static func snapshot(_ store: Store, _ blocking: FocusBlockingService) -> String {
        let harness = blocking.backend as? HarnessScreenTime
        func name(_ id: UUID) -> String {
            id == store.currentUserId ? "me" : (store.friends.first { $0.id == id }?.displayName ?? id.uuidString)
        }
        var obj: [String: Any] = [
            "screenTime": [
                "status": blocking.authStatus.rawValue,
                "authRequests": harness?.authRequests ?? -1,
                "items": blocking.blockedItemCount,
                "shielded": harness?.shieldApplied ?? blocking.isShielding,
                "explainerSeen": blocking.hasSeenExplainer,
            ] as [String: Any],
            "pastGroves": store.recentGroves.count,
        ]
        if let s = store.activeFocusSession {
            obj["session"] = [
                "plannedMinutes": Int(s.plannedDuration / 60),
                "label": s.label ?? NSNull(),
                "attachments": s.attachments.compactMap { store.focusAttachmentTitle($0) },
                "leaves": s.leaves.count,
            ] as [String: Any]
        }
        if let g = store.activeSharedFocusBlock {
            obj["grove"] = [
                "participants": g.participantIds.map(name),
                "presences": store.focusPresences.map { ["name": name($0.userId), "state": $0.state.rawValue] },
            ] as [String: Any]
        }
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}

extension View {
    func focusHarnessProbe() -> some View {
        modifier(FocusHarnessProbeModifier())
    }
}
#endif
