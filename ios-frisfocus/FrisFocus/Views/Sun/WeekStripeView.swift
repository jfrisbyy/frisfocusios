//
//  WeekStripeView.swift
//  FrisFocus
//
//  7-segment week stripe. Days are passed in as opacities (top-right
//  corner of the Sun zone). Right-aligned, 60pt wide × 3pt tall.
//

import SwiftUI

/// How each segment of the stripe is drawn: past days rise from a faint
/// floor to full as they near the day's goal, today always reads as in
/// progress, and days that haven't happened yet stay neutral.
enum WeekStripe {
    static let floor = 0.15
    static let top = 0.9
    static let today = 0.9
    /// A day that hasn't happened yet: quieter than any past day.
    static let neutral = 0.08

    /// `scores` is one entry per segment; `todayIndex` marks which one is
    /// today (everything after it is still to come).
    static func opacities(scores: [Int], goal: Int, todayIndex: Int) -> [Double] {
        let goal = Double(max(1, goal))
        return scores.enumerated().map { index, score in
            if index > todayIndex { return neutral }
            if index == todayIndex { return today }
            let progress = min(max(Double(score) / goal, 0), 1)
            return floor + progress * (top - floor)
        }
    }
}

struct WeekStripeView: View {
    /// Opacity for each of the 7 days (left = Monday). Hardcoded by caller.
    let dayOpacities: [Double]

    private let totalWidth: CGFloat = 60
    private let height: CGFloat = 3
    private let gap: CGFloat = 2

    var body: some View {
        let segmentWidth = (totalWidth - gap * CGFloat(dayOpacities.count - 1)) / CGFloat(dayOpacities.count)

        HStack(spacing: gap) {
            ForEach(Array(dayOpacities.enumerated()), id: \.offset) { _, opacity in
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(Theme.textCream.opacity(opacity))
                    .frame(width: segmentWidth, height: height)
            }
        }
        .frame(width: totalWidth, alignment: .trailing)
    }
}

#Preview {
    ZStack {
        Theme.skyDeep.ignoresSafeArea()
        WeekStripeView(dayOpacities: [0.9, 0.65, 0.8, 0.9, 0.15, 0.15, 0.15])
    }
}
