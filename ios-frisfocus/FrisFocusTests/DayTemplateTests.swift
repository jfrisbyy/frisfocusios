//
//  DayTemplateTests.swift
//  FrisFocusTests
//
//  REQ-082: day templates stamp onto a day, swap reversibly, and an
//  assigned weekday template assembles itself at rollover.
//

import XCTest
@testable import FrisFocus

@MainActor
final class DayTemplateTests: XCTestCase {

    private var cal: Calendar { Calendar.current }

    private func titles(_ store: Store, on day: Date) -> Set<String> {
        Set(store.tasksPinned(on: day).map(\.title) + store.bucketsPinned(on: day).map(\.title))
    }

    func testStampSwapAssign() throws {
        let d = UserDefaults.standard
        let today = cal.startOfDay(for: Date())
        d.set(today, forKey: "lastRolloverDate")

        let store = Store()
        store.viewingDay = nil
        store.today = today
        store.logEntries = []
        store.buckets = []
        store.daySwaps = []
        store.weekTemplateAssignments = []
        store.dayTemplates = []
        let manual = FFTask(title: "Call Mum", category: .people, pointValue: 5, pinSchedule: .today)
        store.tasks = [manual]

        // Save the current day as a template, then build two more.
        let saved = store.saveDayAsTemplate(today, name: "  Mum day ")
        XCTAssertEqual(saved.name, "Mum day")
        XCTAssertEqual(saved.elements.map(\.title), ["Call Mum"])

        let workday = store.addTemplate(DayTemplate(name: "Workday", elements: [
            DayTemplateElement(kind: .task, title: "Inbox zero", category: .work, pointValue: 4, partOfDay: .morning),
            DayTemplateElement(kind: .bucket, title: "Deep work", category: .work, pointValue: 8,
                               candidateTitles: ["Draft", "Review"]),
        ]))
        let holiday = store.addTemplate(DayTemplate(name: "Holiday", elements: [
            DayTemplateElement(kind: .task, title: "Long walk", category: .health, pointValue: 6),
        ]))

        // Stamp: the template's items land on today as real items, and
        // the manual addition stays.
        store.swapDay(today, to: workday)
        XCTAssertEqual(titles(store, on: today), ["Call Mum", "Inbox zero", "Deep work"])
        XCTAssertEqual(store.runningTemplate(for: today)?.id, workday.id)
        XCTAssertEqual(Set(store.todaysPlan.compactMap { item -> String? in
            switch item {
            case .task(let t): return t.title
            case .bucket(let b): return b.title
            default: return nil
            }
        }), ["Call Mum", "Inbox zero", "Deep work"])

        // Swap to the holiday: the workday's stamps leave, manual stays.
        store.swapDay(today, to: holiday)
        XCTAssertEqual(titles(store, on: today), ["Call Mum", "Long walk"])
        XCTAssertEqual(store.swapPreviousTemplateName(on: today), "Workday")

        // Swap back with one tap.
        store.revertDaySwap(on: today)
        XCTAssertEqual(titles(store, on: today), ["Call Mum", "Inbox zero", "Deep work"])
        XCTAssertEqual(store.runningTemplate(for: today)?.id, workday.id)
        XCTAssertEqual(store.tasks.filter { $0.title == "Inbox zero" }.count, 1, "never stamped twice")

        // Assign the holiday to tomorrow's weekday: nothing yet…
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
        let tomorrowWeekday = cal.component(.weekday, from: tomorrow)
        store.setWeekAssignment(holiday, forWeekday: tomorrowWeekday, restampCurrentWeek: false)
        XCTAssertEqual(store.weekAssignmentTemplateId(forWeekday: tomorrowWeekday), holiday.id)
        XCTAssertFalse(titles(store, on: tomorrow).contains("Long walk"))

        // …until tomorrow's rollover materializes it, once.
        XCTAssertTrue(store.performDayRolloverIfNeeded(now: tomorrow.addingTimeInterval(7 * 3600)))
        XCTAssertTrue(titles(store, on: tomorrow).contains("Long walk"))
        store.materializeAssignedTemplateIfNeeded(for: tomorrow)
        let stampKey = AgendaDayKey.key(for: tomorrow)
        XCTAssertEqual(store.tasks.filter { $0.templateStamp?.dayKey == stampKey }.map(\.title), ["Long walk"])

        // It survives a relaunch.
        store.flushPendingSaves()
        let relaunched = Store()
        XCTAssertEqual(relaunched.weekAssignmentTemplateId(forWeekday: tomorrowWeekday), holiday.id)
        XCTAssertEqual(Set(relaunched.dayTemplates.map(\.name)), ["Mum day", "Workday", "Holiday"])
        d.set(today, forKey: "lastRolloverDate")
    }
}
