//
//  NotificationPrefsTests.swift
//  FrisFocusTests
//
//  REQ-262: Settings → Notifications → From friends has six switches
//  stored on the account. Switching a group off saves exactly that
//  group's push kinds (the wire values `send-push` matches on, where a
//  disabled kind is skipped with `kind_disabled`), and the choice
//  follows the account to another device.
//

import XCTest
@testable import FrisFocus

@MainActor
final class NotificationPrefsTests: StubTestCase {

    private func manager() -> NotificationManager {
        NotificationManager(
            permissions: NotificationPermissionClient(
                status: { .authorized }, request: { true }, openSettings: {}),
            defaults: UserDefaults(suiteName: "frisfocus.tests.prefs.\(UUID().uuidString)")!,
            registerForRemote: {})
    }

    private func savedDisabled() -> [String]? {
        let writes = requests(to: "/rest/v1/notification_preferences", method: "POST")
        guard let body = writes.last?.bodyJSON else { return nil }
        let row = (body as? [[String: Any]])?.first ?? (body as? [String: Any])
        return row?["disabled_kinds"] as? [String]
    }

    func testGroupsSaved() async {
        signIn()
        UserDefaults.standard.removeObject(forKey: "notifications.disabledKinds.\(TestHarness.meId)")
        let groups = PushKindGroup.all
        XCTAssertEqual(groups.count, 6, "six switches")
        XCTAssertEqual(Set(groups.flatMap(\.kinds).map(\.rawValue)), Set(PushKind.allCases.map(\.rawValue)),
                       "every push kind sits under a switch")

        let notifications = manager()
        notifications.setUserId(TestHarness.meId)
        await notifications.refreshPushPreferences()

        for group in groups {
            backend.clearRequests()
            notifications.setPushKinds(group.kinds, enabled: false)
            await notifications.preferencesSettled()
            XCTAssertEqual(Set(savedDisabled() ?? []), Set(group.kinds.map(\.rawValue)),
                           "\(group.title): its kinds, and only its kinds, are saved off")
            for kind in group.kinds { XCTAssertFalse(notifications.isPushEnabled(kind)) }
            for other in PushKind.allCases where !group.kinds.contains(other) {
                XCTAssertTrue(notifications.isPushEnabled(other), "\(other.rawValue) stays on")
            }

            // Another device signing in to the same account sees the same switches.
            let elsewhere = manager()
            elsewhere.setUserId(TestHarness.meId)
            await elsewhere.refreshPushPreferences()
            XCTAssertEqual(elsewhere.disabledPushKinds, Set(group.kinds.map(\.rawValue)),
                           "\(group.title): stored on the account, not the phone")

            notifications.setPushKinds(group.kinds, enabled: true)
            await notifications.preferencesSettled()
            XCTAssertEqual(savedDisabled(), [], "switching back on clears it")
        }

        // Two groups off at once are both saved.
        notifications.setPushKinds(groups[0].kinds, enabled: false)
        notifications.setPushKinds(groups[4].kinds, enabled: false)
        await notifications.preferencesSettled()
        XCTAssertEqual(Set(savedDisabled() ?? []), Set((groups[0].kinds + groups[4].kinds).map(\.rawValue)))
    }
}
