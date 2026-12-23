//
//  HarnessPasteboard.swift
//  FrisFocus
//
//  DEBUG ONLY. A UI test can't read the app's pasteboard without a paste
//  prompt, so under the UI harness a screen can carry one invisible
//  element ("harness.pasteboard") whose value is the URL or text on the
//  general pasteboard, re-read twice a second (copying from the share
//  sheet doesn't re-render the screen).
//

#if DEBUG
import SwiftUI
import UIKit

struct HarnessPasteboardProbe: ViewModifier {
    func body(content: Content) -> some View {
        if TestHarness.isUITest {
            content.overlay(alignment: .bottomTrailing) {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    Text(" ")
                        .font(.system(size: 1))
                        .frame(width: 1, height: 1)
                        .allowsHitTesting(false)
                        .accessibilityElement()
                        .accessibilityLabel("harness pasteboard")
                        .accessibilityValue(UIPasteboard.general.url?.absoluteString ?? UIPasteboard.general.string ?? "")
                        .accessibilityIdentifier("harness.pasteboard")
                }
            }
        } else {
            content
        }
    }
}

/// URLs the app handed to the system (`HarnessRecorder`), one per line,
/// on an invisible "harness.openedURLs" element.
struct HarnessOpenedURLsProbe: ViewModifier {
    func body(content: Content) -> some View {
        if TestHarness.isUITest {
            content.overlay(alignment: .bottomTrailing) {
                Text(" ")
                    .font(.system(size: 1))
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
                    .accessibilityElement()
                    .accessibilityLabel("harness opened URLs")
                    .accessibilityValue(HarnessRecorder.shared.openedURLs.joined(separator: "\n"))
                    .accessibilityIdentifier("harness.openedURLs")
            }
        } else {
            content
        }
    }
}

/// What the stub server holds about my relationships, as JSON on an
/// invisible "harness.server" element (re-read twice a second): who I
/// reported, blocked, muted and cheered, my friends, and the tier I set
/// for each friend ("<id>:<tier>").
struct HarnessServerProbe: ViewModifier {
    static func snapshot() -> String {
        let b = StubBackend.shared
        let me = StubBackend.norm(TestHarness.meId) ?? ""
        func ids(_ table: String, mine: String, other: String) -> [String] {
            b.rows(table).filter { (StubBackend.norm(StubBackend.str($0[mine])) ?? "") == me }
                .compactMap { StubBackend.str($0[other]) }.sorted()
        }
        let friends = b.rows("friendships").compactMap { row -> String? in
            let a = StubBackend.norm(StubBackend.str(row["user_a"])) ?? ""
            let z = StubBackend.norm(StubBackend.str(row["user_b"])) ?? ""
            return a == me ? z : (z == me ? a : nil)
        }.sorted()
        var obj: [String: Any] = HarnessCircleHandlers.probeEntries(b)
        obj.merge(HarnessPactsProbe.entries(b)) { a, _ in a }
        obj.merge(HarnessStoriesProbe.entries(b)) { a, _ in a }
        obj.merge(HarnessShareProbe.entries(b)) { a, _ in a }
        let base: [String: Any] = [
            "reported": ids("reports", mine: "reporter_id", other: "reported_user_id"),
            "blocked": ids("blocks", mine: "blocker_id", other: "blocked_id"),
            "muted": ids("mutes", mine: "muter_id", other: "muted_id"),
            "friends": friends,
            // Each report I filed, as "reported|story|goldenHourPost|status|reason|note".
            "reportRows": b.rows("reports")
                .filter { (StubBackend.norm(StubBackend.str($0["reporter_id"])) ?? "") == me }
                .map { r in
                    ["reported_user_id", "story_post_id", "golden_hour_post_id", "status", "reason", "details"]
                        .map { StubBackend.str(r[$0]) ?? "-" }.joined(separator: "|")
                }.sorted(),
            "cheered": ids("cheers", mine: "sender_id", other: "recipient_id"),
            "tiers": b.rows("share_tiers")
                .filter { (StubBackend.norm(StubBackend.str($0["owner_id"])) ?? "") == me }
                .map { "\(StubBackend.str($0["friend_id"]) ?? ""):\(StubBackend.str($0["tier"]) ?? "")" }.sorted(),
        ]
        obj.merge(base) { a, _ in a }
        let data = (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    func body(content: Content) -> some View {
        if TestHarness.isUITest {
            content.overlay(alignment: .bottomLeading) {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    Text(" ")
                        .font(.system(size: 1))
                        .frame(width: 1, height: 1)
                        .allowsHitTesting(false)
                        .accessibilityElement()
                        .accessibilityLabel("harness server")
                        .accessibilityValue(Self.snapshot())
                        .accessibilityIdentifier("harness.server")
                }
            }
        } else {
            content
        }
    }
}

extension View {
    func harnessServerProbe() -> some View { modifier(HarnessServerProbe()) }
    func harnessPasteboardProbe() -> some View { modifier(HarnessPasteboardProbe()) }
    func harnessOpenedURLsProbe() -> some View { modifier(HarnessOpenedURLsProbe()) }
}
#endif
