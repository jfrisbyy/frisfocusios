//
//  HarnessEvents.swift
//  FrisFocus
//
//  DEBUG ONLY. Circle events under the UI harness (VISION §16):
//
//   • The simulator's notification permission can't be granted from a
//     test, so event reminders go to an in-memory center that keeps
//     pending requests the way the system does (same id replaces).
//   • An invisible "harness.events" element on the event page carries a
//     JSON snapshot: the events and RSVPs the stub server holds, the
//     pending reminders, and the send-push requests the app made.
//

#if DEBUG
import SwiftUI
import UserNotifications

@MainActor
final class HarnessPendingCenter: NotificationScheduling {
    static let shared = HarnessPendingCenter()
    private(set) var requests: [String: UNNotificationRequest] = [:]
    func add(_ request: UNNotificationRequest) async throws { requests[request.identifier] = request }
    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        for id in identifiers { requests[id] = nil }
    }
    func pendingNotificationRequests() async -> [UNNotificationRequest] { Array(requests.values) }

    /// Route the app's event reminders here (UI harness only).
    static func install() {
        EventReminders.center = shared
    }
}

struct HarnessEventsProbe: ViewModifier {
    @MainActor
    static func snapshot() -> String {
        let b = StubBackend.shared
        let events = b.rows("circle_events").map { row -> [String: Any] in
            [
                "id": StubBackend.str(row["id"]) ?? "",
                "title": StubBackend.str(row["title"]) ?? "",
                "location": StubBackend.str(row["location"]) ?? "",
                "repeat": StubBackend.str(row["repeat_frequency"]) ?? "",
                "linkedTask": StubBackend.str(row["linked_circle_task_id"]) ?? "",
                "reminder": row["reminder_minutes"] ?? NSNull(),
            ]
        }
        let rsvps = b.rows("circle_event_rsvps").map { row in
            "\(StubBackend.str(row["user_id"]) ?? ""):\(StubBackend.str(row["status"]) ?? "")"
        }.sorted()
        let pushes = b.requests
            .filter { $0.path.hasSuffix("/functions/v1/send-push") }
            .compactMap { $0.bodyJSON as? [String: Any] }
            .map { "\($0["type"] as? String ?? ""):\($0["recipientId"] as? String ?? "")" }
        let eventWrites = b.requests
            .filter { $0.path.hasSuffix("/rest/v1/circle_events") && $0.method != "GET" }
            .map { "\($0.method) \($0.body.map { String(decoding: $0, as: UTF8.self) } ?? "")" }
        let obj: [String: Any] = [
            "eventWrites": eventWrites,
            "events": events,
            "rsvps": rsvps,
            "pendingReminders": HarnessPendingCenter.shared.requests.keys.sorted(),
            "pushes": pushes,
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
                        .accessibilityLabel("harness events")
                        .accessibilityValue(Self.snapshot())
                        .accessibilityIdentifier("harness.events")
                }
            }
        } else {
            content
        }
    }
}

extension View {
    func harnessEventsProbe() -> some View { modifier(HarnessEventsProbe()) }
}
#endif
