//
//  LifecycleSyncTests.swift
//  FrisFocusTests
//
//  REQ-276 (VISION §28): backgrounding flushes everything pending;
//  foregrounding makes every sync service pull and flush, retries what
//  failed to send offline, and clears the icon badge. Both run through
//  `LifecycleSync`, the one code path `ContentView`'s scene-phase handler
//  calls. Real services against the stub server; only the network (and
//  the connection-cost reading) is the boundary.
//

import XCTest
import UIKit
@testable import FrisFocus

@MainActor
final class LifecycleSyncTests: StubTestCase {
    private nonisolated var me: String { TestHarness.meId }
    private var maya: String { HarnessFixtures.maya.id }

    private var badgeWrites: [Int] = []
    private var priorBadgeSetter: ((Int) -> Void)?

    override func setUp() {
        super.setUp()
        let d = UserDefaults.standard
        for key in d.dictionaryRepresentation().keys
        where ["seasonSync.", "notesSync.", "proofLibrarySync.", "socialSync."].contains(where: key.hasPrefix) {
            d.removeObject(forKey: key)
        }
        for (record, _) in FailedSendStore.loadAll(userId: me) { FailedSendStore.remove(record.id) }
        HarnessFixtures.seedMe(backend)
        HarnessFixtures.seedFriends(backend)
        MainActor.assumeIsolated {
            priorBadgeSetter = NotificationManager.badgeSetter
            badgeWrites = []
            NotificationManager.badgeSetter = { [weak self] count in
                // The setter is called from the main actor in the app.
                MainActor.assumeIsolated { self?.badgeWrites.append(count) }
            }
        }
    }

    override func tearDown() {
        MainActor.assumeIsolated {
            if let priorBadgeSetter { NotificationManager.badgeSetter = priorBadgeSetter }
        }
        for (record, _) in FailedSendStore.loadAll(userId: me) { FailedSendStore.remove(record.id) }
        super.tearDown()
    }

    // MARK: Helpers

