//
//  NeedsYouTests.swift
//  FrisFocusTests
//
//  REQ-092: Needs You is high-value open tasks pinned today, Cadence
//  routines with a skip penalty and non-quiet areas idle 7+ days, ranked,
//  and nothing else.
//  REQ-093: it keeps its hours (10 AM–10 PM) and hides once the day's
//  target is hit.
//  REQ-094: "Not today" and "Snooze til evening" hold for that day only;
//  Log it logs, Open opens the routine.
//
//  The time of day is injected (`HarnessClock.override`) so the hours
//  rules don't depend on when the suite runs.
//

import XCTest
@testable import FrisFocus

@MainActor
final class NeedsYouTests: XCTestCase {

    private var cal: Calendar { Calendar.current }
    private var todayStart: Date { cal.startOfDay(for: Date()) }
    private func at(_ hour: Int, _ minute: Int = 0, daysFromToday: Int = 0) -> Date {
        let day = cal.date(byAdding: .day, value: daysFromToday, to: todayStart)!
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    override func setUp() {
        super.setUp()
        for key in ["needsYou.dismissed", "needsYou.snoozedUntil", "needsYou.cachedRead"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        HarnessClock.override = nil
    }

    override func tearDown() {
        HarnessClock.override = nil
        super.tearDown()
    }

    /// A store with a known season and nothing else.
    private func makeStore(dailyGoal: Int = 50) -> Store {
        let store = Store()
        store.viewingDay = nil
        store.today = todayStart
        store.reminderValueThreshold = 8
        var season = Store.seedSeason()
        season.dailyGoal = dailyGoal
        // Three days in: an untouched area hasn't drifted yet.
        season.startDate = cal.date(byAdding: .day, value: -3, to: todayStart)!
        season.startedAt = season.startDate
        season.categories = [
            SeasonCategory(category: .creative, tier: .primary),
            SeasonCategory(category: .fitness, tier: .support),
            SeasonCategory(category: .people, tier: .support),
            SeasonCategory(category: .health, tier: .support),
            SeasonCategory(category: .work, tier: .quiet),
        ]
        store.currentSeason = season
        store.tasks = []
        store.todos = []
        store.logEntries = []
        store.cadenceLinks = []
        store.cadenceConnected = true
        return store
    }

    private func done(_ task: FFTask, daysAgo: Int, points: Int = 1) -> LogEntry {
        let day = cal.date(byAdding: .day, value: -daysAgo, to: at(9))!
        return LogEntry(date: day, taskId: task.id, pointsEarned: points, entryType: .completed, title: task.title)
    }

    // MARK: REQ-092

    func testSourcesAndRanking() {
        let store = makeStore()

        // In: high-value, pinned today, open. One carries a skip penalty.
        let mix = FFTask(title: "Mix the single", category: .creative, pointValue: 10, skipPenalty: -6, pinSchedule: .daily)
        let inbox = FFTask(title: "Inbox to zero", category: .work, pointValue: 9, pinSchedule: .daily)
        // Out: below the value threshold.
        let floss = FFTask(title: "Floss", category: .health, pointValue: 3, pinSchedule: .daily)
        // Out: high value but not pinned today.
        let library = FFTask(title: "Library run", category: .health, pointValue: 9, pinSchedule: .none)
        // Out: pinned and high value but already logged today.
        let run = FFTask(title: "Morning run", category: .fitness, pointValue: 9, pinSchedule: .daily)
        // Area checks (none pinned today):
        // people idle 10 days → drift card.
        let letters = FFTask(title: "Write letters", category: .people, pointValue: 9, pinSchedule: .none)
        // creative: one task idle 20 days but another touched 2 days ago → the AREA isn't idle.
        let oldIdea = FFTask(title: "Old idea", category: .creative, pointValue: 9, pinSchedule: .none)
        let lyrics = FFTask(title: "Lyrics", category: .creative, pointValue: 9, pinSchedule: .none)
        // work is a quiet area: idle forever, never a drift card.
        let taxes = FFTask(title: "Taxes", category: .work, pointValue: 9, pinSchedule: .none)
        store.tasks = [mix, inbox, floss, library, run, oldIdea, lyrics, letters, taxes]
        store.logEntries = [
            done(run, daysAgo: 0),
            done(letters, daysAgo: 10),
            done(oldIdea, daysAgo: 20),
            done(lyrics, daysAgo: 2),
        ]
        // Out: a to-do due today is not a Needs You source.
        store.todos = [Todo(title: "Call the bank", dueDate: at(12), pointValue: 9)]

        // In: a routine with a skip penalty, not yet run.
        let windDown = CadenceLink(accountId: "acct", type: .launchRun, routineId: UUID(),
                                   routineName: "Wind down", recurrence: .daily, skipPenalty: -4)
        // Out: a routine with no penalty.
        let journal = CadenceLink(accountId: "acct", type: .launchRun, routineId: UUID(),
                                  routineName: "Journal", recurrence: .daily)
        // Out: a penalty routine already run today.
        let stretch = CadenceLink(accountId: "acct", type: .launchRun, routineId: UUID(),
                                  routineName: "Stretch", recurrence: .daily, skipPenalty: -3)
        store.cadenceLinks = [windDown, journal, stretch]
        store.logEntries.append(LogEntry(date: at(8), cadenceLinkId: stretch.id, pointsEarned: 3,
                                         entryType: .completed, title: "Stretch"))

        let ranked = store.rankNeedsYou(now: at(14))
        XCTAssertEqual(ranked.map(\.key), [
            "task:\(mix.id.uuidString)",        // penalty at risk + value
            "routine:\(windDown.id.uuidString)",// penalty at risk
            "task:\(inbox.id.uuidString)",      // value only
            "drift:\(Category.people.rawValue)",// idle 10 days
        ], "exactly the four sources, ranked; nothing else")
        XCTAssertEqual(ranked.map(\.kind), [.task, .routine, .task, .drift])
        XCTAssertEqual(ranked.last?.driftDays, 10)
        let priorities = ranked.map(\.priority)
        XCTAssertEqual(priorities, priorities.sorted(by: >), "highest priority first")

        // The live property reads the same list at the injected clock.
        HarnessClock.override = at(14)
        XCTAssertEqual(store.rankedNeedsYou.map(\.key), ranked.map(\.key))

        // Nine days into the season, the never-touched health area has
        // drifted too (idle since the season began); quiet work still hasn't.
        store.currentSeason.startDate = cal.date(byAdding: .day, value: -9, to: todayStart)!
        store.currentSeason.startedAt = store.currentSeason.startDate
        let later = store.rankNeedsYou(now: at(14))
        XCTAssertEqual(Set(later.filter { $0.kind == .drift }.map(\.key)),
                       ["drift:\(Category.people.rawValue)", "drift:\(Category.health.rawValue)"])
        XCTAssertEqual(later.first { $0.key == "drift:\(Category.health.rawValue)" }?.driftDays, 9)
    }

    // MARK: REQ-093

    func testHoursAndTargetHide() {
        let store = makeStore(dailyGoal: 20)
        let mix = FFTask(title: "Mix the single", category: .creative, pointValue: 10, pinSchedule: .daily)
        store.tasks = [mix]

        // Outside 10 AM–10 PM: hidden.
        for (h, m) in [(6, 0), (9, 59), (22, 0), (23, 30)] {
            XCTAssertTrue(store.rankNeedsYou(now: at(h, m)).isEmpty, "nothing at \(h):\(m)")
            XCTAssertFalse(store.isNeedsYouVisible(now: at(h, m)), "section hidden at \(h):\(m)")
        }
        // Inside: shown.
        for (h, m) in [(10, 0), (14, 30), (21, 59)] {
            XCTAssertEqual(store.rankNeedsYou(now: at(h, m)).map(\.title), ["Mix the single"], "shown at \(h):\(m)")
            XCTAssertTrue(store.isNeedsYouVisible(now: at(h, m)), "section shown at \(h):\(m)")
        }
        // The section's live flag follows the injected clock too.
        HarnessClock.override = at(9, 30)
        XCTAssertFalse(store.needsYouSectionVisible)
        XCTAssertTrue(store.rankedNeedsYou.isEmpty)
        HarnessClock.override = at(15)
        XCTAssertTrue(store.needsYouSectionVisible)

        // The day reaches its target: hidden, even inside the hours.
        let other = FFTask(title: "Long session", category: .fitness, pointValue: 25, pinSchedule: .none)
        store.tasks.append(other)
        store.logEntries = [done(other, daysAgo: 0, points: 25)]
        XCTAssertTrue(store.needsYouTargetHit)
        XCTAssertTrue(store.rankNeedsYou(now: at(15)).isEmpty, "target hit: nothing to push")
        XCTAssertFalse(store.isNeedsYouVisible(now: at(15)), "target hit: section hidden")
        XCTAssertFalse(store.needsYouSectionVisible)
    }

    // MARK: REQ-094

    func testActionsPersistPerDay() {
        let store = makeStore()
        let mix = FFTask(title: "Mix the single", category: .creative, pointValue: 10, pinSchedule: .daily)
        let inbox = FFTask(title: "Inbox to zero", category: .work, pointValue: 9, pinSchedule: .daily)
        let lift = FFTask(title: "Lift", category: .fitness, pointValue: 8, pinSchedule: .daily)
        store.tasks = [mix, inbox, lift]
        let windDown = CadenceLink(accountId: "acct", type: .launchRun, routineId: UUID(),
                                   routineName: "Wind down", recurrence: .daily, skipPenalty: -4)
        store.cadenceLinks = [windDown]
        store.flushPendingSaves()

        let twoPM = at(14)
        HarnessClock.override = twoPM
        func item(_ title: String, _ s: Store = store, now: Date = twoPM) -> NeedsYouItem? {
            s.rankNeedsYou(now: now).first { $0.title == title }
        }
        XCTAssertEqual(Set(store.rankNeedsYou(now: twoPM).map(\.title)), ["Mix the single", "Inbox to zero", "Lift", "Wind down"])

        // Not today: gone for the rest of today, no penalty logged.
        store.needsYouNotToday(item("Mix the single")!)
        XCTAssertNil(item("Mix the single"))
        XCTAssertNil(item("Mix the single", now: at(21)))
        XCTAssertFalse(store.logEntries.contains { $0.taskId == mix.id }, "declining costs nothing and logs nothing")

        // Snooze til evening: back at 5 PM.
        store.needsYouSnoozeTilEvening(item("Inbox to zero")!)
        XCTAssertNil(item("Inbox to zero"))
        XCTAssertNil(item("Inbox to zero", now: at(16, 59)))
        XCTAssertNotNil(item("Inbox to zero", now: at(17, 1)), "re-surfaces in the evening")

        // Both survive reopening the app the same day.
        let reopened = Store()
        reopened.viewingDay = nil
        reopened.today = todayStart
        XCTAssertNil(item("Mix the single", reopened))
        XCTAssertNil(item("Inbox to zero", reopened))
        XCTAssertNotNil(item("Lift", reopened))

        // A new day: both are back.
        let tomorrow = at(14, daysFromToday: 1)
        reopened.needsYou.rolloverIfNeeded(now: tomorrow)
        XCTAssertFalse(reopened.needsYou.isHidden(key: "task:\(mix.id.uuidString)", now: tomorrow))
        XCTAssertFalse(reopened.needsYou.isHidden(key: "task:\(inbox.id.uuidString)", now: tomorrow))

        // Log it: logs the task and the card leaves.
        store.needsYouLog(item("Lift")!)
        XCTAssertTrue(store.hasLogEntryToday(forTaskId: lift.id))
        XCTAssertNil(item("Lift"))

        // Open: a routine card opens that routine in Cadence; tasks start focus.
        let routine = item("Wind down")!
        XCTAssertEqual(store.needsYouOpenURL(routine), windDown.runURL)
        XCTAssertNotNil(windDown.runURL)
        XCTAssertFalse(routine.canStartFocus)
        XCTAssertTrue(item("Mix the single", now: tomorrow)?.canStartFocus ?? false)
    }
}
