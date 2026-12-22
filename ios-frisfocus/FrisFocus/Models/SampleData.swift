//
//  SampleData.swift
//  FrisFocus
//
//  Hardcoded data for Prompt 1 (UI-only). A later prompt replaces this
//  with real persistence.
//

import SwiftUI

// MARK: - Category

enum TaskCategory {
    case fitness
    case work
    case health
    case spiritual
    case creative

    var color: Color {
        switch self {
        case .fitness: return Theme.categoryFitness
        case .work: return Theme.categoryWork
        case .health: return Theme.categoryHealth
        case .spiritual: return Theme.categorySpiritual
        case .creative: return Theme.categoryCreative
        }
    }

    var label: String {
        switch self {
        case .fitness: return "Fitness"
        case .work: return "FrisFocus"
        case .health: return "Health"
        case .spiritual: return "Spiritual"
        case .creative: return "Creative"
        }
    }
}

// MARK: - Tier

enum TaskTier {
    case must
    case should
    case could

    var label: String {
        switch self {
        case .must: return "MUST"
        case .should: return "SHOULD"
        case .could: return "COULD"
        }
    }

    var color: Color {
        switch self {
        case .must: return Theme.alertRed
        case .should: return Theme.alertAmber
        case .could: return Theme.textSecondary
        }
    }
}

// MARK: - Today's Few task

struct TodayTask: Identifiable {
    let id = UUID()
    let title: String
    let category: TaskCategory
    let tier: TaskTier?
    let extra: String?     // e.g. "90 min"
    let points: Int
    let pinned: Bool
}

// MARK: - One-shot / Loose end

struct OneShotItem: Identifiable {
    let id = UUID()
    let title: String
    let due: String       // e.g. "Thu 2pm", "today", "no rush", "One-shot · 2d late"
    let points: Int?      // nil = no point value
    let isHero: Bool      // true for the "Call grandma" card in Today's Few
}

// MARK: - Note zone

struct NoteEntry: Identifiable {
    let id = UUID()
    let time: String       // e.g. "8:14 AM"
    let label: String      // e.g. "morning pages"
    let body: String
}

struct FolderTag: Identifiable {
    let id = UUID()
    let name: String
    let backgroundColor: Color
    let textColor: Color
}

// MARK: - Sample data container

enum SampleData {
    // Sun zone
    static let dateLine = "Tue · May 26"
    static let season = "Album Season"
    static let seasonDayNumber = 23
    static let seasonDayTotal = 60
    static let todayScore = 32
    static let todayGoal = 50
    static let weekScore = 112
    static let weekGoal = 350

    // Today's Few
    static let todayTasks: [TodayTask] = [
        TodayTask(
            title: "Lift — push day",
            category: .fitness,
            tier: .must,
            extra: nil,
            points: 10,
            pinned: true
        ),
        TodayTask(
            title: "Ship v2 onboarding to TestFlight",
            category: .work,
            tier: nil,
            extra: "90 min",
            points: 15,
            pinned: true
        )
    ]

    static let todayOneShot = OneShotItem(
        title: "Call grandma",
        due: "One-shot · from Tue",
        points: 4,
        isHero: true
    )

    // Note zone
    static let noteEntry = NoteEntry(
        time: "8:14 AM",
        label: "morning pages",
        body: "Slept rough. Mind kept circling the v2 onboarding — the empty state copy still isn’t right. Going to lift first to clear it, then sit with the screen. Don’t open Slack until after."
    )

    static let folders: [FolderTag] = [
        FolderTag(name: "Songs", backgroundColor: Theme.folderSongsBg, textColor: Theme.folderSongsText),
        FolderTag(name: "Prayer", backgroundColor: Theme.folderPrayerBg, textColor: Theme.folderPrayerText),
        FolderTag(name: "Work", backgroundColor: Theme.folderWorkBg, textColor: Theme.folderWorkText)
    ]
}
