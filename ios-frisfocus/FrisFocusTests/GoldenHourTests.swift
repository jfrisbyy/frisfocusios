//
//  GoldenHourTests.swift
//  FrisFocusTests
//
//  Golden Hour's rules (VISION §17): where the host routes, the gold orb's
//  pick, the strict 5-minute camera, the push a post sends, attendance and
//  the circle's streak.
//

import XCTest
import UserNotifications
@testable import FrisFocus

@MainActor
final class GoldenHourTests: StubTestCase {

    private let utc = "UTC"
    private let center = PendingNotifications()

    override func setUp() {
        super.setUp()
        MainActor.assumeIsolated { GoldenHourService.center = center }
    }

    override func tearDown() {
        HarnessClock.override = nil
        MainActor.assumeIsolated { GoldenHourService.center = UNUserNotificationCenter.current() }
        super.tearDown()
    }

    private func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { GoldenFixture.instant(2027, 4, d, h, m, tz: "UTC") }

    // MARK: REQ-204

    func testHostRouting() {
        let id = UUID()
        let me = "me"
        let service = GoldenFixture.service([(id, "Studio", GoldenFixture.settings(id, .fixed, minute: 20 * 60, tz: utc), [me, "maya"])])
        XCTAssertEqual(service.hostScreen(circleId: id, userId: me, now: at(5, 19)), .residue, "upcoming → residue card")
        XCTAssertEqual(service.hostScreen(circleId: id, userId: me, now: at(5, 20, 2)), .camera, "live, not posted → camera")
        service.posts = [GoldenFixture.post(id, day: "2027-04-05", user: me, firedAt: at(5, 20))]
        XCTAssertEqual(service.hostScreen(circleId: id, userId: me, now: at(5, 20, 3)), .wall, "live, posted → wall")
        XCTAssertEqual(service.hostScreen(circleId: id, userId: me, now: at(5, 20, 30)), .wall, "viewing → wall")
        service.posts = []
        XCTAssertEqual(service.hostScreen(circleId: id, userId: me, now: at(5, 20, 30)), .wall, "viewing, missed → wall (blurred)")
        XCTAssertEqual(service.hostScreen(circleId: id, userId: me, now: at(5, 21, 5)), .residue, "over → residue card")
        // Off for the circle: only the residue card.
        service.settingsByCircle[id]?.enabled = false
        XCTAssertEqual(service.hostScreen(circleId: id, userId: me, now: at(5, 20, 2)), .residue)
    }

    // MARK: REQ-323

    func testOrbPicksMostUrgent() {
        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        let service = GoldenFixture.service([
            (a, "Later", GoldenFixture.settings(a, .fixed, minute: 18 * 60, tz: utc), ["me"]),
            (b, "Sooner", GoldenFixture.settings(b, .fixed, minute: 15 * 60 + 10, tz: utc), ["me"]),
            (c, "Live", GoldenFixture.settings(c, .fixed, minute: 15 * 60 - 2, tz: utc), ["me"]),
            (d, "Wall", GoldenFixture.settings(d, .fixed, minute: 14 * 60 + 30, tz: utc), ["me"]),
        ])
        let now = at(5, 15)
        // Live beats an open wall and anything to come.
        XCTAssertEqual(service.mostUrgent(now: now)?.moment.circleId, c)
        XCTAssertEqual(service.mostUrgent(now: now)?.phase, .live)
        // Two live: the one closing sooner.
        let e = UUID()
        service.circles.append(GoldenCircle(id: e, name: "Live too", members: [], settings: GoldenFixture.settings(e, .fixed, minute: 15 * 60 - 4, tz: utc)))
        service.settingsByCircle[e] = service.circles.last!.settings
        XCTAssertEqual(service.mostUrgent(now: now)?.moment.circleId, e, "closing soonest")
        // Nothing live: the open wall, then the soonest upcoming.
        service.settingsByCircle[c]?.enabled = false
        service.settingsByCircle[e]?.enabled = false
        XCTAssertEqual(service.mostUrgent(now: now)?.moment.circleId, d)
        XCTAssertEqual(service.mostUrgent(now: now)?.phase, .viewing)
        service.settingsByCircle[d]?.enabled = false
        XCTAssertEqual(service.mostUrgent(now: now)?.moment.circleId, b, "the soonest moment to come")
        XCTAssertEqual(service.mostUrgent(now: now)?.phase, .upcoming)
        // Everything over for today: no orb.
        XCTAssertNil(service.mostUrgent(now: at(5, 23)))
        // No circles: no orb.
        XCTAssertNil(GoldenFixture.service([]).mostUrgent(now: now))
    }

    // MARK: REQ-324

