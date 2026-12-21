//
//  WalkthroughTests.swift
//  FrisFocusTests
//
//  REQ-047: concept lessons fire once, and teaching progress syncs to
//  `walkthrough_progress` as the union of what every device has seen.
//

import XCTest
@testable import FrisFocus

@MainActor
final class WalkthroughTests: StubTestCase {

    /// One phone's local storage. Each "device" gets its own defaults so
    /// two managers in one process behave like two installs.
    private func phone(_ name: String) -> UserDefaults {
        let suite = "frisfocus.tests.walkthrough.\(name)"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        return UserDefaults(suiteName: suite)!
    }

    private func serverSeen() -> Set<String>? {
        let row = backend.rows("walkthrough_progress").first {
            StubBackend.norm(StubBackend.str($0["user_id"])) == StubBackend.norm(TestHarness.meId)
        }
        guard let row else { return nil }
        return Set((row["seen_lessons"] as? [String]) ?? [])
    }

    /// Waits for the stub server's row to satisfy `condition`.
    private func waitForServer(
        _ what: String,
        timeout: TimeInterval = 5,
        _ condition: (Set<String>) -> Bool,
        file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let seen = serverSeen(), condition(seen) { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("server never held \(what); it holds \(serverSeen().map { $0.sorted() } ?? [])", file: file, line: line)
    }

    /// The first time a lesson's trigger happens it may show; once its
    /// sheet has been dismissed it never fires again, on this launch or
    /// the next.
    func testLessonFiresOnce() {
        let storage = phone("once")
        let launch1 = WalkthroughManager(defaults: storage)

        // First trigger: the surface may raise the sheet.
        XCTAssertTrue(launch1.claim(.dayShape), "first trigger shows the lesson")
        XCTAssertEqual(launch1.presenting, "dayShape")
        // The sheet is dismissed (what every walkthroughLessonSheet host does).
        launch1.markSeen(.dayShape)
        launch1.release(.dayShape)
        XCTAssertNil(launch1.presenting)

        // Second trigger, same launch: nothing shows.
        XCTAssertFalse(launch1.claim(.dayShape), "second trigger does not show it")

        // Second trigger on a later launch of the same phone: still nothing,
        // while a lesson never seen still can show (so this is the seen
        // record speaking, not the once-per-session budget).
        let launch2 = WalkthroughManager(defaults: storage)
        XCTAssertFalse(launch2.claim(.dayShape), "a seen lesson stays seen across launches")
        XCTAssertTrue(launch2.claim(.fullDay), "an unseen lesson still fires on the next launch")
    }

    /// Two devices on one account each see different lessons; the server
    /// row ends up holding the union, and a device whose copy is stale
    /// never erases what the other one added.
    func testProgressMergesByUnion() async throws {
        signIn()
        let me = TestHarness.meId
        let phoneA = WalkthroughManager(defaults: phone("A"))
        let phoneB = WalkthroughManager(defaults: phone("B"))

        // Before signing in, each phone has seen something different.
        phoneA.markSeen(.dayShape)
        phoneB.markSeen(.firstProof)

        // Phone A signs in first and publishes what it knows.
        phoneA.setUserId(me)
        try await waitForServer("A's lesson") { $0 == ["dayShape"] }

        // Phone B signs in: it adopts A's lesson and publishes the union.
        phoneB.setUserId(me)
        try await waitForServer("the union of A and B") { $0 == ["dayShape", "firstProof"] }
        XCTAssertTrue(phoneB.seen.isSuperset(of: ["dayShape", "firstProof"]))

        // Phone A loaded before B wrote, so its copy is stale. It sees one
        // more lesson; that write must keep B's lesson on the server.
        phoneA.markSeen(.theRead)
        try await waitForServer("all three lessons") { $0 == ["dayShape", "firstProof", "theRead"] }
        XCTAssertTrue(phoneA.seen.contains("firstProof"), "A adopts what B saw")

        // Phone B, stale in turn, sees one more: still the union.
        phoneB.markSeen(.weekShape)
        try await waitForServer("all four lessons") { $0 == ["dayShape", "firstProof", "theRead", "weekShape"] }

        XCTAssertEqual(backend.rows("walkthrough_progress").count, 1, "one row per account")
    }
}
