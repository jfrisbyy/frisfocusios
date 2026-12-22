//
//  CopyTests.swift
//  FrisFocusTests
//
//  Copy that has to say what the code does.
//

import XCTest
@testable import FrisFocus

final class CopyTests: XCTestCase {

    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()      // FrisFocusTests
            .deletingLastPathComponent()      // ios-frisfocus
            .deletingLastPathComponent()      // repo
    }

    /// Phrases that promise friendship just from installing or signing up.
    private let autoFriendClaims = [
        "auto-friend", "auto friend", "autofriend", "automatically friend", "friends automatically",
        "land as your friend", "lands as your friend", "become friends when", "becomes your friend",
        "be friends as soon as", "friends on signup", "friends on sign-up", "friends when they sign up",
        "instantly friends", "you'll be friends", "they'll be your friend", "added as a friend when they join",
    ]

    private func assertNoAutoFriendClaim(_ text: String, _ origin: String, file: StaticString = #filePath, line: UInt = #line) {
        for claim in autoFriendClaims {
            XCTAssertFalse(text.localizedCaseInsensitiveContains(claim), "\(origin) claims auto-friending (\"\(claim)\")", file: file, line: line)
        }
    }

    // MARK: REQ-033

    func testInviteCopyHasNoAutoFriendClaim() throws {
        // 1. What the onboarding invite step says about the shared link:
        //    it opens an add-friend prompt, after sign-in.
        let route = InviteCopy.shareRouteSubtitle
        XCTAssertTrue(route.localizedCaseInsensitiveContains("sign in"), "the link's copy should say it works after sign-in: \(route)")
        XCTAssertTrue(route.localizedCaseInsensitiveContains("add you"), "the link's copy should say it asks to add you: \(route)")
        let invite = InviteCopy.inviteScreenSubtitle
        XCTAssertTrue(invite.localizedCaseInsensitiveContains("sign in"), invite)
        XCTAssertTrue(invite.localizedCaseInsensitiveContains("prompt to add you"), invite)
        let note = InviteCopy.shareMessage(link: "https://example.test/i")
        XCTAssertTrue(note.localizedCaseInsensitiveContains("signed in"), note)
        XCTAssertTrue(note.contains("https://example.test/i"), "the note carries the link")
        for line in InviteCopy.all { assertNoAutoFriendClaim(line, "InviteCopy: \(line)") }

        // 2. The screens use these lines rather than their own.
        let views = repoRoot.appendingPathComponent("ios-frisfocus/FrisFocus/Views")
        let bring = try String(contentsOf: views.appendingPathComponent("ColdStart/BringPeopleStep.swift"), encoding: .utf8)
        XCTAssertTrue(bring.contains("InviteCopy.shareRouteSubtitle"), "BringPeopleStep should use InviteCopy.shareRouteSubtitle")
        XCTAssertTrue(bring.contains("InviteCopy.shareMessage"), "BringPeopleStep should use InviteCopy.shareMessage")
        let friends = try String(contentsOf: views.appendingPathComponent("InviteFriendsView.swift"), encoding: .utf8)
        XCTAssertTrue(friends.contains("InviteCopy.inviteScreenSubtitle"))

        // 3. No onboarding or invite copy anywhere in the app (or on the
        //    hosted invite landing page) claims auto-friending on signup.
        let appSources = repoRoot.appendingPathComponent("ios-frisfocus/FrisFocus")
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: appSources, includingPropertiesForKeys: nil))
        var scanned = 0
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let source = try String(contentsOf: url, encoding: .utf8)
            assertNoAutoFriendClaim(source, url.lastPathComponent)
            scanned += 1
        }
        XCTAssertGreaterThan(scanned, 50, "the app sources were not found")
        let landing = try String(contentsOf: repoRoot.appendingPathComponent("backend/functions/invite/index.ts"), encoding: .utf8)
        assertNoAutoFriendClaim(landing, "invite landing page")
    }
}
