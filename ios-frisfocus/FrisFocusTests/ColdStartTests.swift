//
//  ColdStartTests.swift
//  FrisFocusTests
//
//  The quick path's board (VISION §2.7): where a card sits sets what it
//  is worth, and that worth is never spelled out while building.
//

import XCTest
@testable import FrisFocus

final class ColdStartTests: StubTestCase {

    override func setUp() {
        super.setUp()
        // The view model resumes any draft on this install; start clean.
        UserDefaults.standard.removeObject(forKey: "coldStart.draft.v1")
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: "coldStart.draft.v1")
        super.tearDown()
    }

    // MARK: REQ-316

    @MainActor
    func testRankSetsValue() throws {
        let vm = ColdStartViewModel()
        vm.toggleArea("fitness")
        vm.build()
        let ids = try XCTUnwrap(vm.current?.items.map(\.id))
        XCTAssertGreaterThanOrEqual(ids.count, 7, "the fitness tray has enough starter cards")
        let labels = Dictionary(uniqueKeysWithValues: try XCTUnwrap(vm.current?.items).map { ($0.id, $0.label) })

        // Three cards in each of floor and normal, one in ideal. Placing
        // appends, so placement order is rank order (top first).
        vm.place(ids[0], into: .floor)
        vm.place(ids[1], into: .floor)
        vm.place(ids[2], into: .floor)
        vm.place(ids[3], into: .normal)
        vm.place(ids[4], into: .normal)
        vm.place(ids[5], into: .normal)
        vm.place(ids[6], into: .ideal)

        // Re-rank inside a band: the third normal card dropped above the first.
        vm.place(ids[5], into: .normal, before: ids[3])
        XCTAssertEqual(vm.items(in: .normal).map(\.id), [ids[5], ids[3], ids[4]])

        let board = vm.finalBoard()
        func value(_ id: String) throws -> Int {
            try XCTUnwrap(board.first { $0.label == labels[id] }?.value, "\(labels[id] ?? id) missing from the board")
        }

        // Higher rank inside a band → higher value.
        XCTAssertGreaterThan(try value(ids[0]), try value(ids[1]))
        XCTAssertGreaterThan(try value(ids[1]), try value(ids[2]))
        XCTAssertGreaterThan(try value(ids[5]), try value(ids[3]), "the re-ranked card now leads its band")
        XCTAssertGreaterThan(try value(ids[3]), try value(ids[4]))

        // Higher band → higher value, whatever the rank.
        let floorMax = try [ids[0], ids[1], ids[2]].map(value).max()!
        let normal = try [ids[5], ids[3], ids[4]].map(value)
        XCTAssertGreaterThan(normal.min()!, floorMax, "every normal-day card outweighs every bad-day card")
        XCTAssertGreaterThan(try value(ids[6]), normal.max()!, "the ideal-day card outweighs every normal-day card")

        // Cards left in the tray never reach the board.
        for id in ids.dropFirst(7) {
            XCTAssertFalse(board.contains { $0.label == labels[id] }, "\(labels[id]!) was never placed")
        }

        // The committed season carries those values on its tasks.
        let store = Store()
        store.commitColdStart(ColdStartResult(
            board: board, directionTitles: vm.directionTitles, milestones: [],
            seasonName: "Ranked", endMode: .openEnded, endDate: nil, dailyTarget: vm.resolvedDailyTarget
        ))
        for item in board {
            let task = try XCTUnwrap(store.tasks.first { $0.title == item.label })
            XCTAssertEqual(task.pointValue, item.value, "\(item.label) committed at a different value")
        }
        let committed = { (id: String) throws -> Int in
            try XCTUnwrap(store.tasks.first { $0.title == labels[id] }?.pointValue)
        }
        XCTAssertGreaterThan(try committed(ids[6]), try committed(ids[5]))
        XCTAssertGreaterThan(try committed(ids[5]), try committed(ids[0]))

        // The values stay hidden while building: no board-page or
        // calibrate source prints a card's value.
        let coldStartViews = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("FrisFocus/Views/ColdStart")
        for file in ["DirectionBoardPage.swift", "ColdStartCalibrateView.swift", "StarterTaskEditSheet.swift",
                     "BrowseMoreSheet.swift", "DirectionPickView.swift"] {
            let source = try String(contentsOf: coldStartViews.appendingPathComponent(file), encoding: .utf8)
            for shown in ["\\(card.value)", "\\(item.value)", "\\(task.value)", "\\(value)", "pointValue"] {
                XCTAssertFalse(source.contains(shown), "\(file) shows a card value via \(shown)")
            }
        }
    }
}
