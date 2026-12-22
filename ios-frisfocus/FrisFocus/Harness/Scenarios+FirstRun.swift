//
//  Scenarios+FirstRun.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the end of onboarding and the first
//  launches after it (VISION §2.4, §2.10, §4): the mechanics tour on a
//  first run, a cold launch with restorable credentials, a slow cloud
//  restore after sign-in, and claim name with the first-name handle
//  already taken.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let firstRun: [HarnessScenario] = [
        // The fork for someone who has never seen the mechanics tour:
        // signed in with a handle, no season, lessons seen (so no concept
        // sheet interrupts), the tour NOT done.
        HarnessScenario(
            name: "tourFirstRun",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: {
                let d = UserDefaults.standard
                d.set(WalkthroughLesson.all.map(\.id), forKey: "walkthrough.seenLessons.v1")
                d.set(true, forKey: "ageGate.passed.v1")
                d.set(AppMode.clean.rawValue, forKey: "appMode")
            }
        ),
        // A reinstall: nothing on the phone but the stored refresh token
        // (the keychain outlives an uninstall). The account (@sol) has a
        // season in the cloud. The auth server takes a few seconds to
        // answer the silent refresh, so the cold launch's in-between state
        // can be seen.
        HarnessScenario(
            name: "restoringAccount",
            seedBackend: { HarnessFixtures.seedReturningAccounts($0) },
            seedLocal: {
                TestHarness.keychain.set("stub-refresh-\(HarnessFixtures.seasoned.id)", forKey: "refresh_token")
            },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                HarnessFixtures.installRefreshByToken(b)
                b.delay("refresh", seconds: 4)
            }
        ),
        // Signed out on a phone that passed the age check; the returning
        // accounts of `signInReturning`, but the cloud season backup
        // answers only after 14 s, well past the 8 s sign-in wait.
        HarnessScenario(
            name: "signInSlowRestore",
            seedBackend: { HarnessFixtures.seedReturningAccounts($0) },
            seedLocal: { UserDefaults.standard.set(true, forKey: "ageGate.passed.v1") },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                b.delay("season_sync", seconds: 14)
            }
        ),
        // Claim name for Robin Harness, but someone else already holds
        // @robin: the suggestion has to walk on to a free one.
        HarnessScenario(
            name: "claimNameSuggest",
            signedIn: true,
            seedBackend: { b in
                b.insert("profiles", [HarnessFixtures.profile(HarnessFixtures.racer, "Robin Other", TestHarness.meHandle)])
            },
            seedLocal: { UserDefaults.standard.set(true, forKey: "ageGate.passed.v1") }
        ),
    ]
}

extension HarnessFixtures {
    /// `/oauth/refresh` that honours the stored refresh token itself
    /// (`stub-refresh-<userId>`), as the real auth server does, rather
    /// than the access token a reinstall no longer has.
    static func installRefreshByToken(_ b: StubBackend) {
        b.onRoute { req, backend in
            guard req.host == StubBackend.authHost, req.path == "/oauth/refresh" else { return nil }
            let token = (req.bodyJSON as? [String: Any])?["refresh_token"] as? String ?? ""
            guard token.hasPrefix("stub-refresh-") else { return .json(["error": "invalid_grant"], status: 401) }
            let id = String(token.dropFirst("stub-refresh-".count))
            let row = backend.rows("profiles").first { StubBackend.norm(StubBackend.str($0["id"])) == StubBackend.norm(id) }
            let name = (row?["name"] as? String) ?? "Sam Other"
            let email = (row?["email"] as? String) ?? "\(id.prefix(8))@harness.test"
            return .json([
                "access_token": TestHarness.fakeJWT(sub: id, email: email, name: name),
                "expires_in": 3600,
            ])
        }
    }
}
#endif
