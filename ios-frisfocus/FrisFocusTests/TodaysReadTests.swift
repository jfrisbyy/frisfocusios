//
//  TodaysReadTests.swift
//  FrisFocusTests
//
//  REQ-096: Today's Read is fetched once and cached for the day; reopening
//  shows the cached read without another call. "Think again" is offered
//  only when the day has changed since the read, and at most twice a day.
//
//  The real Store and TodaysReadService talk to the stub `todays-read`
//  function; the time of day is injected (`HarnessClock.override`).
//

import XCTest
@testable import FrisFocus

@MainActor
final class TodaysReadTests: StubTestCase {

    nonisolated private var cal: Calendar { Calendar.current }
    nonisolated private var todayStart: Date { cal.startOfDay(for: Date()) }
    nonisolated private func at(_ hour: Int, daysFromToday: Int = 0) -> Date {
        let day = cal.date(byAdding: .day, value: daysFromToday, to: todayStart)!
        return cal.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
    }

    private var calls: Int { requests(to: "/functions/v1/todays-read", method: "POST").count }

    override func setUp() {
        super.setUp()
        for key in ["needsYou.dismissed", "needsYou.snoozedUntil", "needsYou.cachedRead"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        HarnessClock.override = at(14)
        signIn()
        var n = 0
        backend.onFunction("todays-read") { _, _, _ in
            n += 1
            return .json([
                "read": "Read number \(n). The single is the thing today.",
                "cta_label": "Start the mix",
                "cta_type": "start_focus",
                "cta_target_id": NSNull(),
                "tone": "focus",
            ])
        }
    }

    override func tearDown() {
        HarnessClock.override = nil
        super.tearDown()
    }

    private func makeStore() -> Store {
        let store = Store()
        store.viewingDay = nil
        store.today = todayStart
        store.reminderValueThreshold = 8
        var season = Store.seedSeason()
        season.dailyGoal = 200
        store.currentSeason = season
        store.tasks = [
            FFTask(title: "Mix the single", category: .creative, pointValue: 10, pinSchedule: .daily),
            FFTask(title: "Lift", category: .fitness, pointValue: 9, pinSchedule: .daily),
            FFTask(title: "Read", category: .spiritual, pointValue: 9, pinSchedule: .daily),
            FFTask(title: "Walk", category: .health, pointValue: 9, pinSchedule: .daily),
        ]
        store.logEntries = []
        store.todos = []
        store.cadenceLinks = []
        store.flushPendingSaves()
        return store
    }

    // MARK: REQ-096

    func testCachedPerDay() async {
        let store = makeStore()
        XCTAssertTrue(store.canShowReadPrompt, "no read yet today: the prompt is offered")

        await store.generateTodaysRead()
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(store.needsYou.phase, .shown)
        let read = store.needsYou.read(for: at(14))
        XCTAssertEqual(read?.payload.read, "Read number 1. The single is the thing today.")
        XCTAssertEqual(read?.payload.ctaType, .startFocus)
        XCTAssertEqual(read?.dayKey, NeedsYouState.dayKey(for: at(14)))
        XCTAssertFalse(store.canShowReadPrompt, "one read a day: the prompt is gone")

        // Reopen the app later the same day: the cached read shows, no new call.
        HarnessClock.override = at(16)
        let reopened = Store()
        XCTAssertEqual(reopened.needsYou.phase, .shown)
        XCTAssertEqual(reopened.needsYou.read(for: at(16))?.payload.read, "Read number 1. The single is the thing today.")
        XCTAssertFalse(reopened.canShowReadPrompt)
        // Asking again with nothing changed doesn't spend a call.
        await reopened.generateTodaysRead()
        XCTAssertEqual(calls, 1, "the cached read is reused")

        // The next day the cache doesn't carry over.
        let tomorrow = at(11, daysFromToday: 1)
        XCTAssertNil(reopened.needsYou.read(for: tomorrow))
        reopened.needsYou.rolloverIfNeeded(now: tomorrow)
        XCTAssertNil(reopened.needsYou.read(for: tomorrow))
        XCTAssertEqual(reopened.needsYou.phase, .idle)
    }

    func testThinkAgainRules() async {
        let store = makeStore()
        await store.generateTodaysRead()
        XCTAssertEqual(calls, 1)

        // Nothing has changed since the read: no "Think again".
        XCTAssertFalse(store.canThinkAgain)
        await store.generateTodaysRead()
        XCTAssertEqual(calls, 1, "a re-ask with nothing changed is refused")

        // Crossing into the evening counts as the day changing.
        HarnessClock.override = at(18)
        XCTAssertTrue(store.canThinkAgain, "a crossed part of the day is a change")
        HarnessClock.override = at(14)
        XCTAssertFalse(store.canThinkAgain)

        // The day changes (a task is done): offered.
        store.completeTask(store.tasks[0])
        XCTAssertTrue(store.canThinkAgain)
        await store.generateTodaysRead()
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(store.needsYou.read()?.payload.read, "Read number 2. The single is the thing today.")
        XCTAssertFalse(store.canThinkAgain, "just re-read: nothing new since")

        // Changes again: the second and last think-again of the day.
        store.completeTask(store.tasks[1])
        XCTAssertTrue(store.canThinkAgain)
        await store.generateTodaysRead()
        XCTAssertEqual(calls, 3)

        // A third change: the cap holds.
        store.completeTask(store.tasks[2])
        XCTAssertFalse(store.canThinkAgain, "at most two think-agains a day")
        await store.generateTodaysRead()
        XCTAssertEqual(calls, 3)

        // A new day starts over: no read yet, so the resting prompt again.
        let tomorrow = at(11, daysFromToday: 1)
        HarnessClock.override = tomorrow
        store.today = cal.startOfDay(for: tomorrow)
        store.needsYou.rolloverIfNeeded(now: tomorrow)
        XCTAssertFalse(store.canThinkAgain, "no read yet on the new day")
        XCTAssertTrue(store.canShowReadPrompt, "the new day gets its own read")
    }
}
