//
//  HarnessNotifications.swift
//  FrisFocus
//
//  DEBUG ONLY. The simulator remembers an app's notification answer
//  across installs and XCUITest cannot reset it, so a UI test pins the
//  permission instead:
//
//      -FFNotificationStatus notDetermined|denied|authorized
//      -FFNotificationAnswer allow|deny      (what the one system dialog gets)
//
//  Pinned, the status is read from here and the system dialog is answered
//  with the given answer (the dialog itself is iOS's, not ours). Opening
//  iOS Settings stays real: the app really hands over to Settings.
//

#if DEBUG
import Foundation
import UserNotifications

enum HarnessNotifications {
    @MainActor private static var status: UNAuthorizationStatus = pinnedStatus ?? .notDetermined
    /// How many times the app asked the OS for permission (read by tests
    /// through `requestCount` on the Settings row's accessibility value).
    @MainActor private(set) static var requestCount = 0

    private static var pinnedStatus: UNAuthorizationStatus? {
        switch TestHarness.argument(after: "-FFNotificationStatus") {
        case "notDetermined": return .notDetermined
        case "denied": return .denied
        case "authorized": return .authorized
        default: return nil
        }
    }

    static var client: NotificationPermissionClient? {
        guard TestHarness.isUITest, pinnedStatus != nil else { return nil }
        let allow = TestHarness.argument(after: "-FFNotificationAnswer") != "deny"
        return NotificationPermissionClient(
            status: { status },
            request: {
                requestCount += 1
                // The OS asks once; after that it answers without asking.
                if status == .notDetermined { status = allow ? .authorized : .denied }
                return status == .authorized
            },
            openSettings: NotificationPermissionClient.live.openSettings
        )
    }
}
#endif
