//
//  ForwardSentenceTests.swift
//  FrisFocusTests
//
//  REQ-062: the line under the score never pressures.
//

import XCTest
@testable import FrisFocus

final class ForwardSentenceTests: XCTestCase {

    /// The calm templates, and nothing else.
    private let templates: [NSRegularExpression] = [
        "^\\d+ to a productive day$",
        "^a fresh morning · \\d+ to a productive day$",
        "^the day's not over · \\d+ to a productive day$",
        "^the day's not over$",
        "^productive day locked in$",
        "^\\d+ over goal, no need to push$",
    ].map { try! NSRegularExpression(pattern: $0) }

    private let pressureWords = [
        "late", "behind", "fail", "miss", "hurry", "only", "still", "should", "must",
        "need to", "lost", "short", "!", "deadline", "running out",
    ]

    private func isTemplate(_ s: String) -> Bool {
        templates.contains { $0.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
    }

    func testAlwaysCalm() {
        var seen = Set<String>()
        let goals = [0, 1, 10, 50, 120, 350]
        let progresses = stride(from: -0.2, through: 1.2, by: 0.05).map { $0 }
        for goal in goals {
            for score in [-40, -1, 0, 1, goal / 2, goal - 1, goal, goal + 1, goal * 2, goal + 500] {
                for p in progresses {
                    let s = ForwardSentence.sentence(score: score, goal: goal, dayProgress: p)
                    XCTAssertTrue(isTemplate(s), "\"\(s)\" (score \(score), goal \(goal), progress \(p)) is not a calm template")
                    let lower = s.lowercased()
                    for word in pressureWords where word != "need to" {
                        XCTAssertFalse(lower.contains(word), "\"\(s)\" contains \"\(word)\"")
                    }
                    // "no need to push" is the one sanctioned use of "need to".
                    XCTAssertFalse(lower.replacingOccurrences(of: "no need to push", with: "").contains("need to"), s)
                    XCTAssertFalse(s.contains("-"), "never a negative count: \(s)")
                    seen.insert(s.replacingOccurrences(of: "\\d+", with: "N", options: .regularExpression))
                }
            }
        }

        // The right words for the right moment.
        XCTAssertEqual(ForwardSentence.sentence(score: 22, goal: 50, dayProgress: 0.5), "28 to a productive day")
        XCTAssertEqual(ForwardSentence.sentence(score: 0, goal: 50, dayProgress: 0.05), "a fresh morning · 50 to a productive day")
        XCTAssertEqual(ForwardSentence.sentence(score: 47, goal: 50, dayProgress: 0.95), "the day's not over · 3 to a productive day")
        XCTAssertEqual(ForwardSentence.sentence(score: 50, goal: 50, dayProgress: 0.95), "productive day locked in")
        XCTAssertEqual(ForwardSentence.sentence(score: 56, goal: 50, dayProgress: 0.3), "6 over goal, no need to push")
        XCTAssertEqual(ForwardSentence.sentence(score: -5, goal: 50, dayProgress: 0.99), "the day's not over")
        XCTAssertEqual(seen.count, 6, "every template is reachable: \(seen.sorted())")

        // The Store's own copy (Today's Read, my-day card) speaks the same language.
        let store = Store()
        store.currentSeason = Store.seedSeason()
        for points in [-3, 0, 20, 50, 70] {
            store.logEntries = [LogEntry(date: Date(), pointsEarned: points)]
            XCTAssertTrue(isTemplate(store.forwardSentence), store.forwardSentence)
        }
    }
}
