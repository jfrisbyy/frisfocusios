//
//  ContactsMatchTests.swift
//  FrisFocusTests
//
//  VISION §13 decision: contact emails are hashed before matching, the
//  same as phones. The real ContactsMatchService runs against a stand-in
//  address book and the stub server; every byte it sends is inspected.
//

import Contacts
import CryptoKit
import XCTest
@testable import FrisFocus

final class ContactsMatchTests: StubTestCase {
    private let theo = "00000000-0000-4000-8000-0000000000b2"
    private let nia = "00000000-0000-4000-8000-0000000000b7"

    private func hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: REQ-159

    @MainActor
    func testEmailsAndPhonesHashed() async throws {
        signIn()
        HarnessFriendsBackend.install(backend)
        backend.insert("profiles", [
            HarnessFixtures.profile(TestHarness.meId, TestHarness.meName, TestHarness.meHandle),
            HarnessFixtures.profile(theo, "Theo Lane", "theo"),      // email theo@harness.test
            HarnessFixtures.profile(nia, "Nia Cole", "nia"),
        ])
        backend.insert("contact_keys", [["user_id": nia, "phone_hash": hex("5550107788")]])

        let book = [
            ContactCandidate(id: "1", name: "Theo Lane", emails: ["  Theo@Harness.TEST "], phones: []),
            ContactCandidate(id: "2", name: "Nia Cole", emails: [], phones: ["+1 (555) 010-7788"]),
            ContactCandidate(id: "3", name: "Ana Gray", emails: ["ana@elsewhere.test"], phones: ["555-010-1234"]),
        ]
        let service = ContactsMatchService(source: HarnessContacts(status: .authorized, book: book))
        await service.match(myUserId: TestHarness.meId)

        // The match worked from hashes alone.
        XCTAssertEqual(Set(service.matched.map(\.id)), [theo, nia], "Theo matched by email, Nia by phone")
        XCTAssertEqual(service.inviteCandidates.map(\.name), ["Ana Gray"], "Ana has no account: an invite")

        // What left the phone: hashes of the normalized email and numbers.
        let calls = requests(to: "/rest/v1/rpc/match_contact_hashes", method: "POST")
        XCTAssertEqual(calls.count, 1)
        let body = try XCTUnwrap(calls.first?.bodyJSON as? [String: Any])
        XCTAssertEqual(Set(body.keys), ["p_email_hashes", "p_phone_hashes"])
        XCTAssertEqual(Set(body["p_email_hashes"] as? [String] ?? []),
                       [hex("theo@harness.test"), hex("ana@elsewhere.test")])
        XCTAssertEqual(Set(body["p_phone_hashes"] as? [String] ?? []),
                       [hex("5550107788"), hex("5550101234")])

        // And nothing in clear, anywhere, in any request.
        XCTAssertTrue(requests(to: "/rest/v1/rpc/match_contact_keys").isEmpty, "the plain-email RPC is not used")
        let plain = ["theo@harness.test", "ana@elsewhere.test", "elsewhere", "5550107788", "0107788",
                     "5550101234", "010-1234", "555-010", "Ana Gray"]
        for request in backend.requests {
            let text = (request.body.map { String(decoding: $0, as: UTF8.self) } ?? "")
                + request.query.values.joined(separator: "&") + request.path
            for secret in plain {
                XCTAssertFalse(text.localizedCaseInsensitiveContains(secret),
                               "\(request.method) \(request.path) carried \(secret) in clear")
            }
        }
    }
}
