//
//  Scenarios+Share.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for share cards and cheers (VISION §22):
//  the share camera over a day with completed tasks (preview
//  destinations, hide task chips, sending to friends), Recent activity
//  with a story that has expired, and cheers with a reaction.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    /// A story of mine that is past its 24 hours.
    static let expiredStoryId = "00000000-0000-4000-8000-0000000005f9"

    static let share: [HarnessScenario] = [
        // `social`, and today has two completed tasks: the day card carries
        // their chips. Friends: Maya, Jun, Ola; circle: Morning Pages.
        HarnessScenario(
            name: "shareDay",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
            },
            seedLocal: {
                HarnessFixtures.seedHome()
                let store = Store()
                for task in store.tasks.prefix(2) { store.completeTask(task) }
                store.flushPendingSaves()
            }
        ),
        // `activity` (a live story with two likes, a comment and a cheer),
        // plus a story of mine from 30 hours ago that Ola liked: that row
        // says the story expired.
        HarnessScenario(
            name: "activityExpired",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
                seedMyStory(b)
                let f = HarnessFixtures.self
                b.insert("story_posts", [[
                    "id": expiredStoryId, "author_id": TestHarness.meId, "caption": "Yesterday's long walk",
                    "created_at": StubBackend.iso(Date().addingTimeInterval(-30 * 3_600)),
                ]])
                b.insert("story_likes", [
                    ["id": "00000000-0000-4000-8000-0000000005a1", "post_id": myStoryId,
                     "user_id": f.maya.id, "created_at": StubBackend.iso(Date().addingTimeInterval(-1_200))],
                    ["id": "00000000-0000-4000-8000-0000000005a3", "post_id": expiredStoryId,
                     "user_id": f.ola.id, "created_at": StubBackend.iso(Date().addingTimeInterval(-2 * 3_600))],
                ])
                b.insert("cheers", [[
                    "id": "00000000-0000-4000-8000-0000000005c1", "sender_id": f.maya.id,
                    "recipient_id": TestHarness.meId, "message": "Keep going!",
                    "created_at": StubBackend.iso(Date().addingTimeInterval(-600)),
                ]])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // `social`, with two cheers on me: Maya's (answered with a flame) and
        // Jun's (not yet answered), for the composer and the cheer history.
        HarnessScenario(
            name: "cheers",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
                let f = HarnessFixtures.self
                b.insert("cheers", [
                    ["id": "00000000-0000-4000-8000-0000000005d1", "sender_id": f.maya.id,
                     "recipient_id": TestHarness.meId, "message": "Proud of your week",
                     "created_at": StubBackend.iso(Date().addingTimeInterval(-3 * 3_600)),
                     "reaction": "\u{1F525}", "reaction_at": StubBackend.iso(Date().addingTimeInterval(-2 * 3_600))],
                    ["id": "00000000-0000-4000-8000-0000000005d2", "sender_id": f.jun.id,
                     "recipient_id": TestHarness.meId, "message": "You've got this",
                     "created_at": StubBackend.iso(Date().addingTimeInterval(-2 * 3_600))],
                ])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
    ]
}

/// What the server holds about shares and cheers, for the server probe.
enum HarnessShareProbe {
    private static func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }

    static func entries(_ b: StubBackend) -> [String: Any] {
        let me = s(TestHarness.meId)
        return [
            // Who has a proof from me in their inbox, "recipient|kind".
            "proofsSent": b.rows("direct_messages")
                .filter { s($0["sender_id"]) == me }
                .map { "\(s($0["recipient_id"]))|\(StubBackend.str($0["kind"]) ?? "")" }.sorted(),
            // The cheers I sent, "recipient|message".
            "cheerRows": b.rows("cheers")
                .filter { s($0["sender_id"]) == me }
                .map { "\(s($0["recipient_id"]))|\(StubBackend.str($0["message"]) ?? "")" }.sorted(),
        ]
    }
}
#endif
