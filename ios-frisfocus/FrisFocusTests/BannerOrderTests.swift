//
//  BannerOrderTests.swift
//  FrisFocusTests
//
//  REQ-053: Home's top banners stack in the VISION §4 priority order,
//  whatever order their conditions became true in.
//

import XCTest
@testable import FrisFocus

final class BannerOrderTests: XCTestCase {

    func testBannerPriority() {
        let expected: [HomeBanner] = [
            .sessionExpired, .pastDay, .coldStartCoach, .friendRequest, .activityGlance,
            .upcomingEvent, .goldenHour, .awardToasts, .undo, .seasonInvitation,
        ]
        // Every banner is accounted for.
        XCTAssertEqual(Set(HomeBanner.allCases), Set(expected))

        // All at once, arriving in any order: one stack, top to bottom.
        XCTAssertEqual(HomeBanner.ordered(expected.reversed()), expected)
        var rng = SeededGenerator(seed: 53)
        for _ in 0..<20 {
            XCTAssertEqual(HomeBanner.ordered(expected.shuffled(using: &rng)), expected)
        }

        // A few at once keep the same relative order, with no gaps or repeats.
        XCTAssertEqual(HomeBanner.ordered([.seasonInvitation, .friendRequest, .sessionExpired]),
                       [.sessionExpired, .friendRequest, .seasonInvitation])
        XCTAssertEqual(HomeBanner.ordered([.undo, .goldenHour, .activityGlance, .pastDay]),
                       [.pastDay, .activityGlance, .goldenHour, .undo])
        XCTAssertEqual(HomeBanner.ordered([.awardToasts, .upcomingEvent, .coldStartCoach, .awardToasts]),
                       [.coldStartCoach, .upcomingEvent, .awardToasts])
        XCTAssertEqual(HomeBanner.ordered([]), [])
    }
}

/// Deterministic shuffles, so a failure reproduces.
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
