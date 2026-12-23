//
//  PerfSignpost.swift
//  FrisFocus
//
//  Times the moves the speed bar cares about (VISION §30): from the tap
//  that starts a move to the moment its destination is on screen and has
//  stopped moving. Each move is an `os_signpost` interval (visible in
//  Instruments, category "quality"), and the last few durations are kept so
//  the UI test can read them without the cost of its own queries.
//
//  Moves: "homeToFriends" (profile card's Friends tile -> Friends page up),
//  "openProfile" (profile card's header -> My profile page up).
//

import os
import UIKit

@MainActor
enum PerfSignpost {
    private static let log = OSLog(subsystem: "com.frisfocus.app", category: "quality")
    private static var open: [String: (start: ContinuousClock.Instant, id: OSSignpostID)] = [:]

    /// Finished moves, newest last: milliseconds per move name.
    private(set) static var durationsMs: [String: [Double]] = [:]

    /// The tap that starts `move`.
    static func begin(_ move: String) {
        let id = OSSignpostID(log: log)
        open[move] = (ContinuousClock.now, id)
        os_signpost(.begin, log: log, name: "move", signpostID: id, "%{public}s", move)
    }

    /// The destination's content has been built and is appearing. The move
    /// ends once the system transition carrying it (a sheet or full-screen
    /// cover) has finished, or on the next turn of the run loop if there is
    /// none. A move that was never begun (the page opened another way) is ignored.
    static func destinationAppeared(_ move: String) {
        guard let started = open[move] else { return }
        durationsMs[move + ".built", default: []].append(milliseconds(since: started.start))
        DispatchQueue.main.async {
            if let coordinator = topViewController()?.transitionCoordinator {
                coordinator.animate(alongsideTransition: nil) { _ in
                    Task { @MainActor in end(move) }
                }
            } else {
                end(move)
            }
        }
    }

    private static func end(_ move: String) {
        guard let started = open.removeValue(forKey: move) else { return }
        os_signpost(.end, log: log, name: "move", signpostID: started.id, "%{public}s", move)
        durationsMs[move, default: []].append(milliseconds(since: started.start))
    }

    private static func milliseconds(since start: ContinuousClock.Instant) -> Double {
        let d = ContinuousClock.now - start
        return (Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18) * 1000
    }

    private static func topViewController() -> UIViewController? {
        var top = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
