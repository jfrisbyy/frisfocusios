//
//  NotificationBudget.swift
//  FrisFocus
//
//  iOS keeps at most 64 pending local notifications per app and silently
//  discards the rest, so every local source (plan, Golden Hour,
//  milestones, events, groves) shares one budget. Each source schedules
//  what it wants, then asks the budget to trim: anything beyond the 64
//  soonest-firing requests is removed, so the notification a person will
//  actually receive next is never the one that loses.
//

import Foundation
import UserNotifications

enum NotificationBudget {
    /// iOS's hard limit on pending local notifications.
    static let limit = 64

    /// When a request will fire. A dated calendar trigger is read straight
    /// from its components (so ordering never depends on the wall clock at
    /// the moment of the call); anything else asks the trigger.
    static func fireDate(of request: UNNotificationRequest) -> Date {
        if let calendar = request.trigger as? UNCalendarNotificationTrigger {
            if calendar.dateComponents.year != nil,
               let date = Calendar.current.date(from: calendar.dateComponents) {
                return date
            }
            return calendar.nextTriggerDate() ?? .distantFuture
        }
        if let trigger = request.trigger as? UNTimeIntervalNotificationTrigger {
            return trigger.nextTriggerDate() ?? .distantFuture
        }
        return .distantFuture
    }

    /// Keep the `limit` soonest pending requests; remove the rest.
    /// Returns the identifiers removed.
    @discardableResult
    static func trim(_ center: NotificationScheduling, limit: Int = NotificationBudget.limit) async -> [String] {
        let pending = await center.pendingNotificationRequests()
        guard pending.count > limit else { return [] }
        let ordered = pending.sorted {
            let (a, b) = (fireDate(of: $0), fireDate(of: $1))
            return a == b ? $0.identifier < $1.identifier : a < b
        }
        let dropped = ordered.dropFirst(limit).map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: dropped)
        Log.reminders.debug("notification budget dropped \(dropped.count) latest requests")
        return dropped
    }
}
