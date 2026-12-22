//
//  CircleEventTests.swift
//  FrisFocusTests
//
//  Circle events (VISION §16): the check-in window and its badges, who may
//  delete an event, repeats (weekly by count, monthly, daily to an end
//  date), and the push a new event sends to the other members.
//

import XCTest
import UserNotifications
@testable import FrisFocus

@MainActor
final class CircleEventTests: StubTestCase {

    private let me = UUID()
    private let owner = UUID()
    private let admin = UUID()
    private let other = UUID()
    private let center = PendingNotifications()

    override func setUp() {
        super.setUp()
        HarnessClock.override = nil
        MainActor.assumeIsolated { EventReminders.center = center }
    }

    override func tearDown() {
        HarnessClock.override = nil
        MainActor.assumeIsolated {
            EventReminders.center = UNUserNotificationCenter.current()
            center.removeAll()
        }
        super.tearDown()
    }

    /// A local-only store: me as a plain member of one circle with an
    /// owner, an admin and one other member.
    private func store() -> (Store, FFCircle) {
        let store = FocusFixture.store()
        store.currentUserId = me
        var circle = FFCircle(name: "Run Club", type: .witness, timeframe: .ongoing,
                              memberIds: [owner, admin, me, other], tasks: [], ownerId: owner)
        circle.adminIds = [admin]
        store.circles = [circle]
        store.circleEvents = []
        store.eventRSVPs = []
        store.eventCheckIns = []
        return (store, circle)
    }

    private func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    @discardableResult
    private func make(_ store: Store, _ circle: FFCircle, start: Date, end: Date? = nil,
                      rule: EventRepeat = .none, title: String = "Long run") -> CircleEvent {
        store.createEvent(circleId: circle.id, title: title, details: nil, location: "The track",
                          startAt: start, endAt: end, linkedCircleTaskId: nil, repeatRule: rule,
                          reminderMinutes: 30)
    }

    // MARK: REQ-194

    func testCheckInWindow() {
        let (store, circle) = store()
        let start = at(2027, 3, 10, 18)
        // With an end: open from 17:00 to 19:30.
        let withEnd = make(store, circle, start: start, end: start.addingTimeInterval(90 * 60))
        XCTAssertFalse(store.checkIn(eventId: withEnd.id, now: start.addingTimeInterval(-61 * 60)), "more than 1 h before: refused")
        XCTAssertFalse(store.isCheckedIn(eventId: withEnd.id, now: start.addingTimeInterval(-61 * 60)))
        XCTAssertTrue(store.checkIn(eventId: withEnd.id, now: start.addingTimeInterval(-59 * 60)), "within the hour before: allowed")
        XCTAssertTrue(store.checkIn(eventId: withEnd.id, now: start.addingTimeInterval(45 * 60)), "during: allowed")
        XCTAssertFalse(store.checkIn(eventId: withEnd.id, now: start.addingTimeInterval(91 * 60)), "after the end: refused")
        XCTAssertEqual(store.eventCheckIns.filter { $0.eventId == withEnd.id }.count, 2, "only the two in-window check-ins landed")

        // No end: the window runs 2 h past the start.
        let noEnd = make(store, circle, start: start)
        XCTAssertTrue(store.checkIn(eventId: noEnd.id, now: start.addingTimeInterval(119 * 60)), "1 h 59 after start: allowed")
        XCTAssertFalse(store.checkIn(eventId: noEnd.id, now: start.addingTimeInterval(121 * 60 + 25 * 60)),
                       "past 2 h: refused")
        XCTAssertEqual(store.eventCheckIns.filter { $0.eventId == noEnd.id }.count, 1)

        // The harness clock drives the default.
        HarnessClock.override = start.addingTimeInterval(-2 * 3600)
        XCTAssertFalse(store.checkIn(eventId: noEnd.id), "the default clock is respected")
    }

