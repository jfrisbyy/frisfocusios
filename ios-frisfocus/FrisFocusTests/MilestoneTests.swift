//
//  MilestoneTests.swift
//  FrisFocusTests
//
//  Milestones (VISION §11): step credits and the completion remainder,
//  un-completing, deleting (linked notes stay), and journey media that
//  hasn't reached this phone yet.
//

import XCTest
import UIKit
@testable import FrisFocus

@MainActor
final class MilestoneTests: StubTestCase {

    private var cal: Calendar { Calendar.current }

    private func encode<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    /// A store with an empty season that began last month.
    private func makeStore() -> Store {
        let store = Store()
        var season = Store.seedSeason()
        season.milestones = []
        season.startDate = cal.date(byAdding: .day, value: -30, to: cal.startOfDay(for: Date()))!
        season.startedAt = season.startDate
        store.currentSeason = season
        store.logEntries = []
        return store
    }

    private func entries(_ store: Store, _ milestoneId: UUID, _ type: LogEntryType) -> [LogEntry] {
        store.logEntries.filter { $0.milestoneId == milestoneId && $0.entryType == type }
    }

    /// A milestone worth 100 with points per step: steps of 10, 20, 30.
    private func pointsPerStepMilestone(_ store: Store) -> Milestone {
        let m = store.addMilestone(title: "Finish the record", pointValue: 100, pointsPerStep: true)
        store.addMilestoneStep(to: m.id, title: "Track one", pointValue: 10)
        store.addMilestoneStep(to: m.id, title: "Track two", pointValue: 20)
        store.addMilestoneStep(to: m.id, title: "Track three", pointValue: 30)
        return store.milestone(by: m.id)!
    }

    private func waitUntil(_ what: String, timeout: TimeInterval = 8, _ condition: () -> Bool) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition(), Date() < end { try? await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(condition(), "timed out waiting for \(what)")
    }

    // MARK: REQ-124

    func testStepCredits() {
        let store = makeStore()
        let m = pointsPerStepMilestone(store)
        let steps = m.sortedSteps
        let today = Date()

        // Each checked step credits its own value on the day it's checked.
        store.toggleMilestoneStep(steps[0], in: m.id)
        store.toggleMilestoneStep(steps[1], in: m.id)
        let stepCredits = entries(store, m.id, .milestoneStep)
        XCTAssertEqual(stepCredits.map(\.pointsEarned).sorted(), [10, 20])
        XCTAssertEqual(Set(stepCredits.compactMap(\.milestoneStepId)), [steps[0].id, steps[1].id])
        XCTAssertTrue(stepCredits.allSatisfy { cal.isDate($0.date, inSameDayAs: today) })
        XCTAssertEqual(store.score(on: today), 30)

        // Unchecking takes exactly that step's credit back; re-checking returns it once.
        store.toggleMilestoneStep(store.milestone(by: m.id)!.sortedSteps[1], in: m.id)
        XCTAssertEqual(entries(store, m.id, .milestoneStep).map(\.pointsEarned), [10])
        store.toggleMilestoneStep(store.milestone(by: m.id)!.sortedSteps[1], in: m.id)
        XCTAssertEqual(entries(store, m.id, .milestoneStep).map(\.pointsEarned).sorted(), [10, 20])

        // Steps landed on earlier days keep their own days.
        let threeDaysAgo = cal.date(byAdding: .day, value: -3, to: today)!
        for i in store.logEntries.indices where store.logEntries[i].milestoneStepId == steps[0].id {
            store.logEntries[i].date = threeDaysAgo
        }

        // Completion lands only the remainder (100 − 10 − 20) on the completion day.
        store.completeMilestone(store.milestone(by: m.id)!)
        let done = store.milestone(by: m.id)!
        XCTAssertTrue(done.isCompleted)
        XCTAssertEqual(done.status, .cleared)
        let completion = entries(store, m.id, .milestone)
        XCTAssertEqual(completion.map(\.pointsEarned), [70])
        XCTAssertTrue(cal.isDate(completion[0].date, inSameDayAs: done.completedDate!))
        XCTAssertTrue(cal.isDate(completion[0].date, inSameDayAs: today))
        XCTAssertEqual(store.score(on: today), 20 + 70)
        XCTAssertEqual(store.score(on: threeDaysAgo), 10)
        XCTAssertEqual(store.logEntries.filter { $0.milestoneId == m.id }.map(\.pointsEarned).reduce(0, +), 100,
                       "the milestone is worth its value in total — never more")

        // Completing twice never double-credits.
        store.completeMilestone(store.milestone(by: m.id)!)
        XCTAssertEqual(entries(store, m.id, .milestone).count, 1)

        // Without points per step, steps are progress only and the whole value lands at completion.
        let plain = store.addMilestone(title: "Play the release show", pointValue: 80)
        store.addMilestoneStep(to: plain.id, title: "Book the room", pointValue: 15)
        store.toggleMilestoneStep(store.milestone(by: plain.id)!.sortedSteps[0], in: plain.id)
        XCTAssertTrue(entries(store, plain.id, .milestoneStep).isEmpty)
        XCTAssertEqual(store.milestone(by: plain.id)!.status, .inMotion)
        store.completeMilestone(store.milestone(by: plain.id)!)
        XCTAssertEqual(entries(store, plain.id, .milestone).map(\.pointsEarned), [80])
    }

    func testUncomplete() {
        let store = makeStore()
        let m = pointsPerStepMilestone(store)
        let steps = m.sortedSteps
        store.toggleMilestoneStep(steps[0], in: m.id)
        store.toggleMilestoneStep(steps[2], in: m.id)
        store.completeMilestone(store.milestone(by: m.id)!)
        XCTAssertEqual(entries(store, m.id, .milestone).map(\.pointsEarned), [60])
        XCTAssertEqual(store.score(on: Date()), 100)

        store.uncompleteMilestone(store.milestone(by: m.id)!)
        let undone = store.milestone(by: m.id)!
        XCTAssertFalse(undone.isCompleted)
        XCTAssertNil(undone.completedDate)
        XCTAssertEqual(undone.status, .inMotion)
        XCTAssertTrue(entries(store, m.id, .milestone).isEmpty, "un-completing removes the completion credit")
        XCTAssertEqual(entries(store, m.id, .milestoneStep).map(\.pointsEarned).sorted(), [10, 30],
                       "step credits stay — the steps are still checked")
        XCTAssertEqual(undone.steps.filter(\.isCompleted).count, 2)
        XCTAssertEqual(store.score(on: Date()), 40)

        // Landing it again credits the remainder once more, no double count.
        store.completeMilestone(store.milestone(by: m.id)!)
        XCTAssertEqual(entries(store, m.id, .milestone).map(\.pointsEarned), [60])
        XCTAssertEqual(store.score(on: Date()), 100)

        // The same holds after a relaunch: the state is persisted.
        store.uncompleteMilestone(store.milestone(by: m.id)!)
        store.flushPendingSaves()
        let relaunched = Store()
        XCTAssertFalse(relaunched.milestone(by: m.id)!.isCompleted)
        XCTAssertEqual(relaunched.logEntries.filter { $0.milestoneId == m.id }.map(\.pointsEarned).sorted(), [10, 30])
    }
}
