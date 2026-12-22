//
//  CircleWindowTests.swift
//  FrisFocusTests
//
//  REQ-388, VISION §15: once a time-boxed circle's end date passes, the
//  app refuses new check-offs and contributions (the database refuses
//  them and clips too, see circle_window.sql) and the circle stays
//  readable with its history.
//

import XCTest
@testable import FrisFocus

@MainActor
final class CircleWindowTests: StubTestCase {

    func testClosedAfterWindow() async throws {
        signIn()
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
        HarnessFixtures.seedCircle(backend)
        let cid = HarnessFixtures.circleId
        // Make it a hybrid 14-day circle that ended an hour ago.
        backend.setRows("circles", backend.rows("circles").map { row in
            var r = row
            r["type"] = "hybrid"
            r["timeframe_kind"] = "time_boxed"
            r["end_date"] = StubBackend.iso(Date().addingTimeInterval(-3600))
            r["collective_unit"] = "pages"
            r["collective_target"] = 100
            return r
        })
        let task = try XCTUnwrap(backend.rows("circle_tasks").first?["id"] as? String)
        backend.insert("circle_task_completions", [["circle_id": cid, "task_id": task,
                                                    "user_id": HarnessFixtures.maya.id, "completed_on": "2026-12-10"]])

        let service = CircleGraphService()
        await service.load(myUserId: TestHarness.meId)
        let circle = try XCTUnwrap(service.circles.first)
        XCTAssertTrue(circle.isClosed(), "the window has ended")
        XCTAssertEqual(circle.completions.count, 1, "history stays readable")
        XCTAssertFalse(circle.chapters.isEmpty, "Our story still has the circle")

        backend.clearRequests()
        await service.setCompletion(circleId: circle.id, taskId: UUID(uuidString: task)!, completed: true, myUserId: TestHarness.meId)
        XCTAssertTrue(service.showError, "check-off refused")
        XCTAssertEqual(service.errorMessage, "This circle's window has closed. It stays in Our story.")
        service.showError = false
        await service.addContribution(circleId: circle.id, amount: 5, myUserId: TestHarness.meId)
        XCTAssertTrue(service.showError, "contribution refused")
        XCTAssertTrue(requests(to: "/rest/v1/circle_task_completions", method: "POST").isEmpty)
        XCTAssertTrue(requests(to: "/rest/v1/circle_contributions", method: "POST").isEmpty)
        XCTAssertEqual(service.circles.first?.completions.count, 1, "no optimistic check-off")
        XCTAssertEqual(service.circles.first?.contributionTotal, 0, "no optimistic contribution")

        // An ongoing circle is never closed; one inside its window is open.
        backend.setRows("circles", backend.rows("circles").map { row in
            var r = row
            r["end_date"] = StubBackend.iso(Date().addingTimeInterval(86_400))
            return r
        })
        await service.load(myUserId: TestHarness.meId)
        XCTAssertFalse(try XCTUnwrap(service.circles.first).isClosed())
        service.showError = false
        await service.addContribution(circleId: circle.id, amount: 5, myUserId: TestHarness.meId)
        XCTAssertFalse(service.showError, service.errorMessage ?? "")
        XCTAssertEqual(requests(to: "/rest/v1/circle_contributions", method: "POST").count, 1)
    }
}
