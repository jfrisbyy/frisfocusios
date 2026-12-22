//
//  FocusTests.swift
//  FrisFocusTests
//
//  A running focus session (VISION §9): leaving the app drops a leaf,
//  locking the phone doesn't; a session itself never scores points.
//

import XCTest
import SwiftUI
@testable import FrisFocus

@MainActor
final class FocusTests: StubTestCase {

    private func controller(_ store: Store, _ name: String = #function) -> FocusSessionController {
        FocusSessionController(
            store: store,
            blocking: FocusBlockingService(backend: FakeScreenTime(status: .unavailable), defaults: FocusFixture.defaults(name)),
            activity: FocusActivityManager(publisher: RecordingActivityPublisher()),
            canopyTotal: 26
        )
    }

    /// REQ-104: switching apps (inactive → background with no lock
    /// signal) drops a leaf and the return says so; locking the phone
    /// (the lock signal before background) drops none.
    func testLeaveDropsLeafLockDoesNot() {
        let store = FocusFixture.store()
        let c = controller(store)
        let t0 = Date()
        c.begin(plannedDuration: 25 * 60, label: "Write", attachments: [], now: t0)

        // Switching apps.
        XCTAssertEqual(c.handleScenePhase(.inactive, now: t0 + 10), .none, "inactive alone is not classified")
        XCTAssertEqual(c.handleScenePhase(.background, now: t0 + 11), .leafFell(total: 1))
        XCTAssertEqual(store.activeFocusSession?.leaves.count, 1, "the leave is recorded")
        XCTAssertNil(store.activeFocusSession?.leaves.last?.awaySeconds, "still away")
        XCTAssertEqual(c.handleScenePhase(.active, now: t0 + 71), .welcomeBack(leavesFell: 1, awaySeconds: 60))
        XCTAssertEqual(store.activeFocusSession?.leaves.last?.awaySeconds, 60)

        // Locking the phone: the lock signal comes between inactive and background.
        XCTAssertEqual(c.handleScenePhase(.inactive, now: t0 + 100), .none)
        c.deviceWillLock()
        XCTAssertEqual(c.handleScenePhase(.background, now: t0 + 101), .none, "a lock is not a leave")
        XCTAssertEqual(store.activeFocusSession?.leaves.count, 1, "no leaf fell for the lock")
        XCTAssertEqual(c.handleScenePhase(.active, now: t0 + 400), .returnedFromLock, "no welcome-back after a lock")
        XCTAssertEqual(store.activeFocusSession?.leaves.count, 1)

        // The lock flag is spent: the next app switch is a leave again.
        _ = c.handleScenePhase(.inactive, now: t0 + 500)
        XCTAssertEqual(c.handleScenePhase(.background, now: t0 + 501), .leafFell(total: 2))
        XCTAssertEqual(c.handleScenePhase(.active, now: t0 + 531), .welcomeBack(leavesFell: 2, awaySeconds: 30))

        // After the session ends, leaving the app costs nothing.
        c.finish(now: t0 + 600)
        XCTAssertEqual(c.handleScenePhase(.background, now: t0 + 601), .none)
        XCTAssertEqual(store.focusSessions.last?.leaves.count, 2, "the record keeps exactly the two real leaves")
    }
}
