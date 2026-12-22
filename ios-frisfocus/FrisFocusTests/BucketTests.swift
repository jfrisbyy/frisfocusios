//
//  BucketTests.swift
//  FrisFocusTests
//
//  REQ-081: honoring a bucket block scores once; naming what happened
//  inside records it without scoring again.
//

import XCTest
@testable import FrisFocus

@MainActor
final class BucketTests: XCTestCase {

    func testBucketScoresOnce() {
        let store = Store()
        store.viewingDay = nil
        store.today = Calendar.current.startOfDay(for: Date())
        store.logEntries = []
        let block = Bucket(title: "Movement", category: .fitness, pointValue: 7, pinSchedule: .daily,
                           candidateTitles: ["Strength session", "Run"])
        store.buckets = [block]
        let before = store.todayScore

        store.honorBucket(block)
        XCTAssertEqual(store.todayScore, before + 7, "the block's own value, once")
        XCTAssertTrue(store.hasLogEntryToday(forBucketId: block.id))

        // Naming the specific afterwards records it; the score does not move.
        store.honorBucket(block, specific: "Strength session")
        XCTAssertEqual(store.todayScore, before + 7)
        XCTAssertEqual(store.loggedSpecificToday(forBucketId: block.id), "Strength session")

        // Naming something else again only rewrites what was recorded.
        store.honorBucket(block, specific: "Run")
        XCTAssertEqual(store.todayScore, before + 7)
        XCTAssertEqual(store.loggedSpecificToday(forBucketId: block.id), "Run")
        XCTAssertEqual(store.logEntries.filter { $0.bucketId == block.id }.count, 1, "one credit, ever, for the day")

        // Honoring with a specific straight away is still one credit.
        let other = Bucket(title: "Reading hour", category: .learning, pointValue: 4, pinSchedule: .daily)
        store.buckets.append(other)
        store.honorBucket(other, specific: "Two chapters")
        store.honorBucket(other, specific: "Two chapters")
        XCTAssertEqual(store.todayScore, before + 11)
        XCTAssertEqual(store.loggedSpecificToday(forBucketId: other.id), "Two chapters")

        // Undo takes the one credit back.
        store.unhonorBucket(block)
        XCTAssertEqual(store.todayScore, before + 4)
        XCTAssertFalse(store.hasLogEntryToday(forBucketId: block.id))
    }
}
