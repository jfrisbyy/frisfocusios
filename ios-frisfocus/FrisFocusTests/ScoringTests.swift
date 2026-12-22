//
//  ScoringTests.swift
//  FrisFocusTests
//
//  REQ-057, REQ-058: a day's score is the sum of that local day's log
//  entries (every kind), entries before the season began don't count,
//  and the week is the calendar week of the person's locale.
//

import XCTest
@testable import FrisFocus

@MainActor
final class ScoringTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    /// A fixed local day well away from any season boundary.
    private func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private func makeStore(seasonStartedAt: Date) -> Store {
        let store = Store()
        var season = Store.seedSeason()
        season.startDate = cal.startOfDay(for: seasonStartedAt)
        season.startedAt = seasonStartedAt
        store.currentSeason = season
        store.logEntries = []
        return store
    }

    func testDayScoreSum() {
        let store = makeStore(seasonStartedAt: day(2026, 3, 2, 9))
        let target = day(2026, 3, 11)
        let at = { (h: Int) in self.day(2026, 3, 11, h) }
        store.logEntries = [
            LogEntry(date: at(7), pointsEarned: 10, entryType: .completed),
            LogEntry(date: at(8), pointsEarned: 0, entryType: .skipped),
            LogEntry(date: at(9), pointsEarned: -4, entryType: .penalty),
            LogEntry(date: at(10), pointsEarned: 15, entryType: .boosterBonus),
            LogEntry(date: at(11), pointsEarned: 6, entryType: .trainBonus),
            LogEntry(date: at(12), pointsEarned: 40, entryType: .milestone),
            LogEntry(date: at(23), pointsEarned: 5, entryType: .milestoneStep),
            // Neighbouring days never leak into this one.
            LogEntry(date: day(2026, 3, 10, 23, 59), pointsEarned: 100, entryType: .completed),
            LogEntry(date: day(2026, 3, 12, 0, 1), pointsEarned: 100, entryType: .completed),
        ]
        XCTAssertEqual(store.score(on: target), 10 + 0 - 4 + 15 + 6 + 40 + 5)
        XCTAssertEqual(store.score(on: at(15)), 72, "any instant of the day reads the same day")
        XCTAssertEqual(store.score(on: day(2026, 3, 13)), 0, "a day without entries scores zero")
    }

    func testEntriesBeforeSeasonStartExcluded() {
        // The new season begins at 14:00; the morning belonged to the last one.
        let start = day(2026, 3, 11, 14)
        let store = makeStore(seasonStartedAt: start)
        store.logEntries = [
            LogEntry(date: day(2026, 3, 11, 8), pointsEarned: 30, entryType: .completed),
            LogEntry(date: day(2026, 3, 11, 13, 59), pointsEarned: 12, entryType: .boosterBonus),
            LogEntry(date: day(2026, 3, 11, 14, 30), pointsEarned: 7, entryType: .completed),
            LogEntry(date: day(2026, 3, 11, 20), pointsEarned: -2, entryType: .penalty),
            // Earlier in the same week, under the previous season.
            LogEntry(date: day(2026, 3, 9, 10), pointsEarned: 50, entryType: .completed),
        ]
        XCTAssertEqual(store.score(on: start), 5, "only what landed after 14:00 counts on the start day")
        XCTAssertEqual(store.weekScore(containing: start), 5,
                       "the season's first week opens at zero too; earlier days of that week belonged to the last season")

        // A season that has just begun reads zero, even with a busy morning behind it.
        store.logEntries = Array(store.logEntries.prefix(2))
        XCTAssertEqual(store.score(on: start), 0)
        XCTAssertEqual(store.weekScore(containing: start), 0)
    }

    func testWeekFollowsLocale() {
        var monday = Calendar(identifier: .gregorian)
        monday.locale = Locale(identifier: "en_GB")
        monday.timeZone = cal.timeZone
        var sunday = Calendar(identifier: .gregorian)
        sunday.locale = Locale(identifier: "en_US")
        sunday.timeZone = cal.timeZone
        XCTAssertEqual(monday.firstWeekday, 2, "en_GB starts weeks on Monday")
        XCTAssertEqual(sunday.firstWeekday, 1, "en_US starts weeks on Sunday")

        let store = makeStore(seasonStartedAt: day(2026, 1, 5, 6))
        // 2026-03-08 is a Sunday, 03-09 a Monday, 03-14 a Saturday, 03-15 a Sunday.
        store.logEntries = [
            LogEntry(date: day(2026, 3, 7, 12), pointsEarned: 1),    // Sat
            LogEntry(date: day(2026, 3, 8, 12), pointsEarned: 10),   // Sun
            LogEntry(date: day(2026, 3, 9, 12), pointsEarned: 100),  // Mon
            LogEntry(date: day(2026, 3, 12, 12), pointsEarned: 1000), // Thu
            LogEntry(date: day(2026, 3, 14, 12), pointsEarned: 10_000), // Sat
            LogEntry(date: day(2026, 3, 15, 12), pointsEarned: 100_000), // Sun
        ]
        let thursday = day(2026, 3, 12, 9)
        // Monday-first week: Mon 9 … Sun 15.
        XCTAssertEqual(store.weekScore(containing: thursday, calendar: monday), 100 + 1000 + 10_000 + 100_000)
        // Sunday-first week: Sun 8 … Sat 14.
        XCTAssertEqual(store.weekScore(containing: thursday, calendar: sunday), 10 + 100 + 1000 + 10_000)
        // The Sunday itself belongs to different weeks in each locale.
        XCTAssertEqual(store.weekScore(containing: day(2026, 3, 15, 9), calendar: sunday), 100_000)
        XCTAssertEqual(store.weekScore(containing: day(2026, 3, 8, 9), calendar: monday), 1 + 10)
    }

    /// REQ-344: after lock-in, completing tasks and scoring the day is
    /// all on the phone — it works with the network off and never calls
    /// an AI function.
    func testScoringIsLocal() async throws {
        let backend = StubBackend.shared
        backend.reset()
        HarnessFixtures.installDefaultHandlers(backend)
        TestHarness.signIn(userId: TestHarness.meId)
        var aiCalls: [String] = []
        for name in ["season-setup", "task-tune", "todays-read", "cold-start", "season-name"] {
            backend.onFunction(name) { _, _, _ in
                aiCalls.append(name)
                return .json(["error": "should not be called"], status: 500)
            }
        }

        // A committed (locked-in) season, begun this morning.
        let store = makeStore(seasonStartedAt: cal.startOfDay(for: Date()))
        store.appMode = .clean
        store.currentSeason.isProvisional = false
        let lift = FFTask(title: "Lift", category: .fitness, pointValue: 10, pinSchedule: .daily)
        let pages = FFTask(title: "Morning pages", category: .creative, pointValue: 6, pinSchedule: .daily)
        store.tasks = [lift, pages]
        store.flushPendingSaves()

        backend.setOffline(true)
        defer { backend.setOffline(false) }
        backend.clearRequests()

        store.completeTask(lift)
        store.completeTask(pages)
        store.flushPendingSaves()
        XCTAssertEqual(store.score(on: Date()), 16, "the day scores from the phone alone")
        XCTAssertEqual(store.todayScore, 16)

        // Give anything asynchronous a moment to try the network.
        try await Task.sleep(for: .seconds(1))
        XCTAssertTrue(aiCalls.isEmpty, "scoring called an AI function: \(aiCalls)")
        let functionCalls = backend.requests.filter { $0.path.contains("/functions/v1/") }
        XCTAssertTrue(functionCalls.isEmpty, "scoring reached an edge function: \(functionCalls.map(\.path))")
    }
}
