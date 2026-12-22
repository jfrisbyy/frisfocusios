//
//  StoryTests.swift
//  FrisFocusTests
//
//  VISION §21 Stories, on the real sync services against the stub
//  server: where a capture goes, who shows in "Seen by", expiry, circle
//  clips and their archive, and muted people leaving the feed. The
//  server's own rules (visibility, comments, mute) are proven by the SQL
//  tests; the media sweep by backend/functions/stories-sweep.
//

import XCTest
import UIKit
@testable import FrisFocus

@MainActor
private enum StoryWorld {
    static let f = HarnessFixtures.self

    static func ago(_ minutes: Double) -> String { StubBackend.iso(Date().addingTimeInterval(-minutes * 60)) }
    static func id() -> String { UUID().uuidString.lowercased() }

    /// A store with no social state, synced for me by fresh services.
    static func start(_ me: String = TestHarness.meId) async -> (Store, SocialSyncService) {
        let store = FocusFixture.store()
        store.friends = []
        store.storyPosts = []
        store.likes = []
        store.comments = []
        let social = SocialSyncService()
        await social.start(myUserId: me, store: store)
        return (store, social)
    }

    static func photo() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }.jpegData(compressionQuality: 0.8)!
    }
}

// MARK: - REQ-228

@MainActor
final class StoryAudienceTests: StubTestCase {
    private let f = HarnessFixtures.self

    /// From capture review: the 24 h story, two circles and one friend
    /// make one story, two circle clips and one direct proof — and each
    /// reaches the server as itself.
    func testRouting() async throws {
        signIn()
        let me = TestHarness.meId
        f.seedMe(backend)
        f.seedFriends(backend)
        f.seedCircle(backend)
        let longRun = StoryWorld.id()
        backend.insert("circles", [[
            "id": longRun, "owner_id": me, "name": "Long Run", "type": "parallel",
            "timeframe_kind": "ongoing", "visibility": "private", "join_rule": "invite",
            "created_at": StoryWorld.ago(60 * 24 * 3),
        ]])
        backend.insert("circle_members", [["circle_id": longRun, "user_id": me, "role": "owner"]])

        let (store, social) = await StoryWorld.start()
        let messages = MessageGraphService()
        await messages.load(myUserId: me)
        guard let maya = store.friends.first(where: { $0.displayName == f.maya.name }) else {
            return XCTFail("Maya is a friend after sync")
        }
        let pages = UUID(uuidString: HarnessFixtures.circleId)!
        let run = UUID(uuidString: longRun)!
        backend.clearRequests()

        let result = StoryAudienceRouter.route(
            media: StoryWorld.photo(), type: .photo, caption: "first light", duration: nil,
            audience: StoryAudience(story24h: true, circleIds: [pages, run], friendIds: [maya.id]),
            store: store, messages: messages
        )

        // What the phone made.
        XCTAssertNotNil(result.story)
        XCTAssertNil(result.story?.circleId, "the 24 h story belongs to no circle")
        XCTAssertEqual(Set(result.circleClips.compactMap(\.circleId)), [pages, run])
        XCTAssertEqual(result.proofRecipients, [maya.id])
        XCTAssertEqual(store.activeMyStories.map(\.id), [result.story!.id], "one story in my tape")

        // What reached the server.
        await waitFor("three story rows and one proof", timeout: 10) {
            self.backend.rows("story_posts").count == 3 && self.backend.rows("direct_messages").count == 1
        }
        let posts = backend.rows("story_posts")
        XCTAssertEqual(posts.filter { $0["circle_id"] == nil || $0["circle_id"] is NSNull }.count, 1, "one general story")
        XCTAssertEqual(Set(posts.compactMap { StubBackend.norm(StubBackend.str($0["circle_id"])) }),
                       [HarnessFixtures.circleId, longRun], "one clip per chosen circle")
        XCTAssertTrue(posts.allSatisfy { StubBackend.str($0["author_id"]) == me && StubBackend.str($0["media_path"]) != nil },
                      "every post is mine and carries its photo: \(posts)")
        let proof = backend.rows("direct_messages")[0]
        XCTAssertEqual(StubBackend.str(proof["sender_id"]), me)
        XCTAssertEqual(StubBackend.str(proof["recipient_id"]), f.maya.id)
        XCTAssertEqual(StubBackend.str(proof["kind"]), "proof")
        XCTAssertEqual(StubBackend.str(proof["body"]), "first light")
        XCTAssertNotNil(StubBackend.str(proof["media_path"]))
        XCTAssertEqual(backend.blobPaths("stories").count, 3, "each story row has its own media")
        XCTAssertEqual(backend.blobPaths("proofs").count, 1, "the proof carries its photo")
        XCTAssertFalse(posts.contains { StubBackend.str($0["author_id"]) == f.maya.id }, "the friend gets a proof, not a story")
        social.stop()
    }
}

