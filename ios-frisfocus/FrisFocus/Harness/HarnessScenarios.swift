//
//  HarnessScenarios.swift
//  FrisFocus
//
//  DEBUG ONLY. Named starting states for UI tests. Each scenario says
//  whether the person is signed in, what the stub server holds, what the
//  phone already holds, and any canned replies (RPCs, edge functions).
//
//  Add a scenario here when a test needs a new starting state; keep the
//  fixtures small and named so a failing test reads clearly.
//

#if DEBUG
import Foundation

struct HarnessScenario {
    var name: String
    var signedIn: Bool = false
    var seedBackend: (StubBackend) -> Void = { _ in }
    /// Runs after the harness wiped the install, before the app's own
    /// objects exist. Writes through a throwaway Store so the real one
    /// loads it from disk.
    var seedLocal: () -> Void = {}
    /// Canned RPC / function replies. Installed on every launch (they
    /// are code, not state).
    var installHandlers: (StubBackend) -> Void = { HarnessFixtures.installDefaultHandlers($0) }
}

enum HarnessScenarios {
    static func named(_ name: String) -> HarnessScenario {
        all[name] ?? HarnessScenario(name: name)
    }

    static let all: [String: HarnessScenario] = {
        var list: [HarnessScenario] = [
            // Brand-new install, signed out: the welcome screen.
            HarnessScenario(name: "fresh"),
            // Unit-test host: signed out, empty server.
            HarnessScenario(name: "unit"),
            // Signed in with a claimed handle and no season: the fork.
            HarnessScenario(
                name: "signedInNoSeason",
                signedIn: true,
                seedBackend: { HarnessFixtures.seedMe($0) },
                seedLocal: { HarnessFixtures.seedOnboardedNoSeason() }
            ),
            // Signed in, a live season with tasks, tour and lessons done: Home.
            HarnessScenario(
                name: "home",
                signedIn: true,
                seedBackend: { HarnessFixtures.seedMe($0) },
                seedLocal: { HarnessFixtures.seedHome() }
            ),
            // Home plus three friends and one parallel circle with one of them.
            HarnessScenario(
                name: "social",
                signedIn: true,
                seedBackend: { b in
                    HarnessFixtures.seedMe(b)
                    HarnessFixtures.seedFriends(b)
                    HarnessFixtures.seedCircle(b)
                },
                seedLocal: { HarnessFixtures.seedHome() }
            ),
            // A season on the phone and a stored refresh token the auth
            // server now rejects (401): the session-expired banner.
            HarnessScenario(
                name: "expiredSession",
                seedBackend: { HarnessFixtures.seedMe($0) },
                seedLocal: {
                    HarnessFixtures.seedHome()
                    TestHarness.keychain.set("revoked-refresh-token", forKey: "refresh_token")
                },
                installHandlers: { b in
                    HarnessFixtures.installDefaultHandlers(b)
                    b.onRoute { req, _ in
                        guard req.host == StubBackend.authHost, req.path == "/oauth/refresh" else { return nil }
                        return .json(["error": "invalid_grant"], status: 401)
                    }
                }
            ),
            // Home, but delete-account can't finish (one step fails).
            HarnessScenario(
                name: "deleteFails",
                signedIn: true,
                seedBackend: { HarnessFixtures.seedMe($0) },
                seedLocal: { HarnessFixtures.seedHome() },
                installHandlers: { b in
                    HarnessFixtures.installDefaultHandlers(b)
                    b.onFunction("delete-account") { _, _, _ in
                        .json(["ok": false, "error": "Some data couldn't be removed", "failed": ["storage proofs"]], status: 500)
                    }
                }
            ),
        ]
        list += HarnessExtraScenarios.list
        return Dictionary(list.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
    }()
}

/// Scenarios added by individual features live in extensions of this
/// type (one file per feature is fine) and are appended here.
enum HarnessExtraScenarios {
    /// Every feature's scenarios. An array of arrays, flattened: a long `+`
    /// chain of arrays takes the type-checker too long. Add yours here.
    static var list: [HarnessScenario] {
        let groups: [[HarnessScenario]] = [
            onboarding,
            sun,
            navigation,
            quickPath,
            plan,
            firstRun,
            routing,
            focus,
            agenda,
            needsYou,
            notes,
            milestones,
            seasonSetup,
            friends,
            season,
            circles,
            events,
            goldenHour,
            moderation,
            pacts,
            proofs,
            library,
            stories,
            profile,
            share,
            offline,
            quality,
            tappable,
            tappable2,
        ]
        return groups.flatMap { $0 }
    }
}

enum HarnessFixtures {
    typealias Row = [String: Any]

    static let maya = (id: "00000000-0000-4000-8000-0000000000a1", name: "Maya Reyes", handle: "maya")
    static let jun = (id: "00000000-0000-4000-8000-0000000000a2", name: "Jun Park", handle: "jun")
    static let ola = (id: "00000000-0000-4000-8000-0000000000a3", name: "Ola Bello", handle: "ola")
    static let circleId = "00000000-0000-4000-8000-0000000000c1"

