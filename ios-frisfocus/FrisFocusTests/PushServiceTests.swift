//
//  PushServiceTests.swift
//  FrisFocusTests
//
//  The app's half of push: the APNs token is registered against the
//  signed-in account and removed on sign-out (REQ-367), and a push that
//  arrives while the app is open still shows as a banner with the icon
//  badge cleared (REQ-368). Delivery itself is server-side (send-push).
//

import XCTest
import UserNotifications
@testable import FrisFocus

@MainActor
final class PushServiceTests: StubTestCase {

    private let apnsToken = Data([0xDE, 0xAD, 0xBE, 0xEF, 0x01, 0x02])
    private let hex = "deadbeef0102"

    private func settle(_ seconds: Double = 0.3) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private func tokenRows() -> [[String: Any]] { backend.rows("device_tokens") }

    func testTokenRegisteredAndRemoved() async throws {
        signIn()
        var registrations = 0
        let notifications = NotificationManager(
            permissions: NotificationPermissionClient(status: { .notDetermined }, request: { true }, openSettings: {}),
            defaults: UserDefaults(suiteName: "frisfocus.tests.push.\(UUID().uuidString)")!,
            registerForRemote: { registrations += 1 })
        notifications.setUserId(TestHarness.meId)

        // Permission granted: the app asks iOS for a token.
        await notifications.requestAuthorizationIfNeeded()
        XCTAssertEqual(registrations, 1, "granting permission registers for remote notifications")

        // APNs answers: the token lands against the account.
        notifications.didRegister(deviceToken: apnsToken)
        await notifications.tokenWriteSettled()
        var rows = tokenRows()
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?["token"] as? String, hex)
        XCTAssertEqual(rows.first?["user_id"] as? String, TestHarness.meId)
        XCTAssertEqual(rows.first?["platform"] as? String, "ios")

        // The same token again (every launch) is an upsert, not a second row.
        notifications.didRegister(deviceToken: apnsToken)
        await notifications.tokenWriteSettled()
        XCTAssertEqual(tokenRows().count, 1)

        // Somebody else's token on another phone is untouched by our sign-out.
        backend.insert("device_tokens", [["token": "othertoken", "user_id": "someone-else", "platform": "ios"]])

        // Sign out: this device's row is deleted, while the session is still valid.
        let auth = AuthManager()
        while auth.isLoading { await settle(0.05) }
        let store = Store()
        backend.clearRequests()
        let services = AccountLifecycle.Services(
            auth: auth, store: store, seasonSync: SeasonSyncService(), notesSync: NotesSyncService(),
            proofLibrarySync: ProofLibrarySyncService(), socialSync: SocialSyncService(),
            walkthrough: WalkthroughManager(), notifications: notifications)
        await AccountLifecycle.signOut(services)

        rows = tokenRows()
        XCTAssertEqual(rows.compactMap { $0["token"] as? String }, ["othertoken"],
                       "only this device's token row is gone")
        let delete = try XCTUnwrap(requests(to: "/rest/v1/device_tokens", method: "DELETE").first)
        XCTAssertEqual(StubBackend.userId(fromAuthorization: delete.headers["Authorization"]), TestHarness.meId,
                       "deleted as the person, before the session was dropped")
        XCTAssertNil(auth.user)

        // A token that arrives while signed out is held, not written for nobody.
        notifications.setUserId(nil)
        backend.clearRequests()
        notifications.didRegister(deviceToken: apnsToken)
        await notifications.tokenWriteSettled()
        XCTAssertTrue(requests(to: "/rest/v1/device_tokens").isEmpty, "no account, no write")
    }

    func testForegroundPresentation() {
        var badges: [Int] = []
        let original = NotificationManager.badgeSetter
        NotificationManager.badgeSetter = { badges.append($0) }
        defer { NotificationManager.badgeSetter = original }

        let options = NotificationManager.foregroundPresentation()
        XCTAssertTrue(options.contains(.banner), "the push still shows as a banner")
        XCTAssertFalse(options.contains(.badge), "the badge is not re-applied from the payload")
        XCTAssertEqual(badges, [0], "the app badge is cleared")
    }
}
