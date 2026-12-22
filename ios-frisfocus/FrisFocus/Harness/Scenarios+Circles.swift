//
//  Scenarios+Circles.swift
//  FrisFocus
//
//  DEBUG ONLY. Circle starting states (VISION §15), the stub's copies of
//  the circle RPCs, server events other members cause mid-test, and the
//  circle entries of the "harness.server" probe. The real rules are
//  proven by backend/tests/sql.
//
//  Everyone here builds on `social`: me, friends Maya / Jun / Ola, and
//  the parallel circle "Morning Pages" (me = owner, Maya = member).
//

#if DEBUG
import Foundation

enum HarnessCircleHandlers {
    typealias Row = HarnessFixtures.Row
    private static func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }

    static let rae = (id: "00000000-0000-4000-8000-0000000000d1", name: "Rae Stone", handle: "rae")
    static let tester = (id: "00000000-0000-4000-8000-0000000000d2", name: "Tess Probe", handle: "tessprobe")
    static let kit = (id: "00000000-0000-4000-8000-0000000000f7", name: "Kit Vale", handle: "kit")
    static let longRunId = "00000000-0000-4000-8000-0000000000c2"
    static let bookClubId = "00000000-0000-4000-8000-0000000000c3"
    static let walkersId = "00000000-0000-4000-8000-0000000000c4"
    static let owlsId = "00000000-0000-4000-8000-0000000000c5"
    static let testerCircleId = "00000000-0000-4000-8000-0000000000c6"
    static let milesId = "00000000-0000-4000-8000-0000000000c7"
    static let quietId = "00000000-0000-4000-8000-0000000000c8"

    static func install(_ b: StubBackend) {
        // approve_circle_join_request: owner/admin stamps the request and
        // the requester is seated as a plain member, in one step.
        b.onRPC("approve_circle_join_request") { args, userId, b in
            let reqId = s(args["p_request_id"])
            guard let req = b.rows("circle_join_requests").first(where: { s($0["id"]) == reqId }) else {
                return .error("no such request", status: 404)
            }
            let circleId = s(req["circle_id"])
            let role = b.rows("circle_members").first { s($0["circle_id"]) == circleId && s($0["user_id"]) == s(userId) }?["role"] as? String
            guard role == "owner" || role == "admin" else { return .error("not permitted", status: 403) }
            b.setRows("circle_join_requests", b.rows("circle_join_requests").map { row in
                guard s(row["id"]) == reqId else { return row }
                var r = row
                r["status"] = "approved"
                r["responded_at"] = StubBackend.iso(Date())
                return r
            })
            let requester = s(req["requester_id"])
            if !b.rows("circle_members").contains(where: { s($0["circle_id"]) == circleId && s($0["user_id"]) == requester }) {
                b.insert("circle_members", [["circle_id": circleId, "user_id": requester, "role": "member"]])
            }
            return .json(NSNull())
        }
    }

    /// discover_public_circles over the stub's rows: public, not mine,
    /// not owned by a test account, not ended.
    static func installDiscover(_ b: StubBackend) {
        b.onRPC("discover_public_circles") { args, userId, b in
            let me = s(userId)
            let search = (args["search"] as? String)?.lowercased() ?? ""
            let testers = Set(b.rows("profiles").filter { ($0["is_test"] as? Bool) == true }.map { s($0["id"]) })
            let rows: [Row] = b.rows("circles").compactMap { c in
                let id = s(c["id"])
                let members = b.rows("circle_members").filter { s($0["circle_id"]) == id }
                guard (c["visibility"] as? String) == "public",
                      !members.contains(where: { s($0["user_id"]) == me }),
                      !testers.contains(s(c["owner_id"])) else { return nil }
                if let end = StubBackend.str(c["end_date"]), let d = parse(end), d < Date() { return nil }
                let name = c["name"] as? String ?? ""
                if !search.isEmpty, !name.lowercased().contains(search) { return nil }
                return [
                    "id": id, "name": name, "type": c["type"] ?? "parallel",
                    "timeframe_kind": c["timeframe_kind"] ?? "ongoing", "end_date": c["end_date"] ?? NSNull(),
                    "collective_unit": c["collective_unit"] ?? NSNull(), "collective_target": c["collective_target"] ?? NSNull(),
                    "description": c["description"] ?? NSNull(), "join_rule": c["join_rule"] ?? "open",
                    "member_count": members.count, "created_at": c["created_at"] ?? StubBackend.iso(Date()),
                ]
            }
            return .json(rows)
        }
    }

    /// What other members do on the server mid-test (`-FFServerEvent`).
    static let serverEvents: [String: (StubBackend) -> Void] = [
        // Maya logs 7 miles toward "Miles Together".
        "mayaLogsMiles": { b in
            b.insert("circle_contributions", [["circle_id": milesId, "user_id": HarnessFixtures.maya.id, "amount": 7]])
        },
    ]

    /// Circle state for the "harness.server" probe.
    static func probeEntries(_ b: StubBackend) -> [String: Any] {
        let now = Date()
        return [
            "circleMembers": b.rows("circle_members").map { "\(s($0["circle_id"])):\(s($0["user_id"])):\(StubBackend.str($0["role"]) ?? "")" }.sorted(),
            "circleInvites": b.rows("circle_invitations").map { "\(s($0["circle_id"])):\(s($0["invitee_id"])):\(StubBackend.str($0["status"]) ?? "")" }.sorted(),
            "circleRequests": b.rows("circle_join_requests").map { "\(s($0["circle_id"])):\(s($0["requester_id"])):\(StubBackend.str($0["status"]) ?? "")" }.sorted(),
            // "id|header_url|stored": the header photo each circle points at,
            // and whether that object is really in Storage.
            "circleHeaders": b.rows("circles").compactMap { c -> String? in
                guard let url = StubBackend.str(c["header_url"]) else { return nil }
                let marker = "/object/public/avatars/"
                let path = url.range(of: marker).map { String(url[$0.upperBound...]) } ?? ""
                let stored = !path.isEmpty && b.blob("avatars", path) != nil
                return "\(s(c["id"]))|\(url)|\(stored ? "stored" : "missing")"
            }.sorted(),
            "circles": b.rows("circles").map { c -> String in
                var open = "open"
                if (c["timeframe_kind"] as? String) == "time_boxed", let end = StubBackend.str(c["end_date"]),
                   let d = Self.parse(end), d <= now { open = "closed" }
                return "\(s(c["id"])):\(StubBackend.str(c["type"]) ?? ""):\(open)"
            }.sorted(),
        ]
    }

    static func parse(_ raw: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: raw) { return d }
        return ISO8601DateFormatter().date(from: raw)
    }

    // MARK: Seeds

    static func circle(_ id: String, owner: String, name: String, type: String, daysOld: Double = 7, extra: Row = [:]) -> Row {
        var r: Row = [
            "id": id, "owner_id": owner, "name": name, "type": type, "timeframe_kind": "ongoing",
            "visibility": "private", "join_rule": "open",
            "created_at": StubBackend.iso(Date().addingTimeInterval(-daysOld * 86_400)),
        ]
        for (k, v) in extra { r[k] = v }
        return r
    }

    static func seedSocial(_ b: StubBackend) {
        HarnessFixtures.seedMe(b)
        HarnessFixtures.seedFriends(b)
        HarnessFixtures.seedCircle(b)
    }

    static func day(_ daysAgo: Int) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date().addingTimeInterval(-Double(daysAgo) * 86_400))
    }

    static func setMorningPages(_ b: StubBackend, _ fields: Row) {
        b.setRows("circles", b.rows("circles").map { row in
            guard s(row["id"]) == s(HarnessFixtures.circleId) else { return row }
            var r = row
            for (k, v) in fields { r[k] = v }
            return r
        })
    }
}

