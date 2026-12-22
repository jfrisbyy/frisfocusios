//
//  AccountLifecycle.swift
//  FrisFocus
//
//  Sign out and delete account, end to end (VISION §1).
//
//  Sign-out first pushes every pending sync (season, notes, proof library)
//  while the session is still valid, so nothing the person did offline is
//  lost; then deletes the tokens; then erases every local trace of the
//  account — season, days, tasks, notes, proof cache, capture draft,
//  season-setup snapshot, onboarding progress and the social mirror — so
//  the welcome screen shows and a different account on this phone starts
//  from nothing.
//

import Foundation

@MainActor
enum AccountLifecycle {

    struct Services {
        let auth: AuthManager
        let store: Store
        let seasonSync: SeasonSyncService
        let notesSync: NotesSyncService
        let proofLibrarySync: ProofLibrarySyncService
        let socialSync: SocialSyncService
        let walkthrough: WalkthroughManager
        /// Removes this device's push token before the session goes.
        var notifications: NotificationManager? = nil
    }

    /// Flush, sign out, wipe.
    static func signOut(_ s: Services) async {
        await flushPending(s)
        await s.notifications?.removeDeviceToken()
        await s.auth.signOut()
        wipeLocal(s)
    }

    /// The outcome of a delete-account attempt.
    enum DeleteOutcome: Equatable {
        case deleted
        /// The server could not remove everything; the person stays signed
        /// in and can try again (re-running is safe).
        case partialFailure
    }

    /// Calls `delete-account`; on success signs out and wipes the phone.
    static func deleteAccount(_ s: Services) async -> DeleteOutcome {
        guard await s.auth.deleteAccountOnServer() else { return .partialFailure }
        await s.auth.signOut()
        wipeLocal(s)
        return .deleted
    }

    static func flushPending(_ s: Services) async {
        await s.seasonSync.flushNow()
        await s.notesSync.flushNow()
        await s.proofLibrarySync.flushNow()
    }

    static func wipeLocal(_ s: Services) {
        s.socialSync.stop()
        s.notesSync.stop()
        s.seasonSync.stop()
        s.proofLibrarySync.stop()
        s.store.wipeForAccountChange()
        CaptureDraftStore.clear()
        SeasonSetupResumeStore.clear()
        OnboardingProgress.clear()
        s.walkthrough.resetForAccountChange()
        wipeFiles()
    }

    /// Media and caches the account left on disk (proofs, note photos,
    /// voice memos, milestone media, image cache).
    static func wipeFiles() {
        let fm = FileManager.default
        for dir in [FileManager.SearchPathDirectory.documentDirectory, .applicationSupportDirectory, .cachesDirectory] {
            guard let url = fm.urls(for: dir, in: .userDomainMask).first,
                  let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else { continue }
            for item in items {
                #if DEBUG
                // The UI-test stub server keeps its state here.
                if item.lastPathComponent == "FFHarness" { continue }
                #endif
                try? fm.removeItem(at: item)
            }
        }
    }
}
