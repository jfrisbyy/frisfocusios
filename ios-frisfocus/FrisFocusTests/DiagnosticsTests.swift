//
//  DiagnosticsTests.swift
//  FrisFocusTests
//
//  Funnel telemetry and MetricKit reports (VISION §2): every row lands in
//  `diagnostics_events` keyed by the random install id, never by account.
//

import XCTest
@testable import FrisFocus

@MainActor
final class DiagnosticsTests: StubTestCase {

    private var diagnostics: DiagnosticsService { DiagnosticsService.shared }

    override func setUp() {
        super.setUp()
        MainActor.assumeIsolated { DiagnosticsService.shared.resetForTesting() }
        UserDefaults.standard.removeObject(forKey: "ageGate.passed.v1")
        UserDefaults.standard.removeObject(forKey: "ageGate.blocked.v1")
    }

    override func tearDown() {
        MainActor.assumeIsolated { DiagnosticsService.shared.resetForTesting() }
        UserDefaults.standard.removeObject(forKey: "ageGate.passed.v1")
        UserDefaults.standard.removeObject(forKey: "ageGate.blocked.v1")
        super.tearDown()
    }

    /// Every row inserted into diagnostics_events so far.
    private func sentRows() -> [[String: Any]] {
        requests(to: "/rest/v1/diagnostics_events", method: "POST").flatMap { req -> [[String: Any]] in
            if let many = req.bodyJSON as? [[String: Any]] { return many }
            if let one = req.bodyJSON as? [String: Any] { return [one] }
            return []
        }
    }

    /// Wait until rows matching `done` have gone up (the send is async).
    private func waitForRows(timeout: TimeInterval = 10, until done: ([[String: Any]]) -> Bool) async -> [[String: Any]] {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            let rows = sentRows()
            if done(rows) { return rows }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return sentRows()
    }

    /// A row is anonymous: the install id, nothing that names the account.
    private func assertAnonymous(_ row: [String: Any], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(row["install_id"] as? String, diagnostics.installIdForTesting, "keyed by the install id", file: file, line: line)
        XCTAssertNotEqual(diagnostics.installIdForTesting.lowercased(), TestHarness.meId.lowercased(), file: file, line: line)
        for key in ["user_id", "account_id", "profile_id", "owner_id", "email", "name_of_user"] {
            XCTAssertNil(row[key], "the row carries \(key)", file: file, line: line)
        }
        let text = String(decoding: try! JSONSerialization.data(withJSONObject: row), as: UTF8.self).lowercased()
        XCTAssertFalse(text.contains(TestHarness.meId.lowercased()), "the account id is in the row: \(text)", file: file, line: line)
        XCTAssertFalse(text.contains(TestHarness.meEmail.lowercased()), "the account email is in the row", file: file, line: line)
    }

    // MARK: REQ-037

    func testFunnelEventsAreAnonymous() async throws {
        // Before any account exists: the age check (through the real gate).
        diagnostics.setSignedIn(false)
        diagnostics.record(.ageCheckShown)
        AgeGate.submit(birthDate: Calendar.current.date(from: DateComponents(year: 1990, month: 5, day: 4))!)
        XCTAssertTrue(sentRows().isEmpty, "nothing goes up before a session exists")

        // Signing in flushes what waited, and records the sign-in.
        signIn()
        diagnostics.setSignedIn(true)
        diagnostics.record(.signedIn)

        // Each cold-start step and the conversational door.
        let doorSteps: [FunnelStep] = [
            .coldStartOpened, .coldStartDirectionsChosen, .coldStartBoardFilled,
            .coldStartCapstone, .coldStartCalibrated, .coldStartCommitted,
            .seasonSetupOpened, .seasonSetupCommitted,
        ]
        for step in doorSteps { diagnostics.record(step) }

        // The first task completed, through the real Store.
        let store = Store()
        store.tasks = Store.seedTasks()
        let task = try XCTUnwrap(store.tasks.first)
        if store.hasLogEntryToday(forTaskId: task.id) { store.logEntries.removeAll { $0.taskId == task.id } }
        store.completeTask(task)

        // A step reached twice counts once.
        diagnostics.record(.coldStartOpened)

        let expected: Set<String> = Set(
            ([.ageCheckShown, .ageCheckPassed, .signedIn, .firstTaskCompleted] + doorSteps).map(\.rawValue)
        )
        let rows = await waitForRows { rows in
            expected.isSubset(of: Set(rows.compactMap { $0["name"] as? String }))
        }
        let names = rows.compactMap { $0["name"] as? String }
        XCTAssertEqual(Set(names), expected, "every funnel step is queued")
        XCTAssertEqual(names.count, Set(names).count, "a step is counted once per install: \(names)")
        for row in rows {
            XCTAssertEqual(row["kind"] as? String, "funnel")
            assertAnonymous(row)
        }
    }

