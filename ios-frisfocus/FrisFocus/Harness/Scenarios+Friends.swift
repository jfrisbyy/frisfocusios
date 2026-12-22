//
//  Scenarios+Friends.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for Friends and discovery (VISION §13, §14),
//  plus the stub server's answers to the friend RPCs, worked out from the
//  stub tables the way the real functions do (friendship, blocks both ways,
//  test accounts hidden, a missing tier reads Open).
//
//  People (besides `social`'s Maya, Jun and Ola, all friends):
//   • Theo   — a stranger (from the routing scenarios); email theo@harness.test
//   • Pia    — asked to be my friend (incoming request)
//   • Quinn  — I asked them (outgoing request)
//   • Sky    — a friend of Maya and Jun (2 in common), with a season card
//   • Lee    — a friend of Ola (1 in common)
//   • Nia    — the newest member; her phone is in my contacts
//   • Bo     — a friend of Maya whom I blocked: never suggested
//   • Tess   — a test account and a friend of Maya: never anywhere
//   • Ren    — opted into Near you, one cell from my area
//

#if DEBUG
import CryptoKit
import Foundation

extension HarnessExtraScenarios {
    typealias Person = (id: String, name: String, handle: String)

    static let pia: Person = ("00000000-0000-4000-8000-0000000000b3", "Pia Moreno", "pia")
    static let quinn: Person = ("00000000-0000-4000-8000-0000000000b4", "Quinn Hale", "quinn")
    static let sky: Person = ("00000000-0000-4000-8000-0000000000b5", "Sky Moss", "sky")
    static let lee: Person = ("00000000-0000-4000-8000-0000000000b6", "Lee Ford", "lee")
    static let nia: Person = ("00000000-0000-4000-8000-0000000000b7", "Nia Cole", "nia")
    static let bo: Person = ("00000000-0000-4000-8000-0000000000b8", "Bo Banks", "bo")
    static let tess: Person = ("00000000-0000-4000-8000-0000000000b9", "Tess Tester", "tess")
    static let ren: Person = ("00000000-0000-4000-8000-0000000000ba", "Ren Okafor", "ren")
    static let mayaPactId = "00000000-0000-4000-8000-0000000007a1"
    static let myArea = "a60:-148"

    private static func ago(_ days: Double) -> String { StubBackend.iso(Date().addingTimeInterval(-days * 86_400)) }

    private static func pair(_ x: String, _ y: String) -> HarnessFixtures.Row {
        ["user_a": min(x, y), "user_b": max(x, y)]
    }

    private static func person(_ p: Person, joinedDaysAgo: Double, extra: HarnessFixtures.Row = [:]) -> HarnessFixtures.Row {
        var row = HarnessFixtures.profile(p.id, p.name, p.handle)
        row["created_at"] = ago(joinedDaysAgo)
        for (k, v) in extra { row[k] = v }
        return row
    }

