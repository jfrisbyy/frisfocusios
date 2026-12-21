//
//  ForwardSentence.swift
//  FrisFocus
//
//  The italic line under the score. It reads the day's score against
//  its goal and how far the day has come, and always says something
//  calm. Witness, not judge: it never pressures, and never says late,
//  behind, failed or missed. The whole vocabulary:
//
//    Early, before goal:   "a fresh morning · 42 to a productive day"
//    Before goal:          "28 to a productive day"
//    Evening, before goal: "the day's not over · 3 to a productive day"
//    Below zero:           "the day's not over"
//    At goal:              "productive day locked in"
//    Past goal:            "6 over goal, no need to push"
//

import Foundation

nonisolated enum ForwardSentence {
    /// Returns the line that fits this moment of the day.
    ///
    /// - Parameter dayProgress: 0 at sunrise, 1 at sunset (clamped).
    static func sentence(
        score: Int,
        goal: Int,
        dayProgress: Double
    ) -> String {
        let goal = max(0, goal)
        if score < 0 {
            return "the day's not over"
        }
        if score >= goal {
            return score == goal
                ? "productive day locked in"
                : "\(score - goal) over goal, no need to push"
        }
        let remaining = goal - score
        if dayProgress >= 0.80 {
            return "the day's not over · \(remaining) to a productive day"
        }
        if dayProgress < 0.20 {
            return "a fresh morning · \(remaining) to a productive day"
        }
        return "\(remaining) to a productive day"
    }
}