    // MARK: REQ-320

    /// A diagnostic payload as MetricKit renders it (`jsonRepresentation()`):
    /// one crash and one hang from the previous run.
    private let metricKitPayload = """
    {
      "timeStampBegin" : "2026-12-20 00:00:00 +0000",
      "timeStampEnd" : "2026-12-20 23:59:00 +0000",
      "crashDiagnostics" : [
        {
          "version" : "1.0.0",
          "callStackTree" : {
            "callStackPerThread" : true,
            "callStacks" : [
              {
                "threadAttributed" : true,
                "callStackRootFrames" : [
                  { "binaryUUID" : "70B89F27-1634-3580-A695-57CDB41D7743", "offsetIntoBinaryTextSegment" : 123,
                    "sampleCount" : 1, "binaryName" : "FrisFocus", "address" : 74565 }
                ]
              }
            ]
          },
          "diagnosticMetaData" : {
            "appBuildVersion" : "41", "appVersion" : "1.0", "regionFormat" : "US",
            "exceptionType" : 1, "exceptionCode" : 0, "signal" : 11,
            "osVersion" : "iPhone OS 18.2 (22C152)", "deviceType" : "iPhone17,1",
            "platformArchitecture" : "arm64",
            "terminationReason" : "Namespace SIGNAL, Code 0xb",
            "virtualMemoryRegionInfo" : "0 is not in any region."
          }
        }
      ],
      "hangDiagnostics" : [
        {
          "version" : "1.0.0",
          "callStackTree" : {
            "callStackPerThread" : true,
            "callStacks" : [
              { "threadAttributed" : true,
                "callStackRootFrames" : [ { "binaryName" : "FrisFocus", "address" : 74600, "sampleCount" : 20 } ] }
            ]
          },
          "diagnosticMetaData" : {
            "appBuildVersion" : "41", "appVersion" : "1.0", "hangDuration" : "4 sec",
            "osVersion" : "iPhone OS 18.2 (22C152)", "deviceType" : "iPhone17,1"
          }
        }
      ]
    }
    """

    func testMetricKitPayloadQueuedAnonymously() async throws {
        signIn()
        diagnostics.setSignedIn(true)

        // Delivered the way the MetricKit subscriber hands every payload on.
        diagnostics.ingest(payloadJSON: Data(metricKitPayload.utf8))

        let rows = await waitForRows { rows in
            Set(rows.compactMap { $0["kind"] as? String }).isSuperset(of: ["crash", "hang"])
        }
        let crash = try XCTUnwrap(rows.first { $0["kind"] as? String == "crash" }, "no crash row in \(rows)")
        let hang = try XCTUnwrap(rows.first { $0["kind"] as? String == "hang" }, "no hang row in \(rows)")
        XCTAssertEqual(rows.count, 2, "one row per report")

        XCTAssertEqual(crash["name"] as? String, "Namespace SIGNAL, Code 0xb")
        let crashDetail = try XCTUnwrap(crash["detail"] as? [String: Any])
        XCTAssertEqual(crashDetail["signal"] as? String, "11")
        XCTAssertEqual(crashDetail["exception_type"] as? String, "1")
        XCTAssertTrue((crashDetail["frames"] as? String ?? "").contains("FrisFocus"), "the top frames travel")
        XCTAssertTrue((crash["occurred_at"] as? String ?? "").hasPrefix("2026-12-20"), "stamped with the report's day")

        let hangDetail = try XCTUnwrap(hang["detail"] as? [String: Any])
        XCTAssertEqual(hangDetail["hang_duration"] as? String, "4 sec")

        for row in rows { assertAnonymous(row) }
    }

    /// Signed out, a report waits on the phone and goes up, still
    /// anonymous, once a session exists.
    func testMetricKitPayloadWaitsForSession() async throws {
        diagnostics.setSignedIn(false)
        diagnostics.ingest(payloadJSON: Data(metricKitPayload.utf8))
        try? await Task.sleep(for: .milliseconds(500))
        XCTAssertTrue(sentRows().isEmpty)

        signIn()
        diagnostics.setSignedIn(true)
        let rows = await waitForRows { $0.count >= 2 }
        XCTAssertEqual(Set(rows.compactMap { $0["kind"] as? String }), ["crash", "hang"])
        for row in rows { assertAnonymous(row) }
    }
}