extension HarnessExtraScenarios {
    private typealias H = HarnessCircleHandlers

    static let circles: [HarnessScenario] = [
        // Jun invited me to "Long Run"; Ola invited me to "Book Club".
        HarnessScenario(
            name: "circleInvites", signedIn: true,
            seedBackend: { b in
                H.seedSocial(b)
                let jun = HarnessFixtures.jun.id, ola = HarnessFixtures.ola.id
                b.insert("circles", [
                    H.circle(H.longRunId, owner: jun, name: "Long Run", type: "parallel"),
                    H.circle(H.bookClubId, owner: ola, name: "Book Club", type: "collective",
                             extra: ["collective_unit": "pages", "collective_target": 500]),
                ])
                b.insert("circle_members", [
                    ["circle_id": H.longRunId, "user_id": jun, "role": "owner"],
                    ["circle_id": H.bookClubId, "user_id": ola, "role": "owner"],
                ])
                b.insert("circle_tasks", [["circle_id": H.longRunId, "title": "Run 5k", "position": 0]])
                b.insert("circle_invitations", [
                    ["circle_id": H.longRunId, "inviter_id": jun, "invitee_id": TestHarness.meId, "status": "pending"],
                    ["circle_id": H.bookClubId, "inviter_id": ola, "invitee_id": TestHarness.meId, "status": "pending"],
                ])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // Public circles by a stranger (open and ask-to-join), one by a
        // test account, and one that already ended.
        HarnessScenario(
            name: "circleDiscover", signedIn: true,
            seedBackend: { b in
                H.seedSocial(b)
                b.insert("profiles", [
                    HarnessFixtures.profile(H.rae.id, H.rae.name, H.rae.handle),
                    HarnessFixtures.profile(H.tester.id, H.tester.name, H.tester.handle).merging(["is_test": true]) { _, n in n },
                ])
                let pub: HarnessFixtures.Row = ["visibility": "public"]
                b.insert("circles", [
                    H.circle(H.walkersId, owner: H.rae.id, name: "City Walkers", type: "collective",
                             extra: pub.merging(["join_rule": "open", "collective_unit": "miles", "collective_target": 200, "description": "Walk the city"]) { _, n in n }),
                    H.circle(H.owlsId, owner: H.rae.id, name: "Night Owls", type: "parallel",
                             extra: pub.merging(["join_rule": "approval", "description": "Read before bed"]) { _, n in n }),
                    H.circle(H.testerCircleId, owner: H.tester.id, name: "Tester Circle", type: "parallel", extra: pub),
                    H.circle(H.quietId, owner: H.rae.id, name: "Ended Sprint", type: "parallel", daysOld: 40,
                             extra: pub.merging(["timeframe_kind": "time_boxed", "end_date": StubBackend.iso(Date().addingTimeInterval(-86_400))]) { _, n in n }),
                ])
                b.insert("circle_members", [H.walkersId, H.owlsId, H.quietId].map { ["circle_id": $0, "user_id": H.rae.id, "role": "owner"] }
                         + [["circle_id": H.testerCircleId, "user_id": H.tester.id, "role": "owner"]])
            },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                H.installDiscover(b)
            }
        ),
        // Morning Pages is public, ask-to-join; Jun and Ola asked.
        HarnessScenario(
            name: "circleRequests", signedIn: true,
            seedBackend: { b in
                H.seedSocial(b)
                H.setMorningPages(b, ["visibility": "public", "join_rule": "approval"])
                b.insert("circle_join_requests", [HarnessFixtures.jun.id, HarnessFixtures.ola.id].map {
                    ["circle_id": HarnessFixtures.circleId, "requester_id": $0, "status": "pending"]
                })
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // Friends but no circles at all.
        HarnessScenario(
            name: "circleNone", signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // Morning Pages, time-boxed: began 15 days ago, ended an hour ago.
        // I kept 3 days, Maya kept 5.
        HarnessScenario(
            name: "circleClosed", signedIn: true,
            seedBackend: { b in
                H.seedSocial(b)
                H.setMorningPages(b, [
                    "timeframe_kind": "time_boxed",
                    "created_at": StubBackend.iso(Date().addingTimeInterval(-15 * 86_400)),
                    "end_date": StubBackend.iso(Date().addingTimeInterval(-3600)),
                ])
                let task = s(b.rows("circle_tasks").first?["id"])
                let mine = [2, 4, 6].map { ["circle_id": HarnessFixtures.circleId, "task_id": task, "user_id": TestHarness.meId, "completed_on": H.day($0)] as HarnessFixtures.Row }
                let mayas = [1, 2, 3, 5, 8].map { ["circle_id": HarnessFixtures.circleId, "task_id": task, "user_id": HarnessFixtures.maya.id, "completed_on": H.day($0)] as HarnessFixtures.Row }
                b.insert("circle_task_completions", mine + mayas)
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // Jun's "Long Run" (I'm a member) ended an hour ago.
        HarnessScenario(
            name: "circleClosedMember", signedIn: true,
            seedBackend: { b in
                H.seedSocial(b)
                let jun = HarnessFixtures.jun.id
                b.insert("circles", [H.circle(H.longRunId, owner: jun, name: "Long Run", type: "parallel", daysOld: 15,
                                              extra: ["timeframe_kind": "time_boxed", "end_date": StubBackend.iso(Date().addingTimeInterval(-3600))])])
                b.insert("circle_members", [
                    ["circle_id": H.longRunId, "user_id": jun, "role": "owner"],
                    ["circle_id": H.longRunId, "user_id": TestHarness.meId, "role": "member"],
                ])
                b.insert("circle_tasks", [["circle_id": H.longRunId, "title": "Run 5k", "position": 0]])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // Morning Pages with a history: a number completed, a list set
        // aside, a presence stretch returned from, and the list again now.
        HarnessScenario(
            name: "circleStory", signedIn: true,
            seedBackend: { b in
                H.seedSocial(b)
                let c = HarnessFixtures.circleId, me = TestHarness.meId
                func at(_ d: Double) -> String { StubBackend.iso(Date().addingTimeInterval(-d * 86_400)) }
                b.insert("circle_chapters", [
                    ["circle_id": c, "layers": ["sharedNumber"], "title": "Shared number", "detail": "300 pages",
                     "outcome": "completed", "started_at": at(40), "ended_at": at(30), "actor_id": me],
                    ["circle_id": c, "layers": ["sharedList"], "title": "Shared list", "detail": "Write three pages",
                     "outcome": "set_aside", "started_at": at(30), "ended_at": at(20), "actor_id": me],
                    ["circle_id": c, "layers": [String](), "title": "Just present", "detail": "Everyone kept their own goals",
                     "outcome": "returned", "started_at": at(20), "ended_at": at(7), "actor_id": me],
                    ["circle_id": c, "layers": ["sharedList"], "title": "Back to the list", "detail": "Write three pages",
                     "outcome": "ongoing", "started_at": at(7), "actor_id": me],
                ])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // "Miles Together": collective, 100 miles; Maya 10, me 5.
        HarnessScenario(
            name: "circleCollective", signedIn: true,
            seedBackend: { b in
                H.seedSocial(b)
                b.insert("circles", [H.circle(H.milesId, owner: TestHarness.meId, name: "Miles Together", type: "collective",
                                              extra: ["collective_unit": "miles", "collective_target": 100])])
                b.insert("circle_members", [
                    ["circle_id": H.milesId, "user_id": TestHarness.meId, "role": "owner"],
                    ["circle_id": H.milesId, "user_id": HarnessFixtures.maya.id, "role": "member"],
                ])
                b.insert("circle_contributions", [
                    ["circle_id": H.milesId, "user_id": HarnessFixtures.maya.id, "amount": 10],
                    ["circle_id": H.milesId, "user_id": TestHarness.meId, "amount": 5],
                ])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // The circle hero: Morning Pages with six members (me, Maya, Jun,
        // Ola, Rae, Kit), a clip from Maya today I haven't watched, and two
        // tasks I finished ("Write three pages" yesterday, "Read one chapter"
        // today). Plus "Long Run", a collective circle Jun owns and I'm in.
        HarnessScenario(
            name: "circleHero", signedIn: true,
            seedBackend: { b in
                H.seedSocial(b)
                let c = HarnessFixtures.circleId, me = TestHarness.meId
                b.insert("profiles", [HarnessFixtures.profile(H.rae.id, H.rae.name, H.rae.handle),
                                      HarnessFixtures.profile(H.kit.id, H.kit.name, H.kit.handle)])
                b.insert("circle_members", [HarnessFixtures.jun.id, HarnessFixtures.ola.id, H.rae.id, H.kit.id].map {
                    ["circle_id": c, "user_id": $0, "role": "member"]
                })
                let tasks = b.rows("circle_tasks").filter { s($0["circle_id"]) == s(c) }
                func taskId(_ title: String) -> Any { tasks.first { ($0["title"] as? String) == title }?["id"] ?? "" }
                b.insert("circle_task_completions", [
                    ["circle_id": c, "task_id": taskId("Write three pages"), "user_id": me,
                     "completed_on": H.day(1), "created_at": StubBackend.iso(Date().addingTimeInterval(-86_400))],
                    ["circle_id": c, "task_id": taskId("Read one chapter"), "user_id": me,
                     "completed_on": H.day(0), "created_at": StubBackend.iso(Date().addingTimeInterval(-600))],
                ])
                b.insert("story_posts", [[
                    "author_id": HarnessFixtures.maya.id, "circle_id": c, "caption": "Pages, done",
                    "created_at": StubBackend.iso(Date().addingTimeInterval(-1_800)),
                ]])
                b.insert("circles", [H.circle(H.longRunId, owner: HarnessFixtures.jun.id, name: "Long Run", type: "collective",
                                              extra: ["collective_unit": "miles", "collective_target": 50])])
                b.insert("circle_members", [
                    ["circle_id": H.longRunId, "user_id": HarnessFixtures.jun.id, "role": "owner"],
                    ["circle_id": H.longRunId, "user_id": me, "role": "member"],
                ])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // "Quiet Room": witness, me + Maya + Jun + Ola.
        HarnessScenario(
            name: "circleWitness", signedIn: true,
            seedBackend: { b in
                H.seedSocial(b)
                b.insert("circles", [H.circle(H.quietId, owner: TestHarness.meId, name: "Quiet Room", type: "witness")])
                b.insert("circle_members", [TestHarness.meId, HarnessFixtures.maya.id, HarnessFixtures.jun.id, HarnessFixtures.ola.id].map {
                    ["circle_id": H.quietId, "user_id": $0, "role": $0 == TestHarness.meId ? "owner" : "member"]
                })
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
    ]

    private static func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }
}
#endif
