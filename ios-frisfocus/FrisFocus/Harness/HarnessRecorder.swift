//
//  HarnessRecorder.swift
//  FrisFocus
//
//  DEBUG ONLY. Things the app hands to the system that a UI test can't
//  see land on (a URL opened in another app, say). Recorded here and
//  read back through the harness probe. Observable, so the probe
//  re-renders when something is recorded.
//

#if DEBUG
import Foundation
import Observation

@Observable
final class HarnessRecorder {
    static let shared = HarnessRecorder()

    /// URLs the app asked the system to open, in order.
    private(set) var openedURLs: [String] = []

    func recordOpened(_ url: URL) {
        guard TestHarness.isUITest else { return }
        openedURLs.append(url.absoluteString)
    }
}
#endif
