//
//  Store+Rollover.swift
//  FrisFocus
//
//  The day rollover, as one unit of work that runs exactly once per
//  local day, whichever trigger gets there first: real midnight
//  (NSCalendarDayChanged), a launch, or a return to the foreground.
//
//  In order:
//    1. Sweep stale pins, charge yesterday's skip penalties (never on
//       the first rollover), judge the closed week's floors (first
//       rollover of a week), stamp today's assigned template, offer
//       carry-forward  (`performDayRolloverIfNeeded`)
//    2. Settle pacts whose window has closed
//    3. Refresh plan reminders, the widget and milestone nudges
//    4. Lift any Screen Time shield a killed focus block left behind
//

import Foundation

/// What a rollover did, for the caller and for tests.
struct DayRolloverReport {
    enum Step: String, CaseIterable {
        case pinSweep, skipPenalties, weekFloors, assignedTemplate, carryForward
        case pactSettlement, reminders, widget, milestoneNudges, shieldLift
    }

    let day: Date
    let isFirstRollover: Bool
    let steps: [Step]
    let settledPacts: [Pact]
}

/// The side effects that leave the Store (notifications, the widget,
/// Screen Time). Injected so a test can count them; `.live` in the app.
struct DayRolloverEffects {
    var refreshReminders: @MainActor (Store) -> Void
    var publishWidget: @MainActor (Store) -> Void
    var refreshMilestoneNudges: @MainActor (Store) -> Void
    var liftLeftoverShield: @MainActor (Store) -> Void

    @MainActor static let live = DayRolloverEffects(
        refreshReminders: { $0.schedulePlanReminderRefresh() },
        publishWidget: { WidgetBridge.publish(from: $0) },
        refreshMilestoneNudges: { $0.refreshMilestoneNudges() },
        liftLeftoverShield: { store in
            if store.activeFocusSession == nil && store.activeSharedFocusBlock == nil {
                FocusBlockingService.shared.endShielding()
            }
        }
    )
}

extension Store {
    private static let lastRolloverKey = "lastRolloverDate"
    private static let weekSweepKey = "lastWeeklyPenaltySweep"

    /// Run the day's rollover if it hasn't run for `now`'s local day yet.
    /// Returns nil when it already ran today (every trigger after the
    /// first is a no-op).
    @discardableResult
    func runDayRollover(now: Date = Date(), effects: DayRolloverEffects = .live) -> DayRolloverReport? {
        let isFirst = UserDefaults.standard.object(forKey: Self.lastRolloverKey) == nil
        let weekMarkerBefore = UserDefaults.standard.object(forKey: Self.weekSweepKey) as? Date

        guard performDayRolloverIfNeeded(now: now) else { return nil }

        var steps: [DayRolloverReport.Step] = [.pinSweep]
        if !isFirst { steps.append(.skipPenalties) }
        let weekMarkerAfter = UserDefaults.standard.object(forKey: Self.weekSweepKey) as? Date
        if weekMarkerAfter != weekMarkerBefore { steps.append(.weekFloors) }
        steps.append(contentsOf: [.assignedTemplate, .carryForward])

        let settled = settleExpiredPacts(now: now)
        steps.append(.pactSettlement)

        effects.refreshReminders(self)
        steps.append(.reminders)
        effects.publishWidget(self)
        steps.append(.widget)
        effects.refreshMilestoneNudges(self)
        steps.append(.milestoneNudges)
        effects.liftLeftoverShield(self)
        steps.append(.shieldLift)

        return DayRolloverReport(
            day: Calendar.current.startOfDay(for: now),
            isFirstRollover: isFirst,
            steps: steps,
            settledPacts: settled
        )
    }
}

/// Watches for the local calendar day changing while the app is open
/// (midnight, a time-zone change, DST) and runs the rollover on the spot.
@MainActor
final class DayRolloverWatcher {
    private var observer: NSObjectProtocol?
    private let center: NotificationCenter
    private let clock: () -> Date
    private let effects: DayRolloverEffects

    init(center: NotificationCenter = .default,
         clock: @escaping () -> Date = Date.init,
         effects: DayRolloverEffects = .live) {
        self.center = center
        self.clock = clock
        self.effects = effects
    }

    /// Start watching. `onRollover` hears about each rollover that did work.
    func start(store: Store, onRollover: @escaping @MainActor (DayRolloverReport) -> Void = { _ in }) {
        stop()
        observer = center.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self, weak store] _ in
            MainActor.assumeIsolated {
                guard let self, let store else { return }
                if let report = store.runDayRollover(now: self.clock(), effects: self.effects) {
                    onRollover(report)
                }
            }
        }
    }

    func stop() {
        if let observer { center.removeObserver(observer) }
        observer = nil
    }
}