// MARK: - REQ-231

@MainActor
final class StorySeenByTests: StubTestCase {
    private let f = HarnessFixtures.self

    /// On my circle clip, "Seen by" lists the friend who watched it and
    /// the circle mate who isn't my friend, with a heart for the liker.
    func testIncludesCircleMembers() async throws {
        signIn()
        let me = TestHarness.meId
        f.seedMe(backend)
        f.seedFriends(backend)
        f.seedCircle(backend)
        let kai = "00000000-0000-4000-8000-0000000006ff"
        backend.insert("profiles", [HarnessFixtures.profile(kai, "Kai Moon", "kai")])
        backend.insert("circle_members", [["circle_id": HarnessFixtures.circleId, "user_id": kai, "role": "member"]])

        let clip = StoryWorld.id()
        let story = StoryWorld.id()
        backend.insert("story_posts", [
            ["id": clip, "author_id": me, "caption": "pages done", "circle_id": HarnessFixtures.circleId, "created_at": StoryWorld.ago(30)],
            ["id": story, "author_id": me, "caption": "hello friends", "created_at": StoryWorld.ago(20)],
        ])
        backend.insert("story_views", [
            ["post_id": clip, "viewer_id": f.maya.id],
            ["post_id": clip, "viewer_id": kai],
            ["post_id": story, "viewer_id": f.jun.id],
        ])
        backend.insert("story_likes", [["id": StoryWorld.id(), "post_id": clip, "user_id": kai, "created_at": StoryWorld.ago(10)]])
        backend.insert("story_comments", [["id": StoryWorld.id(), "post_id": clip, "user_id": f.ola.id,
                                           "body": "lovely", "created_at": StoryWorld.ago(9)]])

        let (store, social) = await StoryWorld.start()
        XCTAssertFalse(store.friends.contains { $0.displayName == "Kai Moon" }, "Kai is not my friend")

        let viewers = store.storyViewers(forPost: UUID(uuidString: clip)!)
        XCTAssertEqual(Set(viewers.map(\.friend.displayName)), ["Maya Reyes", "Ola Bello", "Kai Moon"],
                       "the watcher, the commenter and the circle mate all show")
        XCTAssertEqual(viewers.filter(\.didReact).map(\.friend.displayName), ["Kai Moon"], "a heart for the liker only")
        XCTAssertEqual(store.seenCount(forPost: UUID(uuidString: clip)!), 3)
        XCTAssertEqual(store.storyViewers(forPost: UUID(uuidString: story)!).map(\.friend.displayName), ["Jun Park"])
        social.stop()
    }
}

// MARK: - REQ-234

@MainActor
final class StoryExpiryTests: StubTestCase {
    private let f = HarnessFixtures.self

