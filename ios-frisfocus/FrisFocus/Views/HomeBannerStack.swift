//
//  HomeBannerStack.swift
//  FrisFocus
//
//  The top-of-Home banners and the one order they stack in (VISION §4).
//  When several conditions hold at once, Home lays them out top to bottom
//  in exactly this order; HomeView renders through `ordered(_:)`, so the
//  order lives here and nowhere else.
//

import Foundation

enum HomeBanner: Int, CaseIterable, Comparable, Identifiable {
    /// A rejected session: the way back in.
    case sessionExpired
    /// The time machine: Home is showing a past day.
    case pastDay
    /// First-check coaching after the cold-start board lands.
    case coldStartCoach
    /// A friend request arrived, or one was accepted.
    case friendRequest
    /// "N new for you" → Recent activity.
    case activityGlance
    /// The next circle event you're in on.
    case upcomingEvent
    /// The Golden Hour orb.
    case goldenHour
    /// Booster / habit-train award toasts.
    case awardToasts
    /// "Undone — …" after a shake.
    case undo
    /// The invitation into the deeper season conversation.
    case seasonInvitation

    var id: Int { rawValue }

    static func < (a: HomeBanner, b: HomeBanner) -> Bool { a.rawValue < b.rawValue }

    /// The banners whose conditions hold, top to bottom.
    static func ordered(_ active: some Sequence<HomeBanner>) -> [HomeBanner] {
        Array(Set(active)).sorted()
    }
}
