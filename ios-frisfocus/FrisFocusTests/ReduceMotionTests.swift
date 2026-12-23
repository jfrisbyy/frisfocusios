import SwiftUI
import XCTest
@testable import FrisFocus

final class ReduceMotionTests: XCTestCase {
    func testAnimationsRespectReduceMotion() throws {
        // Transitions: big movement becomes a fade only when Reduce Motion is on.
        XCTAssertEqual(MotionPolicy.transitionStyle(reduceMotion: true), .crossFade)
        XCTAssertEqual(MotionPolicy.transitionStyle(reduceMotion: false), .designed)
        // The transition itself is the plain fade only when reduced.
        let slide = AnyTransition.move(edge: .bottom).combined(with: .scale)
        let reduced = String(describing: MotionPolicy.transition(slide, reduceMotion: true))
        XCTAssertEqual(reduced, String(describing: AnyTransition.opacity))
        XCTAssertNotEqual(reduced, String(describing: MotionPolicy.transition(slide, reduceMotion: false)))

        // One-shot animations: a short cross-fade ease replaces springs/slides;
        // no animation stays no animation; normal motion is untouched.
        let spring = Animation.spring(response: 0.5, dampingFraction: 0.7)
        XCTAssertEqual(MotionPolicy.animation(spring, reduceMotion: false), spring)
        XCTAssertEqual(
            MotionPolicy.animation(spring, reduceMotion: true),
            .easeInOut(duration: MotionPolicy.crossFadeDuration)
        )
        XCTAssertNil(MotionPolicy.animation(nil, reduceMotion: true))
        XCTAssertNil(MotionPolicy.animation(nil, reduceMotion: false))

        // Endless loops (sun halo, rays, clouds, stars, golden pulse, typing
        // dots) do not run at all under Reduce Motion.
        let loop = Animation.easeInOut(duration: 3).repeatForever(autoreverses: true)
        XCTAssertNil(MotionPolicy.repeating(loop, reduceMotion: true))
        XCTAssertNotNil(MotionPolicy.repeating(loop, reduceMotion: false))
        XCTAssertFalse(MotionPolicy.runsAmbientLoops(reduceMotion: true))
        XCTAssertTrue(MotionPolicy.runsAmbientLoops(reduceMotion: false))
        XCTAssertFalse(MotionPolicy.glidesSunAndSky(reduceMotion: true))
        XCTAssertTrue(MotionPolicy.glidesSunAndSky(reduceMotion: false))
        XCTAssertFalse(MotionPolicy.movesShareOverlays(reduceMotion: true))
        XCTAssertTrue(MotionPolicy.movesShareOverlays(reduceMotion: false))
    }

    /// The decision functions only help if every screen uses them. Scan the
    /// real view sources: no bare `.transition(`, and every endless animation
    /// lives in a file that consults Reduce Motion.
    func testNoViewBypassesReduceMotion() throws {
        let views = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("FrisFocus/Views")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: views, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThan(files.count, 50, "found the view sources")
        var bareTransitions: [String] = [], unguardedLoops: [String] = []
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            let name = file.lastPathComponent
            for (i, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let l = String(line)
                if l.contains(".transition(") && !l.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
                    bareTransitions.append("\(name):\(i + 1)")
                }
            }
            if text.contains("repeatForever"),
               !text.contains("reduceMotion"), !text.contains("motionRepeating") {
                unguardedLoops.append(name)
            }
        }
        XCTAssertEqual(bareTransitions, [], "use .motionTransition so Reduce Motion cross-fades")
        XCTAssertEqual(unguardedLoops, [], "endless animations must honour Reduce Motion")
    }
}
