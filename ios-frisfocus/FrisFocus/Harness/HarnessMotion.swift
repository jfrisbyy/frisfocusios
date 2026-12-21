//
//  HarnessMotion.swift
//  FrisFocus
//
//  DEBUG ONLY. XCUITest has no way to shake the simulator, so a UI test
//  posts a Darwin notification ("com.frisfocus.harness.shake") and the
//  app hands its key window the very motion event UIKit delivers on a
//  real shake: `motionEnded(.motionShake, with:)`. From there the real
//  path runs unchanged (UIWindow override → .deviceDidShake → .onShake).
//

#if DEBUG
import Foundation
import UIKit

enum HarnessMotion {
    static let shakeNotification = "com.frisfocus.harness.shake"

    private static var listening = false

    /// Start listening for the test's shake. UI tests only.
    @MainActor
    static func listen() {
        guard !listening else { return }
        listening = true
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            nil,
            { _, _, _, _, _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { HarnessMotion.shake() }
                }
            },
            shakeNotification as CFString,
            nil,
            .deliverImmediately
        )
    }

    /// What UIKit does when the device is shaken: the key window gets the
    /// motion-ended event for a shake.
    @MainActor
    static func shake() {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        window?.motionEnded(.motionShake, with: nil)
    }
}
#endif
