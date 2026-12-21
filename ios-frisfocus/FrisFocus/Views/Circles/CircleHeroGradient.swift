//
//  CircleHeroGradient.swift
//  FrisFocus
//
//  Shared circle visuals and date helpers used by the circle room and
//  the story player.
//

import SwiftUI

/// The type-tinted night-sky gradient shared by every circle detail
/// surface, so every body can
/// paint matching backgrounds without duplicating colour values.
struct CircleHeroGradient: View {
    let type: CircleType

    var body: some View {
        LinearGradient(
            colors: Self.colors(for: type),
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static func colors(for type: CircleType) -> [Color] {
        type.heroColors
    }
}

// MARK: - Helpers

enum CircleDateHelpers {
    /// Days remaining between today and a time-boxed circle's end
    /// date, clamped at zero so a just-expired circle reads as
    /// `0 DAYS LEFT` rather than going negative.
    static func daysLeft(until endDate: Date, from now: Date = Date()) -> Int {
        let cal = Calendar.current
        let startOfToday = cal.startOfDay(for: now)
        let startOfEnd = cal.startOfDay(for: endDate)
        let comps = cal.dateComponents([.day], from: startOfToday, to: startOfEnd)
        return max(0, comps.day ?? 0)
    }
}
