//
//  Store+SeasonEnd.swift
//  FrisFocus
//
//  The moment a season reaches its end (VISION §12). A milestone-ending
//  season gets it when the last milestone lands ("Every milestone
//  landed"); a date-ending season gets the same Start the next season /
//  Keep going moment on its end date, once. Nothing is wiped either way:
//  the season keeps going until the person starts the next one.
//

import Foundation

/// Why the season-complete moment is showing.
enum SeasonCompleteReason: Equatable {
    case milestones
    case endDate

    var title: String {
        switch self {
        case .milestones: return "Every milestone landed"
        case .endDate: return "Your season reached its last day"
        }
    }

    func message(seasonName: String) -> String {
        switch self {
        case .milestones:
            return "You’ve reached every milestone of \(seasonName). Start a fresh season whenever you’re ready — nothing changes until you do."
        case .endDate:
            return "Today is the last day of \(seasonName). Start a fresh season whenever you’re ready — nothing changes until you do."
        }
    }
}

extension Store {
    private static func endMomentKey(_ seasonId: UUID) -> String {
        "seasonEnd.dateMomentShown.\(seasonId.uuidString)"
    }

    /// The wall clock the end-date check reads: a fixed clock under the
    /// DEBUG harness (`-FFNow`) so the moment is testable.
    var seasonClockNow: Date {
        #if DEBUG
        if let fixed = HarnessClock.now { return fixed }
        #endif
        return Date()
    }

    /// The local day a date-ending season ends on: its chosen end date,
    /// or the last of its `lengthDays` (day N of N). Nil for the other
    /// end modes.
    var seasonLastDay: Date? {
        guard currentSeason.resolvedEndMode == .date else { return nil }
        let cal = Calendar.current
        if let end = currentSeason.endDate { return cal.startOfDay(for: end) }
        let start = cal.startOfDay(for: currentSeason.startDate)
        return cal.date(byAdding: .day, value: max(1, currentSeason.lengthDays) - 1, to: start)
    }

    /// Offer the season-complete moment for a date-ending season that has
    /// reached its end date. Shows once per season, ever; a later launch
    /// or foreground never asks again. Returns whether it showed.
    @discardableResult
    func checkSeasonEndDate(now: Date? = nil) -> Bool {
        let now = now ?? seasonClockNow
        guard appMode == .clean, !currentSeason.name.isEmpty,
              !currentSeason.categories.isEmpty || !currentSeason.milestones.isEmpty,
              let lastDay = seasonLastDay,
              Calendar.current.startOfDay(for: now) >= lastDay else { return false }
        let key = Self.endMomentKey(currentSeason.id)
        guard !UserDefaults.standard.bool(forKey: key) else { return false }
        UserDefaults.standard.set(true, forKey: key)
        seasonCompleteReason = .endDate
        showSeasonCompletePrompt = true
        return true
    }
}