    func testBadges() {
        let (store, circle) = store()
        let start = at(2027, 3, 10, 18)
        let event = make(store, circle, start: start, end: start.addingTimeInterval(3600))
        XCTAssertNil(event.badge(at: start.addingTimeInterval(-2 * 3600)), "hours before: no badge")
        XCTAssertEqual(event.badge(at: start.addingTimeInterval(-30 * 60)), .startingSoon)
        XCTAssertEqual(event.badge(at: start.addingTimeInterval(-30 * 60))?.label, "STARTING SOON")
        XCTAssertEqual(event.badge(at: start.addingTimeInterval(10 * 60)), .happeningNow)
        XCTAssertEqual(event.badge(at: start.addingTimeInterval(10 * 60))?.label, "HAPPENING NOW")
        XCTAssertNil(event.badge(at: start.addingTimeInterval(61 * 60)), "after the end: no badge")
        let open = make(store, circle, start: start)
        XCTAssertEqual(open.badge(at: start.addingTimeInterval(110 * 60)), .happeningNow, "no end: 2 h")
        XCTAssertNil(open.badge(at: start.addingTimeInterval(125 * 60)))
    }

    // MARK: REQ-195

    func testDeletePermissions() {
        let (store, circle) = store()
        let start = Date().addingTimeInterval(3 * 3600)
        // Someone else's event, with RSVPs, a check-in and a proof.
        let theirs = CircleEvent(circleId: circle.id, creatorId: other, title: "Their run", startAt: start)
        store.circleEvents.append(theirs)
        store.eventRSVPs.append(EventRSVP(eventId: theirs.id, memberId: other, status: .going))
        store.eventRSVPs.append(EventRSVP(eventId: theirs.id, memberId: me, status: .maybe))
        store.eventCheckIns.append(EventCheckIn(eventId: theirs.id, memberId: other))
        var proof = StoryPost(authorId: other, caption: "Done")
        proof.eventId = theirs.id
        store.storyPosts.append(proof)

        // A plain member who didn't create it cannot delete it.
        XCTAssertFalse(store.canManageEvent(theirs))
        XCTAssertFalse(store.deleteEvent(theirs.id))
        XCTAssertNotNil(store.event(by: theirs.id), "a plain member's delete is refused")
        XCTAssertEqual(store.eventRSVPs.filter { $0.eventId == theirs.id }.count, 2)

        // The creator can.
        let mine = make(store, circle, start: start)
        XCTAssertTrue(store.deleteEvent(mine.id))
        XCTAssertNil(store.event(by: mine.id))

        // An admin can delete someone else's: RSVPs and check-ins go, the proof stays.
        store.currentUserId = admin
        XCTAssertTrue(store.deleteEvent(theirs.id))
        XCTAssertNil(store.event(by: theirs.id))
        XCTAssertTrue(store.eventRSVPs.filter { $0.eventId == theirs.id }.isEmpty, "RSVPs go")
        XCTAssertTrue(store.eventCheckIns.filter { $0.eventId == theirs.id }.isEmpty, "check-ins go")
        XCTAssertEqual(store.storyPosts.filter { $0.eventId == theirs.id }.count, 1, "the proof stays")

        // So can the owner.
        let another = CircleEvent(circleId: circle.id, creatorId: other, title: "Again", startAt: start)
        store.circleEvents.append(another)
        store.currentUserId = owner
        XCTAssertTrue(store.deleteEvent(another.id))
    }

    // MARK: REQ-196

    func testRepeats() {
        let (store, circle) = store()
        // Weekly on Wednesdays, 3 occurrences in all.
        let first = at(2027, 3, 3, 18) // a Wednesday
        XCTAssertEqual(Calendar.current.component(.weekday, from: first), 4)
        var rule = EventRepeat(frequency: .weekly)
        rule.weekdays = [4]
        rule.endAfterCount = 3
        let event = make(store, circle, start: first, end: first.addingTimeInterval(3600), rule: rule)
        func series() -> [CircleEvent] {
            store.circleEvents.filter { $0.seriesId == event.seriesId }.sorted { $0.startAt < $1.startAt }
        }

        // While the first hasn't passed, nothing new.
        store.refreshRecurringEvents(now: first.addingTimeInterval(30 * 60))
        XCTAssertEqual(series().count, 1)
        // It passes: the next Wednesday is created, with the same duration.
        store.refreshRecurringEvents(now: first.addingTimeInterval(2 * 3600))
        XCTAssertEqual(series().count, 2)
        XCTAssertEqual(series()[1].startAt, at(2027, 3, 10, 18))
        XCTAssertEqual(series()[1].endAt, at(2027, 3, 10, 19))
        // Idempotent.
        store.refreshRecurringEvents(now: first.addingTimeInterval(3 * 3600))
        XCTAssertEqual(series().count, 2)
        // The second passes: the third.
        store.refreshRecurringEvents(now: at(2027, 3, 10, 20))
        XCTAssertEqual(series().count, 3)
        XCTAssertEqual(series()[2].startAt, at(2027, 3, 17, 18))
        // The count is reached: no fourth.
        store.refreshRecurringEvents(now: at(2027, 3, 17, 20))
        store.refreshRecurringEvents(now: at(2027, 4, 30, 20))
        XCTAssertEqual(series().count, 3, "stops at the end count")
    }

