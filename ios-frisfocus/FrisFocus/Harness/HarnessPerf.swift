//
//  HarnessPerf.swift
//  FrisFocus
//
//  DEBUG ONLY. Shows `PerfSignpost`'s finished moves to a UI test as JSON on
//  an invisible "harness.perf" element, e.g. {"homeToFriends":[212.4,...]}.
//

#if DEBUG
import SwiftUI

struct HarnessPerfProbe: ViewModifier {
    @MainActor static func snapshot() -> String {
        let data = (try? JSONSerialization.data(withJSONObject: PerfSignpost.durationsMs, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    func body(content: Content) -> some View {
        if TestHarness.isUITest {
            content.overlay(alignment: .bottomTrailing) {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    Text(" ")
                        .font(.system(size: 1))
                        .frame(width: 1, height: 1)
                        .allowsHitTesting(false)
                        .accessibilityElement()
                        .accessibilityLabel("harness perf")
                        .accessibilityValue(Self.snapshot())
                        .accessibilityIdentifier("harness.perf")
                }
            }
        } else {
            content
        }
    }
}

extension View {
    func harnessPerfProbe() -> some View { modifier(HarnessPerfProbe()) }
}
#endif
