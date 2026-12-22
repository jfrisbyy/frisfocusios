//
//  TaskTuneTests.swift
//  FrisFocusTests
//
//  REQ-099: a Task Tune reply's proposals are inert until one is tapped;
//  tapping one applies exactly that change and nothing else.
//  REQ-100: a reprice stays within 1–100 and moves at most ±50% of the
//  current value (milestones: 5–500, same swing), matching task-tune.
//
//  The reply comes from the real TaskTuneAI client against the stub
//  `task-tune` function, in the shape the edge function returns.
//

import XCTest
@testable import FrisFocus

@MainActor
final class TaskTuneTests: StubTestCase {

    private func makeStore() -> Store {
        let store = Store()
        store.viewingDay = nil
        store.today = Calendar.current.startOfDay(for: Date())
        var season = Store.seedSeason()
        season.isProvisional = false
        store.currentSeason = season
        store.tasks = [
            FFTask(title: "Mix the single", category: .creative, pointValue: 10, estimatedMinutes: 90,
                   pinSchedule: .daysOfWeek([2, 4, 6])),
            FFTask(title: "Lift", category: .fitness, pointValue: 8, pinSchedule: .daily),
        ]
        store.logEntries = []
        store.flushPendingSaves()
        return store
    }

    /// Everything the person could see change, as comparable JSON.
    private func snapshot(_ store: Store) -> String {
        struct Snap: Encodable { let tasks: [FFTask]; let milestones: [Milestone] }
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        let data = try! enc.encode(Snap(tasks: store.tasks, milestones: store.currentSeason.milestones))
        return String(decoding: data, as: UTF8.self)
    }

    private func installReply() {
        backend.onFunction("task-tune") { _, _, _ in
            .json([
                "message": "It keeps landing on the busiest days. A few ways to make room:",
                "proposals": [
                    ["label": "Weekends only", "detail": "Sat and Sun", "change": ["action": "reschedule", "days": [1, 7]]],
                    ["label": "Worth 14", "detail": "It's the heart of the season", "change": ["action": "reprice", "value": 14]],
                    ["label": "Rest a week", "detail": "Back on its own", "change": ["action": "pause", "days": 7]],
                ],
                "done": false,
                "raw": "{\"say\":\"...\"}",
            ])
        }
    }

    // MARK: REQ-099

    func testApplyOnlyOnTap() async throws {
        signIn()
        installReply()
        let store = makeStore()
        let mix = store.tasks[0]
        let before = snapshot(store)
        let liftBefore = encode(store.tasks[1])
        let milestonesBefore = encode(store.currentSeason.milestones)

        let item = try XCTUnwrap(store.tuneItem(forTaskId: mix.id))
        let reply = try await TaskTuneAI.send(item: item, history: [])
        XCTAssertEqual(requests(to: "/functions/v1/task-tune", method: "POST").count, 1)
        XCTAssertEqual(reply.actionable.map(\.label), ["Weekends only", "Worth 14", "Rest a week"])

        // A reply with proposals, nothing tapped: nothing changed.
        XCTAssertEqual(snapshot(store), before, "proposals are inert until tapped")
        XCTAssertNil(store.tasks[0].pausedUntil)

        // Tap the reprice: exactly that change.
        let reprice = reply.actionable[1]
        XCTAssertEqual(reprice.change, .reprice(value: 14))
        XCTAssertEqual(store.applyTune(reprice.change, toTaskId: mix.id), "Now worth 14 points.")

        var expected = mix
        expected.pointValue = 14
        XCTAssertEqual(store.tasks[0].pointValue, 14)
        XCTAssertEqual(encode(store.tasks[0]), encode(expected), "only the value moved")
        XCTAssertEqual(store.tasks[0].pinSchedule, .daysOfWeek([2, 4, 6]), "not rescheduled")
        XCTAssertNil(store.tasks[0].pausedUntil, "not paused")
        XCTAssertEqual(store.tasks.count, 2)
        XCTAssertEqual(encode(store.tasks[1]), liftBefore, "the other task is untouched")
        XCTAssertEqual(encode(store.currentSeason.milestones), milestonesBefore, "milestones untouched")
    }

    private func encode<T: Encodable>(_ value: T) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        return String(decoding: try! enc.encode(value), as: UTF8.self)
    }

    // MARK: REQ-100

    func testRepriceBounds() throws {
        let store = makeStore()
        let id = store.tasks[0].id

        func reprice(from current: Int, to proposed: Int) -> Int {
            store.tasks[0].pointValue = current
            store.applyTune(.reprice(value: proposed), toTaskId: id)
            return store.tasks[0].pointValue
        }

        // Within the ±50% band: as proposed.
        XCTAssertEqual(reprice(from: 10, to: 14), 14)
        XCTAssertEqual(reprice(from: 10, to: 6), 6)
        // Past the band: held to ±50% of the current value.
        XCTAssertEqual(reprice(from: 10, to: 90), 15)
        XCTAssertEqual(reprice(from: 10, to: 1), 5)
        // Above the old 1–10 cap is fine.
        XCTAssertEqual(reprice(from: 30, to: 40), 40)
        // The 1–100 range still holds when +50% would pass it.
        XCTAssertEqual(reprice(from: 80, to: 140), 100)
        XCTAssertEqual(reprice(from: 100, to: 500), 100)
        // Always at least one point of movement.
        XCTAssertEqual(reprice(from: 1, to: 9), 2)
        XCTAssertEqual(reprice(from: 1, to: -3), 1)

        // Milestones: 5–500, same swing.
        var milestone = store.currentSeason.milestones[0]
        func repriceMilestone(from current: Int, to proposed: Int) -> Int {
            milestone.pointValue = current
            store.updateMilestone(milestone)
            store.applyTune(.reprice(value: proposed), toMilestoneId: milestone.id)
            return store.currentSeason.milestones.first { $0.id == milestone.id }!.pointValue
        }
        XCTAssertEqual(repriceMilestone(from: 100, to: 400), 150)
        XCTAssertEqual(repriceMilestone(from: 100, to: 5), 50)
        XCTAssertEqual(repriceMilestone(from: 400, to: 9000), 500)
        XCTAssertEqual(repriceMilestone(from: 100, to: 120), 120)

        // A proposal decoded off the wire is held to the same bounds.
        let json = #"{"label":"Worth a lot","detail":"","change":{"action":"reprice","value":500}}"#
        let proposal = try JSONDecoder().decode(TaskTuneProposal.self, from: Data(json.utf8))
        store.tasks[0].pointValue = 12
        store.applyTune(proposal.change, toTaskId: id)
        XCTAssertEqual(store.tasks[0].pointValue, 18)
    }
}