    // MARK: REQ-359

    func testMonthlyAndEndDate() {
        let (store, circle) = store()
        // Monthly from January 31st: the next falls on the last day of
        // February, then back on March 31st.
        let jan31 = at(2027, 1, 31, 9)
        let monthly = make(store, circle, start: jan31, rule: EventRepeat(frequency: .monthly), title: "Review")
        func series(_ e: CircleEvent) -> [CircleEvent] {
            store.circleEvents.filter { $0.seriesId == e.seriesId }.sorted { $0.startAt < $1.startAt }
        }
        store.refreshRecurringEvents(now: at(2027, 1, 31, 12))
        XCTAssertEqual(series(monthly).last?.startAt, at(2027, 2, 28, 9))
        store.refreshRecurringEvents(now: at(2027, 2, 28, 12))
        XCTAssertEqual(series(monthly).last?.startAt, at(2027, 3, 31, 9), "the 31st, not drifted to the 28th")

        // Daily, ending on March 5th: occurrences through the 5th, none after.
        var daily = EventRepeat(frequency: .daily)
        daily.endDate = at(2027, 3, 5, 0)
        let walk = make(store, circle, start: at(2027, 3, 3, 7), end: at(2027, 3, 3, 8), rule: daily, title: "Walk")
        for day in 3...8 {
            store.refreshRecurringEvents(now: at(2027, 3, day, 9))
        }
        let starts = series(walk).map { Calendar.current.component(.day, from: $0.startAt) }
        XCTAssertEqual(starts, [3, 4, 5], "the end day is included, nothing after it")
    }

    // MARK: REQ-358

    func testCreateSendsPush() async throws {
        signIn()
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
        HarnessFixtures.seedCircle(backend)
        // Jun is in the circle too.
        backend.insert("circle_members", [["circle_id": HarnessFixtures.circleId,
                                           "user_id": HarnessFixtures.jun.id, "role": "member"]])
        let store = FocusFixture.store()
        store.circles = []
        store.circleEvents = []
        store.eventRSVPs = []
        let social = SocialSyncService()
        await social.start(myUserId: TestHarness.meId, store: store)
        let circleId = try XCTUnwrap(UUID(uuidString: HarnessFixtures.circleId))
        await waitFor("the circle") { store.circle(by: circleId)?.memberIds.count == 3 }
        backend.clearRequests()

        let event = store.createEvent(circleId: circleId, title: "Saturday long run", details: nil, location: "Park",
                                      startAt: Date().addingTimeInterval(86_400), endAt: nil, linkedCircleTaskId: nil,
                                      repeatRule: .none, reminderMinutes: 30)

        func pushes() -> [[String: Any]] {
            requests(to: "/functions/v1/send-push", method: "POST").compactMap { $0.bodyJSON as? [String: Any] }
        }
        await waitFor("pushes to both other members") { pushes().count >= 2 }
        let sent = pushes()
        XCTAssertEqual(Set(sent.compactMap { $0["recipientId"] as? String }),
                       [HarnessFixtures.maya.id, HarnessFixtures.jun.id], "every other member, never me")
        for body in sent {
            XCTAssertEqual(body["type"] as? String, "circle_event")
            XCTAssertEqual((body["circleId"] as? String)?.lowercased(), HarnessFixtures.circleId.lowercased())
            XCTAssertEqual(body["eventId"] as? String, event.id.uuidString, "the push opens the event")
            XCTAssertEqual(body["preview"] as? String, "Saturday long run")
        }
        // The event row reached the server before anyone was told.
        XCTAssertFalse(requests(to: "/rest/v1/circle_events", method: "POST").isEmpty)
        // The tap opens the event.
        let route = DeepLinkRoute(userInfo: ["route": "event", "circleId": HarnessFixtures.circleId,
                                             "eventId": event.id.uuidString])
        XCTAssertEqual(route, .event(eventId: event.id.uuidString))
        social.stop()
    }
}
