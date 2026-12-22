//
//  GoldenHourTimeTests.swift
//  FrisFocusTests
//
//  The Golden Hour moment (VISION §17): every device computes the same
//  instant from the circle's settings and the configurer's timezone, with
//  no server cron. Fixed, turns (a rotating secret pick, surprise if no
//  one picks) and surprise (9 AM–6 PM in the configurer's zone).
//

import XCTest
@testable import FrisFocus

@MainActor
final class GoldenHourTimeTests: XCTestCase {

    private let chicago = "America/Chicago"
    private let circleId = UUID(uuidString: "6A1D2C3B-0000-4000-8000-00000000C001")!

    override func tearDown() {
        HarnessClock.override = nil
        NSTimeZone.default = TimeZone.autoupdatingCurrent
        NSTimeZone.resetSystemTimeZone()
        super.tearDown()
    }

    func testFixed() throws {
        let service = GoldenFixture.service([(circleId, "Studio", GoldenFixture.settings(circleId, .fixed, minute: 20 * 60, tz: chicago), ["a", "b"])])
        let noon = GoldenFixture.instant(2027, 3, 10, 12, tz: chicago)
        let moment = try XCTUnwrap(service.currentMoment(for: circleId, now: noon))
        XCTAssertEqual(moment.fireAt, GoldenFixture.instant(2027, 3, 10, 20, tz: chicago), "20:00 in the configurer's zone")
        XCTAssertEqual(moment.day, "2027-03-10")
        // The same time the next day, across a DST change (March 14th, 2027).
        let after = try XCTUnwrap(service.currentMoment(for: circleId, now: GoldenFixture.instant(2027, 3, 15, 9, tz: chicago)))
        XCTAssertEqual(after.fireAt, GoldenFixture.instant(2027, 3, 15, 20, tz: chicago))
        // Off means no moment at all.
        service.settingsByCircle[circleId]?.enabled = false
        XCTAssertNil(service.currentMoment(for: circleId, now: noon))
    }

    func testTurns() throws {
        let service = GoldenFixture.service([(circleId, "Studio", GoldenFixture.settings(circleId, .turns, tz: chicago), ["a", "b", "c"])])
        let morning = GoldenFixture.instant(2027, 3, 10, 8, tz: chicago)
        // Nobody picked: the surprise time fires instead.
        let fallback = try XCTUnwrap(service.currentMoment(for: circleId, now: morning))
        let surprise = GoldenHourSchedule.surpriseMinute(circleId: circleId, day: "2027-03-10")
        XCTAssertEqual(fallback.fireAt, GoldenHourSchedule.fireDate(day: "2027-03-10", minute: surprise, timeZone: TimeZone(identifier: chicago)!))
        // Today's picker picks 14:30: that's the moment.
        let picker = try XCTUnwrap(service.todaysPicker(for: circleId, now: morning))
        service.setPick(GoldenHourPick(circleId: circleId, day: "2027-03-10", pickerId: picker.id, fireMinute: 14 * 60 + 30))
        let picked = try XCTUnwrap(service.currentMoment(for: circleId, now: morning))
        XCTAssertEqual(picked.fireAt, GoldenFixture.instant(2027, 3, 10, 14, 30, tz: chicago))
        // Tomorrow has no pick yet: back to surprise.
        let tomorrow = try XCTUnwrap(service.currentMoment(for: circleId, now: GoldenFixture.instant(2027, 3, 11, 8, tz: chicago)))
        XCTAssertEqual(tomorrow.fireAt, GoldenHourSchedule.fireDate(
            day: "2027-03-11", minute: GoldenHourSchedule.surpriseMinute(circleId: circleId, day: "2027-03-11"),
            timeZone: TimeZone(identifier: chicago)!))
    }

