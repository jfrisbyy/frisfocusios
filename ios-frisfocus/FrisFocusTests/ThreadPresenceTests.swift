//
//  ThreadPresenceTests.swift
//  FrisFocusTests
//
//  VISION §19 thread presence. Two real ThreadPresenceService instances,
//  me and Maya, each bound to our pair. Realtime websockets can't reach
//  the stub, so the test carries what each phone tracks (`myState`) to
//  the other through `receive(joins:leaves:)`, the one handler every
//  channel event goes through, as Supabase presence diffs do (a re-track
//  is a leave of the old state plus a join of the new). Who may join the
//  pair's private channel is proven by backend/tests/sql/thread_presence.sql.
//

import XCTest
@testable import FrisFocus

@MainActor
final class ThreadPresenceTests: XCTestCase {
    private let me = TestHarness.meId
    private let maya = HarnessFixtures.maya.id
    private let jun = HarnessFixtures.jun.id

    /// What `from` last told the room, delivered to `to` as a re-track.
    private func deliver(_ from: ThreadPresenceService, previous: ThreadPresenceState?, to: ThreadPresenceService) -> ThreadPresenceState {
        let now = from.myState
        to.receive(joins: [now], leaves: previous.map { [$0] } ?? [])
        return now
    }

    private func waitUntil(_ what: String, timeout: TimeInterval = 3, _ condition: () -> Bool) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition(), Date() < end {
            try? await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(condition(), "timed out waiting for \(what)")
    }

    func testStates() async throws {
        // Both phones resolve the same private room for the pair.
        XCTAssertEqual(ThreadPresenceService.topic(me, maya), ThreadPresenceService.topic(maya, me))
        XCTAssertEqual(ThreadPresenceService.topic(me, maya), "thread:\(min(me, maya)):\(max(me, maya))",
                       "the topic shape the channel policy authorizes")

        let mine = ThreadPresenceService()
        let hers = ThreadPresenceService()
        mine.prepare(myUserId: me, friendId: maya)
        hers.prepare(myUserId: maya, friendId: me)
        mine.typingPause = .milliseconds(300)

        // Nobody else in the thread yet.
        XCTAssertNil(hers.friendStatus)
        XCTAssertEqual(hers.friendLine, "PRIVATELY")

        // I open the thread: Maya sees me here now.
        var myLast = deliver(mine, previous: nil, to: hers)
        XCTAssertEqual(myLast.status, "here")
        XCTAssertTrue(hers.friendIsHere)
        XCTAssertEqual(hers.friendLine, "HERE NOW")

        // She opens it too: I see her.
        var herLast = deliver(hers, previous: nil, to: mine)
        XCTAssertEqual(mine.friendLine, "HERE NOW")

        // I type: she sees TYPING…, and the dots.
        mine.noteTyping()
        XCTAssertEqual(mine.myStatus, .typing)
        myLast = deliver(mine, previous: myLast, to: hers)
        XCTAssertEqual(hers.friendLine, "TYPING\u{2026}")
        XCTAssertTrue(hers.friendIsTyping)

        // Another keystroke doesn't re-announce, and a pause falls back to here.
        mine.noteTyping()
        XCTAssertEqual(mine.myStatus, .typing)
        await waitUntil("typing to settle back to here") { mine.myStatus == .here }
        myLast = deliver(mine, previous: myLast, to: hers)
        XCTAssertEqual(hers.friendLine, "HERE NOW")

        // Sending drops typing at once.
        mine.noteTyping()
        myLast = deliver(mine, previous: myLast, to: hers)
        XCTAssertEqual(hers.friendLine, "TYPING\u{2026}")
        mine.noteSent()
        XCTAssertEqual(mine.myStatus, .here)
        myLast = deliver(mine, previous: myLast, to: hers)
        XCTAssertEqual(hers.friendLine, "HERE NOW")

        // She opens my proof in the player: I see WATCHING YOUR PROOF.
        hers.setWatching(true)
        herLast = deliver(hers, previous: herLast, to: mine)
        XCTAssertTrue(mine.friendIsWatching)
        XCTAssertEqual(mine.friendLine, "WATCHING YOUR PROOF")
        XCTAssertTrue(mine.friendIsHere, "watching still counts as here")

        // She closes the player.
        hers.setWatching(false)
        herLast = deliver(hers, previous: herLast, to: mine)
        XCTAssertEqual(mine.friendLine, "HERE NOW")

        // Someone else's state on the channel never moves this thread.
        mine.receive(joins: [ThreadPresenceState(userId: jun, status: "typing")], leaves: [])
        XCTAssertEqual(mine.friendLine, "HERE NOW")
        mine.receive(joins: [], leaves: [ThreadPresenceState(userId: jun, status: "here")])
        XCTAssertEqual(mine.friendLine, "HERE NOW")

        // She leaves the thread: back to privately.
        mine.receive(joins: [], leaves: [herLast])
        XCTAssertNil(mine.friendStatus)
        XCTAssertFalse(mine.friendIsHere)
        XCTAssertEqual(mine.friendLine, "PRIVATELY")

        // Leaving the thread myself clears everything I knew.
        _ = deliver(hers, previous: nil, to: mine)
        XCTAssertTrue(mine.friendIsHere)
        mine.stop()
        XCTAssertNil(mine.friendStatus)
        XCTAssertEqual(mine.myStatus, .here)
    }
}
