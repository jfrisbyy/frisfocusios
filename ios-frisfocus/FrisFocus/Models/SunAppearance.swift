//
//  SunAppearance.swift
//  FrisFocus
//
//  How big and bright the sun is drawn. Depends only on the day's score
//  against its goal, never on the clock (the clock moves the sun along
//  its arc; see SunSky):
//
//    • 0 points: a small, muted disc (35 % size, body at 42 %, no glow).
//    • toward goal: grows linearly with score ÷ goal.
//    • at goal: full size, full glow.
//    • past goal: stays full size; the core whitens with the overshoot
//      (fully white at twice the goal).
//

import Foundation

nonisolated struct SunAppearance: Equatable {
    /// score ÷ goal, clamped to 0…1.
    let progress: Double
    /// Disc size relative to full (0.35…1).
    let scale: Double
    /// Opacity of the warm body (0.42…1). Never zero: a quiet sun always reads.
    let bodyOpacity: Double
    /// Halo, bleed and rays (0…1).
    let glow: Double
    /// How far the core is mixed toward white (0…1); above zero only past goal.
    let whiteMix: Double

    static let minimumScale = 0.35
    static let minimumBodyOpacity = 0.42

    init(score: Int, goal: Int) {
        let ratio = Double(score) / max(1.0, Double(goal))
        let p = max(0.0, min(1.0, ratio))
        progress = p
        scale = Self.minimumScale + p * (1 - Self.minimumScale)
        bodyOpacity = Self.minimumBodyOpacity + p * (1 - Self.minimumBodyOpacity)
        glow = p
        whiteMix = max(0.0, min(1.0, ratio - 1.0))
    }

    /// Small and muted: nothing earned yet.
    var isMutedDisc: Bool { progress == 0 }
    /// Full size: the goal is reached.
    var isFullSize: Bool { scale >= 1 }
    /// The core has started to whiten: past goal.
    var hasWhiteCore: Bool { whiteMix > 0 }
}
