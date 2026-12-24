//
//  RetireTests.swift
//  FrisFocusTests
//
//  Dead code the vision retires stays gone (VISION §32, REQ-301).
//

import XCTest

final class RetireTests: XCTestCase {

    private var appSources: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()      // FrisFocusTests
            .deletingLastPathComponent()      // ios-frisfocus
            .appendingPathComponent("FrisFocus")
    }

    private func swiftSources() throws -> [(URL, String)] {
        let walker = try XCTUnwrap(FileManager.default.enumerator(at: appSources, includingPropertiesForKeys: nil))
        return try walker.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
            .map { ($0, try String(contentsOf: $0, encoding: .utf8)) }
    }

    /// SampleData.swift (the old "loose end" sample models and a "2d late"
    /// comment) is gone, and so are the types it declared.
    func testSampleDataRetired() throws {
        XCTAssertFalse(FileManager.default.fileExists(atPath: appSources.appendingPathComponent("Models/SampleData.swift").path),
                       "SampleData.swift is retired")
        let retiredTypes = ["SampleData", "OneShotItem", "NoteEntry", "TodayTask", "FolderTag", "TaskCategory", "TaskTier"]
        var checked = 0
        for (url, code) in try swiftSources() {
            checked += 1
            for name in retiredTypes {
                let declaration = try NSRegularExpression(pattern: "\\b(struct|enum|class|typealias)\\s+\(name)\\b")
                XCTAssertNil(declaration.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)),
                             "\(url.lastPathComponent) declares retired type \(name)")
            }
            XCTAssertFalse(code.contains("2d late"), "\(url.lastPathComponent) still carries the '2d late' sample copy")
        }
        XCTAssertGreaterThan(checked, 100, "expected to scan the app's sources")
    }
}
