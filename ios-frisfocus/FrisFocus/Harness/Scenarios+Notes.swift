//
//  Scenarios+Notes.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the notes, journal and capture tests,
//  and what the harness probe reports about them.
//

#if DEBUG
import Foundation
import UIKit

extension HarnessExtraScenarios {
    static let notes: [HarnessScenario] = [
        // Home with tags on, two folders and four notes, none today:
        // pinned "Packing list" (Trips, 3 days ago), "Sourdough starter"
        // (Recipes, yesterday), "Banana bread" (Recipes, 2 days ago),
        // unfiled "Call grandma" (yesterday).
        HarnessScenario(
            name: "notes",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedNotesLibrary() }
        ),
    ]
}

extension HarnessFixtures {
    static let recipesFolderId = UUID(uuidString: "00000000-0000-4000-8000-0000000000f1")!
    static let tripsFolderId = UUID(uuidString: "00000000-0000-4000-8000-0000000000f2")!
    static let captureStickerTask = "Morning walk"

    @MainActor
    static func seedNotesLibrary() {
        seedHome()
        let store = Store()
        let cal = Calendar.current
        func daysAgo(_ n: Int, hour: Int) -> Date {
            let day = cal.date(byAdding: .day, value: -n, to: cal.startOfDay(for: Date()))!
            return cal.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
        }
        store.folders = [
            NoteFolder(id: recipesFolderId, name: "Recipes", colorKey: .green),
            NoteFolder(id: tripsFolderId, name: "Trips", colorKey: .blue),
        ]
        store.notes = [
            Note(createdAt: daysAgo(3, hour: 9), body: "Packing list: charger, socks, the good pen",
                 folderId: tripsFolderId, isPinned: true),
            Note(createdAt: daysAgo(1, hour: 8), body: "Sourdough starter fed at eight", folderId: recipesFolderId),
            Note(createdAt: daysAgo(2, hour: 18), body: "Banana bread, less sugar next time", folderId: recipesFolderId),
            Note(createdAt: daysAgo(1, hour: 19), body: "Call grandma"),
        ]
        store.noteTagsEnabled = true
        store.flushPendingSaves()
    }
}

/// What the probe says about notes and the last capture export.
@MainActor
enum HarnessNotesProbe {
    static func extras(_ store: Store) -> [String: Any] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let fm = FileManager.default
        let todaysDone = Set(store.logEntries
            .filter { cal.isDate($0.date, inSameDayAs: Date()) }
            .compactMap { entry in store.tasks.first { $0.id == entry.taskId }?.title })
        return [
            "notes": store.notes.map { n -> [String: Any] in
                [
                    "body": n.body ?? NSNull(),
                    "label": n.label ?? NSNull(),
                    "day": cal.dateComponents([.day], from: today, to: cal.startOfDay(for: n.createdAt)).day ?? 0,
                    "voiceMemos": n.voiceMemos.count,
                    "voiceMemoFilesOnDisk": n.voiceMemos.filter { $0.url.map { fm.fileExists(atPath: $0.path) } ?? false }.count,
                    "photos": n.photos.count,
                    "photoFilesOnDisk": n.photos.filter { $0.url.map { fm.fileExists(atPath: $0.path) } ?? false }.count,
                    "folder": store.folder(for: n)?.name ?? NSNull(),
                    "tags": n.tags,
                    "pinned": n.isPinned,
                ]
            },
            "folders": store.sortedFolders.map(\.name),
            "todos": store.todos.map { t -> [String: Any] in
                ["title": t.title,
                 "dueDay": t.dueDate.map { cal.dateComponents([.day], from: today, to: cal.startOfDay(for: $0)).day ?? 0 } ?? NSNull()]
            },
            "todaysPlan": store.todaysPlan.compactMap { item -> String? in
                switch item {
                case .task(let t): return t.title
                case .todo(let t): return t.title
                default: return nil
                }
            },
            "taskTitles": store.tasks.map(\.title),
            "doneToday": Array(todaysDone).sorted(),
            "captureExport": CaptureExportReceipt.shared.last ?? NSNull(),
        ]
    }
}
#endif
