//
//  Scenarios+Routing.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for deep links and push routing (VISION §4):
//  someone to be invited by, a circle, a friend to have a thread with, and
//  a milestone whose id the test knows.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    /// Not a friend yet: the person an invite link points at.
    static let theo = (id: "00000000-0000-4000-8000-0000000000b2", name: "Theo Lane", handle: "theo")
    /// The first seeded milestone ("Finish 3 demos"), with a fixed id.
    static let routedMilestoneId = "00000000-0000-4000-8000-0000000000e1"
    /// A text story I posted an hour ago.
    static let myStoryId = "00000000-0000-4000-8000-0000000005f1"

    static func seedMyStory(_ b: StubBackend) {
        b.insert("story_posts", [[
            "id": myStoryId, "author_id": TestHarness.meId, "caption": "First light on the hill",
            "created_at": StubBackend.iso(Date().addingTimeInterval(-3_600)),
        ]])
        // A few more, so the tape plays long enough to look at.
        b.insert("story_posts", (2...8).map { i in [
            "id": "00000000-0000-4000-8000-0000000005f\(i)", "author_id": TestHarness.meId,
            "caption": "Later, part \(i)",
            "created_at": StubBackend.iso(Date().addingTimeInterval(-3_600 + Double(i) * 60)),
        ] })
    }

    static let routing: [HarnessScenario] = [
        // `social`, plus Theo (a stranger) and a milestone with a known id.
        HarnessScenario(
            name: "routing",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
                b.insert("profiles", [HarnessFixtures.profile(theo.id, theo.name, theo.handle)])
                seedMyStory(b)
            },
            seedLocal: {
                HarnessFixtures.seedHome()
                let store = Store()
                if !store.currentSeason.milestones.isEmpty {
                    store.currentSeason.milestones[0].id = UUID(uuidString: routedMilestoneId)!
                }
                store.flushPendingSaves()
            }
        ),
        // `social`, plus a story of mine with two likes and a comment on
        // it, and a cheer from Maya: four new things for the activity glance.
        HarnessScenario(
            name: "activity",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
                seedMyStory(b)
                let f = HarnessFixtures.self
                b.insert("story_likes", [
                    ["id": "00000000-0000-4000-8000-0000000005a1", "post_id": myStoryId,
                     "user_id": f.maya.id, "created_at": StubBackend.iso(Date().addingTimeInterval(-1_200))],
                    ["id": "00000000-0000-4000-8000-0000000005a2", "post_id": myStoryId,
                     "user_id": f.jun.id, "created_at": StubBackend.iso(Date().addingTimeInterval(-1_000))],
                ])
                b.insert("story_comments", [
                    ["id": "00000000-0000-4000-8000-0000000005b1", "post_id": myStoryId,
                     "user_id": f.ola.id, "body": "That light!",
                     "created_at": StubBackend.iso(Date().addingTimeInterval(-800))],
                ])
                b.insert("cheers", [
                    ["id": "00000000-0000-4000-8000-0000000005c1", "sender_id": f.maya.id,
                     "recipient_id": TestHarness.meId, "message": "Keep going!",
                     "created_at": StubBackend.iso(Date().addingTimeInterval(-600))],
                ])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // `signInReturning` (signed out; sign in as Sol, who has a synced
        // season, with `-FFSignInAs`), plus Theo to be invited by.
        HarnessScenario(
            name: "inviteSignedOut",
            seedBackend: { b in
                HarnessFixtures.seedReturningAccounts(b)
                b.insert("profiles", [HarnessFixtures.profile(theo.id, theo.name, theo.handle)])
            },
            seedLocal: { UserDefaults.standard.set(true, forKey: "ageGate.passed.v1") }
        ),
    ]
}
#endif
