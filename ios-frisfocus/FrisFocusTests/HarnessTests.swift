//
//  HarnessTests.swift
//  FrisFocusTests
//
//  REQ-374: the stub-backend switch exists only in DEBUG builds, and
//  under the harness every request is answered in-process.
//

import XCTest
import Supabase
@testable import FrisFocus

final class HarnessTests: XCTestCase {

    /// Repo paths, read from the host filesystem (the simulator can see it).
    private var appSources: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()      // FrisFocusTests
            .deletingLastPathComponent()      // ios-frisfocus
            .appendingPathComponent("FrisFocus")
    }

    private var pbxproj: URL {
        appSources.deletingLastPathComponent().appendingPathComponent("FrisFocus.xcodeproj/project.pbxproj")
    }

    func testStubDisabledInRelease() throws {
        // 1. The Release configuration does not define DEBUG.
        let project = try String(contentsOf: pbxproj, encoding: .utf8)
        let configs = project.components(separatedBy: "isa = XCBuildConfiguration;").dropFirst()
        let release = configs.filter { $0.contains("name = Release;") }
        XCTAssertFalse(release.isEmpty, "no Release build configurations found")
        for block in release {
            for line in block.split(separator: "\n") where line.contains("SWIFT_ACTIVE_COMPILATION_CONDITIONS")
                || line.contains("OTHER_SWIFT_FLAGS") || line.contains("GCC_PREPROCESSOR_DEFINITIONS") {
                XCTAssertFalse(line.contains("DEBUG"), "Release defines DEBUG: \(line)")
            }
        }

        // 2. Every harness file is wholly inside #if DEBUG … #endif.
        let harnessDir = appSources.appendingPathComponent("Harness")
        let harnessFiles = try FileManager.default.contentsOfDirectory(at: harnessDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(harnessFiles.isEmpty)
        for file in harnessFiles {
            let code = try String(contentsOf: file, encoding: .utf8)
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !$0.hasPrefix("//") }
            XCTAssertEqual(code.first, "#if DEBUG", "\(file.lastPathComponent) must open with #if DEBUG")
            XCTAssertEqual(code.last, "#endif", "\(file.lastPathComponent) must close with #endif")
        }

        // 3. Outside Harness/, every mention of the harness sits inside an #if DEBUG block.
        let names = ["TestHarness", "StubBackend", "StubURLProtocol", "HarnessScenarios", "HarnessFixtures"]
        let enumerator = FileManager.default.enumerator(at: appSources, includingPropertiesForKeys: nil)!
        var checked = 0
        for case let file as URL in enumerator where file.pathExtension == "swift" && !file.path.contains("/Harness/") {
            let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false)
            var depth: [Bool] = []   // stack: is this #if block DEBUG-only?
            for (n, raw) in lines.enumerated() {
                let line = raw.trimmingCharacters(in: .whitespaces)
                if line.hasPrefix("#if ") { depth.append(line == "#if DEBUG") }
                else if line.hasPrefix("#else") || line.hasPrefix("#elseif") { if !depth.isEmpty { depth[depth.count - 1] = false } }
                else if line.hasPrefix("#endif") { _ = depth.popLast() }
                else if !line.hasPrefix("//"), names.contains(where: { line.contains($0) }) {
                    checked += 1
                    XCTAssertTrue(depth.contains(true), "\(file.lastPathComponent):\(n + 1) uses the harness outside #if DEBUG")
                }
            }
        }
        XCTAssertGreaterThan(checked, 0, "expected the app to reference the harness behind #if DEBUG")

        // 4. In this (DEBUG, unit-test) build the harness is on and routes the
        //    Supabase client to the in-process stub.
        XCTAssertTrue(TestHarness.isActive)
        XCTAssertEqual(AppEnv.supabaseURL, StubBackend.supabaseURL)
    }

    /// A Supabase query is answered by the stub, with PostgREST filters applied.
    func testSupabaseQueriesHitTheStub() async throws {
        let backend = StubBackend.shared
        backend.setRows("profiles", [
            ["id": "a", "name": "Ana", "username": "ana"],
            ["id": "b", "name": "Ben", "username": "ben"],
        ])
        struct P: Decodable { let id: String; let name: String }
        let rows: [P] = try await supabase.from("profiles").select("id, name").in("id", values: ["b"]).execute().value
        XCTAssertEqual(rows.map(\.name), ["Ben"])
        XCTAssertTrue(backend.requests.contains { $0.path == "/rest/v1/profiles" })
    }
}
