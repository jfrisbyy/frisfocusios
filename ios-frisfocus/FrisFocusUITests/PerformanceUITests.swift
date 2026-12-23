//
//  PerformanceUITests.swift
//  FrisFocusUITests
//
//  VISION §30: Home to Friends and opening a profile each settle within
//  500 ms, on an account with 50 friends and 10 circles (`qualityBusy`,
//  Harness/Scenarios+Quality.swift).
//
//  How it is measured: the app times each move itself (PerfSignpost, also an
//  os_signpost interval, category "quality"), from the tap that starts it to
//  the moment the destination is on screen and its transition has finished.
//  The test drives six moves on one launch, drops the first (a warm-up that
//  pays one-time costs such as font and image caches), and reads the other
//  five from the invisible "harness.perf" element; the median is the figure
//  that must be within 500 ms. The app's own clock is used because an
//  XCUITest stopwatch around taps and queries mostly measures the test
//  runner's idle waits (2 to 3 s on this Mac under load), not the app.
//

import XCTest

final class PerformanceUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    static let runs = 5
    static let budget: Double = 0.5

    private func launch() -> XCUIApplication {
        let app = XCUIApplication.harness("qualityBusy")
        app.launch()
        app.buttons["nav.profile"].firstMatch.waitToAppear(30)
        return app
    }

    private func median(_ xs: [Double]) -> Double { xs.sorted()[xs.count / 2] }

    /// Runs `move` six times (the first is a warm-up) and returns the app's
    /// own timing of the last five, in milliseconds.
    private func timeRuns(_ app: XCUIApplication, name: String, prepare: () -> Void, move: () -> Void, leave: () -> Void) -> [Double] {
        for _ in 0...Self.runs {
            prepare()
            move()
            leave()
        }
        let probe = app.descendants(matching: .any)["harness.perf"]
        XCTAssertTrue(probe.waitForExistence(timeout: 10), "the perf probe is on Home")
        // The probe refreshes twice a second; wait until all six moves are in.
        let deadline = Date().addingTimeInterval(10)
        var all: [Double] = []
        repeat {
            let json = (probe.value as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: [Double]]
            all = json?[name] ?? []
            if all.count > Self.runs { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        } while Date() < deadline
        XCTAssertGreaterThan(all.count, Self.runs, "the app timed every move: \(all)")
        let json = (probe.value as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: [Double]]
        let line = "PERF \(name) built(ms)=\(json?[name + ".built"] ?? []) settled(ms)=\(all)"
        print(line)
        // Kept next to the evidence so a run can be read without the result bundle.
        let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".gaps/evidence/perf-\(name).txt")
        try? line.write(to: out, atomically: true, encoding: .utf8)
        return Array(all.suffix(Self.runs))
    }

    /// Home → Friends: from the open profile quick card, the Friends tile
    /// until the Friends page shows its first friend.
    @MainActor
    func testHomeToFriendsUnder500ms() throws {
        let app = launch()
        let times = timeRuns(app, name: "homeToFriends", prepare: {
            app.buttons["nav.profile"].firstMatch.waitToAppear(15).tap()
            app.buttons["quickcard.tile.friends"].waitToAppear(10)
        }, move: {
            app.buttons["quickcard.tile.friends"].tap()
            XCTAssertTrue(app.staticTexts["Friend 01"].waitForExistence(timeout: 10), "Friends shows the first friend")
        }, leave: {
            app.navigationBars.buttons.element(boundBy: 0).tap()
            app.buttons["nav.profile"].firstMatch.waitToAppear(10)
            if app.buttons["quickcard.tile.friends"].exists { app.buttons["nav.profile"].firstMatch.tap() }
        })
        let m = median(times)
        print("PERF Home→Friends runs=\(times.map { String(format: "%.0f", $0) }) median=\(Int(m)) ms")
        XCTAssertLessThanOrEqual(m, Self.budget * 1000, "median \(Int(m)) ms over \(times)")
    }

    /// Opening my profile: from the profile quick card until the page shows.
    @MainActor
    func testOpenProfileUnder500ms() throws {
        let app = launch()
        let times = timeRuns(app, name: "openProfile", prepare: {
            app.buttons["nav.profile"].firstMatch.waitToAppear(15).tap()
            app.buttons["quickcard.tile.myProfile"].waitToAppear(10)
        }, move: {
            app.buttons["quickcard.tile.myProfile"].tap()
            XCTAssertTrue(app.buttons["Close your profile"].waitForExistence(timeout: 10), "the profile page is up")
        }, leave: {
            app.buttons["Close your profile"].tap()
            app.buttons["nav.profile"].firstMatch.waitToAppear(10)
        })
        let m = median(times)
        print("PERF OpenProfile runs=\(times.map { String(format: "%.0f", $0) }) median=\(Int(m)) ms")
        XCTAssertLessThanOrEqual(m, Self.budget * 1000, "median \(Int(m)) ms over \(times)")
    }
}