    func testSurprise() throws {
        let service = GoldenFixture.service([(circleId, "Studio", GoldenFixture.settings(circleId, .surprise, tz: chicago), ["a"])])
        let again = GoldenFixture.service([(circleId, "Studio", GoldenFixture.settings(circleId, .surprise, tz: chicago), ["a"])])
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: chicago)!
        var minutes: Set<Int> = []
        for dayOffset in 0..<90 {
            let reference = GoldenFixture.instant(2027, 1, 1, 7, tz: chicago).addingTimeInterval(Double(dayOffset) * 86_400)
            let m = try XCTUnwrap(service.currentMoment(for: circleId, now: reference))
            let hour = cal.component(.hour, from: m.fireAt)
            XCTAssertTrue((9..<18).contains(hour), "surprise falls 9 AM–6 PM in the configurer's zone, got \(hour)h")
            XCTAssertEqual(m.fireAt, again.currentMoment(for: circleId, now: reference)?.fireAt, "deterministic")
            minutes.insert(cal.component(.hour, from: m.fireAt) * 60 + cal.component(.minute, from: m.fireAt))
        }
        XCTAssertGreaterThan(minutes.count, 30, "it moves from day to day")
    }

    func testCrossTimezone() throws {
        let instant = GoldenFixture.instant(2027, 6, 2, 11, tz: chicago)
        var results: [Date] = []
        for deviceZone in ["Asia/Tokyo", "America/Los_Angeles", "Europe/London"] {
            NSTimeZone.default = TimeZone(identifier: deviceZone)!
            for mode in [GoldenHourMode.fixed, .turns, .surprise] {
                let service = GoldenFixture.service([(circleId, "Studio", GoldenFixture.settings(circleId, mode, minute: 18 * 60 + 15, tz: chicago), ["a", "b"])])
                let m = try XCTUnwrap(service.currentMoment(for: circleId, now: instant))
                results.append(m.fireAt)
                XCTAssertEqual(m.day, "2027-06-02", "the day is the configurer's day on a \(deviceZone) device")
            }
        }
        // Per mode, every device got the same instant.
        for mode in 0..<3 {
            let perDevice = stride(from: mode, to: results.count, by: 3).map { results[$0] }
            XCTAssertEqual(Set(perDevice).count, 1, "mode \(mode) differs across devices: \(perDevice)")
        }
        XCTAssertEqual(results[0], GoldenFixture.instant(2027, 6, 2, 18, 15, tz: chicago))
    }

    // MARK: REQ-325

    func testTurnsRotationAndSecrecy() throws {
        let members = ["ana", "ben", "cy"]
        let service = GoldenFixture.service([(circleId, "Studio", GoldenFixture.settings(circleId, .turns, tz: chicago), members)])
        let morning = GoldenFixture.instant(2027, 3, 10, 8, tz: chicago)

        // Exactly one member is asked today.
        let picker = try XCTUnwrap(service.todaysPicker(for: circleId, now: morning)).id
        let asked = members.filter { service.isAskedToPick(circleId: circleId, userId: $0, now: morning) }
        XCTAssertEqual(asked, [picker], "only today's picker is asked")

        // They pick 15:00. Nobody else can see it before it fires.
        service.setPick(GoldenHourPick(circleId: circleId, day: "2027-03-10", pickerId: picker, fireMinute: 15 * 60))
        XCTAssertFalse(service.isAskedToPick(circleId: circleId, userId: picker, now: morning), "picked: no longer asked")
        XCTAssertEqual(service.visiblePickMinute(circleId: circleId, viewer: picker, now: morning), 15 * 60)
        for other in members where other != picker {
            XCTAssertNil(service.visiblePickMinute(circleId: circleId, viewer: other, now: morning), "\(other) can't see it yet")
            XCTAssertNil(service.visiblePickMinute(circleId: circleId, viewer: other,
                                                   now: GoldenFixture.instant(2027, 3, 10, 14, 59, tz: chicago)))
            XCTAssertEqual(service.visiblePickMinute(circleId: circleId, viewer: other,
                                                     now: GoldenFixture.instant(2027, 3, 10, 15, 0, tz: chicago)), 15 * 60,
                           "once it fires it's no secret")
        }

        // The rotation advances one member a day, through everyone.
        var pickers: [String] = []
        for day in 10...15 {
            pickers.append(try XCTUnwrap(service.todaysPicker(for: circleId, now: GoldenFixture.instant(2027, 3, day, 8, tz: chicago))).id)
        }
        let sorted = members.sorted()
        let start = try XCTUnwrap(sorted.firstIndex(of: pickers[0]))
        XCTAssertEqual(pickers, (0..<6).map { sorted[(start + $0) % sorted.count] }, "one step per day")
        XCTAssertNotEqual(pickers[0], pickers[1], "tomorrow is someone else's turn")
        // Tomorrow's picker is asked tomorrow, and today's isn't.
        let tomorrow = GoldenFixture.instant(2027, 3, 11, 8, tz: chicago)
        XCTAssertTrue(service.isAskedToPick(circleId: circleId, userId: pickers[1], now: tomorrow))
        XCTAssertFalse(service.isAskedToPick(circleId: circleId, userId: pickers[0], now: tomorrow))
    }
}
