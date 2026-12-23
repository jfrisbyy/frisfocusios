//
//  Scenarios+Quality.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the quality bars (VISION §30).
//
//  `qualityBusy` — signed in on Home with a live season, 50 friends
//  (Friend 01 … Friend 50) and 10 circles (Circle 01 … Circle 10, I own
//  them, each with a handful of friends and two tasks): the account the
//  speed bar (REQ-296) is measured on.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let qualityFriendCount = 50
    static let qualityCircleCount = 10

    static func qualityFriend(_ n: Int) -> (id: String, name: String, handle: String) {
        let label = String(format: "%02d", n)
        return (String(format: "00000000-0000-4000-8000-%012x", 0xe00 + n), "Friend \(label)", "friend\(label)")
    }

    static func qualityCircleId(_ n: Int) -> String {
        String(format: "00000000-0000-4000-8000-%012x", 0xc00 + n)
    }

    static func seedQualityBusy(_ b: StubBackend) {
        HarnessFixtures.seedMe(b)
        let friends = (1...qualityFriendCount).map(qualityFriend)
        b.insert("profiles", friends.map { HarnessFixtures.profile($0.id, $0.name, $0.handle) })
        b.insert("friendships", friends.map { f in
            ["user_a": min(TestHarness.meId, f.id), "user_b": max(TestHarness.meId, f.id)] as HarnessFixtures.Row
        })
        let made = StubBackend.iso(Date().addingTimeInterval(-7 * 86_400))
        var circles: [HarnessFixtures.Row] = [], members: [HarnessFixtures.Row] = [], tasks: [HarnessFixtures.Row] = []
        for c in 1...qualityCircleCount {
            let id = qualityCircleId(c)
            circles.append([
                "id": id, "owner_id": TestHarness.meId, "name": String(format: "Circle %02d", c),
                "type": "parallel", "timeframe_kind": "ongoing", "visibility": "private",
                "join_rule": "invite", "created_at": made,
            ])
            members.append(["circle_id": id, "user_id": TestHarness.meId, "role": "owner"])
            for k in 0..<4 {
                members.append(["circle_id": id, "user_id": qualityFriend(((c - 1) * 4 + k) % qualityFriendCount + 1).id, "role": "member"])
            }
            tasks.append(["circle_id": id, "title": "Write three pages", "position": 0, "point_value": 10])
            tasks.append(["circle_id": id, "title": "Read one chapter", "position": 1, "point_value": 5])
        }
        b.insert("circles", circles)
        b.insert("circle_members", members)
        b.insert("circle_tasks", tasks)
    }

    static let quality: [HarnessScenario] = [
        HarnessScenario(
            name: "qualityBusy",
            signedIn: true,
            seedBackend: seedQualityBusy,
            seedLocal: { HarnessFixtures.seedHome() }
        ),
    ]
}
#endif
