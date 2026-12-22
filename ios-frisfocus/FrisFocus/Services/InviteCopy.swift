//
//  InviteCopy.swift
//  FrisFocus
//
//  The words that describe what a shared invite link does, in one place
//  so they can only ever say what the code does: opening the link (after
//  the friend signs in, on a phone that has the app) shows an add-friend
//  prompt for the inviter. Nobody becomes friends just by signing up, and
//  there is no deferred deep link across an install (VISION §2 Decision).
//

import Foundation

enum InviteCopy {
    /// Under "Share your link" on the onboarding invites step.
    static let shareRouteSubtitle =
        "When they open it and sign in, it asks if they want to add you."

    /// Under the invite card on the Friends invite screen.
    static let inviteScreenSubtitle =
        "Share your link or let a friend scan your code. After they sign in, it opens a prompt to add you."

    /// The prefilled note that travels with a shared link.
    static func shareMessage(link: String) -> String {
        "I'm keeping an honest record of my days on FrisFocus. Watch my sun rise — and let me watch yours. Open this once you're signed in and it'll ask to add me: \(link)"
    }

    /// The text sent to a contact who isn't on FrisFocus yet.
    static func contactInviteMessage(handle: String?, link: String) -> String {
        let me = handle.map { "I'm on FrisFocus as \($0)" } ?? "I'm on FrisFocus"
        return "\(me). Once you've signed in, open this and add me — let's keep each other going. \(link)"
    }

    /// Every user-facing line above, for checks that they stay honest.
    static var all: [String] {
        [
            shareRouteSubtitle,
            inviteScreenSubtitle,
            shareMessage(link: "https://example.test/invite"),
            contactInviteMessage(handle: "@robin", link: "https://example.test/invite"),
            contactInviteMessage(handle: nil, link: "https://example.test/invite"),
        ]
    }
}
