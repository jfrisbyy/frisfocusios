//
//  Scenarios+GoldenHour.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for Golden Hour (VISION §17). "Morning
//  Pages" (me, Maya, Jun) runs Golden Hour in fixed mode, its moment set
//  relative to launch so each phase is real: live, the viewing hour, or
//  over. The schedule's zone is one where it is around noon right now,
//  so a moment minutes or hours away never crosses midnight.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let eveningSketchId = "00000000-0000-4000-8000-0000000000c2"
    static let mayasCircleId = "00000000-0000-4000-8000-0000000000c3"

    /// An IANA zone where the local time is between 11:30 and 12:30 now.
    static var noonZone: TimeZone {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let hour = utc.component(.hour, from: Date())
        var offset = 12 - hour
        if offset > 12 { offset -= 24 }
        if offset < -12 { offset += 24 }
        let name = offset == 0 ? "Etc/GMT" : offset > 0 ? "Etc/GMT-\(offset)" : "Etc/GMT+\(-offset)"
        return TimeZone(identifier: name) ?? TimeZone(identifier: "UTC")!
    }

    /// Minute of the day, in `noonZone`, `delta` seconds from now.
    static func goldenMinute(_ delta: TimeInterval) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = noonZone
        let c = cal.dateComponents([.hour, .minute], from: Date().addingTimeInterval(delta))
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func goldenDay(_ daysAgo: Int = 0) -> String {
        GoldenHourSchedule.dayKey(for: Date().addingTimeInterval(TimeInterval(-daysAgo * 86_400)), timeZone: noonZone)
    }

    /// The fire instant for a moment set `delta` seconds from now (whole minutes).
    static func goldenFire(_ delta: TimeInterval, daysAgo: Int = 0) -> Date {
        GoldenHourSchedule.fireDate(day: goldenDay(daysAgo), minute: goldenMinute(delta), timeZone: noonZone)!
    }

    static func seedGoldenCircle(_ b: StubBackend, fireIn delta: TimeInterval) {
        HarnessFixtures.seedMe(b)
        HarnessFixtures.seedFriends(b)
        HarnessFixtures.seedCircle(b)
        b.insert("circle_members", [["circle_id": HarnessFixtures.circleId, "user_id": HarnessFixtures.jun.id, "role": "member"]])
        b.insert("golden_hour_settings", [[
            "circle_id": HarnessFixtures.circleId, "enabled": true, "mode": "fixed",
            "fire_minute": goldenMinute(delta), "time_zone": noonZone.identifier,
        ]])
    }

    /// A post by `user` on a day, `after` seconds past that day's fire.
    static func goldenPost(_ b: StubBackend, user: String, fireIn delta: TimeInterval, daysAgo: Int = 0, after: TimeInterval = 60) {
        let fired = goldenFire(delta, daysAgo: daysAgo)
        b.insert("golden_hour_posts", [[
            "id": UUID().uuidString.lowercased(), "circle_id": HarnessFixtures.circleId, "day": goldenDay(daysAgo),
            "user_id": user, "media_path": daysAgo == 0 ? "\(HarnessFixtures.circleId)/\(goldenDay(daysAgo))/\(user).jpg" : NSNull(),
            "media_kind": "photo", "media_duration": NSNull(),
            "fired_at": StubBackend.iso(fired), "posted_at": StubBackend.iso(fired.addingTimeInterval(after)),
            "seconds_to_spare": Int(300 - after),
        ]])
    }

    /// The database stamps posted_at itself; the stub mirrors that default.
    static func installGoldenPostDefaults(_ b: StubBackend) {
        HarnessFixtures.installDefaultHandlers(b)
        b.onRoute { req, backend in
            guard req.method == "POST", req.path == "/rest/v1/golden_hour_posts",
                  var row = req.bodyJSON as? [String: Any] else { return nil }
            row["id"] = UUID().uuidString.lowercased()
            row["posted_at"] = StubBackend.iso(Date())
            backend.insert("golden_hour_posts", [row])
            return .json(row, status: 201)
        }
    }

    static let goldenHour: [HarnessScenario] = [
        // Live (fired a minute ago), Maya posted, I haven't. A second
        // circle's moment is still to come, three hours out.
        HarnessScenario(
            name: "goldenLive",
            signedIn: true,
            seedBackend: { b in
                seedGoldenCircle(b, fireIn: -60)
                goldenPost(b, user: HarnessFixtures.maya.id, fireIn: -60, after: 20)
                b.insert("circles", [[
                    "id": eveningSketchId, "owner_id": TestHarness.meId, "name": "Evening Sketch",
                    "type": "parallel", "timeframe_kind": "ongoing", "visibility": "private", "join_rule": "invite",
                    "created_at": StubBackend.iso(Date().addingTimeInterval(-86_400)),
                ]])
                b.insert("circle_members", [["circle_id": eveningSketchId, "user_id": TestHarness.meId, "role": "owner"]])
                b.insert("golden_hour_settings", [[
                    "circle_id": eveningSketchId, "enabled": true, "mode": "fixed",
                    "fire_minute": goldenMinute(3 * 3_600), "time_zone": noonZone.identifier,
                ]])
            },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: { installGoldenPostDefaults($0) }
        ),
        // Live, Maya and I posted, Jun hasn't yet.
        HarnessScenario(
            name: "goldenLivePosted",
            signedIn: true,
            seedBackend: { b in
                seedGoldenCircle(b, fireIn: -60)
                goldenPost(b, user: HarnessFixtures.maya.id, fireIn: -60, after: 20)
                goldenPost(b, user: TestHarness.meId, fireIn: -60, after: 40)
            },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: { installGoldenPostDefaults($0) }
        ),
        // The viewing hour (fired 20 minutes ago): Maya posted, I missed it.
        HarnessScenario(
            name: "goldenViewingMissed",
            signedIn: true,
            seedBackend: { b in
                seedGoldenCircle(b, fireIn: -20 * 60)
                goldenPost(b, user: HarnessFixtures.maya.id, fireIn: -20 * 60, after: 90)
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // Over (fired 2 hours ago): Maya and I made it today; the circle
        // also showed up the two days before (Jun, then Maya).
        HarnessScenario(
            name: "goldenOver",
            signedIn: true,
            seedBackend: { b in
                seedGoldenCircle(b, fireIn: -2 * 3_600)
                goldenPost(b, user: HarnessFixtures.maya.id, fireIn: -2 * 3_600)
                goldenPost(b, user: TestHarness.meId, fireIn: -2 * 3_600, after: 120)
                goldenPost(b, user: HarnessFixtures.jun.id, fireIn: -2 * 3_600, daysAgo: 1)
                goldenPost(b, user: HarnessFixtures.maya.id, fireIn: -2 * 3_600, daysAgo: 2)
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // Maya's circle, where I'm a plain member; Golden Hour is on
        // (surprise) and set by her.
        HarnessScenario(
            name: "goldenMember",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                b.insert("circles", [[
                    "id": mayasCircleId, "owner_id": HarnessFixtures.maya.id, "name": "Maya's Studio",
                    "type": "parallel", "timeframe_kind": "ongoing", "visibility": "private", "join_rule": "invite",
                    "created_at": StubBackend.iso(Date().addingTimeInterval(-86_400)),
                ]])
                b.insert("circle_members", [
                    ["circle_id": mayasCircleId, "user_id": HarnessFixtures.maya.id, "role": "owner"],
                    ["circle_id": mayasCircleId, "user_id": TestHarness.meId, "role": "member"],
                ])
                b.insert("golden_hour_settings", [[
                    "circle_id": mayasCircleId, "enabled": true, "mode": "fixed",
                    "fire_minute": goldenMinute(3 * 3_600), "time_zone": noonZone.identifier,
                ]])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
    ]
}
#endif
