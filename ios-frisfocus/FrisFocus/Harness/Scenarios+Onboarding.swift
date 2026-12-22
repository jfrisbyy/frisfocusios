//
//  Scenarios+Onboarding.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the onboarding tests (VISION §2):
//  returning accounts with and without a season, the claim-name step,
//  and the fork with a saved season conversation.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let onboarding: [HarnessScenario] = [
        // Signed out on a phone that passed the age check. The stub server
        // holds two returning accounts: one with a handle and a synced
        // season, one with a handle and no season. Sign in with
        // `-FFSignInAs` to pick one (any other id has no profile at all).
        HarnessScenario(
            name: "signInReturning",
            seedBackend: { b in
                HarnessFixtures.seedReturningAccounts(b)
            },
            seedLocal: { UserDefaults.standard.set(true, forKey: "ageGate.passed.v1") }
        ),
        // A brand-new install, signed out; the stub server holds an
        // account whose profile records a passed age check (from another
        // phone) and one without.
        HarnessScenario(
            name: "freshWithAccounts",
            seedBackend: { b in
                HarnessFixtures.seedReturningAccounts(b)
            }
        ),
        // Signed in, no profile yet: the claim-name step. @maya is taken.
        HarnessScenario(
            name: "claimName",
            signedIn: true,
            seedBackend: { b in
                b.insert("profiles", [HarnessFixtures.profile(HarnessFixtures.maya.id, HarnessFixtures.maya.name, HarnessFixtures.maya.handle)])
            },
            seedLocal: { UserDefaults.standard.set(true, forKey: "ageGate.passed.v1") },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                // Availability answers take a moment, as they do on a phone,
                // so the Checking badge is on screen long enough to see.
                b.delay("profiles", seconds: 1.0)
            }
        ),
        // Claim name, but whatever handle is saved is grabbed by someone
        // else between the availability check and the save.
        HarnessScenario(
            name: "claimNameRace",
            signedIn: true,
            seedBackend: { b in
                b.insert("profiles", [HarnessFixtures.profile(HarnessFixtures.maya.id, HarnessFixtures.maya.name, HarnessFixtures.maya.handle)])
            },
            seedLocal: { UserDefaults.standard.set(true, forKey: "ageGate.passed.v1") },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                b.onRoute { req, backend in
                    guard req.host == StubBackend.supabaseHost, req.method == "POST",
                          req.path == "/rest/v1/profiles" else { return nil }
                    let body = req.bodyJSON
                    let row = (body as? [String: Any]) ?? (body as? [[String: Any]])?.first
                    guard let handle = row?["username"] as? String else { return nil }
                    // Someone else takes it first; the unique index refuses ours.
                    backend.insert("profiles", [HarnessFixtures.profile(HarnessFixtures.racer, "Quick Racer", handle)])
                    return .json([
                        "code": "23505",
                        "message": "duplicate key value violates unique constraint \"profiles_username_key\"",
                        "details": "Key (username)=(\(handle)) already exists.",
                        "hint": NSNull(),
                    ], status: 409)
                }
            }
        ),
        // The fork, with a season conversation put down halfway.
        HarnessScenario(
            name: "forkSavedConversation",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: {
                HarnessFixtures.seedOnboardedNoSeason()
                SeasonSetupResumeStore.save(SetupConversationSnapshot(
                    history: [], currentMessage: "What does a good week look like right now?",
                    lastAnswer: nil, priorMessage: nil, threads: [], teaching: nil,
                    arcProgress: 0.3, userTurns: 2, savedAt: Date()
                ))
            }
        ),
    ]
}

extension HarnessFixtures {
    /// A returning account with a handle and a season synced to the cloud.
    static let seasoned = (id: "00000000-0000-4000-8000-0000000000d1", name: "Sol Seasoned", handle: "sol")
    /// A returning account with a handle and no season.
    static let handleOnly = (id: "00000000-0000-4000-8000-0000000000d2", name: "Hana Handle", handle: "hana")
    /// Someone with no profile at all (a first sign-in).
    static let newcomer = "00000000-0000-4000-8000-0000000000d3"
    /// Whoever grabs a handle mid-save in `claimNameRace`.
    static let racer = "00000000-0000-4000-8000-0000000000d4"

    @MainActor
    static func seedReturningAccounts(_ b: StubBackend) {
        var sol = profile(seasoned.id, seasoned.name, seasoned.handle)
        sol["age_check_passed"] = true
        var hana = profile(handleOnly.id, handleOnly.name, handleOnly.handle)
        hana["age_check_passed"] = true
        b.insert("profiles", [sol, hana])

        let encoder = JSONEncoder()
        func payload<T: Encodable>(_ value: T) -> String {
            String(data: try! encoder.encode(value), encoding: .utf8)!
        }
        let stamp = StubBackend.iso(Date().addingTimeInterval(-3600))
        b.insert("season_sync", [
            ["user_id": seasoned.id, "slice_key": "season", "payload": payload(Store.seedSeason()), "updated_at": stamp],
            ["user_id": seasoned.id, "slice_key": "tasks", "payload": payload(Store.seedTasks()), "updated_at": stamp],
        ])
    }

    /// `my_age_check_passed` / `record_age_check_passed`: the caller's own
    /// profile flag, as the database functions do it.
    static func installAgeCheckFlag(_ b: StubBackend) {
        b.onRPC("my_age_check_passed") { _, userId, backend in
            guard let userId else { return .error("not signed in", status: 401) }
            let row = backend.rows("profiles").first { StubBackend.norm(StubBackend.str($0["id"])) == StubBackend.norm(userId) }
            return .json((row?["age_check_passed"] as? Bool) ?? false)
        }
        b.onRPC("record_age_check_passed") { _, userId, backend in
            guard let userId else { return .error("not signed in", status: 401) }
            let rows = backend.rows("profiles").map { row -> Row in
                guard StubBackend.norm(StubBackend.str(row["id"])) == StubBackend.norm(userId) else { return row }
                var r = row
                r["age_check_passed"] = true
                return r
            }
            backend.setRows("profiles", rows)
            return .empty()
        }
    }
}
#endif
