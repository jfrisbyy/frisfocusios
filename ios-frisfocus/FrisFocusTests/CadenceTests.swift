//
//  CadenceTests.swift
//  FrisFocusTests
//
//  VISION §27, the integration with the sibling Cadence app:
//   • REQ-268  eligibility needs both `frisfocus` and `cadence`.
//   • REQ-269  verified routine / outcome events credit points (at most
//              15 per link) and removing a link keeps what it earned.
//   • REQ-270  Cadence points stay out of what friends see unless opted in.
//   • REQ-371  a launch-run routine's play button opens Cadence.
//
//  The real service and Store run against the stub backend: events are
//  rows in `cadence_outcome_events`, read by `CadenceLinkService.sync`.
//

import XCTest
@testable import FrisFocus

@MainActor
final class CadenceTests: StubTestCase {

    private let cal = Calendar.current
    private let accountId = TestHarness.meId

    // MARK: - Fixtures

    private func makeStore(dailyGoal: Int = 20) -> Store {
        let store = Store()
        store.wipeForAccountChange()
        store.appMode = .clean
        var season = Store.seedSeason()
        let today = cal.startOfDay(for: Date())
        season.startDate = cal.date(byAdding: .day, value: -20, to: today)!
        season.startedAt = season.startDate
        season.dailyGoal = dailyGoal
        store.currentSeason = season
        store.tasks = []
        store.todos = []
        store.logEntries = []
        store.cadenceLinks = []
        store.cadenceOutcomeFulfillments = []
        store.consumedCadenceEventIds = []
        store.cadenceConnected = true
        store.cadenceSurfacePointsSocially = false
        return store
    }

    private func routineLink(points: Int = 8, routineId: UUID = UUID()) -> CadenceLink {
        CadenceLink(accountId: accountId, type: .launchRun, routineId: routineId,
                    routineName: "Evening wind-down", stepCount: 5, estMinutes: 10,
                    points: points, recurrence: .daily)
    }

    private func outcomeLink(_ kind: CadenceOutcomeKind, threshold: Double, points: Int = 7) -> CadenceLink {
        CadenceLink(accountId: accountId, type: .passiveOutcome, outcomeKind: kind,
                    threshold: threshold, points: points, recurrence: .nightly)
    }

    @discardableResult
    private func addEvent(_ type: String, routine: UUID? = nil, verified: Bool = true,
                          metrics: [String: Any] = [:], at date: Date = Date()) -> UUID {
        let id = UUID()
        var row: [String: Any] = [
            "id": id.uuidString,
            "account_id": accountId,
            "source_app": "cadence",
            "event_type": type,
            "occurred_at": ISO8601DateFormatter().string(from: date),
            "verified": verified,
            "metrics": metrics,
            "consumed_by_frisfocus": false,
        ]
        if let routine { row["routine_id"] = routine.uuidString }
        backend.insert("cadence_outcome_events", [row])
        return id
    }

    private func sync(_ store: Store) async {
        signIn()
        await CadenceLinkService().sync(into: store, myUserId: accountId)
    }

    private func consumedFlags() -> [Bool] {
        backend.rows("cadence_outcome_events").compactMap { $0["consumed_by_frisfocus"] as? Bool }
    }

    // MARK: - REQ-268

    func testEligibility() async {
        signIn()
        let service = CadenceLinkService()
        service.forceEligible = false   // the real rule, not the developer shortcut

        func hold(_ products: Set<String>) {
            backend.onRPC("esengo_has_product") { args, _, _ in
                .json(products.contains((args["p_product"] as? String) ?? ""))
            }
        }

        XCTAssertFalse(service.isEligible, "nothing refreshed yet")

        hold(["frisfocus"])
        await service.refresh(myUserId: accountId)
        XCTAssertTrue(service.hasFrisFocus)
        XCTAssertFalse(service.hasCadence)
        XCTAssertFalse(service.isEligible, "FrisFocus alone shows no Cadence")

        hold(["cadence"])
        await service.refresh(myUserId: accountId)
        XCTAssertTrue(service.hasCadence)
        XCTAssertFalse(service.hasFrisFocus)
        XCTAssertFalse(service.isEligible, "Cadence alone shows no Cadence")

        hold([])
        await service.refresh(myUserId: accountId)
        XCTAssertFalse(service.isEligible)

        hold(["frisfocus", "cadence"])
        await service.refresh(myUserId: accountId)
        XCTAssertTrue(service.isEligible, "both entitlements: the Cadence surfaces show")

        // Signing out drops it again.
        await service.refresh(myUserId: nil)
        XCTAssertFalse(service.isEligible)
    }

