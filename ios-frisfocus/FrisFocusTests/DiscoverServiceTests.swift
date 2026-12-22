//
//  DiscoverServiceTests.swift
//  FrisFocusTests
//
//  VISION §14: signed-in users can read only the public profile columns,
//  and test accounts are hidden by the server, not by each client query.
//  Every query Discover makes is run for real against the stub server and
//  checked against the columns the lockdown grants (the database side is
//  backend/tests/sql/discover_queries.sql).
//

import XCTest
@testable import FrisFocus

final class DiscoverServiceTests: StubTestCase {
    /// `grant select (…) on public.profiles to authenticated` in
    /// backend/migrations/20260906093851_lock_down_profiles.sql.
    static let readableProfileColumns: Set<String> = [
        "id", "name", "username", "avatar_url", "header_url", "bio",
        "area_key", "area_name", "created_at", "updated_at",
    ]
    private static let reserved: Set<String> = ["select", "order", "limit", "offset", "on_conflict", "columns"]

    private typealias P = HarnessExtraScenarios
    private let f = HarnessFixtures.self

    /// The columns a PostgREST filter value names (`or=(a.eq.1,b.eq.2)`).
    private func columns(inLogic value: String) -> [String] {
        value.trimmingCharacters(in: CharacterSet(charactersIn: "()"))
            .split(separator: ",")
            .compactMap { $0.split(separator: ".").first.map(String.init) }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "()")) }
            .filter { $0 != "and" && $0 != "or" }
    }

    // MARK: REQ-162

    @MainActor
    func testQueriesUseReadableColumnsOnly() async throws {
        signIn()
        HarnessFriendsBackend.install(backend)
        P.seedFriendsWorld(backend, nearYou: true)

        let graph = FriendGraphService()
        await graph.load(myUserId: TestHarness.meId)
        let discover = DiscoverService()
        backend.clearRequests()

        await discover.refresh(myUserId: TestHarness.meId, graph: graph)
        await discover.refreshNearby(myUserId: TestHarness.meId, graph: graph, areaKey: P.myArea)
        await discover.search(query: "Sky", myUserId: TestHarness.meId)
        let glimpse = await discover.seasonGlimpse(of: P.sky.id)
        let mutuals = await graph.mutualFriends(with: P.sky.id, myUserId: TestHarness.meId)

        // Each query answered.
        let suggested = discover.suggestions.map(\.profile.name)
        XCTAssertEqual(discover.suggestions.first?.profile.id, P.sky.id, "Sky (2 in common) leads: \(suggested)")
        XCTAssertEqual(discover.suggestions.first?.mutualCount, 2)
        XCTAssertEqual(discover.suggestions.first { $0.profile.id == P.lee.id }?.mutualCount, 1)
        XCTAssertTrue(suggested.contains("Theo Lane") && suggested.contains("Nia Cole"), "newest members: \(suggested)")
        XCTAssertEqual(discover.nearby.map(\.profile.id), [P.ren.id], "Near you")
        XCTAssertEqual(discover.searchResults.map(\.id), [P.sky.id], "live search")
        XCTAssertEqual(glimpse?.seasonName, "Garden Season", "the preview's season")
        XCTAssertEqual(Set(mutuals.map(\.id)), [f.maya.id, f.jun.id], "mutual friends")

        // Test accounts and blocked people come back from none of them.
        let everyone = Set(discover.suggestions.map(\.id) + discover.nearby.map(\.id) + discover.searchResults.map(\.id))
        XCTAssertFalse(everyone.contains(P.tess.id), "a test account surfaced")
        XCTAssertFalse(everyone.contains(P.bo.id), "a blocked person surfaced")

        // Every profiles read selects and filters on granted columns only.
        let profileReads = requests(to: "/rest/v1/profiles", method: "GET")
        XCTAssertFalse(profileReads.isEmpty, "Discover read profiles")
        for read in profileReads {
            let selected = (read.query["select"] ?? "*").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            XCTAssertFalse(selected.contains("*"), "a select * would name unreadable columns: \(read.query)")
            for column in selected {
                XCTAssertTrue(Self.readableProfileColumns.contains(column), "selects unreadable \(column): \(read.query)")
            }
            for (key, value) in read.query where !Self.reserved.contains(key) {
                let named = (key == "or" || key == "and") ? columns(inLogic: value) : [key]
                for column in named {
                    XCTAssertTrue(Self.readableProfileColumns.contains(column), "filters on unreadable \(column): \(read.query)")
                }
            }
            if let order = read.query["order"], let column = order.split(separator: ".").first {
                XCTAssertTrue(Self.readableProfileColumns.contains(String(column)), "orders by unreadable \(column)")
            }
        }

        // Friends of friends and mutuals go through the server, because the
        // friendships policy shows a person only their own edges.
        XCTAssertTrue(requests(to: "/rest/v1/friendships", method: "GET").isEmpty,
                      "Discover read someone else's friendships directly")
        XCTAssertEqual(requests(to: "/rest/v1/rpc/friends_of_friends").count, 1)
        XCTAssertEqual(requests(to: "/rest/v1/rpc/mutual_friends").count, 1)

        // No request anywhere names is_test.
        for request in backend.requests {
            let text = request.query.map { "\($0)=\($1)" }.joined() + (request.body.map { String(decoding: $0, as: UTF8.self) } ?? "")
            XCTAssertFalse(text.contains("is_test"), "\(request.path) names is_test")
        }
    }
}
