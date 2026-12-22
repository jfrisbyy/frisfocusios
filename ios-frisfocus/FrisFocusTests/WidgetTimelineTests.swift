//
//  WidgetTimelineTests.swift
//  FrisFocusTests
//
//  VISION §26, "Today's sun" widget. The real snapshot builder runs on a
//  real Store and the real timeline code (the same file the widget
//  extension compiles) turns each snapshot into what the widget says.
//

import WidgetKit
import XCTest
@testable import FrisFocus

@MainActor
final class WidgetTimelineTests: XCTestCase {

    /// A clean store with a 40-point daily goal and these daily tasks.
    private func store(_ tasks: [FFTask]) -> Store {
        let store = FocusFixture.store()
        store.currentSeason.dailyGoal = 40
        store.todos = []
        store.buckets = []
        store.tasks = tasks
        return store
    }

    private func suite(_ name: String = #function) -> UserDefaults {
        let suiteName = "widget-tests.\(name).\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suiteName) }
        return UserDefaults(suiteName: suiteName)!
    }

    // MARK: REQ-266

    func testStates() throws {
        let now = Date()
        let morning = FFTask(title: "Morning pages", category: .creative, pointValue: 10, pinSchedule: .daily)
        var evening = FFTask(title: "Evening walk", category: .fitness, pointValue: 10, pinSchedule: .daily)
        evening.partOfDay = .evening
        let s = store([morning, evening])

        // In progress: one of two done. The sun sits at score ÷ goal and the
        // next task, with its part of the day, is named.
        s.completeTask(morning)
        let progress = WidgetBridge.makeSnapshot(from: s, now: now)
        XCTAssertEqual(progress.doneCount, 1)
        XCTAssertEqual(progress.totalCount, 2)
        let logged = Double(s.myDay.todayLogged)
        XCTAssertGreaterThan(logged, 0, "completing a task must score")
        XCTAssertEqual(progress.sunRatio, min(1, logged / 40), accuracy: 0.0001)
        let inProgress = SunWidgetContent(snapshot: progress, at: now)
        XCTAssertEqual(inProgress.phase, .inProgress)
        XCTAssertEqual(inProgress.ratio, progress.sunRatio, accuracy: 0.0001)
        XCTAssertGreaterThan(inProgress.ratio, 0)
        XCTAssertLessThan(inProgress.ratio, 1)
        XCTAssertEqual(inProgress.headline, "1 done · 1 to go")
        XCTAssertEqual(inProgress.nextTitle, "Evening walk")
        XCTAssertEqual(inProgress.nextDetail, "~evening")
        XCTAssertEqual(inProgress.eyebrow, s.currentSeason.name.uppercased())

        // A stale day: the same snapshot, written yesterday, read today.
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        let stale = WidgetBridge.makeSnapshot(from: s, now: yesterday)
        XCTAssertNotEqual(stale.dayKey, progress.dayKey)
        let newDay = SunWidgetContent(snapshot: stale, at: now)
        XCTAssertEqual(newDay.phase, .newDay)
        XCTAssertEqual(newDay.headline, "A new day is waiting")
        XCTAssertEqual(newDay.subline, "Open the app to light it")
        XCTAssertEqual(newDay.ratio, 0, "yesterday's sun is not today's")
        XCTAssertNil(newDay.nextTitle)

        // All done: "All N done", the sun at its fullest for the score.
        s.completeTask(evening)
        let done = WidgetBridge.makeSnapshot(from: s, now: now)
        XCTAssertEqual(done.doneCount, 2)
        let allDone = SunWidgetContent(snapshot: done, at: now)
        XCTAssertEqual(allDone.phase, .allDone)
        XCTAssertEqual(allDone.headline, "All 2 done")
        XCTAssertNil(allDone.nextTitle)
        XCTAssertGreaterThan(allDone.ratio, inProgress.ratio)

        // Demo and uninitialized installs: the placeholder, never sample data.
        let demo = store([morning, evening])
        demo.appMode = .demo
        let demoContent = SunWidgetContent(snapshot: WidgetBridge.makeSnapshot(from: demo, now: now), at: now)
        XCTAssertEqual(demoContent.phase, .placeholder)
        XCTAssertEqual(demoContent.headline, "No plan yet")
        XCTAssertEqual(demoContent.ratio, 0)
        XCTAssertNil(demoContent.nextTitle)
        let uninitialized = SunWidgetContent(snapshot: nil, at: now)
        XCTAssertEqual(uninitialized.phase, .placeholder)
        XCTAssertEqual(uninitialized.subline, "Open FrisFocus to shape today")
        XCTAssertEqual(uninitialized.eyebrow, "FRISFOCUS")

        // Crossing midnight flips the very same snapshot to a new day.
        let cal = Calendar.current
        let nextMorning = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!.addingTimeInterval(60)
        XCTAssertEqual(SunWidgetContent(snapshot: done, at: nextMorning).phase, .newDay)
    }

