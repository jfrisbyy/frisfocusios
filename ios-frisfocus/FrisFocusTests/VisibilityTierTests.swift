//
//  VisibilityTierTests.swift
//  FrisFocusTests
//
//  VISION §14: each tier renders what it promises. Quiet is the season and
//  the mood line; Open is progress and rhythm with no task names; Full is
//  the real day, unfinished items only with the sub-switch. Open is the
//  default. Points, behaviors to reduce, penalty limits, private focus
//  attachments and (unless opted in) Cadence points never reach a friend.
//

import XCTest
@testable import FrisFocus

final class VisibilityTierTests: StubTestCase {

    // MARK: Fixtures

    private let card = SeasonCard(
        intention: "Finish the record",
        seasonName: "Studio Season",
        seasonStartDate: Date().addingTimeInterval(-9 * 86_400),
        seasonLengthDays: 60,
        milestonesDone: 1,
        milestonesTotal: 3,
        lifetimeDays: 41,
        moodLine: "loving the early light",
        milestones: [SeasonCardMilestone(title: "First draft", isDone: true)]
    )

    private let day = FriendDay(
        moodLine: "Showing up today.",
        todayLogged: 35,
        rhythmDays: 4,
        weekHeldBack: false,
        rhythmBars: [0.2, 0.6, 0, 1, 0.4, 0.8, 0.5],
        rhythmSummary: "building",
        routines: [
            FriendRoutine(title: "Morning stretch", detail: "done today", isComplete: true),
            FriendRoutine(title: "Wind-down", detail: "~20 min · tonight", isComplete: false),
        ],
        tasks: [
            FriendDayTask(title: "Write three pages", isDone: true, category: .creative),
            FriendDayTask(title: "Mix track two", isDone: false, category: .creative),
            FriendDayTask(title: "Run 5k", isDone: true, category: .fitness),
        ],
        focusText: "45m",
        focusSessions: 2,
        milestoneTitle: "First draft",
        milestoneProgress: "landed",
        milestoneAddedToday: false
    )

