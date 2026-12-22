//
//  MilestoneNudgeTests.swift
//  FrisFocusTests
//
//  The milestone nudge (VISION §11): one local notification at 9 AM on
//  the target date while it isn't done; never repeats; cancelled on
//  complete or delete; undated milestones get none.
//

import XCTest
import UserNotifications
@testable import FrisFocus

@MainActor
final class MilestoneNudgeTests: XCTestCase {

    private let center = PendingNotifications()
    private var cal: Calendar { Calendar.current }

    override func setUp() {
        super.setUp()
        MilestoneNudgeService.center = center
        addTeardownBlock { @MainActor in MilestoneNudgeService.center = UNUserNotificationCenter.current() }
    }

    private func nudges() async -> [UNNotificationRequest] {
        await MilestoneNudgeService.settled()
        return await center.pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix("milestone-nudge-") }
    }

    func testSingleNudge() async throws {
        let store = Store()
        var season = Store.seedSeason()
        season.milestones = []
        store.currentSeason = season
        store.logEntries = []

        let target = cal.date(byAdding: .day, value: 5, to: cal.startOfDay(for: Date()))!
        let dated = store.addMilestone(title: "Finish the record", targetDate: target.addingTimeInterval(15 * 3600), pointValue: 100)
        let undated = store.addMilestone(title: "Play the release show", pointValue: 80)

        // One nudge, for the dated milestone only, at 9 AM on its date.
        var pending = await nudges()
        XCTAssertEqual(pending.count, 1, "\(pending.map(\.identifier))")
        let nudge = try XCTUnwrap(pending.first)
        XCTAssertEqual(nudge.identifier, MilestoneNudgeService.identifier(for: dated.id))
        XCTAssertFalse(pending.contains { $0.identifier == MilestoneNudgeService.identifier(for: undated.id) })
        let trigger = try XCTUnwrap(nudge.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats, "a nudge never repeats")
        let fire = try XCTUnwrap(cal.date(from: trigger.dateComponents))
        XCTAssertEqual(fire, cal.date(bySettingHour: 9, minute: 0, second: 0, of: target))
        XCTAssertEqual(nudge.content.userInfo["route"] as? String, "milestone")
        XCTAssertEqual(nudge.content.userInfo["milestoneId"] as? String, dated.id.uuidString)
        XCTAssertTrue(nudge.content.body.contains("Finish the record"))

        // Refreshing again (edits, relaunches) replaces — never stacks.
        store.refreshMilestoneNudges()
        store.refreshMilestoneNudges()
        var edited = store.milestone(by: dated.id)!
        edited.title = "Finish the record, really"
        store.updateMilestone(edited)
        pending = await nudges()
        XCTAssertEqual(pending.count, 1)
        XCTAssertTrue(pending[0].content.body.contains("Finish the record, really"))

        // Completing removes it; un-completing brings the one nudge back.
        store.completeMilestone(store.milestone(by: dated.id)!)
        pending = await nudges()
        XCTAssertTrue(pending.isEmpty, "a completed milestone has no nudge")
        store.uncompleteMilestone(store.milestone(by: dated.id)!)
        pending = await nudges()
        XCTAssertEqual(pending.map(\.identifier), [MilestoneNudgeService.identifier(for: dated.id)])

        // Deleting removes it.
        store.deleteMilestone(store.milestone(by: dated.id)!)
        pending = await nudges()
        XCTAssertTrue(pending.isEmpty, "a deleted milestone has no nudge")

        // A target date already past gets none either.
        _ = store.addMilestone(title: "Last week's goal",
                               targetDate: cal.date(byAdding: .day, value: -2, to: Date()),
                               pointValue: 10)
        pending = await nudges()
        XCTAssertTrue(pending.isEmpty)
    }
}