    /// A general story older than 24 h is gone from every feed even
    /// though the sync still fetches it (its window runs to 25 h so the
    /// sweep never races the screen); a circle clip of any age stays.
    func testHiddenAfter24h() async throws {
        signIn()
        let me = TestHarness.meId
        f.seedMe(backend)
        f.seedFriends(backend)
        f.seedCircle(backend)
        let fresh = StoryWorld.id(), stale = StoryWorld.id(), mineStale = StoryWorld.id(), clip = StoryWorld.id()
        backend.insert("story_posts", [
            ["id": fresh, "author_id": f.maya.id, "caption": "this morning", "created_at": StoryWorld.ago(23 * 60)],
            ["id": stale, "author_id": f.jun.id, "caption": "yesterday", "created_at": StoryWorld.ago(24 * 60 + 20)],
            ["id": mineStale, "author_id": me, "caption": "my yesterday", "created_at": StoryWorld.ago(24 * 60 + 10)],
            ["id": clip, "author_id": f.maya.id, "caption": "pages", "circle_id": HarnessFixtures.circleId,
             "created_at": StoryWorld.ago(3 * 24 * 60)],
        ])

        let (store, social) = await StoryWorld.start()
        let ids = Set(store.storyPosts.map(\.id))
        XCTAssertTrue(ids.contains(UUID(uuidString: stale)!), "the sync still holds the 24h20m story (25 h window)")

        let maya = store.friends.first { $0.displayName == f.maya.name }!
        let jun = store.friends.first { $0.displayName == f.jun.name }!
        XCTAssertEqual(store.friendStoryFeed(muted: []).map(\.id), [UUID(uuidString: fresh)!], "only the 23 h story is in the feed")
        XCTAssertEqual(store.activeFriendStories.map(\.id), [UUID(uuidString: fresh)!])
        XCTAssertTrue(store.hasAnyActiveStories(forFriendId: maya.id))
        XCTAssertFalse(store.hasAnyActiveStories(forFriendId: jun.id), "Jun's ring is gone at 24 h")
        XCTAssertTrue(store.activeMyStories.isEmpty, "my own day-old story has left my tape too")
        XCTAssertNil(store.currentStoryPost(forFriendId: jun.id))

        // The circle clip never expires.
        let circle = UUID(uuidString: HarnessFixtures.circleId)!
        XCTAssertEqual(store.circleClips(circleId: circle, scope: .whole).map(\.id), [UUID(uuidString: clip)!])
        XCTAssertFalse(store.storyPosts.first { $0.id == UUID(uuidString: clip)! }!.isExpired())
        social.stop()
    }
}

// MARK: - REQ-235

@MainActor
final class CircleClipTests: StubTestCase {
    private let f = HarnessFixtures.self

    /// Today shows today's clips, Whole journey the 30-day live window,
    /// a task-tied clip carries its earned task, and opening Our story
    /// pulls the history older than 30 days, which then stays.
    func testWindowAndArchive() async throws {
        signIn()
        let me = TestHarness.meId
        f.seedMe(backend)
        f.seedFriends(backend)
        f.seedCircle(backend)
        let task = backend.rows("circle_tasks").first { StubBackend.str($0["title"]) == "Write three pages" }!
        let taskId = StubBackend.str(task["id"])!
        let cid = HarnessFixtures.circleId
        let today = StoryWorld.id(), tenDays = StoryWorld.id(), old = StoryWorld.id(), ancient = StoryWorld.id(), general = StoryWorld.id()
        backend.insert("story_posts", [
            ["id": today, "author_id": f.maya.id, "caption": "three pages", "circle_id": cid,
             "attached_task_id": taskId, "created_at": StoryWorld.ago(5)],
            ["id": tenDays, "author_id": me, "caption": "ten days in", "circle_id": cid, "created_at": StoryWorld.ago(10 * 24 * 60)],
            ["id": old, "author_id": f.maya.id, "caption": "week six", "circle_id": cid, "created_at": StoryWorld.ago(45 * 24 * 60)],
            ["id": ancient, "author_id": me, "caption": "the first page", "circle_id": cid, "created_at": StoryWorld.ago(400 * 24 * 60)],
            ["id": general, "author_id": f.maya.id, "caption": "not a clip", "created_at": StoryWorld.ago(5)],
        ])
        func u(_ s: String) -> UUID { UUID(uuidString: s)! }
        let circleId = u(cid)

        let (store, social) = await StoryWorld.start()
        XCTAssertEqual(store.circleClips(circleId: circleId, scope: .today).map(\.id), [u(today)], "Today: today's clip")
        XCTAssertEqual(store.circleClips(circleId: circleId, scope: .whole).map(\.id), [u(tenDays), u(today)],
                       "Whole journey: the live 30-day window, oldest first")

        // The earned badge.
        guard let circle = store.circle(by: circleId) else { return XCTFail("the circle synced") }
        let clips = store.circleClips(circleId: circleId, scope: .whole)
        XCTAssertEqual(store.earnedTask(for: clips[1], in: circle)?.title, "Write three pages")
        XCTAssertNil(store.earnedTask(for: clips[0], in: circle), "an untied clip has no badge")

        // Opening Our story loads the history.
        await social.loadCircleArchive(circleId: circleId)
        XCTAssertEqual(store.circleClips(circleId: circleId, scope: .whole).map(\.id), [u(ancient), u(old), u(tenDays), u(today)])
        XCTAssertEqual(store.circleClips(circleId: circleId, scope: .today).map(\.id), [u(today)], "Today is unchanged")

        // A routine refresh keeps the history being read.
        await social.refreshStories()
        XCTAssertEqual(store.circleClips(circleId: circleId, scope: .whole).count, 4)
        social.stop()
    }
}

