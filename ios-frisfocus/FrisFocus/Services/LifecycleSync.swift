//
//  LifecycleSync.swift
//  FrisFocus
//
//  What the app does with its sync services when the scene changes phase
//  (VISION §28): backgrounding flushes everything that is pending, and
//  coming back pulls and flushes every service, retries what failed while
//  the phone had no network, and clears the icon badge.
//
//  This lives outside `ContentView` so the same code path runs in the app
//  and in the unit tests that drive it.
//

import Foundation
import UIKit

@MainActor
struct LifecycleSync {
    let store: Store
    let userId: String?
    let seasonSync: SeasonSyncService
    let notesSync: NotesSyncService
    let proofLibrarySync: ProofLibrarySyncService
    let socialSync: SocialSyncService
    let messageGraph: MessageGraphService
    let friendGraph: FriendGraphService
    let goldenHour: GoldenHourService
    let cadence: CadenceLinkService

    /// The app is leaving the foreground: write what is debounced, then
    /// push every queue. Best effort, inside a background-task assertion so
    /// iOS lets the requests finish; anything that doesn't get out stays
    /// queued on disk for the next foreground.
    func background() async {
        store.flushPendingSaves()
        guard userId != nil else { return }
        var assertion = UIBackgroundTaskIdentifier.invalid
        assertion = UIApplication.shared.beginBackgroundTask(withName: "ff.flushPending") {
            UIApplication.shared.endBackgroundTask(assertion)
            assertion = .invalid
        }
        async let season: Void = seasonSync.flushNow()
        async let notes: Void = notesSync.flushNow()
        async let proofs: Void = proofLibrarySync.flushNow()
        async let stories: Void = socialSync.retryPendingStoryUploads()
        _ = await (season, notes, proofs, stories)
        if assertion != .invalid { UIApplication.shared.endBackgroundTask(assertion) }
    }

    /// The app is back in front: every sync service pulls what changed
    /// while it was away and flushes what the person did offline, then the
    /// icon badge clears (they are looking at the app now).
    func foreground() async {
        if let myId = userId {
            async let cadenceDone: Void = cadence.sync(into: store, myUserId: myId)
            // Anything that arrived while the socket was suspended, then
            // whatever failed to send offline goes out on its own.
            async let messages: Void = syncMessages(myId)
            async let proofs: Void = syncProofs()
            async let friends: Void = friendGraph.load(myUserId: myId)
            // A turns-mode pick may have landed; refresh the alerts.
            async let golden: Void = goldenHour.load(myUserId: myId)
            async let social: Void = syncSocial()
            async let notes: Void = syncNotes()
            async let season: Void = syncSeason()
            _ = await (cadenceDone, messages, proofs, friends, golden, social, notes, season)
        }
        NotificationManager.clearBadge()
    }

    private func syncMessages(_ myId: String) async {
        await messageGraph.load(myUserId: myId)
        await messageGraph.retryFailedSends(myUserId: myId)
    }

    private func syncProofs() async {
        await proofLibrarySync.refresh()
        await proofLibrarySync.flushNow()
    }

    private func syncSocial() async {
        await socialSync.refreshAll()
        await socialSync.retryPendingStoryUploads()
    }

    private func syncNotes() async {
        await notesSync.pullRemote()
        await notesSync.flushNow()
    }

    private func syncSeason() async {
        await seasonSync.pullRemote()
        await seasonSync.flushNow()
    }
}
