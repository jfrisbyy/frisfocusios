//
//  GoldenHourScheduleTests.swift
//  FrisFocusTests
//
//  Golden Hour's local notifications (VISION §17, §25): the next 3 days
//  across circles, at most 12 moments, soonest first; a 10-minute heads-up
//  only in fixed mode; the "wall disappears" reminder cancelled once the
//  wall is opened.
//

import XCTest
import UserNotifications
@testable import FrisFocus

@MainActor
final class GoldenHourScheduleTests: XCTestCase {

    private let center = PendingNotifications()
    private let utc = "UTC"

    override func setUp() {
        super.setUp()
        MainActor.assumeIsolated { GoldenHourService.center = center }
        // 06:00 UTC on a fixed day.
        HarnessClock.override = GoldenFixture.instant(2027, 4, 5, 6, tz: "UTC")
    }

    override func tearDown() {
        HarnessClock.override = nil
        MainActor.assumeIsolated {
            GoldenHourService.center = UNUserNotificationCenter.current()
            center.removeAll()
        }
        super.tearDown()
    }

    private func fireDate(_ request: UNNotificationRequest) -> Date? {
        guard let trigger = request.trigger as? UNCalendarNotificationTrigger else { return nil }
        return Calendar.current.date(from: trigger.dateComponents)
    }

    private func circles(_ count: Int, mode: GoldenHourMode) -> [(id: UUID, name: String, settings: GoldenHourSettings, members: [String])] {
        (0..<count).map { i in
            let id = UUID()
            // Fixed at 09:00, 09:30, 10:00 … UTC.
            return (id, "Circle \(i)", GoldenFixture.settings(id, mode, minute: 9 * 60 + i * 30, tz: utc), ["me"])
        }
    }

    func testCapAndOrder() async throws {
        let many = circles(9, mode: .surprise)
        let service = GoldenFixture.service(many)
        await service.rescheduleFireNotifications().value

        let pending = await center.pendingNotificationRequests()
        let fires = pending.filter { $0.identifier.hasPrefix("golden-fire-") }
        XCTAssertEqual(fires.count, 12, "9 circles × 3 days = 27 moments, capped at 12")
        XCTAssertLessThanOrEqual(pending.filter { $0.identifier.hasPrefix("golden-") }.count, 24, "≤ 24 of iOS's 64 slots")

        // The 12 kept are the 12 soonest of every candidate in the next 3 days.
        let now = try XCTUnwrap(HarnessClock.override)
        var candidates: [Date] = []
        for c in many {
            for d in 0..<3 {
                if let m = service.moment(for: c.settings, onDayOf: now.addingTimeInterval(Double(d) * 86_400)), m.fireAt > now {
                    candidates.append(m.fireAt)
                }
            }
        }
        XCTAssertEqual(candidates.count, 27)
        let kept = fires.compactMap(fireDate).sorted()
        XCTAssertEqual(kept, Array(candidates.sorted().prefix(12)), "soonest first")
        XCTAssertTrue(kept.allSatisfy { $0 > now && $0 < now.addingTimeInterval(3 * 86_400) }, "within the next 3 days")
        for request in fires {
            XCTAssertEqual(request.content.userInfo["route"] as? String, "golden", "a tap opens Golden Hour")
        }

        // Rescheduling replaces, never piles up.
        await service.rescheduleFireNotifications().value
        let again = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("golden-fire-") }
        XCTAssertEqual(again.count, 12)
    }

    func testHeadsUpFixedOnly() async throws {
        let fixedId = UUID(), turnsId = UUID(), surpriseId = UUID()
        let service = GoldenFixture.service([
            (fixedId, "Fixed", GoldenFixture.settings(fixedId, .fixed, minute: 20 * 60, tz: utc), ["me"]),
            (turnsId, "Turns", GoldenFixture.settings(turnsId, .turns, tz: utc), ["me"]),
            (surpriseId, "Surprise", GoldenFixture.settings(surpriseId, .surprise, tz: utc), ["me"]),
        ])
        await service.rescheduleFireNotifications().value
        let pending = await center.pendingNotificationRequests()
        let fires = pending.filter { $0.identifier.hasPrefix("golden-fire-") }
        let soon = pending.filter { $0.identifier.hasPrefix("golden-soon-") }
        XCTAssertEqual(fires.count, 9, "every circle's moment is scheduled")
        XCTAssertEqual(soon.count, 3, "a heads-up for each of the fixed circle's 3 days")
        XCTAssertTrue(soon.allSatisfy { $0.identifier.contains(fixedId.uuidString) }, "only fixed mode gets a heads-up")
        XCTAssertFalse(soon.contains { $0.identifier.contains(turnsId.uuidString) || $0.identifier.contains(surpriseId.uuidString) })
        // Ten minutes before 20:00.
        let firstSoon = try XCTUnwrap(soon.compactMap(fireDate).min())
        XCTAssertEqual(firstSoon, GoldenFixture.instant(2027, 4, 5, 19, 50, tz: utc))
        XCTAssertTrue(soon.allSatisfy { $0.content.body.contains("10 minutes") })
    }

    func testWallReminderCancelled() async throws {
        let id = UUID()
        let service = GoldenFixture.service([(id, "Studio", GoldenFixture.settings(id, .fixed, minute: 20 * 60, tz: utc), ["me", "maya"])])
        // Two minutes after the 20:00 fire, I've posted.
        HarnessClock.override = GoldenFixture.instant(2027, 4, 5, 20, 2, tz: utc)
        let moment = try XCTUnwrap(service.currentMoment(for: id, now: HarnessClock.override!))
        service.scheduleClosingReminder(for: moment)
        var closing: [UNNotificationRequest] = []
        for _ in 0..<50 where closing.isEmpty {
            try? await Task.sleep(for: .milliseconds(50))
            closing = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("golden-close-") }
        }
        XCTAssertEqual(closing.count, 1, "posting schedules the closing reminder")
        let reminder = try XCTUnwrap(closing.first)
        XCTAssertEqual(reminder.content.body, "The wall disappears in 10 minutes.")
        let trigger = try XCTUnwrap(reminder.trigger as? UNTimeIntervalNotificationTrigger)
        XCTAssertEqual(trigger.timeInterval, 48 * 60, accuracy: 1, "fires at 20:50, ten minutes before the wall closes")

        // Opening the wall cancels it.
        service.cancelClosingReminder(circleId: id, day: moment.day)
        let left = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("golden-close-") }
        XCTAssertTrue(left.isEmpty, "opening the wall cancels the reminder")
    }
}
