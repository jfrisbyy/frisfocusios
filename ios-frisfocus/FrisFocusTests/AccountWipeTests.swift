//
//  AccountWipeTests.swift
//  FrisFocusTests
//
//  REQ-008: sign-out pushes every pending sync while still signed in,
//  then deletes the tokens and erases the account from the phone.
//

import XCTest
@testable import FrisFocus

@MainActor
final class AccountWipeTests: StubTestCase {

    private func settle(_ seconds: Double = 0.3) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    func testSignOutFlushesThenWipes() async throws {
        signIn()
        let store = Store()
        store.currentSeason = Store.seedSeason()
        store.tasks = Store.seedTasks()
        store.flushPendingSaves()

        let auth = AuthManager()
        let seasonSync = SeasonSyncService()
        let notesSync = NotesSyncService()
        let proofSync = ProofLibrarySyncService()
        let socialSync = SocialSyncService()
        let walkthrough = WalkthroughManager()
        while auth.isLoading { await settle(0.05) }
        XCTAssertEqual(auth.user?.id, TestHarness.meId)

        await seasonSync.start(myUserId: TestHarness.meId, store: store)
        await notesSync.start(myUserId: TestHarness.meId, store: store)
        await proofSync.start(myUserId: TestHarness.meId, store: store)

        // Offline edits queue but can't go up.
        backend.setOffline(true)
        var task = store.tasks[0]
        task.title = "Edited while offline"
        store.tasks[0] = task
        store.flushPendingSaves()
        store.addNote(Note(body: "Written on the train"))
        let proof = ProofLibraryItem(filename: "proof-offline.jpg")
        store.proofLibrary.append(proof)
        proofSync.proofRecorded(proof.id)
        store.friends = [Friend(displayName: "Maya R.", initials: "MR", accentColorHex: "7F77DD")]
        OnboardingProgress.save(.fork)
        await settle(1.2)   // let any debounced flush try (and fail) offline

        // Back online; sign out.
        backend.setOffline(false)
        backend.clearRequests()
        let services = AccountLifecycle.Services(
            auth: auth, store: store, seasonSync: seasonSync, notesSync: notesSync,
            proofLibrarySync: proofSync, socialSync: socialSync, walkthrough: walkthrough)
        await AccountLifecycle.signOut(services)

        // 1. Every pending queue went up, authenticated as the person —
        //    i.e. before the tokens were deleted.
        func flushed(_ table: String) -> [StubRequestRecord] {
            requests(to: "/rest/v1/\(table)", method: "POST")
                .filter { StubBackend.userId(fromAuthorization: $0.headers["Authorization"]) == TestHarness.meId }
        }
        XCTAssertFalse(flushed("season_sync").isEmpty, "season slices flushed")
        XCTAssertTrue(flushed("season_sync").contains { String(data: $0.body ?? Data(), encoding: .utf8)?.contains("Edited while offline") == true },
                      "the offline task edit went up")
        XCTAssertFalse(flushed("notes").isEmpty, "notes flushed")
        XCTAssertFalse(flushed("proof_library").isEmpty, "proof library rows flushed")

        // 2. Signed out.
        XCTAssertNil(auth.user)
        XCTAssertNil(KeychainHelper.get("access_token"))
        XCTAssertNil(KeychainHelper.get("refresh_token"))

        // 3. Nothing of the account is left, in memory or on disk.
        XCTAssertEqual(store.appMode, .uninitialized, "the welcome screen shows")
        XCTAssertTrue(store.currentSeason.name.isEmpty)
        XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertTrue(store.notes.isEmpty)
        XCTAssertTrue(store.proofLibrary.isEmpty)
        XCTAssertTrue(store.friends.isEmpty)
        XCTAssertTrue(store.logEntries.isEmpty)
        XCTAssertNil(OnboardingProgress.restore())
        XCTAssertNil(SeasonSetupResumeStore.load())
        XCTAssertNil(UserDefaults.standard.string(forKey: "appMode"))

        let reloaded = Store()
        XCTAssertEqual(reloaded.appMode, .uninitialized)
        XCTAssertTrue(reloaded.tasks.isEmpty)
        XCTAssertTrue(reloaded.notes.isEmpty)
        XCTAssertTrue(reloaded.friends.isEmpty)
        XCTAssertTrue(reloaded.currentSeason.name.isEmpty)
    }
}
