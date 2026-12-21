//
//  AccountCopy.swift
//  FrisFocus
//
//  The words that describe deleting an account, in one place so the
//  confirm alert and the Privacy Policy can never disagree with each
//  other or with what `delete-account` actually erases (VISION §1, §29).
//

import Foundation

nonisolated enum AccountCopy {
    /// Where the control lives.
    static let deletionPath = "Account & settings → Delete account"

    /// Everything `delete-account` erases, in plain words.
    static let erasedItems: [String] = [
        "your profile",
        "your seasons and days",
        "your tasks",
        "your notes and journal media",
        "your proofs and proof library",
        "your messages",
        "your stories",
        "your Golden Hour posts",
        "your pacts",
        "the circles you own and your place in others",
        "your focus sessions",
        "your friends, blocks and mutes",
        "your settings and notification preferences",
    ]

    static var erasedSentence: String {
        let items = erasedItems
        return items.dropLast().joined(separator: ", ") + ", and " + items.last!
    }

    /// The confirm alert's message.
    static var confirmMessage: String {
        "This permanently erases \(erasedSentence). This can't be undone."
    }

    /// The Privacy Policy's paragraph.
    static var policyParagraph: String {
        "You can delete your account in the app (\(deletionPath)). This permanently erases \(erasedSentence). There is no grace period and no backup copy."
    }
}
