//
//  ContactsMatchService.swift
//  FrisFocus
//
//  Find friends from the address book. Contacts are read locally, and
//  only SHA-256 hashes of their emails and phone numbers leave the phone
//  (`match_contact_hashes`). Nothing about the address book is stored
//  server-side — the function only returns profile ids for the hashes we
//  supplied. The address book sits behind `ContactsSource` so tests and
//  the UI harness can stand in for CNContactStore.
//

import Foundation
import Contacts
import CryptoKit
import Supabase

/// One address-book person we could invite: a display name plus the raw
/// emails/phones needed to compose the invite text.
nonisolated struct ContactCandidate: Identifiable, Sendable, Hashable {
    let id: String
    let name: String
    let emails: [String]
    let phones: [String]

    var primaryPhone: String? { phones.first }

    var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap { $0.first }
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}

/// Where the address book comes from. The system one in the app; a
/// stand-in under tests and the UI harness.
protocol ContactsSource: Sendable {
    func authorizationStatus() -> CNAuthorizationStatus
    func requestAccess() async -> Bool
    func fetchContacts() -> [ContactCandidate]
}

/// The real address book.
nonisolated struct SystemContactsSource: ContactsSource {
    func authorizationStatus() -> CNAuthorizationStatus {
        CNContactStore.authorizationStatus(for: .contacts)
    }

    func requestAccess() async -> Bool {
        (try? await CNContactStore().requestAccess(for: .contacts)) ?? false
    }

    /// Read name + emails + phones for every contact. Blocking; callers
    /// run it off the main actor.
    func fetchContacts() -> [ContactCandidate] {
        let store = CNContactStore()
        let keys: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactOrganizationNameKey as CNKeyDescriptor,
            CNContactEmailAddressesKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor
        ]
        let request = CNContactFetchRequest(keysToFetch: keys)
        request.sortOrder = .givenName
        var result: [ContactCandidate] = []
        do {
            try store.enumerateContacts(with: request) { contact, _ in
                let fullName = [contact.givenName, contact.familyName]
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
                let name = fullName.isEmpty ? contact.organizationName : fullName
                let emails = contact.emailAddresses.map { ($0.value as String).lowercased() }
                let phones = contact.phoneNumbers.map { $0.value.stringValue }
                guard !name.isEmpty, !(emails.isEmpty && phones.isEmpty) else { return }
                result.append(ContactCandidate(id: contact.identifier, name: name, emails: emails, phones: phones))
            }
        } catch {
            Log.contactsMatch.error("enumerate failed: \(error)")
        }
        return result
    }
}

/// Wire params for the matching RPC: hashes only.
private nonisolated struct MatchContactHashesParams: Encodable, Sendable {
    let pEmailHashes: [String]
    let pPhoneHashes: [String]

    enum CodingKeys: String, CodingKey {
        case pEmailHashes = "p_email_hashes"
        case pPhoneHashes = "p_phone_hashes"
    }
}

/// One match row: which profile matched, and by which supplied hash.
private nonisolated struct MatchedHashRow: Decodable, Sendable {
    let profileId: String
    let matchedEmailHash: String?
    let matchedPhoneHash: String?

    enum CodingKeys: String, CodingKey {
        case profileId = "profile_id"
        case matchedEmailHash = "matched_email_hash"
        case matchedPhoneHash = "matched_phone_hash"
    }
}

@Observable
@MainActor
final class ContactsMatchService {
    @ObservationIgnored private let source: ContactsSource
    var authorization: CNAuthorizationStatus
    var isWorking = false
    var hasLoaded = false
    /// People from the address book who already have an account.
    var matched: [RemoteProfile] = []
    /// Everyone else worth inviting (has a phone number to text).
    var inviteCandidates: [ContactCandidate] = []
    var errorMessage: String?

    init(source: ContactsSource = ContactsMatchService.defaultSource) {
        self.source = source
        self.authorization = source.authorizationStatus()
    }

    /// The system address book, or the UI harness's stand-in.
    nonisolated static var defaultSource: ContactsSource {
        #if DEBUG
        if let harness = HarnessContacts.sourceIfRequested { return harness }
        #endif
        return SystemContactsSource()
    }

    var isAuthorized: Bool {
        authorization == .authorized || authorization == .limited
    }

    var isDenied: Bool {
        authorization == .denied || authorization == .restricted
    }

    /// Ask for access if we haven't yet, then run the match.
    func connectAndMatch(myUserId: String) async {
        if authorization == .notDetermined {
            _ = await source.requestAccess()
            authorization = source.authorizationStatus()
        }
        guard isAuthorized else { return }
        await match(myUserId: myUserId)
    }

