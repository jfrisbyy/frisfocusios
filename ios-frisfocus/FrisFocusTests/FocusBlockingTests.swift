//
//  FocusBlockingTests.swift
//  FrisFocusTests
//
//  App blocking via Screen Time (VISION §9). Apple's authorization can't
//  run in the simulator, so the app's decisions are driven through the
//  Screen Time seam: what each state says and leads to, and that the
//  shield is lifted on every way out of a block.
//

import XCTest
import SwiftUI
@testable import FrisFocus

@MainActor
final class FocusBlockingTests: StubTestCase {

    /// Words that would make a calm screen read like a scolding or a crash.
    private let harsh = ["error", "failed", "invalid", "late", "must"]

    private func assertPlain(_ g: FocusBlockingService.Guidance, _ state: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(g.headline.isEmpty, "\(state): headline", file: file, line: line)
        XCTAssertGreaterThan(g.help.count, 40, "\(state): the help explains", file: file, line: line)
        let text = (g.headline + " " + g.help).lowercased()
        for word in harsh {
            XCTAssertFalse(text.contains(word), "\(state) help reads harsh (\(word)): \(g.help)", file: file, line: line)
        }
    }

    /// REQ-107: not determined, denied and unavailable each explain
    /// themselves in plain words and lead to the right next step.
    func testAuthorizationStates() async {
        // Not determined: a yes from Apple comes first.
        let notYet = FakeScreenTime(status: .notDetermined)
        let a = FocusBlockingService(backend: notYet, defaults: FocusFixture.defaults("notYet"))
        a.acknowledgeExplainer()
        let ga = a.guidance
        assertPlain(ga, "notDetermined")
        XCTAssertEqual(ga.nextStep, .askApple)
        XCTAssertEqual(ga.actionTitle, "Allow app blocking")
        XCTAssertTrue(ga.help.contains("Apple"), "says who asks")
        XCTAssertEqual(notYet.authRequests, 0, "opening the block list asks nothing")
        // The next step asks Apple; a yes opens the picker.
        let outcome = await a.beginChoosingApps()
        XCTAssertEqual(notYet.authRequests, 1, "the next step asks Apple once")
        XCTAssertEqual(outcome, .showPicker)
        XCTAssertEqual(a.authStatus, .approved)
        XCTAssertEqual(a.guidance.nextStep, .chooseApps, "approved: choose the apps")

        // Denied: the switch is in Settings; the app never re-asks.
        let no = FakeScreenTime(status: .denied)
        let b = FocusBlockingService(backend: no, defaults: FocusFixture.defaults("denied"))
        b.acknowledgeExplainer()
        let gb = b.guidance
        assertPlain(gb, "denied")
        XCTAssertEqual(gb.nextStep, .openSettings)
        XCTAssertEqual(gb.actionTitle, "Open Settings")
        XCTAssertTrue(gb.help.contains("Settings › Screen Time"), "names where the switch lives")
        let deniedOutcome = await b.beginChoosingApps()
        XCTAssertEqual(deniedOutcome, .openSettings)
        XCTAssertEqual(no.authRequests, 0, "denied never re-prompts")

        // Unavailable (the simulator): nothing to do, focus still works.
        let none = FakeScreenTime(status: .unavailable)
        let c = FocusBlockingService(backend: none, defaults: FocusFixture.defaults("unavailable"))
        c.acknowledgeExplainer()
        let gc = c.guidance
        assertPlain(gc, "unavailable")
        XCTAssertEqual(gc.nextStep, .none)
        XCTAssertNil(gc.actionTitle, "no button that can't do anything")
        XCTAssertTrue(gc.help.contains("still works"), "reassures the block itself still runs")
        let unavailableOutcome = await c.beginChoosingApps()
        XCTAssertEqual(unavailableOutcome, .nothing)
        XCTAssertEqual(none.authRequests, 0)
        XCTAssertFalse(c.canBlockForReal)

        // Apple refusing the request keeps it retryable with plain words.
        let refused = FakeScreenTime(status: .notDetermined)
        refused.answer = .failure(NSError(domain: "FamilyControls", code: 3))
        let d = FocusBlockingService(backend: refused, defaults: FocusFixture.defaults("refused"))
        d.acknowledgeExplainer()
        let refusedOutcome = await d.beginChoosingApps()
        XCTAssertEqual(refusedOutcome, .showFailure)
        XCTAssertEqual(d.lastFailure?.canRetry, true, "a refusal stays retryable")
        XCTAssertEqual(d.guidance.nextStep, .askApple, "still offers to ask again")

        // The three headlines differ: each state says its own thing.
        XCTAssertEqual(Set([ga.headline, gb.headline, gc.headline]).count, 3)
    }

