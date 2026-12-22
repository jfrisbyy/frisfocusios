//
//  FocusActivityManager.swift
//  FrisFocus
//
//  F3 — App-side controller for the focus-block Live Activity. Starts
//  one activity when a session begins, pushes a state update each
//  time a leaf falls, and ends it when the session closes. The
//  countdown itself uses ActivityKit's timer-interval rendering, so
//  we only need to push on real state changes — not on every second.
//
//  The manager builds the attributes and content state; handing them to
//  ActivityKit goes through `FocusActivityPublishing`, so the payload the
//  app builds is testable without a running Live Activity.
//

import ActivityKit
import Foundation
import os.log

/// Hands a built Live Activity payload to the system.
@MainActor
protocol FocusActivityPublishing: AnyObject {
    func start(attributes: FocusActivityAttributes, state: FocusActivityAttributes.ContentState, staleDate: Date)
    func update(state: FocusActivityAttributes.ContentState, staleDate: Date)
    func end()
}

/// The real ActivityKit publisher.
@MainActor
final class ActivityKitPublisher: FocusActivityPublishing {
    private let log = Logger(subsystem: "com.frisfocus.app", category: "FocusActivity")
    private var activity: Activity<FocusActivityAttributes>?

    func start(attributes: FocusActivityAttributes, state: FocusActivityAttributes.ContentState, staleDate: Date) {
        guard activity == nil else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            log.debug("Live Activities disabled by the user; skipping start.")
            return
        }
        do {
            activity = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: staleDate),
                pushType: nil
            )
        } catch {
            log.error("Failed to start focus Live Activity: \(String(describing: error))")
        }
    }

    func update(state: FocusActivityAttributes.ContentState, staleDate: Date) {
        guard let activity else { return }
        let content = ActivityContent(state: state, staleDate: staleDate)
        Task { await activity.update(content) }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}

/// Builds the focus Live Activity payload and keeps one activity per
/// session. Kept as a singleton because the session lifecycle outlives
/// the focus screen.
@MainActor
final class FocusActivityManager {
    static let shared = FocusActivityManager(publisher: ActivityKitPublisher())

    private let publisher: FocusActivityPublishing
    /// Whether an activity is running for the current session.
    private(set) var isRunning = false
    /// The last content state handed to the system.
    private(set) var lastState: FocusActivityAttributes.ContentState?

    init(publisher: FocusActivityPublishing) {
        self.publisher = publisher
    }

    /// The content state for a session at this moment.
    static func contentState(
        startedAt: Date,
        plannedDuration: TimeInterval,
        leavesFallen: Int,
        canopyTotal: Int
    ) -> FocusActivityAttributes.ContentState {
        FocusActivityAttributes.ContentState(
            startedAt: startedAt,
            plannedDuration: plannedDuration,
            leavesFallen: min(leavesFallen, canopyTotal),
            canopyTotal: canopyTotal
        )
    }

    private static func staleDate(_ startedAt: Date, _ plannedDuration: TimeInterval) -> Date {
        startedAt.addingTimeInterval(plannedDuration + 60)
    }

    /// Starts a Live Activity for the given focus session. Safe to call
    /// when one is already running — it no-ops so we don't stack
    /// duplicates.
    func start(
        startedAt: Date,
        plannedDuration: TimeInterval,
        label: String?,
        canopyTotal: Int,
        leavesFallen: Int = 0
    ) {
        guard !isRunning else { return }
        isRunning = true
        let state = Self.contentState(
            startedAt: startedAt,
            plannedDuration: plannedDuration,
            leavesFallen: leavesFallen,
            canopyTotal: canopyTotal
        )
        lastState = state
        publisher.start(
            attributes: FocusActivityAttributes(label: label),
            state: state,
            staleDate: Self.staleDate(startedAt, plannedDuration)
        )
    }

    /// Pushes the latest leaf count to the running activity. Only call on
    /// real state changes (e.g. when a leaf falls).
    func update(
        startedAt: Date,
        plannedDuration: TimeInterval,
        leavesFallen: Int,
        canopyTotal: Int
    ) {
        guard isRunning else { return }
        let state = Self.contentState(
            startedAt: startedAt,
            plannedDuration: plannedDuration,
            leavesFallen: leavesFallen,
            canopyTotal: canopyTotal
        )
        lastState = state
        publisher.update(state: state, staleDate: Self.staleDate(startedAt, plannedDuration))
    }

    /// Ends the running activity so the lock screen doesn't keep a stale
    /// focus block after the session closes.
    func end() {
        guard isRunning else { return }
        isRunning = false
        lastState = nil
        publisher.end()
    }
}