    // MARK: REQ-267

    func testURLAndRefresh() throws {
        // Tapping opens Home on today, and the app really routes that URL there.
        XCTAssertEqual(SunWidgetShared.tapURL.absoluteString, "frisfocus://today")
        XCTAssertEqual(IncomingLink(url: SunWidgetShared.tapURL), .today)

        // Between pushes the timeline asks to be refreshed in 30 minutes.
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        let noon = cal.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 12))!
        let snapshot = WidgetSnapshot(
            dayKey: SunWidgetShared.dayKey(for: noon, calendar: cal), doneCount: 1, totalCount: 3,
            sunRatio: 0.3, seasonName: "Rebuild", nextTitle: "Walk", nextDetail: nil, updatedAt: noon
        )
        let midday = SunTimeline.timeline(snapshot: snapshot, now: noon, calendar: cal)
        XCTAssertEqual(midday.policy, .after(noon.addingTimeInterval(30 * 60)))
        XCTAssertEqual(SunWidgetShared.refreshInterval, 1800)
        XCTAssertEqual(midday.entries.map(\.date), [noon])
        XCTAssertEqual(midday.entries.first?.snapshot, snapshot)

        // Just before midnight, an entry lands on midnight so the new day
        // shows on the dot rather than up to half an hour late.
        let late = cal.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 23, minute: 50))!
        let midnight = cal.date(from: DateComponents(year: 2026, month: 6, day: 11))!
        let overnight = SunTimeline.timeline(snapshot: snapshot, now: late, calendar: cal)
        XCTAssertEqual(overnight.entries.map(\.date), [late, midnight])
        XCTAssertEqual(overnight.policy, .after(late.addingTimeInterval(30 * 60)))
        XCTAssertEqual(SunWidgetContent(snapshot: snapshot, at: overnight.entries[0].date, calendar: cal).phase, .inProgress)
        XCTAssertEqual(SunWidgetContent(snapshot: snapshot, at: overnight.entries[1].date, calendar: cal).phase, .newDay)

        // When the plan changes the app reloads the widget at once; when
        // nothing changed it does not spend a reload.
        let task = FFTask(title: "Morning pages", category: .creative, pointValue: 10, pinSchedule: .daily)
        let other = FFTask(title: "Evening walk", category: .fitness, pointValue: 10, pinSchedule: .daily)
        let s = store([task, other])
        let defaults = suite()
        var reloads = 0
        let now = Date()
        WidgetBridge.publish(from: s, defaults: defaults, now: now) { reloads += 1 }
        XCTAssertEqual(reloads, 1, "the first snapshot reloads the widget")
        XCTAssertEqual(SunWidgetShared.load(from: defaults)?.doneCount, 0)

        WidgetBridge.publish(from: s, defaults: defaults, now: now.addingTimeInterval(60)) { reloads += 1 }
        XCTAssertEqual(reloads, 1, "an unchanged plan must not reload")

        s.completeTask(task)
        WidgetBridge.publish(from: s, defaults: defaults, now: now.addingTimeInterval(120)) { reloads += 1 }
        XCTAssertEqual(reloads, 2, "a changed plan reloads the widget")
        let stored = try XCTUnwrap(SunWidgetShared.load(from: defaults))
        XCTAssertEqual(stored.doneCount, 1)
        XCTAssertEqual(stored.nextTitle, "Evening walk")
    }
}
