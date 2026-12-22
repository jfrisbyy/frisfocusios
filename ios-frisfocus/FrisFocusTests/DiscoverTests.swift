//
//  DiscoverTests.swift
//  FrisFocusTests
//
//  VISION §13: "Near you" is opt-in, by a coarse ~50 km area. Off (the
//  default), Discover reads and sends no location at all; on, only the
//  grid cell and a city-level name are stored and matched — never the
//  coordinates.
//

import XCTest
@testable import FrisFocus

final class DiscoverTests: StubTestCase {
    private typealias P = HarnessExtraScenarios

    private func text(of request: StubRequestRecord) -> String {
        request.query.map { "\($0)=\($1)" }.joined(separator: "&")
            + (request.body.map { String(decoding: $0, as: UTF8.self) } ?? "")
    }

    // MARK: REQ-355

    @MainActor
    func testNearYouOptInCoarse() async throws {
        signIn()
        HarnessFriendsBackend.install(backend)
        P.seedFriendsWorld(backend, nearYou: false)
        backend.insert("profiles", [HarnessFixtures.profile(P.ren.id, P.ren.name, P.ren.handle)
            .merging(["area_key": "a122:-299", "area_name": "Anchorage"]) { _, new in new }])

        let graph = FriendGraphService()
        let profiles = ProfileStore()
        let discover = DiscoverService()

        // Off by default: Discover loads exactly as the screen does, and
        // nothing about location is read, stored or sent.
        await graph.load(myUserId: TestHarness.meId)
        await profiles.load(myUserId: TestHarness.meId, force: true)
        XCTAssertFalse(profiles.nearYouEnabled, "Near you starts off")
        backend.clearRequests()
        await discover.refresh(myUserId: TestHarness.meId, graph: graph)
        await discover.refreshNearby(myUserId: TestHarness.meId, graph: graph, areaKey: profiles.myProfile?.areaKey)
        XCTAssertTrue(discover.nearby.isEmpty, "no Near you section while off")
        XCTAssertFalse(discover.suggestions.isEmpty, "the rest of Discover still loads")
        for request in backend.requests {
            XCTAssertFalse(text(of: request).contains("area_key=") || text(of: request).contains("\"area_key\""),
                           "Near you off, yet \(request.method) \(request.path) touched the area: \(text(of: request))")
            XCTAssertNotEqual(request.method, "PATCH", "Near you off, yet the profile was written")
        }

        // On: a real coordinate in Anchorage becomes a half-degree cell.
        let lat = 61.2181, lon = -149.9003
        backend.clearRequests()
        let ok = await profiles.enableNearYou(latitude: lat, longitude: lon, myUserId: TestHarness.meId)
        XCTAssertTrue(ok)
        let writes = requests(to: "/rest/v1/profiles", method: "PATCH")
        XCTAssertEqual(writes.count, 1)
        let body = try XCTUnwrap(writes.first?.bodyJSON as? [String: Any])
        XCTAssertEqual(Set(body.keys), ["area_key", "area_name", "updated_at"], "only the area is stored")
        let key = try XCTUnwrap(body["area_key"] as? String)
        XCTAssertEqual(key, "a122:-300", "the 0.5° cell containing the point")
        for request in backend.requests {
            for leak in ["61.21", "149.90", "61.2181", "-149.9003", "latitude", "longitude"] {
                XCTAssertFalse(text(of: request).contains(leak), "\(request.path) carried \(leak)")
            }
        }
        XCTAssertEqual(StubBackend.shared.rows("profiles").first { ($0["id"] as? String) == TestHarness.meId }?["area_key"] as? String, key)

        // Coarse: points ~20 km apart share the cell; the cell is ~55 km of latitude.
        XCTAssertEqual(AreaGrid.key(latitude: 61.40, longitude: -149.60), key, "a neighbour 20 km away has the same area")
        XCTAssertEqual(AreaGrid.cellSize * 111, 55.5, accuracy: 1, "a cell is about 50 km")

        // Matching uses only the cell and its neighbours.
        backend.clearRequests()
        await discover.refreshNearby(myUserId: TestHarness.meId, graph: graph, areaKey: profiles.myProfile?.areaKey)
        XCTAssertEqual(discover.nearby.map(\.profile.id), [P.ren.id], "Ren, one cell over, is near")
        let match = try XCTUnwrap(requests(to: "/rest/v1/profiles", method: "GET").first)
        let filter = try XCTUnwrap(match.query["area_key"])
        XCTAssertTrue(filter.hasPrefix("in.("), "matched by area cell: \(filter)")
        for cell in AreaGrid.neighborKeys(of: key) {
            XCTAssertTrue(filter.contains(cell), "the 3×3 cells around mine: \(filter)")
        }
        XCTAssertFalse(text(of: match).contains("61.") || text(of: match).contains("149."), "matched by coordinates")
    }
}