    /// Read the address book and match it against accounts.
    func match(myUserId: String) async {
        guard isAuthorized, !isWorking else { return }
        isWorking = true
        defer {
            isWorking = false
            hasLoaded = true
        }

        let source = self.source
        let contacts = await Task.detached(priority: .userInitiated) {
            source.fetchContacts()
        }.value

        guard !contacts.isEmpty else {
            matched = []
            inviteCandidates = []
            return
        }

        // Build the key → contact maps (capped, deduped).
        var emailToContact: [String: String] = [:]
        var hashToContact: [String: String] = [:]
        for contact in contacts {
            for email in contact.emails {
                guard let hash = Self.emailHash(email) else { continue }
                if emailToContact[hash] == nil { emailToContact[hash] = contact.id }
            }
            for phone in contact.phones {
                guard let normalized = Self.normalizePhone(phone) else { continue }
                let hash = Self.phoneHash(normalized)
                if hashToContact[hash] == nil { hashToContact[hash] = contact.id }
            }
        }

        do {
            var matchedIds = Set<String>()
            var matchedContactIds = Set<String>()

            // Chunk the keys so giant address books stay well under any
            // payload limits.
            let emailChunks = Array(emailToContact.keys).chunked(into: 400)
            let hashChunks = Array(hashToContact.keys).chunked(into: 400)
            let rounds = max(emailChunks.count, hashChunks.count)
            for index in 0..<rounds {
                let params = MatchContactHashesParams(
                    pEmailHashes: index < emailChunks.count ? emailChunks[index] : [],
                    pPhoneHashes: index < hashChunks.count ? hashChunks[index] : []
                )
                let rows: [MatchedHashRow] = try await supabase
                    .rpc("match_contact_hashes", params: params)
                    .execute()
                    .value
                for row in rows {
                    guard row.profileId != myUserId else {
                        // My own card in my contacts — not an invite target.
                        if let email = row.matchedEmailHash, let cid = emailToContact[email] { matchedContactIds.insert(cid) }
                        if let hash = row.matchedPhoneHash, let cid = hashToContact[hash] { matchedContactIds.insert(cid) }
                        continue
                    }
                    matchedIds.insert(row.profileId)
                    if let email = row.matchedEmailHash, let cid = emailToContact[email] { matchedContactIds.insert(cid) }
                    if let hash = row.matchedPhoneHash, let cid = hashToContact[hash] { matchedContactIds.insert(cid) }
                }
            }

            // Resolve the matched accounts into renderable profiles.
            if matchedIds.isEmpty {
                matched = []
            } else {
                let profiles: [RemoteProfile] = try await supabase
                    .from("profiles")
                    .select("id, name, username, avatar_url, header_url, area_key, area_name")
                    .in("id", values: Array(matchedIds))
                    .execute()
                    .value
                matched = profiles.sorted {
                    $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
                }
            }

            // Everyone unmatched with a textable number becomes an invite.
            inviteCandidates = contacts.filter {
                !matchedContactIds.contains($0.id) && !$0.phones.isEmpty
            }
        } catch {
            Log.contactsMatch.error("match failed: \(error)")
            errorMessage = "Couldn't check your contacts. Please try again."
        }
    }

    // MARK: - Phone normalization

    /// Reduce a phone string to a comparable form: digits only, last 10
    /// kept (drops country codes / formatting), so the same number typed
    /// differently on two phones still matches.
    nonisolated static func normalizePhone(_ raw: String) -> String? {
        let digits = raw.filter(\.isNumber)
        guard digits.count >= 7 else { return nil }
        return String(digits.suffix(10))
    }

    /// SHA-256 hex of a normalized number — the only phone-derived value
    /// that ever leaves the device for matching.
    nonisolated static func phoneHash(_ normalized: String) -> String {
        sha256Hex(normalized)
    }

    /// SHA-256 hex of a lower-cased, trimmed email — the only
    /// email-derived value that ever leaves the device. The server hashes
    /// profile emails the same way (`public.email_hash`).
    nonisolated static func emailHash(_ raw: String) -> String? {
        let email = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard email.contains("@") else { return nil }
        return sha256Hex(email)
    }

    nonisolated static func sha256Hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Chunking helper

private extension Array {
    nonisolated func chunked(into size: Int) -> [[Element]] {
        guard size > 0, !isEmpty else { return isEmpty ? [] : [self] }
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}