    // MARK: - REQ-269

    func testRoutineCredit() async throws {
        let store = makeStore()
        let routineId = UUID()
        let link = routineLink(points: 8, routineId: routineId)
        store.addCadenceLink(link)

        // An unverified completion earns nothing but is still settled.
        addEvent("routine_completed", routine: routineId, verified: false)
        await sync(store)
        XCTAssertEqual(store.todayScore, 0, "an unverified event never scores")
        XCTAssertFalse(store.isCadenceLinkEarnedToday(link))

        // A verified one credits the link's points.
        let eventId = addEvent("routine_completed", routine: routineId)
        await sync(store)
        XCTAssertTrue(store.isCadenceLinkEarnedToday(link), "the plan row reads earned from Cadence")
        XCTAssertEqual(store.cadenceEarnedPoints(link), 8)
        XCTAssertNotNil(store.cadenceEarnedTimeLabel(link))
        XCTAssertEqual(store.todayScore, 8)
        XCTAssertTrue(store.consumedCadenceEventIds.contains(eventId))
        XCTAssertFalse(consumedFlags().contains(false), "every handled event is marked consumed in the backend")

        // The same event arriving again changes nothing.
        backend.setRows("cadence_outcome_events", backend.rows("cadence_outcome_events").map {
            var row = $0; row["consumed_by_frisfocus"] = false; return row
        })
        await sync(store)
        XCTAssertEqual(store.todayScore, 8, "an event is never scored twice")

        // An event for a routine that isn't linked credits nothing.
        addEvent("routine_completed", routine: UUID())
        await sync(store)
        XCTAssertEqual(store.todayScore, 8)
    }

    func testOutcomeCredit() async throws {
        let store = makeStore()
        let sleep = outcomeLink(.sleepDuration, threshold: 6, points: 7)
        let focus = outcomeLink(.focusBlock, threshold: 60, points: 5)
        store.addCadenceLink(sleep)
        store.addCadenceLink(focus)

        // Short of the bar: recorded, not scored.
        addEvent("sleep_summary", metrics: ["duration_minutes": 300.0, "verdict": "short"])
        // Over the bar but not verified: not scored.
        addEvent("focus_block", verified: false, metrics: ["minutes": 90.0])
        await sync(store)
        XCTAssertEqual(store.todayScore, 0)
        XCTAssertFalse(store.isPassiveOutcomeFulfilled(sleep))

        // Verified and over the bar: each fills itself and credits.
        addEvent("sleep_summary", metrics: ["duration_minutes": 400.0, "verdict": "good"])
        addEvent("focus_block", metrics: ["minutes": 65.0])
        await sync(store)
        XCTAssertEqual(store.todayScore, 12, "7 for sleep + 5 for the focus block")
        XCTAssertEqual(store.latestCadenceFulfillment(for: sleep)?.summary, "6h 40m last night")
        XCTAssertEqual(store.latestCadenceFulfillment(for: focus)?.summary, "1h 05m focused today")
        XCTAssertEqual(store.latestCadenceFulfillment(for: sleep)?.points, 7)
        XCTAssertTrue(store.isPassiveOutcomeFulfilled(focus))
    }

    func testCapPerLink() async throws {
        let store = makeStore(dailyGoal: 100)
        let routineId = UUID()
        let routine = routineLink(points: 99, routineId: routineId)
        let sleep = outcomeLink(.sleepDuration, threshold: 6, points: 40)
        store.addCadenceLink(routine)
        store.addCadenceLink(sleep)

        addEvent("routine_completed", routine: routineId)
        addEvent("sleep_summary", metrics: ["duration_minutes": 480.0, "verdict": "good"])
        // A second completion the same day is the same credit.
        addEvent("routine_completed", routine: routineId)
        await sync(store)

        XCTAssertEqual(CadenceLink.pointCeiling, 15)
        XCTAssertEqual(store.cadenceEarnedPoints(routine), 15, "a launch-run link credits at most 15")
        XCTAssertEqual(store.latestCadenceFulfillment(for: sleep)?.points, 15, "so does a passive outcome")
        let perLink = Dictionary(grouping: store.logEntries.filter { $0.cadenceLinkId != nil }, by: \.cadenceLinkId!)
        XCTAssertEqual(perLink.count, 2)
        for (_, entries) in perLink {
            XCTAssertEqual(entries.map(\.pointsEarned).reduce(0, +), 15, "no link earns past 15")
        }
        XCTAssertEqual(store.todayScore, 30)
    }

