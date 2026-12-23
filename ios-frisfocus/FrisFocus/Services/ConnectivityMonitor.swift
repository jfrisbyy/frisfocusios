//
//  ConnectivityMonitor.swift
//  FrisFocus
//
//  Whether the phone can reach the network at all (VISION §28). It only
//  drives a calm line on social surfaces and the season conversation;
//  nothing in the app is blocked by it, because every action that needs
//  the network already queues and retries on its own.
//

import Foundation
import Network
import Observation

@Observable
@MainActor
final class ConnectivityMonitor {
    static let shared = ConnectivityMonitor()

    /// The line shown wherever something would wait for the network.
    static let offlineLine = "You're offline. This will send when you're back."

    /// True while the phone has no usable network path.
    private(set) var isOffline = false

    @ObservationIgnored private var monitor: NWPathMonitor?
    @ObservationIgnored private var harnessObserver: NSObjectProtocol?

    private init() {
        #if DEBUG
        // Under the harness the simulator's real network says nothing about
        // the test: the stub server's offline switch is the connection.
        if TestHarness.isActive {
            isOffline = StubBackend.shared.isOffline
            harnessObserver = NotificationCenter.default.addObserver(
                forName: StubBackend.offlineDidChange, object: nil, queue: .main
            ) { [weak self] note in
                let offline = note.userInfo?["offline"] as? Bool ?? false
                MainActor.assumeIsolated { self?.isOffline = offline }
            }
            return
        }
        #endif
        let monitor = NWPathMonitor()
        self.monitor = monitor
        monitor.pathUpdateHandler = { [weak self] path in
            let offline = path.status != .satisfied
            Task { @MainActor in self?.isOffline = offline }
        }
        monitor.start(queue: DispatchQueue(label: "frisfocus.connectivity"))
    }
}
