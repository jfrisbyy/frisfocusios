//
//  SunModelTests.swift
//  FrisFocusTests
//
//  REQ-059: the sun's size and glow track score ÷ daily goal, not time.
//

import XCTest
@testable import FrisFocus

final class SunModelTests: XCTestCase {

    func testSunScaleByRatio() {
        let goal = 50
        let zero = SunAppearance(score: 0, goal: goal)
        let half = SunAppearance(score: 25, goal: goal)
        let atGoal = SunAppearance(score: 50, goal: goal)
        let past = SunAppearance(score: 75, goal: goal)

        // 0: a small muted disc, still visible, no glow.
        XCTAssertTrue(zero.isMutedDisc)
        XCTAssertEqual(zero.scale, 0.35, accuracy: 0.0001)
        XCTAssertEqual(zero.glow, 0, accuracy: 0.0001)
        XCTAssertEqual(zero.bodyOpacity, 0.42, accuracy: 0.0001)
        XCTAssertGreaterThan(zero.bodyOpacity, 0, "a quiet sun always reads on the horizon")
        XCTAssertFalse(zero.hasWhiteCore)

        // Half goal: growing, part-way, glowing part-way.
        XCTAssertFalse(half.isMutedDisc)
        XCTAssertFalse(half.isFullSize)
        XCTAssertEqual(half.scale, 0.675, accuracy: 0.0001)
        XCTAssertEqual(half.glow, 0.5, accuracy: 0.0001)
        XCTAssertGreaterThan(half.scale, zero.scale)
        XCTAssertGreaterThan(half.bodyOpacity, zero.bodyOpacity)
        XCTAssertFalse(half.hasWhiteCore)

        // Growth is monotonic on the way to goal.
        var last = zero.scale
        for s in stride(from: 5, through: 50, by: 5) {
            let a = SunAppearance(score: s, goal: goal)
            XCTAssertGreaterThan(a.scale, last, "score \(s)")
            last = a.scale
        }

        // Goal: full size, full glow, core not yet white.
        XCTAssertTrue(atGoal.isFullSize)
        XCTAssertEqual(atGoal.scale, 1, accuracy: 0.0001)
        XCTAssertEqual(atGoal.glow, 1, accuracy: 0.0001)
        XCTAssertEqual(atGoal.bodyOpacity, 1, accuracy: 0.0001)
        XCTAssertFalse(atGoal.hasWhiteCore)

        // Past goal: same size, a whitening core.
        XCTAssertEqual(past.scale, 1, accuracy: 0.0001, "the sun never grows past full size")
        XCTAssertTrue(past.hasWhiteCore)
        XCTAssertEqual(past.whiteMix, 0.5, accuracy: 0.0001)
        XCTAssertEqual(SunAppearance(score: 200, goal: goal).whiteMix, 1, accuracy: 0.0001)

        // The ratio is what matters, not the raw number.
        XCTAssertEqual(SunAppearance(score: 10, goal: 20), SunAppearance(score: 50, goal: 100))
        // A day in the red reads as a quiet disc, not a vanished sun.
        XCTAssertEqual(SunAppearance(score: -8, goal: goal), zero)
        // A zero goal doesn't divide by zero.
        XCTAssertTrue(SunAppearance(score: 3, goal: 0).isFullSize)
    }
}