    private func json(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    private let taskNames = ["Write three pages", "Mix track two", "Run 5k", "Morning stretch", "Wind-down"]

    // MARK: REQ-167

    func testQuiet() throws {
        let page = FriendFacingPage.project(day: day, card: card, tier: .quiet, showOpenItems: true)
        XCTAssertEqual(page.seasonName, "Studio Season")
        XCTAssertEqual(page.seasonDay, 10)
        XCTAssertEqual(page.moodLine, "loving the early light")
        // Nothing else: not the intention, the counter, the shape or the day.
        XCTAssertNil(page.intention)
        XCTAssertNil(page.daysShownUp)
        XCTAssertNil(page.progress)
        XCTAssertNil(page.focusSessions)
        XCTAssertTrue(page.rhythm.isEmpty && page.areas.isEmpty && page.milestones.isEmpty)
        XCTAssertTrue(page.items.isEmpty && page.routines.isEmpty)
        let text = try json(page)
        for name in taskNames + ["Finish the record", "First draft", "Creative", "Fitness"] {
            XCTAssertFalse(text.contains(name), "Quiet carries \(name)")
        }
    }

    func testOpen() throws {
        let page = FriendFacingPage.project(day: day, card: card, tier: .open, showOpenItems: true)
        XCTAssertEqual(page.seasonName, "Studio Season")
        XCTAssertEqual(page.moodLine, "loving the early light")
        // Progress and rhythm.
        XCTAssertEqual(try XCTUnwrap(page.progress), day.momentum, accuracy: 0.0001)
        XCTAssertEqual(page.rhythm, day.rhythmBars)
        XCTAssertEqual(page.intention, "Finish the record")
        XCTAssertEqual(page.milestones, ["First draft"])
        // The day as area summaries, not names.
        XCTAssertEqual(page.areas, [
            .init(area: Category.creative.displayName, done: 1, total: 2),
            .init(area: Category.fitness.displayName, done: 1, total: 1),
        ])
        XCTAssertTrue(page.items.isEmpty && page.routines.isEmpty, "Open names no tasks or routines")
        let text = try json(page)
        for name in taskNames {
            XCTAssertFalse(text.contains(name), "Open carries the task name \(name)")
        }
    }

    func testFull() throws {
        let page = FriendFacingPage.project(day: day, card: card, tier: .full, showOpenItems: false)
        // The real day: what was done, by name.
        XCTAssertEqual(page.items.map(\.title), ["Write three pages", "Run 5k"])
        XCTAssertTrue(page.items.allSatisfy(\.isDone))
        XCTAssertEqual(page.routines.map(\.title), ["Morning stretch"])
        XCTAssertEqual(try XCTUnwrap(page.progress), 2.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(page.focusSessions, 2)
        XCTAssertEqual(page.seasonName, "Studio Season")
        XCTAssertFalse(page.showsOpenItems)
        // Unfinished items stay out while the sub-switch is off (its default).
        let text = try json(page)
        XCTAssertFalse(text.contains("Mix track two"))
        XCTAssertFalse(text.contains("Wind-down"))
        XCTAssertFalse(SharingSettings.from(tier: .full).showOpenItemsAtFull, "the sub-switch starts off")
    }

    func testOpenItemsSubSwitch() throws {
        let settings = SharingSettings.from(tier: .full, showOpenItemsAtFull: true)
        XCTAssertEqual(settings.tier, .full)
        let page = FriendFacingPage.project(day: day, card: card, tier: settings.tier,
                                            showOpenItems: settings.showOpenItemsAtFull)
        XCTAssertTrue(page.showsOpenItems)
        XCTAssertEqual(page.items.map(\.title), ["Write three pages", "Mix track two", "Run 5k"])
        XCTAssertEqual(page.items.filter { !$0.isDone }.map(\.title), ["Mix track two"])
        XCTAssertEqual(page.routines.map(\.title), ["Morning stretch", "Wind-down"])
        // The switch means nothing below Full.
        for tier in [VisibilityTier.quiet, .open] {
            let lower = FriendFacingPage.project(day: day, card: card, tier: tier, showOpenItems: true)
            XCTAssertTrue(lower.items.isEmpty, "\(tier) shows items with the switch on")
            XCTAssertFalse(lower.showsOpenItems)
        }
    }

    // MARK: REQ-168 — Open is the default

    @MainActor
    func testDefaultOpen() async throws {
        signIn()
        HarnessFriendsBackend.install(backend)
        let f = HarnessFixtures.self
        f.seedMe(backend)
        f.seedFriends(backend)
        // Maya chose Full; Jun's card has no tier at all; Ola has no row.
        backend.insert("season_cards", [
            ["user_id": f.maya.id, "card": "{\"seasonName\":\"Studio Season\"}"],
            ["user_id": f.jun.id, "card": "{\"seasonName\":\"Marathon Season\"}"],
        ])
        backend.insert("share_tiers", [["owner_id": f.maya.id, "friend_id": TestHarness.meId, "tier": "full"]])
        backend.onRPC("get_season_cards") { _, _, _ in
            .json([
                ["user_id": f.maya.id, "card": "{\"seasonName\":\"Studio Season\"}", "tier": "full"],
                ["user_id": f.jun.id, "card": "{\"seasonName\":\"Marathon Season\"}", "tier": NSNull()],
            ])
        }

        let store = Store()
        store.appMode = .clean
        store.friends = []
        let social = SocialSyncService()
        await social.start(myUserId: TestHarness.meId, store: store)
        defer { social.stop() }

        func tier(_ name: String) -> VisibilityTier? { store.friends.first { $0.displayName == name }?.sharesWithMe.tier }
        XCTAssertEqual(tier("Maya Reyes"), .full, "a chosen tier is kept")
        XCTAssertEqual(tier("Jun Park"), .open, "a card with no tier reads Open")
        XCTAssertEqual(tier("Ola Bello"), .open, "a friend with no share_tiers row reads Open")
        // And a new friendship I haven't dialled shares Open with them.
        XCTAssertEqual(store.friends.first { $0.displayName == "Ola Bello" }?.theirClearanceToMyData.tier, .open)
        XCTAssertEqual(SharingSettings().tier, .open)
    }

    // MARK: REQ-169 — never shared, at any tier

    @MainActor
    func testNeverSharedFields() throws {
        let store = Store()
        store.appMode = .clean
        store.currentSeason = Store.seedSeason()
        store.currentSeason.moodLine = "steady"
        // A task with a weekly limit (a penalty) — its name is the day, its limit is not.
        var limited = FFTask(title: "Coffee", category: .health, pointValue: 9137, pinSchedule: .daily)
        limited.penalty = PenaltyRule(enabled: true, timesThreshold: 5517, condition: .moreThan, penaltyPoints: 6613)
        store.tasks = [limited, FFTask(title: "Practice scales", category: .creative, pointValue: 8429, pinSchedule: .daily)]
        store.logEntries = [LogEntry(date: Date(), taskId: limited.id, pointsEarned: 9137)]
        // A behavior to reduce, logged today.
        let avoid = AvoidanceItem(name: "Doomscrolling", pointsPerOccurrence: 7723)
        store.avoidanceItems = [avoid]
        // A finished focus session with a private attachment.
        let secret = Todo(title: "Secret dentist prep", dueDate: Date().addingTimeInterval(9 * 86_400))
        store.todos = [secret]
        store.focusSessions = [FocusSession(
            label: "Deep work", startedAt: Date().addingTimeInterval(-3_600), plannedDuration: 1_800,
            endedAt: Date().addingTimeInterval(-1_700),
            attachments: [FocusTaskAttachment(taskId: secret.id, shared: false, kind: .todo)]
        )]
        // A Cadence routine worth points.
        store.cadenceConnected = true
        store.cadenceLinks = [CadenceLink(accountId: "acct", type: .launchRun, routineName: "Evening wind-down",
                                          points: 8841, recurrence: .daily)]
        store.cadenceSurfacePointsSocially = false

        let forbiddenNumbers = ["9137", "8429", "5517", "6613", "7723", "8841"] + (store.todayScore >= 100 ? ["\(store.todayScore)"] : [])
        let forbiddenWords = ["Doomscrolling", "Secret dentist prep"]
        let forbiddenKeys = ["point", "score", "penalty", "avoid", "attachment", "logged", "threshold"]

        func keys(_ any: Any) -> [String] {
            if let dict = any as? [String: Any] { return dict.keys.map { $0 } + dict.values.flatMap(keys) }
            if let list = any as? [Any] { return list.flatMap(keys) }
            return []
        }

        let page = store.friendFacingPage(tier: .full, showOpenItems: true)
        XCTAssertEqual(Set(page.items.map(\.title)), ["Coffee", "Practice scales"], "Full still shows the real day")
        XCTAssertEqual(page.routines.map(\.title), ["Evening wind-down"])

        // Every friend-facing payload: the page and the published season card.
        let payloads = [try json(page), try XCTUnwrap(store.mySeasonCard.encodedJSON())]
        XCTAssertNotEqual(store.todayScore, 0, "today has points to keep private")
        for text in payloads {
            for number in forbiddenNumbers {
                XCTAssertFalse(text.contains(number), "a friend-facing payload carries the value \(number): \(text)")
            }
            for word in forbiddenWords {
                XCTAssertFalse(text.contains(word), "a friend-facing payload carries \(word)")
            }
            let object = try JSONSerialization.jsonObject(with: Data(text.utf8))
            for key in keys(object) {
                for bad in forbiddenKeys {
                    XCTAssertFalse(key.lowercased().contains(bad), "a friend-facing payload has the field \(key)")
                }
            }
        }

        // Cadence points only with the opt-in.
        store.cadenceSurfacePointsSocially = true
        let optedIn = store.friendFacingPage(tier: .full, showOpenItems: true)
        XCTAssertEqual(optedIn.routines.first?.points, 8841, "opted in, Cadence points are shared")
        XCTAssertTrue(try json(optedIn).contains("8841"))
        XCTAssertFalse(try json(optedIn).contains("9137"), "but never the other points")
    }
}
