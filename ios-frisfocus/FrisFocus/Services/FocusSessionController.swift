//
//  FocusSessionController.swift
//  FrisFocus
//
//  The running focus session's behavior, shared by the solo scene and
//  the grove: start (reusing a live session), the leave-vs-lock
//  classifier the scene-phase change calls, the Live Activity payload,
//  the Screen Time shield, and the one way out that always lifts it.
//  Views keep only their animation state and react to the events.
//
//  Lifecycle classification:
//   - `protectedDataWillBecomeUnavailable` arrives (device locking) →
//     the following `.background` is a lock, NOT a leave.
//   - `.background` without that signal → a real leave: a leaf falls.
//   - Return to `.active` → close the open leave; after a real leave,
//     "Welcome back · N leaves fell".
//

import Foundation
import SwiftUI

@MainActor
final class FocusSessionController {
    enum Event: Equatable {
        case none
        /// A real leave: one more leaf fell (total this session).
        case leafFell(total: Int)
        /// Back after a real leave.
        case welcomeBack(leavesFell: Int, awaySeconds: TimeInterval)
        /// Back after a lock: nothing to say.
        case returnedFromLock
    }

    let store: Store
    let blocking: FocusBlockingService
    let activity: FocusActivityManager
    /// How many leaves the canopy holds (the Live Activity renders fullness from it).
    let canopyTotal: Int

    /// Set by the lock signal; the next `.background` is then a lock.
    private(set) var isLocking = false
    /// True once the session has ended, so late lifecycle events are ignored.
    private(set) var hasEnded = false

    init(
        store: Store,
        blocking: FocusBlockingService = .shared,
        activity: FocusActivityManager = .shared,
        canopyTotal: Int
    ) {
        self.store = store
        self.blocking = blocking
        self.activity = activity
        self.canopyTotal = canopyTotal
    }

    /// "Welcome back · 2 leaves fell".
    static func welcomeBackTitle(leavesFell n: Int) -> String {
        "Welcome back · \(n) \(n == 1 ? "leaf" : "leaves") fell"
    }

    // MARK: - Start

    /// Begin the block, or pick up the one already running (a solo block
    /// that blossoms into a grove keeps its wall-clock timer). Starts the
    /// Live Activity and the shield.
    @discardableResult
    func begin(
        plannedDuration: TimeInterval,
        label: String?,
        attachments: [FocusTaskAttachment],
        now: Date = Date()
    ) -> FocusSession {
        let session: FocusSession
        if let active = store.activeFocusSession,
           active.endedAt == nil,
           active.startedAt.addingTimeInterval(active.plannedDuration) > now {
            session = active
        } else {
            session = store.startFocusSession(
                plannedDuration: plannedDuration,
                label: label,
                attachments: attachments
            )
        }
        activity.start(
            startedAt: session.startedAt,
            plannedDuration: session.plannedDuration,
            label: session.label,
            canopyTotal: canopyTotal,
            leavesFallen: session.leaves.count
        )
        blocking.beginShielding()
        return session
    }

    // MARK: - Leaving and locking

    /// The device is about to lock (`protectedDataWillBecomeUnavailable`).
    func deviceWillLock() {
        isLocking = true
    }

    /// The scene-phase change handler.
    @discardableResult
    func handleScenePhase(_ phase: ScenePhase, now: Date = Date()) -> Event {
        guard !hasEnded, store.activeFocusSession != nil else { return .none }
        switch phase {
        case .background:
            if isLocking { return .none }
            return recordLeave(at: now)
        case .active:
            let hadOpenLeave = store.activeFocusSession?.leaves.last.map { $0.awaySeconds == nil } ?? false
            store.closeOpenFocusLeave(at: now)
            let wasLock = isLocking
            isLocking = false
            publishPresence(.inBlock)
            if wasLock { return .returnedFromLock }
            guard hadOpenLeave, let session = store.activeFocusSession,
                  let last = session.leaves.last else { return .none }
            return .welcomeBack(leavesFell: session.leaves.count, awaySeconds: last.awaySeconds ?? 0)
        default:
            // `.inactive`: don't classify yet; the lock signal may still come.
            return .none
        }
    }

    private func recordLeave(at now: Date) -> Event {
        store.recordFocusLeave(at: now)
        guard let session = store.activeFocusSession else { return .none }
        activity.update(
            startedAt: session.startedAt,
            plannedDuration: session.plannedDuration,
            leavesFallen: session.leaves.count,
            canopyTotal: canopyTotal
        )
        publishPresence(.steppedAway)
        return .leafFell(total: session.leaves.count)
    }

    /// In a grove, my coarse presence (never a count) follows me.
    private func publishPresence(_ state: PresenceState) {
        guard store.activeSharedFocusBlock != nil else { return }
        let fallen = store.activeFocusSession?.leaves.count ?? 0
        store.publishMyFocusPresence(
            state: state,
            leafTier: LeafTier.bucket(leavesFallen: fallen, of: canopyTotal)
        )
    }

    // MARK: - End

    /// The one way out — timer done, "End here", or the close button.
    /// Ends the session (and the grove), the Live Activity, and lifts
    /// the shield. Returns how many leaves fell.
    @discardableResult
    func finish(now: Date = Date()) -> Int {
        guard !hasEnded else { return 0 }
        hasEnded = true
        let leafCount = store.activeFocusSession?.leaves.count ?? 0
        store.endFocusSession(at: now)
        if store.activeSharedFocusBlock != nil {
            store.endSharedFocusBlock(at: now)
        }
        activity.end()
        blocking.endShielding()
        return leafCount
    }
}
