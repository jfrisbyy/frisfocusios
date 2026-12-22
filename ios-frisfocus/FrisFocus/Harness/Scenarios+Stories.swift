//
//  Scenarios+Stories.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for stories (VISION §21), on the `social`
//  world (Maya, Jun and Ola are friends; Morning Pages is a circle):
//
//   • storiesPost  — no story of mine yet, and the server refuses the
//                    first story it is sent (the upload fails once), so
//                    "Didn't send" and its retry can be seen.
//   • stories      — Maya has a tape of three (two 5 s moments and a 7 s
//                    clip), Jun and Ola one each, and I posted one an
//                    hour ago that Maya and Jun liked and Ola commented on.
//   • storiesQuiet — the same, but nobody has reacted to my story yet.
//
//  Act as a friend on the same server with `-FFActAs <id>`.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let myStoryPostId = "00000000-0000-4000-8000-0000000006f1"
    static let mayaStoryIds = ["00000000-0000-4000-8000-0000000006a1",
                               "00000000-0000-4000-8000-0000000006a2",
                               "00000000-0000-4000-8000-0000000006a3"]
    static let junStoryId = "00000000-0000-4000-8000-0000000006b1"
    static let olaStoryId = "00000000-0000-4000-8000-0000000006c1"

    /// Set once the `storiesPost` server has refused its one story.
    nonisolated(unsafe) private static var refusedFirstStory = false

    private static func minutesAgo(_ m: Double) -> String { StubBackend.iso(Date().addingTimeInterval(-m * 60)) }

    static func seedStoriesWorld(_ b: StubBackend, reactions: Bool) {
        let f = HarnessFixtures.self
        f.seedMe(b)
        f.seedFriends(b)
        f.seedCircle(b)
        b.insert("story_posts", [
            ["id": mayaStoryIds[0], "author_id": f.maya.id, "caption": "Maya one, the studio", "created_at": minutesAgo(40)],
            ["id": mayaStoryIds[1], "author_id": f.maya.id, "caption": "Maya two, the window", "created_at": minutesAgo(30)],
            ["id": mayaStoryIds[2], "author_id": f.maya.id, "caption": "Maya clip, the take",
             "media_path": "\(f.maya.id)/clip.mp4", "media_kind": "video", "media_duration": 7.0,
             "created_at": minutesAgo(20)],
            ["id": junStoryId, "author_id": f.jun.id, "caption": "Jun's long run", "created_at": minutesAgo(25)],
            ["id": olaStoryId, "author_id": f.ola.id, "caption": "Ola's garden", "created_at": minutesAgo(15)],
            ["id": myStoryPostId, "author_id": TestHarness.meId, "caption": "First light on the hill", "created_at": minutesAgo(60)],
        ])
        guard reactions else { return }
        b.insert("story_likes", [
            ["id": "00000000-0000-4000-8000-0000000006d1", "post_id": myStoryPostId, "user_id": f.maya.id, "created_at": minutesAgo(50)],
            ["id": "00000000-0000-4000-8000-0000000006d2", "post_id": myStoryPostId, "user_id": f.jun.id, "created_at": minutesAgo(45)],
        ])
        b.insert("story_comments", [
            ["id": "00000000-0000-4000-8000-0000000006e1", "post_id": myStoryPostId, "user_id": f.ola.id,
             "body": "That light!", "created_at": minutesAgo(44)],
        ])
        b.insert("story_views", [
            ["post_id": myStoryPostId, "viewer_id": f.maya.id],
            ["post_id": myStoryPostId, "viewer_id": f.jun.id],
            ["post_id": myStoryPostId, "viewer_id": f.ola.id],
        ])
    }

    static let stories: [HarnessScenario] = [
        HarnessScenario(
            name: "storiesPost",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
            },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                b.onRoute { req, _ in
                    guard !refusedFirstStory, req.method == "POST",
                          req.path.hasSuffix("/rest/v1/story_posts") else { return nil }
                    refusedFirstStory = true
                    return .error("stubbed failure", status: 500)
                }
            }
        ),
        HarnessScenario(
            name: "stories",
            signedIn: true,
            seedBackend: { seedStoriesWorld($0, reactions: true) },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        HarnessScenario(
            name: "storiesQuiet",
            signedIn: true,
            seedBackend: { seedStoriesWorld($0, reactions: false) },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
    ]
}

/// What the stub server holds about stories, for the `harness.server`
/// probe: every post ("id|author|caption"), like ("post|user") and
/// comment ("post|user|body").
enum HarnessStoriesProbe {
    static func entries(_ b: StubBackend) -> [String: Any] {
        func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? StubBackend.str(v) ?? "" }
        return [
            "storyPosts": b.rows("story_posts").map { "\(s($0["id"]))|\(s($0["author_id"]))|\(StubBackend.str($0["caption"]) ?? "")" }.sorted(),
            "storyLikes": b.rows("story_likes").map { "\(s($0["post_id"]))|\(s($0["user_id"]))" }.sorted(),
            "storyComments": b.rows("story_comments").map { "\(s($0["post_id"]))|\(s($0["user_id"]))|\(StubBackend.str($0["body"]) ?? "")" }.sorted(),
        ]
    }
}
#endif