    static func profile(_ id: String, _ name: String, _ handle: String) -> Row {
        ["id": id, "name": name, "username": handle, "email": "\(handle)@harness.test", "is_test": false]
    }

    static func seedMe(_ b: StubBackend) {
        b.insert("profiles", [profile(TestHarness.meId, TestHarness.meName, TestHarness.meHandle)])
    }

    static func seedFriends(_ b: StubBackend) {
        let people = [maya, jun, ola]
        b.insert("profiles", people.map { profile($0.id, $0.name, $0.handle) })
        b.insert("friendships", people.map { p in
            let a = min(TestHarness.meId, p.id), z = max(TestHarness.meId, p.id)
            return ["user_a": a, "user_b": z] as Row
        })
    }

    static func seedCircle(_ b: StubBackend) {
        b.insert("circles", [[
            "id": circleId, "owner_id": TestHarness.meId, "name": "Morning Pages",
            "type": "parallel", "timeframe_kind": "ongoing", "visibility": "private",
            "join_rule": "invite", "created_at": StubBackend.iso(Date().addingTimeInterval(-7 * 86_400)),
        ]])
        b.insert("circle_members", [
            ["circle_id": circleId, "user_id": TestHarness.meId, "role": "owner"],
            ["circle_id": circleId, "user_id": maya.id, "role": "member"],
        ])
        b.insert("circle_tasks", [
            ["circle_id": circleId, "title": "Write three pages", "position": 0, "point_value": 10],
            ["circle_id": circleId, "title": "Read one chapter", "position": 1, "point_value": 5],
        ])
    }

    /// Replies every scenario wants unless it overrides them.
    static func installDefaultHandlers(_ b: StubBackend) {
        b.onRPC("filter_not_blocked") { args, _, _ in
            .json((args["ids"] as? [String]) ?? (args["candidate_ids"] as? [String]) ?? [])
        }
        b.onRPC("get_season_cards") { _, _, _ in .json([]) }
        b.onRPC("discover_public_circles") { _, _, _ in .json([]) }
        b.onRPC("search_people") { _, _, _ in .json([]) }
        b.onRPC("match_contact_keys") { _, _, _ in .json([]) }
        b.onRPC("esengo_has_product") { _, _, _ in .json(false) }
        HarnessCircleHandlers.install(b)
        installAgeCheckFlag(b)
        installAuthServer(b)
    }

    /// Who a sign-in through the UI becomes: `-FFSignInAs <id>`, else the
    /// harness person. The name comes from their profile row when seeded.
    static var signInTarget: String { TestHarness.argument(after: "-FFSignInAs") ?? TestHarness.meId }

    /// Rork Auth: initiate → (the harness browser returns a code) → token.
    static func installAuthServer(_ b: StubBackend) {
        b.onRoute { req, backend in
            guard req.host == StubBackend.authHost else { return nil }
            switch req.path {
            case "/oauth/initiate":
                return .json(["auth_url": "https://auth.stub.frisfocus.test/authorize?state=harness", "state": "harness"])
            case "/oauth/token":
                let id = signInTarget
                let row = backend.rows("profiles").first { StubBackend.norm(StubBackend.str($0["id"])) == StubBackend.norm(id) }
                let name = (row?["name"] as? String) ?? (id == TestHarness.meId ? TestHarness.meName : "Sam Other")
                let email = (row?["email"] as? String) ?? "\(id.prefix(8))@harness.test"
                return .json([
                    "access_token": TestHarness.fakeJWT(sub: id, email: email, name: name),
                    "refresh_token": "stub-refresh-\(id)",
                    "user": ["id": id, "email": email, "name": name],
                ])
            case "/oauth/refresh":
                guard let token = TestHarness.keychain.string(forKey: "access_token"),
                      let sub = StubBackend.userId(fromAuthorization: "Bearer \(token)") else {
                    return .json(["error": "invalid_grant"], status: 401)
                }
                return .json(["access_token": TestHarness.fakeJWT(sub: sub, email: "\(sub.prefix(8))@harness.test", name: TestHarness.meName), "expires_in": 3600])
            default:
                return .error("no auth stub for \(req.path)", status: 404)
            }
        }
    }

    // MARK: Local state

    private static func markTeachingDone() {
        let d = UserDefaults.standard
        d.set(true, forKey: "walkthrough.mechanicsTour.done.v1")
        d.set(WalkthroughLesson.all.map(\.id), forKey: "walkthrough.seenLessons.v1")
        // Someone already using the app passed the age check on this install.
        d.set(true, forKey: "ageGate.passed.v1")
    }

    @MainActor
    static func seedOnboardedNoSeason() {
        markTeachingDone()
        UserDefaults.standard.set(AppMode.clean.rawValue, forKey: "appMode")
    }

    @MainActor
    static func seedHome() {
        markTeachingDone()
        let store = Store()
        store.currentSeason = Store.seedSeason()
        store.tasks = Store.seedTasks()
        store.todos = Store.seedTodos()
        store.logEntries = Store.seedLogEntries()
        store.folders = Store.seedFolders()
        store.notes = Store.seedNotes()
        store.flushPendingSaves()
        UserDefaults.standard.set(AppMode.clean.rawValue, forKey: "appMode")
    }
}
#endif