// MARK: - REQ-237

@MainActor
final class MuteTests: StubTestCase {
    private let f = HarnessFixtures.self

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: "moderation.hiddenStories.\(TestHarness.meId)")
        super.tearDown()
    }

    /// Muting Maya takes her stories out of my feed, now and on the next
    /// launch, and nothing about it goes anywhere but my own mutes row.
    func testMutedStoriesHidden() async throws {
        signIn()
        let me = TestHarness.meId
        f.seedMe(backend)
        f.seedFriends(backend)
        let mayaStory = StoryWorld.id(), junStory = StoryWorld.id()
        backend.insert("story_posts", [
            ["id": mayaStory, "author_id": f.maya.id, "caption": "Maya's morning", "created_at": StoryWorld.ago(30)],
            ["id": junStory, "author_id": f.jun.id, "caption": "Jun's run", "created_at": StoryWorld.ago(20)],
        ])
        let moderation = ModerationService()
        await moderation.loadBlocks(myUserId: me)
        let (store, social) = await StoryWorld.start()
        func feed() -> Set<UUID> { Set(store.friendStoryFeed(muted: moderation.mutedLocalIds).map(\.id)) }
        XCTAssertEqual(feed(), [UUID(uuidString: mayaStory)!, UUID(uuidString: junStory)!])

        backend.clearRequests()
        await moderation.mute(f.maya.id, myUserId: me)
        XCTAssertFalse(moderation.showError, moderation.errorMessage ?? "")
        XCTAssertEqual(feed(), [UUID(uuidString: junStory)!], "Maya's story left the feed")
        await social.refreshStories()
        XCTAssertEqual(feed(), [UUID(uuidString: junStory)!], "and stays out after a sync")

        // She is never told: the only write is my own mutes row, no push,
        // no message, and the friendship is untouched.
        let writes = backend.requests.filter { $0.method != "GET" && $0.method != "HEAD" }
        XCTAssertEqual(writes.map(\.path), ["/rest/v1/mutes"], "nothing but the mute was written: \(writes.map(\.path))")
        XCTAssertTrue(requests(to: "/functions/v1/send-push").isEmpty)
        let mutes = backend.rows("mutes")
        XCTAssertEqual(mutes.count, 1)
        XCTAssertEqual(StubBackend.str(mutes[0]["muter_id"]), me)
        XCTAssertEqual(StubBackend.str(mutes[0]["muted_id"]), f.maya.id)
        XCTAssertEqual(backend.rows("friendships").count, 3, "still friends")
        XCTAssertTrue(store.friends.contains { $0.displayName == f.maya.name }, "still in my friends")

        // A later launch: new services, same account, same quiet.
        let moderation2 = ModerationService()
        await moderation2.loadBlocks(myUserId: me)
        let (store2, social2) = await StoryWorld.start()
        XCTAssertEqual(Set(store2.friendStoryFeed(muted: moderation2.mutedLocalIds).map(\.id)), [UUID(uuidString: junStory)!])
        social.stop()
        social2.stop()
    }
}
