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

    // MARK: REQ-386

    /// Nothing the person reads says "failed", "late", "overdue" or "missed",
    /// and no error line carries an HTTP status. Scans every string literal in
    /// Views/ and Services/ that holds more than one word (single tokens are
    /// identifiers, keys and test hooks such as "todaysRead.failed").
    func testNoFailedWordingInUserFacingCopy() throws {
        let app = repoRoot.appendingPathComponent("ios-frisfocus/FrisFocus")
        let banned = try NSRegularExpression(
            pattern: #"\b(failed|failure|failures|late|overdue|missed|HTTP)\b|\\\((?:[A-Za-z_]+\.)*(?:statusCode|status)\)"#,
            options: [.caseInsensitive])
        let literal = try NSRegularExpression(pattern: #""(?:[^"\\\n]|\\.)*""#)
        // Lines whose strings never reach the screen: logging and identifiers.
        let notUserFacing = ["Log.", "log.", "logger.", "print(", "NSLog(", "assertionFailure(", "fatalError(",
                             "accessibilityIdentifier(", "UserDefaults", "Key(", "forHTTPHeaderField", "httpMethod"]
        var scanned = 0
        var offenders: [String] = []
        for folder in ["Views", "Services"] {
            let root = app.appendingPathComponent(folder)
            let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
            for case let url as URL in files where url.pathExtension == "swift" {
                scanned += 1
                var debugDepth = 0
                var lineNo = 0
                for line in try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n") {
                    lineNo += 1
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    // `#if DEBUG` regions are harness-only and never ship.
                    if trimmed.hasPrefix("#if DEBUG") { debugDepth += 1 }
                    else if trimmed.hasPrefix("#if") && debugDepth > 0 { debugDepth += 1 }
                    else if trimmed.hasPrefix("#endif") && debugDepth > 0 { debugDepth -= 1 }
                    if debugDepth > 0 || trimmed.hasPrefix("//") { continue }
                    if notUserFacing.contains(where: { line.contains($0) }) { continue }
                    let ns = line as NSString
                    for match in literal.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                        let text = ns.substring(with: match.range)
                        guard text.contains(" ") else { continue }
                        if banned.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil {
                            offenders.append("\(folder)/\(url.lastPathComponent):\(lineNo) \(text)")
                        }
                    }
                }
            }
        }
        // The scan itself catches what it is meant to catch.
        for bad in ["\"Sign in failed\"", "\"Upload failed with status \\(status)\"", "\"The read failed (\\(http.statusCode)).\"", "\"You are late\""] {
            XCTAssertNotNil(banned.firstMatch(in: bad, range: NSRange(location: 0, length: (bad as NSString).length)), bad)
        }
        XCTAssertGreaterThan(scanned, 100, "the Views and Services sources were not found")
        XCTAssertEqual(offenders, [], "user-facing copy must stay calm: no failed/late/overdue/missed, no HTTP status codes")
    }
}
