//
//  Store+Stories.swift
//  FrisFocus
//
//  The story rules the surfaces share (VISION §21), kept out of the
//  views so every surface asks the same question the same way:
//
//   • The friends feed: unexpired general stories, minus anyone muted.
//   • A circle's tape: Today, or the whole journey.
//   • The "earned" badge: the circle task a clip documents.
//

import Foundation

extension Store {
    /// The friends story feed: unexpired general stories, newest first,
    /// with muted people's stories left out. Muting is quiet — nothing
    /// is sent anywhere; their stories simply don't come to you.
    func friendStoryFeed(muted: Set<UUID>) -> [StoryPost] {
        guard !muted.isEmpty else { return activeFriendStories }
        return activeFriendStories.filter { !muted.contains($0.authorId) }
    }

    /// One circle's clips for the player, oldest first. `.today` keeps
    /// the clips made on `now`'s local day; `.whole` is every clip held,
    /// including history pulled from the archive.
    func circleClips(circleId: UUID, scope: CircleStoryScope, now: Date = Date()) -> [StoryPost] {
        let cal = Calendar.current
        return storyPosts
            .filter { post in
                guard post.circleId == circleId else { return false }
                switch scope {
                case .today: return cal.isDate(post.createdAt, inSameDayAs: now)
                case .whole: return true
                }
            }
            .sorted { $0.createdAt < $1.createdAt }
    }

    /// The circle task a clip was made for, when it was tied to one that
    /// the circle still has — the "earned" badge.
    func earnedTask(for post: StoryPost, in circle: FFCircle) -> CircleTask? {
        guard post.circleId == circle.id, let taskId = post.attachedCircleTaskId else { return nil }
        return circle.tasks.first { $0.id == taskId }
    }
}
