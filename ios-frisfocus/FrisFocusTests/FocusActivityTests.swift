//
//  FocusActivityTests.swift
//  FrisFocusTests
//
//  The focus Live Activity payload (VISION §9, §26): the attributes and
//  content state the app builds, handed to ActivityKit as a session
//  starts, as each leaf falls, and as it ends.
//

import XCTest
import SwiftUI
@testable import FrisFocus

@MainActor
final class FocusActivityTests: StubTestCase {

    /// REQ-109: when a leaf falls, the Live Activity content carries
    /// startedAt, plannedDuration, leavesFallen and canopyTotal.
    func testPayloadUpdates() {
        let store = FocusFixture.store()
        let publisher = RecordingActivityPublisher()
        let activity = FocusActivityManager(publisher: publisher)
        let c = FocusSessionController(
            store: store,
            blocking: FocusBlockingService(backend: FakeScreenTime(status: .unavailable), defaults: FocusFixture.defaults()),
            activity: activity,
            canopyTotal: 26
        )
        let t0 = Date()
        let session = c.begin(plannedDuration: 45 * 60, label: "Deep work", attachments: [], now: t0)

        // Start: the label and a full canopy.
        let started = FocusActivityAttributes.ContentState(
            startedAt: session.startedAt, plannedDuration: 45 * 60, leavesFallen: 0, canopyTotal: 26)
        XCTAssertEqual(publisher.calls, [.start(label: "Deep work", started)])

        // A leaf falls.
        _ = c.handleScenePhase(.background, now: t0 + 30)
        let oneLeaf = FocusActivityAttributes.ContentState(
            startedAt: session.startedAt, plannedDuration: 45 * 60, leavesFallen: 1, canopyTotal: 26)
        XCTAssertEqual(publisher.calls.last, .update(oneLeaf))
        XCTAssertEqual(activity.lastState, oneLeaf)

        // Coming back and locking push nothing: only a real change does.
        _ = c.handleScenePhase(.active, now: t0 + 60)
        c.deviceWillLock()
        _ = c.handleScenePhase(.background, now: t0 + 90)
        _ = c.handleScenePhase(.active, now: t0 + 120)
        XCTAssertEqual(publisher.calls.count, 2, "no update without a fallen leaf")

        // A second leaf.
        _ = c.handleScenePhase(.background, now: t0 + 200)
        XCTAssertEqual(publisher.calls.last, .update(.init(
            startedAt: session.startedAt, plannedDuration: 45 * 60, leavesFallen: 2, canopyTotal: 26)))

        // The wall-clock anchor never moves (the system countdown reads it).
        for call in publisher.calls {
            if case .update(let s) = call {
                XCTAssertEqual(s.startedAt, session.startedAt)
                XCTAssertEqual(s.plannedDuration, 45 * 60)
            }
        }

        // The payload round-trips as ActivityKit encodes it.
        let data = try? JSONEncoder().encode(oneLeaf)
        let decoded = data.flatMap { try? JSONDecoder().decode(FocusActivityAttributes.ContentState.self, from: $0) }
        XCTAssertEqual(decoded, oneLeaf)

        // Ending closes the activity once.
        c.finish(now: t0 + 300)
        XCTAssertEqual(publisher.calls.last, .end)
        XCTAssertNil(activity.lastState)
        c.finish(now: t0 + 301)
        XCTAssertEqual(publisher.calls.filter { $0 == .end }.count, 1)

        // Picking up a running session (a relaunch) restarts it with the fallen count.
        let store2 = FocusFixture.store()
        store2.activeFocusSession = FocusSession(
            label: nil, startedAt: Date().addingTimeInterval(-600), plannedDuration: 25 * 60,
            leaves: [FocusLeave(leftAt: Date().addingTimeInterval(-300), awaySeconds: 20)])
        let publisher2 = RecordingActivityPublisher()
        let c2 = FocusSessionController(
            store: store2,
            blocking: FocusBlockingService(backend: FakeScreenTime(status: .unavailable), defaults: FocusFixture.defaults("resume")),
            activity: FocusActivityManager(publisher: publisher2),
            canopyTotal: 26
        )
        let resumed = c2.begin(plannedDuration: 45 * 60, label: "ignored", attachments: [])
        XCTAssertEqual(resumed.plannedDuration, 25 * 60, "the running session wins")
        XCTAssertEqual(publisher2.calls, [.start(label: nil, .init(
            startedAt: resumed.startedAt, plannedDuration: 25 * 60, leavesFallen: 1, canopyTotal: 26))])
    }
}
