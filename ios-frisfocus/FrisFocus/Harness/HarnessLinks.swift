//
//  HarnessLinks.swift
//  FrisFocus
//
//  DEBUG ONLY. XCUITest can open a URL in the app but cannot tap a push
//  notification or deliver a universal link to an unsigned build. These
//  hooks hand the app exactly what iOS would, at the same entry points:
//
//   • `frisfocus://harness/push?route=circle&circleId=…` (foreground tap)
//     → `NotificationManager.handleTap(userInfo:)` with those keys, the
//     call `AppDelegate.userNotificationCenter(_:didReceive:)` makes.
//   • `-FFPushTap "route=circle&circleId=…"` (cold launch from a tap)
//     → the same call `application(_:didFinishLaunchingWithOptions:)`
//     makes with `launchOptions[.remoteNotification]`.
//   • `frisfocus://harness/open?url=<https…>` → the inner URL goes to the
//     app's own `onOpenURL` handling, as a universal link would.
//   • `frisfocus://harness/server?event=<name>` → another person acts on
//     the stub server (see `HarnessServerEvents`).
//
//  Only active under a UI test (`-FFHarness`).
//

#if DEBUG
import Foundation

enum HarnessLinks {
    private static func isHarnessURL(_ url: URL, path: String) -> Bool {
        TestHarness.isUITest
            && url.scheme?.lowercased() == InviteLink.scheme
            && url.host?.lowercased() == "harness"
            && url.path == path
    }

    private static func payload(fromQuery query: String?) -> [AnyHashable: Any] {
        var c = URLComponents()
        c.percentEncodedQuery = query
        var out: [AnyHashable: Any] = [:]
        for item in c.queryItems ?? [] { out[item.name] = item.value ?? "" }
        return out
    }

    /// A push payload delivered as a foreground tap.
    static func pushPayload(from url: URL) -> [AnyHashable: Any]? {
        guard isHarnessURL(url, path: "/push") else { return nil }
        return payload(fromQuery: URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedQuery)
    }

    /// A link the system would deliver to the app (e.g. the hosted invite page).
    static func forwardedURL(from url: URL) -> URL? {
        guard isHarnessURL(url, path: "/open"),
              let inner = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "url" })?.value else { return nil }
        return URL(string: inner)
    }

    /// `frisfocus://harness/server?event=<name>`: something happens on
    /// the stub server while the app runs (someone else acts), as a
    /// scenario defines it in `HarnessServerEvents`. True when handled.
    @discardableResult
    static func runServerEvent(from url: URL) -> Bool {
        guard isHarnessURL(url, path: "/server"),
              let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "event" })?.value,
              let event = HarnessServerEvents.all[name] else { return false }
        event(StubBackend.shared)
        StubBackend.shared.persist()
        return true
    }

    /// The push the app was cold-launched from, if the test asked for one.
    static var launchPushPayload: [AnyHashable: Any]? {
        guard TestHarness.isUITest, let query = TestHarness.argument(after: "-FFPushTap") else { return nil }
        return payload(fromQuery: query)
    }
}
#endif
