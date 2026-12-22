//
//  IncomingLink.swift
//  FrisFocus
//
//  Every URL the app can be opened with, decoded in one place (VISION §4):
//
//   • `frisfocus://add-friend?u=<id>` and the hosted
//     `…/functions/v1/invite?u=<id>` page → the Add friend sheet.
//   • `frisfocus://today` → Home, on today.
//
//  Pure value decoding; the app shell decides what each one does.
//

import Foundation

nonisolated enum IncomingLink: Equatable {
    /// Open the Add friend sheet for this account.
    case addFriend(userId: String)
    /// Bring Home to today: close whatever is on top, leave any past day.
    case today

    init?(url: URL) {
        if let id = InviteLink.userId(from: url) {
            self = .addFriend(userId: id)
            return
        }
        if url.scheme?.lowercased() == InviteLink.scheme, url.host?.lowercased() == "today" {
            self = .today
            return
        }
        return nil
    }
}
