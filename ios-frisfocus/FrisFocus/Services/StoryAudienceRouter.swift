//
//  StoryAudienceRouter.swift
//  FrisFocus
//
//  Where one finished capture goes (VISION §21, Audience). Any mix is
//  allowed, and each destination becomes its own real thing:
//
//   • the 24 h story → one general story post (friends, expires in a day)
//   • each chosen circle → one circle clip (never expires; the
//     originating circle keeps the earned-task badge and event tag)
//   • each chosen friend → one direct proof in your thread with them
//
//  Picking several friends is never a group thread: each one gets their
//  own proof.
//

import Foundation

/// The destinations picked in capture review.
struct StoryAudience: Equatable {
    var story24h: Bool
    var circleIds: [UUID]
    var friendIds: [UUID]
}

/// What a routed capture created.
struct StoryRouteResult {
    var story: StoryPost?
    var circleClips: [StoryPost] = []
    /// Friends whose direct proof was handed to their thread.
    var proofRecipients: [UUID] = []
}

@MainActor
enum StoryAudienceRouter {
    @discardableResult
    static func route(
        media: Data?,
        type: MediaType,
        caption: String?,
        duration: Double?,
        audience: StoryAudience,
        originatingCircleId: UUID? = nil,
        earnedTaskId: UUID? = nil,
        originatingEventId: UUID? = nil,
        store: Store,
        messages: MessageGraphService?
    ) -> StoryRouteResult {
        var result = StoryRouteResult()

        if audience.story24h {
            result.story = store.postMedia(
                imageData: media,
                type: type,
                caption: caption,
                circleId: nil,
                attachedCircleTaskId: nil,
                durationSeconds: duration
            )
        }

        for circleId in audience.circleIds {
            let isOrigin = circleId == originatingCircleId
            result.circleClips.append(store.postMedia(
                imageData: media,
                type: type,
                caption: caption,
                circleId: circleId,
                attachedCircleTaskId: isOrigin ? earnedTaskId : nil,
                eventId: isOrigin ? originatingEventId : nil,
                durationSeconds: duration
            ))
        }

        guard !audience.friendIds.isEmpty else { return result }

        // A signed-in phone sends each friend a real proof through their
        // thread (upload, row, push; a failure stays in the thread with
        // tap-to-retry). Without an account there is no thread to reach,
        // so the moment is kept on this phone only.
        let trimmed = caption?.trimmingCharacters(in: .whitespacesAndNewlines)
        let proofCaption = (trimmed?.isEmpty == false) ? trimmed : nil
        var localOnly: [UUID] = []
        for friendId in audience.friendIds {
            if let messages,
               let social = store.social,
               let myUserId = social.myUserId,
               let remote = social.remoteId(forLocal: friendId),
               let media, !media.isEmpty,
               messages.startProofSend(
                   to: remote,
                   data: media,
                   mediaKind: type == .video ? .video : .photo,
                   durationSeconds: duration,
                   caption: proofCaption,
                   myUserId: myUserId
               ) {
                result.proofRecipients.append(friendId)
            } else {
                localOnly.append(friendId)
            }
        }
        if !localOnly.isEmpty, store.social?.myUserId == nil {
            let shares = store.sendDirect(
                imageData: media,
                type: type,
                caption: caption,
                friendIds: localOnly,
                circleIds: [],
                durationSeconds: duration
            )
            result.proofRecipients.append(contentsOf: shares.compactMap(\.recipientFriendId))
        }
        return result
    }
}
