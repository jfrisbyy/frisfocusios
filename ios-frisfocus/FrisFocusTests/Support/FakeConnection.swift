//
//  FakeConnection.swift
//  FrisFocusTests
//
//  A connection-cost source a test drives by hand: a simulator cannot be
//  told it is on cellular, so the test says what the network looks like
//  and everything the app decides from it runs for real.
//

import Foundation
@testable import FrisFocus

final class FakeConnection: ConnectionCostMonitoring, @unchecked Sendable {
    private var handler: (@Sendable (Bool) -> Void)?
    private let initial: Bool

    /// `unmetered: false` is cellular (or a hotspot); true is Wi-Fi.
    init(unmetered: Bool) { initial = unmetered }

    func start(_ onChange: @escaping @Sendable (Bool) -> Void) {
        handler = onChange
        onChange(initial)
    }

    func cancel() { handler = nil }

    /// The network changed.
    func set(unmetered: Bool) { handler?(unmetered) }
}

/// Wi-Fi from the first moment.
func AlwaysCheapConnection() -> FakeConnection { FakeConnection(unmetered: true) }
