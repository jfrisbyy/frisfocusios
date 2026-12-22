//
//  NotificationPrimeTests.swift
//  FrisFocusTests
//
//  REQ-054: the notification prime card on Home shows only once there is
//  something deliverable (a cheer, friend, like, comment or request) and
//  the OS permission is still undetermined; "No thanks" is for good.
//

import XCTest
import UserNotifications
@testable import FrisFocus

@MainActor
final class NotificationPrimeTests: StubTestCase {

    /// One install's storage, fresh for each test.
    private func phone(_ name: String) -> UserDefaults {
        let suite = "frisfocus.tests.prime.\(name)"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        return UserDefaults(suiteName: suite)!
    }

    /// A permission door whose OS status the test sets, counting how
    /// often the system dialog would have been shown.
    private final class FakeOS {
        var status: UNAuthorizationStatus = .notDetermined
        var requests = 0
        var settingsOpened = 0
        var client: NotificationPermissionClient {
            NotificationPermissionClient(
                status: { self.status },
                request: { self.requests += 1; self.status = .denied; return false },
                openSettings: { self.settingsOpened += 1 }
            )
        }
    }

    private func emptyStore() -> Store {
        let store = Store()
        store.cheers = []
        store.friends = []
        store.likes = []
        store.comments = []
        return store
    }

    private func friend(_ name: String) -> Friend {
        Friend(displayName: name, initials: String(name.prefix(1)), accentColorHex: "#C9A227")
    }

    private func offered(_ m: NotificationManager, _ store: Store, requests: Int = 0) -> Bool {
        m.shouldOfferPrime(onLiveHome: true,
                           hasDeliverable: NotificationManager.hasDeliverable(store: store, incomingRequests: requests))
    }

    func testPrimeEligibility() async {
        let os = FakeOS()
        let manager = NotificationManager(permissions: os.client, defaults: phone("eligibility"))
        await manager.refreshPrimeEligibility()

        // Undetermined, nothing deliverable yet: no card.
        let store = emptyStore()
        XCTAssertFalse(offered(manager, store), "nothing deliverable → no prime card")

        // Each deliverable kind on its own brings it.
        let maya = friend("Maya")
        store.cheers = [Cheer(fromFriendId: maya.id, fromName: "Maya", fromInitials: "M", fromColorHex: "#C9A227",
                              toUserId: store.currentUserId, message: "Go on!")]
        XCTAssertTrue(offered(manager, store), "a cheer to me")
        store.cheers = []

        store.friends = [maya]
        XCTAssertTrue(offered(manager, store), "a friend")
        store.friends = []

        store.likes = [Like(postId: UUID(), fromFriendId: maya.id, fromName: "Maya")]
        XCTAssertTrue(offered(manager, store), "a like")
        store.likes = []

        store.comments = [Comment(postId: UUID(), fromFriendId: maya.id, fromName: "Maya", fromInitials: "M", text: "Lovely")]
        XCTAssertTrue(offered(manager, store), "a comment")
        store.comments = []

        XCTAssertTrue(offered(manager, store, requests: 1), "a friend request")
        XCTAssertFalse(offered(manager, store), "and gone again with nothing deliverable")

        // Not on the live home (onboarding, demo, the fork): never.
        XCTAssertFalse(manager.shouldOfferPrime(onLiveHome: false, hasDeliverable: true))

        // Once the OS has answered, either way, the card is done.
        store.friends = [maya]
        for decided in [UNAuthorizationStatus.authorized, .denied, .provisional] {
            os.status = decided
            await manager.refreshPrimeEligibility()
            XCTAssertFalse(offered(manager, store), "OS status \(decided.rawValue) → no card")
        }
        XCTAssertEqual(os.requests, 0, "the card never asks the OS by itself")
    }

    func testNoThanksIsPermanent() async {
        let os = FakeOS()
        let storage = phone("noThanks")
        let manager = NotificationManager(permissions: os.client, defaults: storage)
        await manager.refreshPrimeEligibility()
        let store = emptyStore()
        store.friends = [friend("Jun")]
        XCTAssertTrue(offered(manager, store), "precondition: the card is showing")

        manager.declinePrime()
        XCTAssertFalse(offered(manager, store), "No thanks hides it at once")
        XCTAssertEqual(os.requests, 0, "No thanks never shows the system dialog")

        // The conditions recur: more people, a request, a fresh look at the OS.
        store.likes = [Like(postId: UUID(), fromFriendId: UUID(), fromName: "Ola")]
        await manager.refreshPrimeEligibility()
        XCTAssertFalse(offered(manager, store, requests: 2), "it never comes back on this launch")

        // Nor on the next one.
        let nextLaunch = NotificationManager(permissions: os.client, defaults: storage)
        await nextLaunch.refreshPrimeEligibility()
        XCTAssertFalse(offered(nextLaunch, store, requests: 2), "it never comes back on a later launch")

        // A different install that never said no still gets the offer.
        let otherPhone = NotificationManager(permissions: os.client, defaults: phone("other"))
        await otherPhone.refreshPrimeEligibility()
        XCTAssertTrue(offered(otherPhone, store), "the decline is this install's answer, not a global off switch")
    }
}
