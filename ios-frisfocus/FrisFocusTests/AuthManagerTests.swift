//
//  AuthManagerTests.swift
//  FrisFocusTests
//
//  Sign-in, restore and refresh against the stub Rork Auth server.
//

import CryptoKit
import XCTest
@testable import FrisFocus

@MainActor
final class AuthManagerTests: StubTestCase {

    private func b64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Requests the app made to the auth server.
    private func authRequests(_ path: String) -> [StubRequestRecord] {
        backend.requests.filter { $0.host == StubBackend.authHost && $0.path == path }
    }

    private func waitUntil(_ timeout: TimeInterval = 5, _ condition: () -> Bool) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition() && Date() < end { try? await Task.sleep(nanoseconds: 50_000_000) }
    }

    /// A fresh manager that has finished its launch-time restore.
    private func makeManager() async -> AuthManager {
        let auth = AuthManager()
        await waitUntil { !auth.isLoading }
        return auth
    }

    private func installAuthServer(refreshStatus: Int = 200, refreshExpiresIn: TimeInterval = 3600) {
        backend.onRoute { req, _ in
            guard req.host == StubBackend.authHost else { return nil }
            switch req.path {
            case "/oauth/initiate":
                return .json(["auth_url": "https://accounts.example.test/authorize?state=s1", "state": "s1"])
            case "/oauth/token":
                return .json([
                    "access_token": TestHarness.fakeJWT(sub: "u-google", email: "g@example.test", name: "Gee Oogle"),
                    "refresh_token": "r-1",
                    "user": ["id": "u-google", "email": "g@example.test", "name": "Gee Oogle", "picture": "https://img.example.test/g.png"],
                ])
            case "/oauth/refresh":
                if refreshStatus != 200 { return .error("rejected", status: refreshStatus) }
                return .json([
                    "access_token": TestHarness.fakeJWT(sub: TestHarness.meId, email: TestHarness.meEmail, name: TestHarness.meName, expiresIn: refreshExpiresIn),
                    "expires_in": Int(refreshExpiresIn),
                ])
            default:
                return nil
            }
        }
    }

    // MARK: REQ-002

    func testGooglePKCERequest() async throws {
        installAuthServer()
        let auth = await makeManager()
        var presentedScheme: String?
        var presentedURL: URL?
        auth.webAuthPresenter = { url, scheme in
            presentedURL = url; presentedScheme = scheme
            return "code-123"
        }

        await auth.signIn(provider: "google")

        let initiate = try XCTUnwrap(authRequests("/oauth/initiate").last?.bodyJSON as? [String: Any])
        XCTAssertEqual(initiate["provider"] as? String, "google")
        let challenge = try XCTUnwrap(initiate["code_challenge"] as? String)

        let token = try XCTUnwrap(authRequests("/oauth/token").last?.bodyJSON as? [String: Any])
        XCTAssertEqual(token["code"] as? String, "code-123")
        let verifier = try XCTUnwrap(token["code_verifier"] as? String)
        // S256: the challenge is base64url(SHA-256(verifier)).
        XCTAssertEqual(challenge, b64url(Data(SHA256.hash(data: Data(verifier.utf8)))))
        XCTAssertGreaterThanOrEqual(verifier.count, 43, "RFC 7636 verifiers are at least 43 chars")

        XCTAssertEqual(presentedScheme, "rork-\(AppEnv.projectID)")
        XCTAssertEqual(presentedURL?.host, "accounts.example.test")
        XCTAssertEqual(auth.user?.id, "u-google")
        XCTAssertNotNil(KeychainHelper.get("access_token"))
    }

    // MARK: REQ-003

    func testSignInUpsertsProfile() async throws {
        installAuthServer()
        let auth = await makeManager()
        auth.webAuthPresenter = { _, _ in "code-xyz" }
        await auth.signIn(provider: "google")

        await waitUntil { !self.requests(to: "/rest/v1/profiles", method: "POST").isEmpty }
        let upsert = try XCTUnwrap(requests(to: "/rest/v1/profiles", method: "POST").last)
        XCTAssertTrue((upsert.headers["Prefer"] ?? "").contains("resolution=merge-duplicates"), "profile write must be an upsert")
        let body = try XCTUnwrap((upsert.bodyJSON as? [String: Any]) ?? (upsert.bodyJSON as? [[String: Any]])?.first)
        XCTAssertEqual(body["id"] as? String, "u-google")
        XCTAssertEqual(body["email"] as? String, "g@example.test")
        XCTAssertEqual(body["name"] as? String, "Gee Oogle")
        XCTAssertEqual(body["avatar_url"] as? String, "https://img.example.test/g.png")
        // The upsert runs as the signed-in user.
        XCTAssertEqual(StubBackend.userId(fromAuthorization: upsert.headers["Authorization"]), "u-google")

        // A restore upserts too.
        backend.clearRequests()
        let restored = await makeManager()
        XCTAssertEqual(restored.user?.id, "u-google")
        await waitUntil { !self.requests(to: "/rest/v1/profiles", method: "POST").isEmpty }
        XCTAssertFalse(requests(to: "/rest/v1/profiles", method: "POST").isEmpty, "restore should upsert the profile")
    }

    // MARK: REQ-004

    func testRestoreWithValidToken() async throws {
        installAuthServer()
        signIn()
        let auth = await makeManager()
        XCTAssertEqual(auth.user?.id, TestHarness.meId)
        XCTAssertFalse(auth.showError)
        XCTAssertTrue(authRequests("/oauth/refresh").isEmpty, "a valid token needs no refresh")
        XCTAssertTrue(authRequests("/oauth/initiate").isEmpty, "no sign-in prompt")
    }

    func testRestoreViaRefresh() async throws {
        installAuthServer()
        // Only a refresh token is stored.
        TestHarness.keychain.set("stub-refresh-token", forKey: "refresh_token")
        let auth = await makeManager()
        XCTAssertEqual(authRequests("/oauth/refresh").count, 1)
        XCTAssertEqual(auth.user?.id, TestHarness.meId)
        XCTAssertNotNil(KeychainHelper.get("access_token"))
    }

    // MARK: REQ-005

    func testRefreshWhenExpiringSoon() async throws {
        installAuthServer()
        // Ten minutes left on the access token.
        TestHarness.keychain.set(TestHarness.fakeJWT(sub: TestHarness.meId, email: TestHarness.meEmail, name: TestHarness.meName, expiresIn: 600), forKey: "access_token")
        TestHarness.keychain.set("stub-refresh-token", forKey: "refresh_token")
        let auth = await makeManager()
        XCTAssertEqual(auth.user?.id, TestHarness.meId)
        XCTAssertTrue(authRequests("/oauth/refresh").isEmpty)

        let before = KeychainHelper.get("access_token")
        await auth.refreshSessionIfExpiringSoon()   // what the foreground hook calls
        XCTAssertEqual(authRequests("/oauth/refresh").count, 1)
        XCTAssertNotEqual(KeychainHelper.get("access_token"), before)

        // A comfortably fresh token is left alone.
        backend.clearRequests()
        await auth.refreshSessionIfExpiringSoon()
        XCTAssertTrue(authRequests("/oauth/refresh").isEmpty)
    }

    // MARK: REQ-007

    func testRefreshNetworkFailureKeepsSession() async throws {
        // 5xx: tokens kept, no banner.
        installAuthServer(refreshStatus: 503)
        TestHarness.keychain.set("stub-refresh-token", forKey: "refresh_token")
        let auth = await makeManager()
        XCTAssertEqual(authRequests("/oauth/refresh").count, 1)
        XCTAssertFalse(auth.sessionExpired)
        XCTAssertEqual(KeychainHelper.get("refresh_token"), "stub-refresh-token")
        XCTAssertTrue(auth.hasRestorableSession)

        // Offline: same.
        backend.setOffline(true)
        await auth.retryRestoreIfNeeded()
        XCTAssertFalse(auth.sessionExpired)
        XCTAssertEqual(KeychainHelper.get("refresh_token"), "stub-refresh-token")

        // The next foreground retries, and succeeds once the server is back.
        backend.setOffline(false)
        backend.reset()
        installAuthServer()
        await auth.retryRestoreIfNeeded()
        XCTAssertEqual(authRequests("/oauth/refresh").count, 1)
        XCTAssertEqual(auth.user?.id, TestHarness.meId)
    }

    // MARK: REQ-311

    /// After a real sign-in, the tokens exist only behind KeychainHelper —
    /// never in UserDefaults.standard and never in a file the app writes.
    /// (Under the test harness KeychainHelper is backed by a dedicated
    /// suite because unsigned simulator builds have no Keychain; that one
    /// plist is the Keychain stand-in and is the only place allowed.)
    func testTokensOnlyInKeychain() async throws {
        installAuthServer()
        let auth = await makeManager()
        auth.webAuthPresenter = { _, _ in "code-k" }
        await auth.signIn(provider: "google")
        let access = try XCTUnwrap(KeychainHelper.get("access_token"))
        let refresh = try XCTUnwrap(KeychainHelper.get("refresh_token"))
        UserDefaults.standard.synchronize()

        for (key, value) in UserDefaults.standard.dictionaryRepresentation() {
            let text = "\(value)"
            XCTAssertFalse(text.contains(access), "access token stored in UserDefaults key \(key)")
            XCTAssertFalse(text.contains(refresh), "refresh token stored in UserDefaults key \(key)")
        }

        let fm = FileManager.default
        let library = fm.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        let documents = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var scanned = 0
        for root in [library, documents] {
            guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
            for case let file as URL in walker {
                guard (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                // The harness Keychain stand-in, including the temporary file
                // CFPreferences writes next to it during an atomic save
                // ("…keychain.plist.<suffix>"). Real stores are still scanned.
                if file.lastPathComponent.hasPrefix("frisfocus.harness.keychain") { continue }
                guard let data = try? Data(contentsOf: file), data.count < 20_000_000 else { continue }
                scanned += 1
                XCTAssertNil(data.range(of: Data(access.utf8)), "access token written to \(file.path)")
                XCTAssertNil(data.range(of: Data(refresh.utf8)), "refresh token written to \(file.path)")
            }
        }
        XCTAssertGreaterThan(scanned, 0, "expected to scan the app's files")

        // Production code reaches the real Keychain: KeychainHelper's
        // non-harness path is SecItem, and nothing else persists tokens.
        let source = try String(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("FrisFocus/Services/KeychainHelper.swift"), encoding: .utf8)
        XCTAssertTrue(source.contains("SecItemAdd") && source.contains("kSecClassGenericPassword"))
    }
}
