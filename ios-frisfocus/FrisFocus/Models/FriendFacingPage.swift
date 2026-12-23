//
//  FriendFacingPage.swift
//  FrisFocus
//
//  What a friend at a given tier sees of my page — one projection, so
//  the "See your page as friends do" preview and every friend-facing
//  surface show the same thing (VISION §14):
//
//   • Quiet — the season and the mood line. Nothing about the day.
//   • Open  — progress and rhythm, days as area summaries. No task names.
//   • Full  — the real day: routines and tasks by name. Unfinished items
//             only when the off-by-default sub-switch is on.
//
//  Never shared at any tier: points (today's score, task and penalty
//  values), behaviors to reduce, penalty limits, private focus
//  attachments, and Cadence points unless the person opted in. None of
//  those has a field here, so no tier can carry them.
//

import Foundation

struct FriendFacingPage: Equatable, Encodable {
    /// An area of the day, as a count: what Open shows instead of names.
    struct Area: Equatable, Encodable {
        let area: String
        let done: Int
        let total: Int
    }

    /// One named item of the day (Full only).
    struct Item: Equatable, Encodable {
        let title: String
        let isDone: Bool
        let area: String
    }

    /// One Cadence routine (Full only). `points` only with the opt-in.
    struct Routine: Equatable, Encodable {
        let title: String
        let isComplete: Bool
        let points: Int?
    }

    let tier: VisibilityTier

    // Every tier.
    let seasonName: String?
    let seasonDay: Int?
    let moodLine: String?

    // Open and Full.
    let intention: String?
    let daysShownUp: Int?
    /// 0…1. Open: recent momentum. Full: share of today's items done.
    let progress: Double?
    /// The last days' shape, each 0…1 of the day's target.
    let rhythm: [Double]
    let areas: [Area]
    let milestones: [String]

    // Full.
    let items: [Item]
    let routines: [Routine]
    let focusSessions: Int?
    /// Whether unfinished items are included (the Full sub-switch).
    let showsOpenItems: Bool

    /// Project `day` and `card` to what a friend at `tier` receives.
    static func project(
        day: FriendDay,
        card: SeasonCard,
        tier: VisibilityTier,
        showOpenItems: Bool,
        cadencePoints: [String: Int]? = nil
    ) -> FriendFacingPage {
        let quiet = tier == .quiet
        let full = tier == .full
        let areas = quiet ? [] : day.categoryBreakdown.map {
            Area(area: $0.category.displayName, done: $0.done, total: $0.total)
        }
        let items = full
            ? day.visibleTasks(showOpen: showOpenItems).map {
                Item(title: $0.title, isDone: $0.isDone, area: $0.category.displayName)
            }
            : []
        let routines = full
            ? day.routines.filter { showOpenItems || $0.isComplete }.map {
                Routine(title: $0.title, isComplete: $0.isComplete, points: cadencePoints?[$0.title])
            }
            : []
        let mood = card.moodLine.flatMap { $0.isEmpty ? nil : $0 }
        return FriendFacingPage(
            tier: tier,
            seasonName: card.seasonName,
            seasonDay: card.currentDay,
            moodLine: mood,
            intention: quiet ? nil : card.intention,
            daysShownUp: quiet ? nil : card.lifetimeDays.flatMap { $0 > 0 ? $0 : nil },
            progress: quiet ? nil : (full ? day.completionFraction : day.momentum),
            rhythm: quiet ? [] : day.rhythmBars,
            areas: areas,
            milestones: quiet ? [] : card.milestones.map(\.title),
            items: items,
            routines: routines,
            focusSessions: full ? day.focusSessions : nil,
            showsOpenItems: full && showOpenItems
        )
    }
}

extension Store {
    /// My page as a friend at `tier` receives it.
    func friendFacingPage(tier: VisibilityTier, showOpenItems: Bool = false) -> FriendFacingPage {
        // Cadence routine points are shared only with the opt-in.
        let cadencePoints: [String: Int]? = cadenceSurfacePointsSocially
            ? Dictionary(todaysCadenceLinks.map { ($0.displayTitle, $0.points) }, uniquingKeysWith: { a, _ in a })
            : nil
        return FriendFacingPage.project(
            day: myDay(friendFacing: true),
            card: mySeasonCard,
            tier: tier,
            showOpenItems: showOpenItems,
            cadencePoints: cadencePoints
        )
    }
}
