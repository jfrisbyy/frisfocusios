//
//  LegalCopyTests.swift
//  FrisFocusTests
//
//  REQ-015: the Privacy Policy describes deletion the way the app does it.
//

import XCTest
@testable import FrisFocus

final class LegalCopyTests: XCTestCase {

    func testDeletionCopyMatchesUI() throws {
        let policy = AccountCopy.policyParagraph
        let confirm = AccountCopy.confirmMessage

        // The path the policy names is the real one.
        XCTAssertTrue(policy.contains("Account & settings → Delete account"))
        XCTAssertFalse(policy.contains("You → Delete account"), "stale path")

        // The policy and the confirm alert list exactly the same things.
        for item in AccountCopy.erasedItems {
            XCTAssertTrue(policy.contains(item), "policy omits \(item)")
            XCTAssertTrue(confirm.contains(item), "confirm alert omits \(item)")
        }

        // The Privacy Policy screen actually shows that paragraph.
        let deletion = try XCTUnwrap(LegalDocument.privacy.sections.first { $0.heading == "Deleting your account" })
        XCTAssertEqual(deletion.body, policy)

        // The list covers what delete-account erases (backend/functions/delete-account).
        let mustCover = ["profile", "seasons", "tasks", "notes", "proof", "messages", "stories",
                         "Golden Hour", "pacts", "circles", "focus", "friends", "blocks", "mutes", "notification"]
        for word in mustCover {
            XCTAssertTrue(policy.localizedCaseInsensitiveContains(word), "deletion copy should mention \(word)")
        }
    }
}
