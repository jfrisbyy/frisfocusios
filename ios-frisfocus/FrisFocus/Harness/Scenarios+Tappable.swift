//
//  Scenarios+Tappable.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for "every person is tappable" (VISION §24).
//
//  `tappableCrowd`: `social` plus two more friends (Rae, Tove), all in
//  Morning Pages with Maya, Jun and Ola, so the circle is six people and
//  every stack shows "+2".
//  `tappableCrowdClip`: the same, and Maya has a circle clip I haven't
//  watched (its "New story" badge sits over the card's corner).
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let tove: Person = ("00000000-0000-4000-8000-0000000003a1", "Tove Aldous", "tove")

    private static func seedCrowd(_ b: StubBackend, withClip: Bool) {
        let f = HarnessFixtures.self
        let me = TestHarness.meId
        f.seedMe(b)
        f.seedFriends(b)
        f.seedCircle(b)
        let more = [rae, tove]
        b.insert("profiles", more.map { f.profile($0.id, $0.name, $0.handle) })
        b.insert("friendships", more.map { p in
            ["user_a": min(me, p.id), "user_b": max(me, p.id)] as HarnessFixtures.Row
        })
        b.insert("circle_members", ([f.jun, f.ola].map { $0.id } + more.map { $0.id }).map {
            ["circle_id": f.circleId, "user_id": $0, "role": "member"]
        })
        guard withClip else { return }
        b.insert("story_posts", [[
            "author_id": f.maya.id, "circle_id": f.circleId, "caption": "Pages, done",
            "created_at": StubBackend.iso(Date().addingTimeInterval(-1_800)),
        ]])
    }

    static let tappable: [HarnessScenario] = [
        HarnessScenario(
            name: "tappableCrowd",
            signedIn: true,
            seedBackend: { seedCrowd($0, withClip: false) },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        HarnessScenario(
            name: "tappableCrowdClip",
            signedIn: true,
            seedBackend: { seedCrowd($0, withClip: true) },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
    ]
}
#endif
