//
//  TodoDayRule.swift
//  FrisFocus
//
//  The one rule for where a to-do stands against a day (VISION §6):
//  only a pointed to-do due that day enters the day's plan; once its
//  day has passed it is never added back on its own, never styled red
//  or "late", and reaches today only through the morning carry-forward
//  prompt. Every surface (plan, agenda, card, quick-add, Needs You,
//  carry-forward) reads these instead of comparing dates itself.
//

import Foundation

enum TodoStanding: Equatable {
    /// Checked off.
    case done
    /// Dated the day in question.
    case dueToday
    /// Dated a later day.
    case upcoming
    /// No date: a list item that waits until someone gives it one.
    case unscheduled
    /// Its day has gone by. Not on today; carry-forward may offer it.
    case passed
}

extension Todo {
    func standing(on day: Date, calendar cal: Calendar = .current) -> TodoStanding {
        if isCompleted { return .done }
        guard let due = dueDate else { return .unscheduled }
        let d = cal.startOfDay(for: due), today = cal.startOfDay(for: day)
        if d == today { return .dueToday }
        return d > today ? .upcoming : .passed
    }

    /// On `day`'s plan: pointed and due that day, or checked off that
    /// day (so the record of what got done stays visible).
    func isOnPlan(on day: Date, calendar cal: Calendar = .current) -> Bool {
        if let done = completedAt, cal.isDate(done, inSameDayAs: day) { return true }
        guard pointValue != nil, let due = dueDate else { return false }
        return cal.isDate(due, inSameDayAs: day)
    }

    /// What the morning prompt on `today` offers: yesterday's open,
    /// pointed to-dos. Older ones have quietly expired.
    func isCarryForwardCandidate(on today: Date, calendar cal: Calendar = .current) -> Bool {
        guard !isCompleted, pointValue != nil, let due = dueDate,
              let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: today))
        else { return false }
        return cal.isDate(due, inSameDayAs: yesterday)
    }
}