    private func encode<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    private func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }

    private struct Phone {
        var store: Store
        var sync: LifecycleSync
        var season: SeasonSyncService
        var notes: NotesSyncService
        var proofs: ProofLibrarySyncService
        var social: SocialSyncService
        var messages: MessageGraphService
        var friends: FriendGraphService
    }

    /// A signed-in phone with an empty record and every sync service
    /// started, as it is a moment after launch.
    private func launchPhone() async -> Phone {
        let store = Store()
        store.wipeForAccountChange()
        store.appMode = .clean
        store.notes = []
        store.folders = []
        store.proofLibrary = []
        store.storyPosts = []
        store.friends = []
        let season = SeasonSyncService()
        let notes = NotesSyncService()
        let proofs = ProofLibrarySyncService(connection: { FakeConnection(unmetered: true) })
        let social = SocialSyncService()
        let messages = MessageGraphService()
        let friends = FriendGraphService()
        await season.start(myUserId: me, store: store)
        await notes.start(myUserId: me, store: store)
        await proofs.start(myUserId: me, store: store)
        await social.start(myUserId: me, store: store)
        await messages.load(myUserId: me)
        let sync = LifecycleSync(
            store: store, userId: me, seasonSync: season, notesSync: notes, proofLibrarySync: proofs,
            socialSync: social, messageGraph: messages, friendGraph: friends,
            goldenHour: GoldenHourService(), cadence: CadenceLinkService()
        )
        return Phone(store: store, sync: sync, season: season, notes: notes, proofs: proofs,
                     social: social, messages: messages, friends: friends)
    }

    private func photo() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }.jpegData(compressionQuality: 0.8)!
    }

    private func cloudPayload(_ slice: String) -> String? {
        backend.rows("season_sync").first { ($0["slice_key"] as? String) == slice }?["payload"] as? String
    }

    // MARK: Background flushes pending changes

    func testBackgroundFlush() async throws {
        signIn()
        let phone = await launchPhone()
        let store = phone.store

        // No network: a season is built, a note written, a proof saved and a
        // story posted. Each is queued on the phone and none reaches the cloud.
        backend.setOffline(true)
        var season = Store.seedSeason()
        season.name = "Written Before Backgrounding"
        store.currentSeason = season
        store.tasks = Store.seedTasks()
        store.flushPendingSaves()
        let note = Note(body: "A thought on the train")
        store.addNote(note)
        let proofId = try XCTUnwrap(store.recordProofToLibrary(.photo(Data(repeating: 7, count: 2_048) + Data([0xFF, 0xD9])), source: .saved))
        let post = store.postMedia(imageData: photo(), type: .photo, caption: "Still here", circleId: nil, attachedCircleTaskId: nil)
        // Let each service's own debounced attempt run, and fail, offline.
        try await Task.sleep(for: .seconds(1.5))

        XCTAssertNil(cloudPayload("season"), "nothing reached the cloud while offline")
        XCTAssertTrue(backend.rows("notes").isEmpty)
        XCTAssertTrue(backend.rows("proof_library").isEmpty)
        XCTAssertTrue(backend.rows("story_posts").isEmpty)

        // The network is back, and the app is sent to the background.
        backend.setOffline(false)
        await phone.sync.background()

        XCTAssertTrue((cloudPayload("season") ?? "").contains("Written Before Backgrounding"),
                      "the season flushed on backgrounding")
        XCTAssertNotNil(cloudPayload("tasks"), "the board flushed too")
        XCTAssertTrue(backend.rows("notes").contains { s($0["id"]) == note.id.uuidString.lowercased() },
                      "the note flushed")
        XCTAssertTrue(backend.rows("proof_library").contains { s($0["id"]) == proofId.uuidString.lowercased() },
                      "the proof library row flushed")
        XCTAssertTrue(backend.rows("story_posts").contains { s($0["id"]) == post.id.uuidString.lowercased() },
                      "the story that failed offline went out")
        phone.season.stop()
        phone.notes.stop()
        phone.proofs.stop()
        phone.social.stop()
    }

    // MARK: Foreground pulls, flushes and clears the badge

    func testForegroundPull() async throws {
        signIn()
        let phone = await launchPhone()
        let store = phone.store

        // The phone goes offline and the person keeps going: a note and a
        // season edit are queued, a message and a story fail to send.
        backend.setOffline(true)
        var season = Store.seedSeason()
        season.name = "Built While Away"
        store.currentSeason = season
        store.flushPendingSaves()
        let note = Note(body: "Written offline")
        store.addNote(note)
        await phone.messages.sendNote(to: maya, text: "On my way", myUserId: me)
        let post = store.postMedia(imageData: photo(), type: .photo, caption: "Offline story", circleId: nil, attachedCircleTaskId: nil)
        try await Task.sleep(for: .seconds(1.5))
        XCTAssertEqual(phone.messages.failedMessageIds.count, 1, "the message is waiting to be sent")

        // Meanwhile, on the server (another phone, a friend): a newer board,
        // a note from the other phone, a proof in the library, a message from
        // Maya, and a new friend.
        let stamp = StubBackend.iso(Date().addingTimeInterval(60))
        backend.insert("season_sync", [
            ["user_id": me, "slice_key": "tasks", "payload": try encode(Store.seedTasks()), "updated_at": stamp],
        ])
        let otherNote = UUID()
        backend.insert("notes", [[
            "id": otherNote.uuidString, "user_id": me, "body": "From the other phone", "label": NSNull(),
            "folder_id": NSNull(), "is_pinned": false, "tags": [String](), "voice_memos": [Any](),
            "photos": [Any](), "created_at": stamp, "updated_at": stamp,
        ]])
        let libraryItem = UUID()
        backend.insert("proof_library", [[
            "id": libraryItem.uuidString, "user_id": me, "kind": "photo", "captured_at": stamp,
            "media_path": NSNull(), "shared_to": [String](),
        ]])
        backend.insert("direct_messages", [[
            "id": UUID().uuidString.lowercased(), "sender_id": maya, "recipient_id": me, "kind": "note",
            "body": "Welcome back", "created_at": stamp,
        ]])
        let quinn = (id: "00000000-0000-4000-8000-0000000000b4", name: "Quinn Ames", handle: "quinn")
        backend.insert("profiles", [HarnessFixtures.profile(quinn.id, quinn.name, quinn.handle)])
        backend.insert("friendships", [["user_a": min(me, quinn.id), "user_b": max(me, quinn.id)]])

        // The app comes back to the front with the icon showing a badge.
        NotificationManager.syncBadge(7)
        XCTAssertEqual(badgeWrites.last, 7)
        backend.setOffline(false)
        await phone.sync.foreground()

        // Pulled.
        XCTAssertTrue(store.notes.contains { $0.id == otherNote }, "the note from the other phone arrived")
        XCTAssertEqual(Set(store.tasks.map(\.title)), Set(Store.seedTasks().map(\.title)), "the newer board arrived")
        XCTAssertTrue(store.proofLibrary.contains { $0.id == libraryItem }, "the library row arrived")
        XCTAssertTrue(phone.friends.friends.contains { $0.id == quinn.id }, "the new friend arrived")
        XCTAssertTrue(phone.messages.messages.contains { $0.body == "Welcome back" }, "Maya's message arrived")

        // Flushed.
        XCTAssertTrue(backend.rows("notes").contains { s($0["id"]) == note.id.uuidString.lowercased() },
                      "the note written offline went up")
        XCTAssertTrue((cloudPayload("season") ?? "").contains("Built While Away"), "the season edit went up")
        XCTAssertTrue(backend.rows("direct_messages").contains { ($0["body"] as? String) == "On my way" },
                      "the message that failed offline was sent")
        XCTAssertTrue(phone.messages.failedMessageIds.isEmpty, "nothing is left waiting to send")
        XCTAssertTrue(backend.rows("story_posts").contains { s($0["id"]) == post.id.uuidString.lowercased() },
                      "the offline story was sent")

        // And the badge cleared, last.
        XCTAssertEqual(badgeWrites.last, 0, "the icon badge is cleared when the app is in front")
        phone.season.stop()
        phone.notes.stop()
        phone.proofs.stop()
        phone.social.stop()
    }
}
