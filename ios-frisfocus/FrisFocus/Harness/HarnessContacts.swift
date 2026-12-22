//
//  HarnessContacts.swift
//  FrisFocus
//
//  DEBUG ONLY. A stand-in address book for UI tests, chosen with
//  `-FFContacts <denied|ask|empty|some>`:
//
//   • denied — access was turned off in Settings.
//   • ask    — never asked; "Connect contacts" grants access.
//   • empty  — allowed, but no one in the book is on FrisFocus or textable.
//   • some   — allowed: Theo (matches by email), Nia (matches by phone)
//              and Ana (no account, has a number: an Invite row).
//
//  Without the flag the app uses the real CNContactStore.
//

#if DEBUG
import Contacts
import Foundation

nonisolated final class HarnessContacts: ContactsSource, @unchecked Sendable {
    private let lock = NSLock()
    private var status: CNAuthorizationStatus
    private let book: [ContactCandidate]

    init(status: CNAuthorizationStatus, book: [ContactCandidate]) {
        self.status = status
        self.book = book
    }

    /// The people in the `some` book. Theo's email and Nia's phone match
    /// accounts the friends scenarios seed.
    static let someBook: [ContactCandidate] = [
        ContactCandidate(id: "c-theo", name: "Theo Lane", emails: ["Theo@Harness.test"], phones: []),
        ContactCandidate(id: "c-nia", name: "Nia C", emails: [], phones: ["+1 (555) 010-7788"]),
        ContactCandidate(id: "c-ana", name: "Ana Gray", emails: ["ana@elsewhere.test"], phones: ["555-010-1234"]),
    ]

    static var sourceIfRequested: ContactsSource? {
        guard TestHarness.isUITest, let mode = TestHarness.argument(after: "-FFContacts") else { return nil }
        switch mode {
        case "denied": return HarnessContacts(status: .denied, book: someBook)
        case "ask": return HarnessContacts(status: .notDetermined, book: someBook)
        case "empty": return HarnessContacts(status: .authorized, book: [])
        default: return HarnessContacts(status: .authorized, book: someBook)
        }
    }

    func authorizationStatus() -> CNAuthorizationStatus { lock.withLock { status } }

    func requestAccess() async -> Bool {
        lock.withLock {
            if status == .notDetermined { status = .authorized }
            return status == .authorized
        }
    }

    func fetchContacts() -> [ContactCandidate] {
        lock.withLock { status == .authorized ? book : [] }
    }
}
#endif