    /// Season card JSON as the owner's phone publishes it.
    private static func card(_ season: String, mood: String, intention: String) -> String {
        let start = SyncDates.iso(Date().addingTimeInterval(-11 * 86_400))
        let obj: [String: Any] = [
            "seasonName": season, "seasonStartDate": start, "seasonLengthDays": 60,
            "moodLine": mood, "intention": intention, "lifetimeDays": 40,
            "milestones": [["title": "First draft", "weekNumber": 2, "isDone": true]],
        ]
        let data = try! JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    /// `social`, plus requests both ways, people to discover, a blocked
    /// person, a test account, season cards and tiers, and a pact with Maya.
    static func seedFriendsWorld(_ b: StubBackend, nearYou: Bool) {
        let f = HarnessFixtures.self
        f.seedMe(b)
        f.seedFriends(b)
        f.seedCircle(b)
        // Ola is in Morning Pages too, so her Open-tier day has a shape.
        b.insert("circle_members", [["circle_id": f.circleId, "user_id": f.ola.id, "role": "member"]])
        b.insert("profiles", [
            person(theo, joinedDaysAgo: 30),
            person(pia, joinedDaysAgo: 20),
            person(quinn, joinedDaysAgo: 19),
            person(sky, joinedDaysAgo: 15),
            person(lee, joinedDaysAgo: 14),
            person(nia, joinedDaysAgo: 1),
            person(bo, joinedDaysAgo: 2),
            person(tess, joinedDaysAgo: 0.5, extra: ["is_test": true]),
        ])
        if nearYou {
            b.insert("profiles", [person(ren, joinedDaysAgo: 40, extra: ["area_key": "a60:-147", "area_name": "Anchorage"])])
            b.setRows("profiles", b.rows("profiles").map { row in
                guard StubBackend.norm(StubBackend.str(row["id"])) == StubBackend.norm(TestHarness.meId) else { return row }
                var mine = row
                mine["area_key"] = myArea
                mine["area_name"] = "Anchorage"
                return mine
            })
        }
        b.insert("friendships", [
            pair(f.maya.id, f.jun.id),
            pair(sky.id, f.maya.id), pair(sky.id, f.jun.id),
            pair(lee.id, f.ola.id),
            pair(bo.id, f.maya.id), pair(tess.id, f.maya.id),
        ])
        b.insert("blocks", [["blocker_id": TestHarness.meId, "blocked_id": bo.id]])
        b.insert("friend_requests", [
            ["requester_id": pia.id, "addressee_id": TestHarness.meId, "status": "pending", "created_at": ago(0.2)],
            ["requester_id": TestHarness.meId, "addressee_id": quinn.id, "status": "pending", "created_at": ago(0.3)],
        ])
        b.insert("contact_keys", [["user_id": nia.id, "phone_hash": ContactsMatchService.phoneHash("5550107788")]])
        b.insert("season_cards", [
            ["user_id": f.maya.id, "card": card("Studio Season", mood: "loving the early light", intention: "Finish the record")],
            ["user_id": f.jun.id, "card": card("Marathon Season", mood: "legs are tired", intention: "Run a sub-four")],
            ["user_id": sky.id, "card": card("Garden Season", mood: "dirt under my nails", intention: "Grow our food")],
        ])
        // Maya shows me her full day; Jun keeps it quiet; Ola never chose (Open).
        b.insert("share_tiers", [
            ["owner_id": f.maya.id, "friend_id": TestHarness.meId, "tier": "full"],
            ["owner_id": f.jun.id, "friend_id": TestHarness.meId, "tier": "quiet"],
        ])
        // Maya finished one of the circle's tasks today.
        if let task = b.rows("circle_tasks").first(where: { ($0["title"] as? String) == "Write three pages" }) {
            b.insert("circle_task_completions", [[
                "circle_id": f.circleId, "task_id": task["id"] ?? "", "user_id": f.maya.id,
                "completed_on": SyncDates.dayKey(Date()), "created_at": ago(0.1),
            ]])
        }
        b.insert("pacts", [[
            "id": mayaPactId, "proposer_id": TestHarness.meId, "partner_id": f.maya.id,
            "title": "Ten-minute stretch", "duration_days": 14, "status": "active",
            "start_date": SyncDates.dayKey(Date().addingTimeInterval(-3 * 86_400)), "created_at": ago(3),
        ]])
        b.insert("pact_tasks", [["pact_id": mayaPactId, "title": "Stretch ten minutes", "position": 0]])
        // A story from Maya an hour ago.
        b.insert("story_posts", [[
            "author_id": f.maya.id, "caption": "Studio, first light", "created_at": ago(0.04),
        ]])
    }

    static let friends: [HarnessScenario] = [
        profilePreview,
        HarnessScenario(
            name: "friends",
            signedIn: true,
            seedBackend: { seedFriendsWorld($0, nearYou: false) },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: installFriendsHandlers
        ),
        // `friends`, with Near you on for me and Ren nearby.
        HarnessScenario(
            name: "friendsNearYou",
            signedIn: true,
            seedBackend: { seedFriendsWorld($0, nearYou: true) },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: installFriendsHandlers
        ),
        // Everyone on the app is already my friend: nothing to discover.
        HarnessScenario(
            name: "discoverEmpty",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
            },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: installFriendsHandlers
        ),
        // No friends yet; Theo and Nia to suggest, Bo blocked, Tess a test account.
        HarnessScenario(
            name: "pymk",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                b.insert("profiles", [
                    person(theo, joinedDaysAgo: 3), person(nia, joinedDaysAgo: 1), person(sky, joinedDaysAgo: 4),
                    person(bo, joinedDaysAgo: 2), person(tess, joinedDaysAgo: 0.5, extra: ["is_test": true]),
                ])
                b.insert("blocks", [["blocker_id": TestHarness.meId, "blocked_id": bo.id]])
            },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: installFriendsHandlers
        ),
        // No friends, and the only other people are blocked or test accounts.
        HarnessScenario(
            name: "pymkNone",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                b.insert("profiles", [
                    person(bo, joinedDaysAgo: 2), person(tess, joinedDaysAgo: 0.5, extra: ["is_test": true]),
                ])
                b.insert("blocks", [["blocker_id": TestHarness.meId, "blocked_id": bo.id]])
            },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: installFriendsHandlers
        ),
    ]

    /// `home`, with an intention, a status line, one task done today
    /// ("Morning prayer + reading") and one still open ("Wash face · brush teeth").
    static let profilePreview = HarnessScenario(
        name: "profilePreview",
        signedIn: true,
        seedBackend: { HarnessFixtures.seedMe($0) },
        seedLocal: {
            HarnessFixtures.seedHome()
            let store = Store()
            store.currentSeason.intention = "Finish the album"
            store.currentSeason.moodLine = "steady and slow"
            if let done = store.tasks.first(where: { $0.title == "Morning prayer + reading" }) {
                store.logEntries.append(LogEntry(date: Date(), taskId: done.id, pointsEarned: done.pointValue,
                                                 title: done.title))
            }
            store.flushPendingSaves()
        }
    )

    static func installFriendsHandlers(_ b: StubBackend) {
        HarnessFixtures.installDefaultHandlers(b)
        HarnessFriendsBackend.install(b)
    }
}

