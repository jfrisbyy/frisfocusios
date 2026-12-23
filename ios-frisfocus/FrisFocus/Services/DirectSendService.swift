//
//  DirectSendService.swift
//  FrisFocus
//
//  Sending a share or capture to chosen friends (VISION §22). Each
//  friend gets the card as a proof in `direct_messages`, through the
//  same `MessageGraphService` path the Proofs inbox uses, so it lands
//  in their inbox, pushes them, and a failure sits in the thread with
//  "Not sent · Tap to retry" (persisted on disk). The "Sent to…" line
//  is only ever composed from what actually landed.
//

import Foundation

/// Who got it and who didn't, by the Store's local friend ids.
struct DirectSendReport: Equatable {
    var delivered: [UUID] = []
    /// Not delivered. Each is held for retry in that friend's thread,
    /// except a friend that couldn't be resolved at all.
    var notDelivered: [UUID] = []

    var allDelivered: Bool { notDelivered.isEmpty && !delivered.isEmpty }
}

@MainActor
enum DirectSendService {
    /// Sends one card to every chosen friend as a proof. Friends are
    /// sent to one at a time; one failing never stops the others.
    static func send(
        data: Data,
        type: MediaType,
        durationSeconds: Double?,
        caption: String?,
        friendIds: [UUID],
        store: Store,
        social: SocialSyncService,
        messages: MessageGraphService,
        myUserId: String
    ) async -> DirectSendReport {
        var report = DirectSendReport()
        for friendId in friendIds {
            guard let remote = social.remoteId(forLocal: friendId) else {
                report.notDelivered.append(friendId)
                continue
            }
            let outcome = await messages.sendProofOutcome(
                to: remote,
                data: data,
                mediaKind: type == .video ? .video : .photo,
                durationSeconds: durationSeconds,
                caption: caption,
                myUserId: myUserId
            )
            if outcome == .delivered {
                report.delivered.append(friendId)
            } else {
                report.notDelivered.append(friendId)
            }
        }
        // What was really exchanged counts on each friend's page: one
        // local record per friend the server actually has it for.
        if !report.delivered.isEmpty {
            store.sendDirect(imageData: data, type: type, caption: caption,
                             friendIds: report.delivered, circleIds: [],
                             durationSeconds: durationSeconds)
        }
        return report
    }

    /// The line the sender sees once the sends have settled. "Sent to…"
    /// appears only for friends it actually reached; anyone it didn't
    /// reach is named quietly, with the retry in their thread.
    static func toast(for report: DirectSendReport, names: (UUID) -> String, summary: ([String]) -> String) -> String? {
        let sent = report.delivered.map(names)
        let held = report.notDelivered.map(names)
        switch (sent.isEmpty, held.isEmpty) {
        case (true, true): return nil
        case (false, true): return "Sent to \(summary(sent))"
        case (true, false): return "Not sent to \(summary(held)) yet \u{00B7} it\u{2019}s waiting to retry in Proofs"
        case (false, false):
            return "Sent to \(summary(sent)) \u{00B7} not yet to \(summary(held)), waiting to retry in Proofs"
        }
    }
}
