//
//  OfflineQueueTests.swift
//  FrisFocusTests
//
//  REQ-274 (VISION §28): a message, a story and a new circle attempted
//  with no network persist on the phone, survive the app going away, and
//  go out when the network returns. Nothing silently vanishes.
//

import XCTest
import UIKit
@testable import FrisFocus

@MainActor
final class OfflineQueueTests: StubTestCase {
    private nonisolated var me: String { TestHarness.meId }
    private var maya: String { HarnessFixtures.maya.id }

    override func setUp() {
        super.setUp()
        let d = UserDefaults.standard
        for key in d.dictionaryRepresentation().keys where key.hasPrefix("socialSync.") { d.removeObject(forKey: key) }
        d.removeObject(forKey: "pendingCircleCreates")
        for (record, _) in FailedSendStore.loadAll(userId: me) { FailedSendStore.remove(record.id) }
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
    }

    override func tearDown() {
        for (record, _) in FailedSendStore.loadAll(userId: me) { FailedSendStore.remove(record.id) }
        super.tearDown()
    }

    private func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }

    private func photo() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { ctx in
            UIColor.purple.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }.jpegData(compressionQuality: 0.8)!
    }

    func testSocialActionsQueue() async throws {
        signIn()
        let store = FocusFixture.store()
        store.friends = []
        store.storyPosts = []
        store.circles = []
        let social = SocialSyncService()
        await social.start(myUserId: me, store: store)
        await waitFor("friends") { store.friends.count == 3 }
        let messages = MessageGraphService()
        await messages.load(myUserId: me)

        // No network.
        backend.setOffline(true)

        // A message.
        await messages.sendNote(to: maya, text: "Running a few minutes behind", myUserId: me)
        let queuedMessage = try XCTUnwrap(messages.thread(withFriendId: maya, myUserId: me).first)
        XCTAssertEqual(messages.sendState(queuedMessage.id), .failed, "the message stays in the thread, waiting")
        await waitFor("the message on disk") { FailedSendStore.loadAll(userId: self.me).count == 1 }

        // A story.
        let post = store.postMedia(imageData: photo(), type: .photo, caption: "Out for a walk", circleId: nil, attachedCircleTaskId: nil)
        await waitFor("the story marked as not sent") { social.failedStoryUploadIds.contains(post.id) }
        XCTAssertTrue(store.storyPosts.contains { $0.id == post.id }, "the story is kept on the phone")

        // A circle.
        let mayaLocal = social.localId(forRemote: maya)
        let circle = store.createCircle(name: "Evening pages", type: .parallel, memberFriendIds: [mayaLocal],
                                        timeframe: .ongoing, taskTitles: ["Write a page"])
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertTrue(store.pendingCircleCreateIds.contains(circle.id), "the circle waits for its first confirmed send")
        XCTAssertTrue(store.circles.contains { $0.id == circle.id }, "and stays on the phone")

        XCTAssertTrue(backend.rows("direct_messages").isEmpty)
        XCTAssertTrue(backend.rows("story_posts").isEmpty)
        XCTAssertTrue(backend.rows("circles").isEmpty)

        // The app goes away and comes back: each queue is read from disk.
        let reopenedMessages = MessageGraphService()
        let reopenedSocial = SocialSyncService()
        let reopenedStore = Store()
        reopenedSocial.loadStoryUploadState(for: me)
        XCTAssertTrue(reopenedSocial.pendingStoryUploadIds.contains(post.id), "the story is still queued after a relaunch")
        XCTAssertTrue(reopenedStore.pendingCircleCreateIds.contains(circle.id), "the circle is still queued after a relaunch")
        backend.setOffline(false)
        await reopenedMessages.load(myUserId: me)
        XCTAssertEqual(reopenedMessages.failedMessageIds, [queuedMessage.id], "the message is still waiting after a relaunch")

        // The network returns: each one goes out.
        await reopenedMessages.retryFailedSends(myUserId: me)
        XCTAssertTrue(backend.rows("direct_messages").contains { ($0["body"] as? String) == "Running a few minutes behind" && s($0["recipient_id"]) == maya },
                      "the message was sent")
        XCTAssertTrue(reopenedMessages.failedMessageIds.isEmpty)
        await waitFor("nothing left on disk") { FailedSendStore.loadAll(userId: self.me).isEmpty }

        await social.retryPendingStoryUploads()
        XCTAssertTrue(backend.rows("story_posts").contains { s($0["id"]) == post.id.uuidString.lowercased() }, "the story was sent")
        XCTAssertFalse(social.failedStoryUploadIds.contains(post.id))

        await social.refreshAll()
        await waitFor("the circle on the server") {
            self.backend.rows("circles").contains { self.s($0["id"]) == circle.id.uuidString.lowercased() }
                && self.backend.rows("circle_members").contains { self.s($0["circle_id"]) == circle.id.uuidString.lowercased() }
        }
        await waitFor("the circle's invitation") {
            self.backend.rows("circle_invitations").contains { self.s($0["invitee_id"]) == self.maya }
        }
        await waitFor("the circle no longer pending") { !store.pendingCircleCreateIds.contains(circle.id) }
        social.stop()
    }
}
