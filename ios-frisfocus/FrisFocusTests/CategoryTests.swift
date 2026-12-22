//
//  CategoryTests.swift
//  FrisFocusTests
//
//  REQ-084: the 8 stable area slots are renamed and recolored per
//  season without losing their slot; quiet areas never raise drift; an
//  area that still holds live items can't be removed.
//

import XCTest
@testable import FrisFocus

@MainActor
final class CategoryTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    private func freshStore() -> Store {
        let store = Store()
        store.viewingDay = nil
        store.today = cal.startOfDay(for: Date())
        store.currentSeason = Store.seedSeason()
        store.logEntries = []
        store.tasks = []
        store.buckets = []
        store.avoidanceItems = []
        store.boosters = []
        return store
    }

    func testRenameRecolor() {
        XCTAssertEqual(Category.allCases.count, 8)
        XCTAssertEqual(Set(Category.allCases.map(\.rawValue)),
                       ["spiritual", "fitness", "health", "work", "creative", "apartment", "learning", "people"])

        let store = freshStore()
        let task = FFTask(title: "Lift", category: .fitness, pointValue: 6)
        store.tasks = [task]

        store.renameSeasonCategory(.fitness, to: "  Movement ")
        store.recolorSeasonCategory(.fitness, hex: "#123456")
        XCTAssertEqual(store.categoryDisplayName(.fitness), "Movement")
        XCTAssertEqual(store.categoryColorHex(.fitness), "#123456")
        XCTAssertEqual(store.categoryDisplayName(.health), "Health", "other slots keep their names")

        // The renamed name maps back to its stable slot, and so does the
        // built-in name of any slot.
        XCTAssertEqual(store.seasonCategory(named: "movement"), .fitness)
        XCTAssertEqual(store.seasonCategory(named: "Health"), .health)
        XCTAssertNil(store.seasonCategory(named: "Gardening"))
        XCTAssertEqual(store.categoryDisplayName(store.tasks[0].category), "Movement",
                       "the task is still filed under the slot and wears its new name")

        // A brand-new area renamed straight away joins with that name.
        store.renameSeasonCategory(.learning, to: "Piano")
        XCTAssertEqual(store.seasonCategoryRecord(.learning)?.customName, "Piano")
        XCTAssertEqual(store.seasonCategory(named: "Piano"), .learning)

        // The rename lives on the season (keyed by slot) and survives a relaunch.
        store.flushPendingSaves()
        let relaunched = Store()
        XCTAssertEqual(relaunched.categoryDisplayName(.fitness), "Movement")
        XCTAssertEqual(relaunched.categoryColorHex(.fitness), "#123456")
        XCTAssertEqual(relaunched.seasonCategoryRecord(.fitness)?.category, .fitness)

        // Clearing the override restores the built-in name and swatch.
        store.renameSeasonCategory(.fitness, to: nil)
        store.recolorSeasonCategory(.fitness, hex: nil)
        XCTAssertEqual(store.categoryDisplayName(.fitness), "Fitness")
        XCTAssertEqual(store.categoryColorHex(.fitness), Category.fitness.hexColor)
        XCTAssertNil(store.seasonCategory(named: "Movement"))
    }

    func testQuietNoDrift() throws {
        let store = freshStore()
        // Seed season: work is quiet, fitness is support.
        XCTAssertEqual(store.seasonCategoryRecord(.work)?.tier, .quiet)
        XCTAssertEqual(store.seasonCategoryRecord(.fitness)?.tier, .support)

        let quietTask = FFTask(title: "Inbox zero", category: .work, pointValue: 12)
        let supportTask = FFTask(title: "Long run", category: .fitness, pointValue: 12)
        store.tasks = [quietTask, supportTask]
        let tenDaysAgo = cal.date(byAdding: .day, value: -10, to: Date())!
        store.logEntries = [
            LogEntry(date: tenDaysAgo, taskId: quietTask.id, todoId: nil, pointsEarned: 12),
            LogEntry(date: tenDaysAgo, taskId: supportTask.id, todoId: nil, pointsEarned: 12),
        ]
        let elevenAM = try XCTUnwrap(cal.date(bySettingHour: 11, minute: 0, second: 0, of: Date()))

        let drift = store.rankNeedsYou(now: elevenAM).filter { $0.kind == .drift }
        XCTAssertEqual(drift.map(\.category), [.fitness], "only the non-quiet area drifts")

        // Demote fitness to quiet: it goes silent too. Promote work: it speaks.
        let fIdx = try XCTUnwrap(store.currentSeason.categories.firstIndex { $0.category == .fitness })
        let wIdx = try XCTUnwrap(store.currentSeason.categories.firstIndex { $0.category == .work })
        store.currentSeason.categories[fIdx].tier = .quiet
        store.currentSeason.categories[wIdx].tier = .primary
        let after = store.rankNeedsYou(now: elevenAM).filter { $0.kind == .drift }
        XCTAssertEqual(after.map(\.category), [.work])
    }

    func testCannotRemoveAreaWithItems() {
        let store = freshStore()
        let task = FFTask(title: "Lift", category: .fitness, pointValue: 6)
        let block = Bucket(title: "Studio time", category: .creative, pointValue: 6, pinSchedule: .daily)
        let avoid = AvoidanceItem(name: "Late snacks", pointsPerOccurrence: 3, category: .health)
        store.tasks = [task]
        store.buckets = [block]
        store.avoidanceItems = [avoid]

        XCTAssertFalse(store.removeSeasonCategory(.fitness), "a task still lives in fitness")
        XCTAssertFalse(store.removeSeasonCategory(.creative), "a block still lives in creative")
        XCTAssertFalse(store.removeSeasonCategory(.health), "a behavior to reduce lives in health")
        XCTAssertNotNil(store.seasonCategoryRecord(.fitness))
        XCTAssertNotNil(store.seasonCategoryRecord(.creative))
        XCTAssertNotNil(store.seasonCategoryRecord(.health))

        // An empty area goes.
        XCTAssertTrue(store.removeSeasonCategory(.spiritual))
        XCTAssertNil(store.seasonCategoryRecord(.spiritual))

        // Once its items move or go, the area can go too.
        store.deleteTask(task)
        XCTAssertTrue(store.removeSeasonCategory(.fitness))
        store.deleteBucket(block)
        XCTAssertTrue(store.removeSeasonCategory(.creative))
    }
}