    /// REQ-108: the shield comes off when a block ends on time, when it is
    /// cancelled ("End here" / close), and on the next launch after the
    /// app was killed mid-block.
    func testShieldLifted() {
        let screenTime = FakeScreenTime(status: .approved, pickedCount: 3)
        let defaults = FocusFixture.defaults()
        func service() -> FocusBlockingService {
            let s = FocusBlockingService(backend: screenTime, defaults: defaults)
            s.refreshSelectionCount()
            return s
        }
        func controller(_ store: Store, _ blocking: FocusBlockingService) -> FocusSessionController {
            FocusSessionController(store: store, blocking: blocking,
                                   activity: FocusActivityManager(publisher: RecordingActivityPublisher()),
                                   canopyTotal: 26)
        }

        // 1. Ends on time.
        let store = FocusFixture.store()
        let blocking = service()
        let t0 = Date()
        let c1 = controller(store, blocking)
        c1.begin(plannedDuration: 25 * 60, label: nil, attachments: [], now: t0)
        XCTAssertTrue(screenTime.shieldApplied, "the chosen apps are silenced during the block")
        XCTAssertTrue(blocking.isShielding)
        c1.finish(now: t0 + 25 * 60)
        XCTAssertFalse(screenTime.shieldApplied, "lifted when the block ends")
        XCTAssertFalse(blocking.isShielding)

        // 2. Cancelled early, after leaving and coming back ("End here").
        let c2 = controller(store, blocking)
        c2.begin(plannedDuration: 25 * 60, label: nil, attachments: [], now: t0)
        XCTAssertTrue(screenTime.shieldApplied)
        _ = c2.handleScenePhase(.background, now: t0 + 60)
        _ = c2.handleScenePhase(.active, now: t0 + 90)
        c2.finish(now: t0 + 120)
        XCTAssertFalse(screenTime.shieldApplied, "lifted when the block is cancelled")

        // 3. A grove ended early lifts it too, and ends the grove.
        let c3 = controller(store, blocking)
        c3.begin(plannedDuration: 45 * 60, label: nil, attachments: [], now: t0)
        store.startSharedFocusBlock(friendIds: [], plannedDuration: 45 * 60)
        XCTAssertTrue(screenTime.shieldApplied)
        c3.finish(now: t0 + 300)
        XCTAssertFalse(screenTime.shieldApplied, "lifted when a grove ends")
        XCTAssertNil(store.activeSharedFocusBlock)

        // 4. Killed mid-block: Apple's shield outlives the process, the
        //    in-memory session does not. The next launch lifts it.
        let c4 = controller(store, blocking)
        c4.begin(plannedDuration: 60 * 60, label: nil, attachments: [], now: Date())
        XCTAssertTrue(screenTime.shieldApplied, "mid-block")
        // — the process dies here; nothing is finished —
        let relaunchedStore = Store()
        XCTAssertNil(relaunchedStore.activeFocusSession, "no session survives a kill")
        let relaunchedBlocking = service()
        relaunchedBlocking.liftLeftoverShield(for: relaunchedStore)
        XCTAssertFalse(screenTime.shieldApplied, "no shield remains on the next launch")

        // The launch safety net leaves a running block alone.
        let c5 = controller(relaunchedStore, relaunchedBlocking)
        c5.begin(plannedDuration: 60 * 60, label: nil, attachments: [], now: Date())
        relaunchedBlocking.liftLeftoverShield(for: relaunchedStore)
        XCTAssertTrue(screenTime.shieldApplied, "a block still running keeps its shield")
        c5.finish()
        XCTAssertFalse(screenTime.shieldApplied)
    }
}