    func testCaptureLimits() async {
        // Tap for a photo; hold for a clip of at most 10 s.
        XCTAssertEqual(GoldenCapture.shot(forPressOf: 0.1), .photo)
        XCTAssertEqual(GoldenCapture.shot(forPressOf: 4), .clip(seconds: 4))
        XCTAssertEqual(GoldenCapture.shot(forPressOf: 25), .clip(seconds: 10), "a clip stops at 10 s")
        XCTAssertEqual(GoldenCapture.maxClipSeconds, 10)

        // The shutter is open for exactly 5 minutes from fire.
        let moment = GoldenHourMoment(circleId: UUID(), day: "2027-04-05", fireAt: at(5, 20))
        XCTAssertEqual(GoldenCapture.shutter(for: moment, now: at(5, 20)), .open(remaining: 300))
        XCTAssertEqual(GoldenCapture.shutter(for: moment, now: at(5, 20, 4).addingTimeInterval(59)), .open(remaining: 1))
        guard case .closed(let copy) = GoldenCapture.shutter(for: moment, now: at(5, 20, 5)) else {
            return XCTFail("closed at 5 minutes")
        }
        XCTAssertEqual(GoldenCapture.shutter(for: moment, now: at(5, 19, 59)), .closed(copy: copy), "not before it fires")
        XCTAssertEqual(copy, "The window has closed. Tomorrow's hour is yours.")
        for word in ["late", "fail", "missed", "too slow"] {
            XCTAssertFalse(copy.lowercased().contains(word), "calm copy, no '\(word)'")
        }

        // After the window the service refuses to post — nothing is uploaded.
        signIn()
        let id = UUID()
        let service = GoldenFixture.service([(id, "Studio", GoldenFixture.settings(id, .fixed, minute: 20 * 60, tz: utc), [TestHarness.meId])])
        HarnessClock.override = at(5, 20, 6)
        let ok = await service.postCapture(circleId: id, data: Data(repeating: 1, count: 64), mediaKind: .photo,
                                           durationSeconds: nil, myUserId: TestHarness.meId)
        XCTAssertFalse(ok)
        XCTAssertEqual(service.errorMessage, "The 5-minute window has closed.")
        XCTAssertTrue(backend.requests.filter { $0.path.contains("golden") }.isEmpty, "no upload, no row")
    }

    // MARK: REQ-203

    func testPostNotifiesMembers() async throws {
        signIn()
        let me = TestHarness.meId, maya = HarnessFixtures.maya.id, jun = HarnessFixtures.jun.id
        let id = UUID()
        let service = GoldenFixture.service([(id, "Studio", GoldenFixture.settings(id, .fixed, minute: 20 * 60, tz: utc), [me, maya, jun])])
        // The database sets posted_at; the stub mirrors that one default.
        backend.onRoute { req, b in
            guard req.method == "POST", req.path == "/rest/v1/golden_hour_posts",
                  var row = req.bodyJSON as? [String: Any] else { return nil }
            row["id"] = UUID().uuidString.lowercased()
            row["posted_at"] = StubBackend.iso(Date())
            b.insert("golden_hour_posts", [row])
            return .json(row, status: 201)
        }
        // 1 min 30 s after the 20:00 fire.
        HarnessClock.override = at(5, 20, 1).addingTimeInterval(30)
        let ok = await service.postCapture(circleId: id, data: Data(repeating: 7, count: 2_048), mediaKind: .photo,
                                           durationSeconds: nil, myUserId: me)
        XCTAssertTrue(ok, service.errorMessage ?? "")
        XCTAssertEqual(backend.blobPaths("golden-hour").count, 1, "the capture uploaded")

        func pushes() -> [[String: Any]] {
            requests(to: "/functions/v1/send-push", method: "POST").compactMap { $0.bodyJSON as? [String: Any] }
        }
        await waitFor("golden_post pushes") { pushes().count >= 2 }
        let sent = pushes()
        XCTAssertEqual(Set(sent.compactMap { $0["recipientId"] as? String }), [maya, jun], "the other members, never me")
        for body in sent {
            XCTAssertEqual(body["type"] as? String, "golden_post")
            XCTAssertEqual(body["circleId"] as? String, id.uuidString)
            XCTAssertEqual(body["preview"] as? String, "3:30 left", "with the time left")
        }
    }

    // MARK: REQ-326

    func testStreakAndAttendance() {
        let id = UUID()
        let members = ["me", "maya", "jun", "ola"]
        let service = GoldenFixture.service([(id, "Studio", GoldenFixture.settings(id, .fixed, minute: 20 * 60, tz: utc), members)])
        func p(_ day: Int, _ user: String) -> GoldenHourPost {
            GoldenFixture.post(id, day: String(format: "2027-04-%02d", day), user: user, firedAt: at(day, 20))
        }
        // 4th: me. (5th: nobody.) 6th: maya. 7th: me, jun. 8th: ola. 9th (today): me, maya, me again.
        service.posts = [p(4, "me"), p(6, "maya"), p(7, "me"), p(7, "jun"), p(8, "ola"), p(9, "me"), p(9, "maya"), p(9, "me")]

        // After today's hour: 2 of 4 made it today; the circle showed up 4 days running.
        let tonight = at(9, 21, 30)
        XCTAssertTrue(service.attendance(circleId: id, day: "2027-04-09") == (made: 2, total: 4))
        XCTAssertEqual(service.circleStreak(circleId: id, now: tonight), 4, "6th through 9th; the empty 5th ends it")

        // Before today's moment, with nobody yet: the run through yesterday stands.
        service.posts.removeAll { $0.day == "2027-04-09" }
        XCTAssertEqual(service.circleStreak(circleId: id, now: at(9, 10)), 3)
        XCTAssertTrue(service.attendance(circleId: id, day: "2027-04-09") == (made: 0, total: 4))
        // Today's hour over and nobody came: the streak is gone.
        XCTAssertEqual(service.circleStreak(circleId: id, now: tonight), 0)
        // One member's streak is their own run.
        XCTAssertEqual(service.streak(circleId: id, userId: "me", now: at(8, 21, 30)), 1)
    }
}