    func testUnlinkKeepsPoints() async throws {
        let store = makeStore()
        let routineId = UUID()
        let routine = routineLink(points: 8, routineId: routineId)
        let sleep = outcomeLink(.sleepDuration, threshold: 6, points: 7)
        store.addCadenceLink(routine)
        store.addCadenceLink(sleep)
        addEvent("routine_completed", routine: routineId)
        addEvent("sleep_summary", metrics: ["duration_minutes": 420.0, "verdict": "good"])
        await sync(store)
        XCTAssertEqual(store.todayScore, 15)

        store.removeCadenceLink(routine)
        store.removeCadenceLink(sleep)

        XCTAssertTrue(store.cadenceLinks.isEmpty)
        XCTAssertEqual(store.todayScore, 15, "what the links earned stays earned")
        XCTAssertEqual(store.logEntries.filter { $0.cadenceLinkId != nil }.count, 2)
        XCTAssertEqual(store.logEntries.compactMap(\.title).sorted(),
                       [routine.displayTitle, sleep.displayTitle].sorted(),
                       "and the day still says what earned it")
        XCTAssertEqual(store.cadenceOutcomeFulfillments.count, 1)
    }

    // MARK: - REQ-270

    func testPrivateByDefault() throws {
        let store = makeStore(dailyGoal: 20)
        let today = Date()
        let twoDaysAgo = cal.date(byAdding: .day, value: -2, to: today)!
        let link = routineLink(points: 8)
        store.cadenceLinks = [link]
        store.logEntries = [
            LogEntry(date: today, pointsEarned: 10, entryType: .completed, title: "Write"),
            LogEntry(date: today, cadenceLinkId: link.id, pointsEarned: 8, entryType: .completed, title: link.displayTitle),
            // A day that only Cadence filled.
            LogEntry(date: twoDaysAgo, cadenceLinkId: link.id, pointsEarned: 8, entryType: .completed, title: link.displayTitle),
        ]

        // Mine always counts everything.
        XCTAssertEqual(store.todayScore, 18)

        // What friends are built from leaves Cadence out by default.
        XCTAssertFalse(store.cadenceSurfacePointsSocially, "private by default")
        XCTAssertEqual(store.socialVisibleTodayScore, 10)
        let privatePage = store.friendFacingPage(tier: .open)
        XCTAssertEqual(try XCTUnwrap(privatePage.rhythm.last), 0.5, accuracy: 0.001, "10 of 20, not 18 of 20")
        XCTAssertEqual(privatePage.rhythm[7], 0, accuracy: 0.001, "the Cadence-only day shows as quiet")
        XCTAssertEqual(store.mySeasonCard.lifetimeDays, 1, "the Cadence-only day isn't a day shown up")
        XCTAssertEqual(store.myDay.todayLogged, 18, "my own view is untouched")

        // Opting in shares them.
        store.setCadenceSurfacePointsSocially(true)
        XCTAssertEqual(store.socialVisibleTodayScore, 18)
        let openPage = store.friendFacingPage(tier: .open)
        XCTAssertEqual(try XCTUnwrap(openPage.rhythm.last), 0.9, accuracy: 0.001)
        XCTAssertEqual(openPage.rhythm[7], 0.4, accuracy: 0.001)
        XCTAssertEqual(store.mySeasonCard.lifetimeDays, 2)

        // And back out again.
        store.setCadenceSurfacePointsSocially(false)
        XCTAssertEqual(store.socialVisibleTodayScore, 10)
    }

    // MARK: - REQ-371

    func testPlayDeepLink() throws {
        let store = makeStore()
        let routineId = UUID(uuidString: "00000000-0000-4000-8000-0000000000E1")!
        let link = routineLink(points: 8, routineId: routineId)
        store.addCadenceLink(link)
        let passive = outcomeLink(.sleepDuration, threshold: 6)
        store.addCadenceLink(passive)

        // The launch-run routine is in today's plan; the passive outcome is not.
        XCTAssertEqual(store.todaysCadenceLinks.map(\.id), [link.id])

        var opened: [URL] = []
        let url = try XCTUnwrap(CadencePlay.play(try XCTUnwrap(store.todaysCadenceLinks.first)) { opened.append($0) })
        XCTAssertEqual(opened, [url], "play opens exactly one link")
        XCTAssertEqual(url.absoluteString, "cadence://run?routineId=00000000-0000-4000-8000-0000000000E1")
        XCTAssertEqual(url.scheme, "cadence")
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value,
                       routineId.uuidString, "it names this routine")

        // A passive outcome has nothing to run.
        XCTAssertNil(CadencePlay.play(passive) { opened.append($0) })
        XCTAssertEqual(opened.count, 1)
    }
}