/// The friend RPCs and the profiles read rule, answered from stub tables.
enum HarnessFriendsBackend {
    typealias Row = StubBackend.JSONRow

    private static func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }

    static func isTest(_ row: Row) -> Bool { (row["is_test"] as? Bool) == true }

    static func blocked(_ x: String, _ y: String, _ b: StubBackend) -> Bool {
        b.rows("blocks").contains {
            (s($0["blocker_id"]) == s(x) && s($0["blocked_id"]) == s(y))
                || (s($0["blocker_id"]) == s(y) && s($0["blocked_id"]) == s(x))
        }
    }

    static func friendIds(of id: String, _ b: StubBackend) -> Set<String> {
        Set(b.rows("friendships").compactMap { row -> String? in
            if s(row["user_a"]) == s(id) { return s(row["user_b"]) }
            if s(row["user_b"]) == s(id) { return s(row["user_a"]) }
            return nil
        })
    }

    static func profile(_ id: String, _ b: StubBackend) -> Row? {
        b.rows("profiles").first { s($0["id"]) == s(id) }
    }

    /// Visible to `me` in discovery: not me, not a test account, no block.
    static func discoverable(_ row: Row, me: String?, _ b: StubBackend) -> Bool {
        guard let me else { return false }
        let id = s(row["id"])
        return id != s(me) && !isTest(row) && !blocked(me, id, b)
    }

    static func publicColumns(_ row: Row) -> Row {
        var out: Row = [:]
        for key in ["id", "name", "username", "avatar_url", "header_url", "area_key", "area_name"] {
            out[key] = row[key] ?? NSNull()
        }
        return out
    }

    static func sha(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func install(_ b: StubBackend) {
        // profiles: test accounts are hidden from everyone but themselves.
        b.readPolicy("profiles") { row, caller in
            !isTest(row) || (caller.map { s(row["id"]) == s($0) } ?? false)
        }

        b.onRPC("filter_not_blocked") { args, me, b in
            let ids = (args["candidate_ids"] as? [String]) ?? (args["ids"] as? [String]) ?? []
            guard let me else { return .json([String]()) }
            return .json(ids.filter { !blocked(me, $0, b) })
        }

        b.onRPC("search_people") { args, me, b in
            let q = ((args["q"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
            guard q.count >= 2 else { return .json([Row]()) }
            let handle = q.trimmingCharacters(in: CharacterSet(charactersIn: "@")).lowercased()
            let hits = b.rows("profiles").filter { row in
                guard discoverable(row, me: me, b) else { return false }
                let name = ((row["name"] as? String) ?? "").lowercased()
                let user = ((row["username"] as? String) ?? "").lowercased()
                let email = ((row["email"] as? String) ?? "").lowercased()
                return name.contains(q.lowercased()) || user.contains(handle)
                    || (q.contains("@") && !q.hasPrefix("@") && email == q.lowercased())
            }
            return .json(hits.map(publicColumns))
        }

        b.onRPC("friends_of_friends") { _, me, b in
            guard let me else { return .json([Row]()) }
            let mine = friendIds(of: me, b)
            let pending = Set(b.rows("friend_requests").filter { s($0["status"]) == "pending" }.flatMap { r -> [String] in
                if s(r["requester_id"]) == s(me) { return [s(r["addressee_id"])] }
                if s(r["addressee_id"]) == s(me) { return [s(r["requester_id"])] }
                return []
            })
            var counts: [String: Int] = [:]
            for friend in mine {
                for candidate in friendIds(of: friend, b) where candidate != s(me) && !mine.contains(candidate) && !pending.contains(candidate) {
                    counts[candidate, default: 0] += 1
                }
            }
            let rows: [Row] = counts.compactMap { id, count in
                guard let p = profile(id, b), discoverable(p, me: me, b) else { return nil }
                var row = publicColumns(p)
                row["mutual_count"] = count
                return row
            }
            return .json(rows.sorted { ($0["mutual_count"] as? Int ?? 0) > ($1["mutual_count"] as? Int ?? 0) })
        }

        b.onRPC("mutual_friends") { args, me, b in
            guard let me, let other = args["other_id"] as? String, !blocked(me, other, b) else { return .json([Row]()) }
            let both = friendIds(of: me, b).intersection(friendIds(of: other, b))
            return .json(both.compactMap { id in
                profile(id, b).flatMap { discoverable($0, me: me, b) ? publicColumns($0) : nil }
            })
        }

        b.onRPC("discover_season_glimpses") { args, me, b in
            let ids = Set(((args["target_ids"] as? [String]) ?? []).map { s($0) })
            let rows: [Row] = b.rows("season_cards").compactMap { row in
                let id = s(row["user_id"])
                guard ids.contains(id), let p = profile(id, b), discoverable(p, me: me, b),
                      let text = row["card"] as? String,
                      let card = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? Row else { return nil }
                return ["user_id": id, "season_name": card["seasonName"] ?? NSNull(),
                        "season_start_date": card["seasonStartDate"] ?? NSNull(),
                        "season_length_days": card["seasonLengthDays"] ?? NSNull(),
                        "cover_id": card["coverId"] ?? NSNull(), "accent_hex": card["accentHex"] ?? NSNull()]
            }
            return .json(rows)
        }

        // Friends (and I) read a card; a missing tier is Open; Quiet strips detail.
        b.onRPC("get_season_cards") { args, me, b in
            guard let me else { return .json([Row]()) }
            let ids = Set(((args["target_ids"] as? [String]) ?? []).map { s($0) })
            let mine = friendIds(of: me, b)
            let rows: [Row] = b.rows("season_cards").compactMap { row in
                let owner = s(row["user_id"])
                guard ids.contains(owner) else { return nil }
                if owner == s(me) { return ["user_id": owner, "card": row["card"] ?? NSNull(), "tier": "full"] }
                guard mine.contains(owner), !blocked(me, owner, b) else { return nil }
                let tier = b.rows("share_tiers").first {
                    s($0["owner_id"]) == owner && s($0["friend_id"]) == s(me)
                }.map { s($0["tier"]) } ?? "open"
                var text = row["card"] as? String
                if tier == "quiet", let t = text, var obj = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? Row {
                    for key in ["milestones", "intention", "pastSeasons", "milestonesDone", "milestonesTotal", "lifetimeDays"] {
                        obj.removeValue(forKey: key)
                    }
                    text = (try? JSONSerialization.data(withJSONObject: obj)).map { String(decoding: $0, as: UTF8.self) }
                }
                return ["user_id": owner, "card": text ?? NSNull(), "tier": tier]
            }
            return .json(rows)
        }

        b.onRPC("match_contact_hashes") { args, me, b in
            let emailHashes = Set((args["p_email_hashes"] as? [String]) ?? [])
            let phoneHashes = Set((args["p_phone_hashes"] as? [String]) ?? [])
            var out: [Row] = []
            for row in b.rows("profiles") where discoverable(row, me: me, b) || s(row["id"]) == s(me ?? "") {
                guard let email = row["email"] as? String else { continue }
                let hash = sha(email.trimmingCharacters(in: .whitespaces).lowercased())
                if emailHashes.contains(hash) {
                    out.append(["profile_id": row["id"] ?? "", "matched_email_hash": hash, "matched_phone_hash": NSNull()])
                }
            }
            for key in b.rows("contact_keys") {
                guard let hash = key["phone_hash"] as? String, phoneHashes.contains(hash),
                      let p = profile(s(key["user_id"]), b), discoverable(p, me: me, b) else { continue }
                out.append(["profile_id": p["id"] ?? "", "matched_email_hash": NSNull(), "matched_phone_hash": hash])
            }
            return .json(out)
        }
    }
}
#endif

#if DEBUG
/// Things other people do on the server while the app runs. A UI test
/// schedules them at launch with `-FFServerEvent <name>@<seconds>`
/// (repeatable); each runs that many seconds after boot and posts
/// `didChange`, which the app treats like a realtime change. (Opening a
/// URL from a UI test relaunches the app, so it can't carry live events.)
enum HarnessServerEvents {
    static let didChange = Notification.Name("HarnessServerEvents.didChange")

    private static func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }

    @MainActor
    static func scheduleFromLaunchArguments() {
        let args = TestHarness.arguments
        for (i, arg) in args.enumerated() where arg == "-FFServerEvent" && i + 1 < args.count {
            let parts = args[i + 1].split(separator: "@")
            guard let name = parts.first.map(String.init), let event = all[name] else { continue }
            let delay = parts.count > 1 ? Double(parts[1]) ?? 0 : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                event(StubBackend.shared)
                StubBackend.shared.persist()
                NotificationCenter.default.post(name: didChange, object: nil)
            }
        }
    }

    static let all: [String: (StubBackend) -> Void] = friendsEvents.merging(HarnessCircleHandlers.serverEvents) { a, _ in a }

    private static let friendsEvents: [String: (StubBackend) -> Void] = [
        // Lee sends me a friend request.
        "leeAsks": { b in
            b.insert("friend_requests", [[
                "requester_id": HarnessExtraScenarios.lee.id, "addressee_id": TestHarness.meId, "status": "pending",
            ]])
        },
        // Quinn accepts the request I sent.
        "quinnAccepts": { b in
            let quinn = HarnessExtraScenarios.quinn.id
            let me = TestHarness.meId
            b.setRows("friend_requests", b.rows("friend_requests").map { row in
                guard s(row["requester_id"]) == s(me), s(row["addressee_id"]) == s(quinn) else { return row }
                var accepted = row
                accepted["status"] = "accepted"
                return accepted
            })
            b.insert("friendships", [["user_a": min(me, quinn), "user_b": max(me, quinn)]])
        },
    ]
}
#endif
