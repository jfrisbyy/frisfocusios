//
//  TestHarness.swift
//  FrisFocus
//
//  DEBUG ONLY. The switch that puts the app on the stub backend with a
//  known starting state, for UI tests (launch arguments) and unit tests
//  (automatic under XCTest). None of this file exists in a Release build,
//  and every call site is wrapped in `#if DEBUG`.
//
//  UI tests launch with:
//      -FFHarness                 use the stub backend (required)
//      -FFScenario <name>         which starting state (default "fresh")
//      -FFReset                   wipe local data and reseed (first launch of a test)
//      -FFOffline                 every request fails as if offline
//      -FFFail <name>             that table / rpc / function returns 500 (repeatable)
//      -FFNow <ISO8601>           (read by scenarios that need a fixed clock)
//      -FFActAs <userId>          sign in as that person (keeps the stub server)
//
//  Launching without -FFReset keeps the previous launch's local data and
//  stub-server state, so a test can relaunch to prove something persisted.
//

#if DEBUG
import Foundation
import UIKit

nonisolated enum TestHarness {
    static let arguments = ProcessInfo.processInfo.arguments
    static let environment = ProcessInfo.processInfo.environment

    /// Launched by a UI test with `-FFHarness`.
    static let isUITest = arguments.contains("-FFHarness")
    /// Hosting the unit-test bundle.
    static let isUnitTest = environment["XCTestConfigurationFilePath"] != nil && !isUITest
    static let isActive = isUITest || isUnitTest

    static func argument(after flag: String) -> String? {
        guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
        return arguments[i + 1]
    }

    static var scenarioName: String {
        argument(after: "-FFScenario") ?? (isUnitTest ? "unit" : "fresh")
    }

    static var shouldReset: Bool { isUnitTest || arguments.contains("-FFReset") }

    /// Stand-in for the Keychain (unsigned simulator builds can't use it).
    static let keychain: UserDefaults = UserDefaults(suiteName: "frisfocus.harness.keychain")!

    /// The session the Supabase client uses under the harness.
    static let stubSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self] + (config.protocolClasses ?? [])
        return URLSession(configuration: config)
    }()

    /// The signed-in test person.
    static let meId = "00000000-0000-4000-8000-000000000001"
    static let meEmail = "me@harness.test"
    static let meName = "Robin Harness"
    static let meHandle = "robin"

    private static var booted = false

    /// Runs once, before any app object is created.
    @MainActor
    static func bootIfNeeded() {
        guard isActive, !booted else { return }
        booted = true
        URLProtocol.registerClass(StubURLProtocol.self)

        let backend = StubBackend.shared
        let support = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("FFHarness", isDirectory: true)
        backend.persistenceURL = isUnitTest ? nil : support.appendingPathComponent("backend.json")

        let scenario = HarnessScenarios.named(scenarioName)
        if shouldReset {
            wipeLocalState()
            backend.reset()
            scenario.installHandlers(backend)
            scenario.seedBackend(backend)
            if scenario.signedIn { signIn() }
            scenario.seedLocal()
            backend.persist()
        } else {
            backend.restore()
            scenario.installHandlers(backend)
        }
        // `-FFActAs <userId>`: this launch is that person's phone, on the
        // same stub server (the other side of a two-person flow).
        if let who = argument(after: "-FFActAs") {
            let row = backend.rows("profiles").first { StubBackend.norm(StubBackend.str($0["id"])) == StubBackend.norm(who) }
            signIn(userId: who, email: StubBackend.str(row?["email"]) ?? "\(who)@harness.test",
                   name: StubBackend.str(row?["name"]) ?? "Someone")
        }
        if arguments.contains("-FFOffline") { backend.setOffline(true) }
        // `-FFFail <table|rpc|function>` (repeatable): that call returns a 500.
        for (i, arg) in arguments.enumerated() where arg == "-FFFail" && i + 1 < arguments.count {
            backend.fail(arguments[i + 1])
        }
        // A reset launch starts with nothing on the pasteboard, so a test
        // can tell what the app itself copied.
        if isUITest, shouldReset { UIPasteboard.general.items = [] }
        if isUITest { UIView.setAnimationsEnabled(!arguments.contains("-FFNoAnimations")) }
        if isUITest { HarnessMotion.listen() }
        if isUITest { HarnessServerEvents.scheduleFromLaunchArguments() }
        if isUITest { HarnessPendingCenter.install() }
        if isUITest { HarnessConnectivity.listen() }
    }

    /// A signed-in session: a far-future, unsigned JWT the stub trusts.
    static func signIn(userId: String = meId, email: String = meEmail, name: String = meName) {
        keychain.set(fakeJWT(sub: userId, email: email, name: name), forKey: "access_token")
        keychain.set("stub-refresh-token", forKey: "refresh_token")
    }

    static func fakeJWT(sub: String, email: String, name: String, expiresIn: TimeInterval = 10 * 365 * 86_400) -> String {
        func b64(_ obj: [String: Any]) -> String {
            let data = try! JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
            return data.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        let header = b64(["alg": "none", "typ": "JWT"])
        let payload = b64(["sub": sub, "email": email, "name": name, "exp": Int(Date().timeIntervalSince1970 + expiresIn)])
        return "\(header).\(payload).stub"
    }

    /// Erase everything the app keeps on this install.
    static func wipeLocalState() {
        if let bundleId = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleId)
        }
        keychain.removePersistentDomain(forName: "frisfocus.harness.keychain")
        // The unit-test host shares its sandbox with XCTest; leave files alone there.
        guard isUITest else { return }
        let fm = FileManager.default
        for dir in [FileManager.SearchPathDirectory.documentDirectory, .applicationSupportDirectory, .cachesDirectory] {
            guard let url = fm.urls(for: dir, in: .userDomainMask).first,
                  let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else { continue }
            for item in items { try? fm.removeItem(at: item) }
        }
        let tmp = fm.temporaryDirectory
        for item in (try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil)) ?? [] {
            try? fm.removeItem(at: item)
        }
    }
}
#endif
