//
//  StubTestCase.swift
//  FrisFocusTests
//
//  Base class for unit tests that touch the network. The host app runs on
//  the DEBUG stub backend under XCTest; this clears it before each test
//  and offers small helpers to sign in and read what was sent.
//

import XCTest
@testable import FrisFocus

class StubTestCase: XCTestCase {
    var backend: StubBackend { StubBackend.shared }

    override func setUp() {
        super.setUp()
        backend.reset()
        HarnessFixtures.installDefaultHandlers(backend)
        TestHarness.keychain.removeObject(forKey: "access_token")
        TestHarness.keychain.removeObject(forKey: "refresh_token")
    }

    /// Sign the harness person in (a token the stub trusts).
    func signIn(_ userId: String = TestHarness.meId) {
        TestHarness.signIn(userId: userId)
    }

    /// Requests to one REST table (or rpc/function path suffix).
    func requests(to pathSuffix: String, method: String? = nil) -> [StubRequestRecord] {
        backend.requests.filter { $0.path.hasSuffix(pathSuffix) && (method == nil || $0.method == method) }
    }
}
