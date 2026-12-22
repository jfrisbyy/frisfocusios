//
//  DiscoverService.swift
//  FrisFocus
//
//  People discovery: surfaces real accounts the signed-in user isn't
//  connected to yet, ranked friends-of-friends first (by mutual count)
//  and then newest members. Reads only the public profile columns the
//  lockdown grants (test accounts are hidden by the server's read
//  policy, never by a client filter), plus the `friends_of_friends`
//  RPC; the caller supplies who's already connected so nothing here
//  depends on the rest of the friend service's state.
//

import Foundation
import Supabase

/// A person worth suggesting: their public profile plus how many of the
/// user's friends they share.
nonisolated struct DiscoverSuggestion: Identifiable, Sendable, Hashable {
    let profile: RemoteProfile
    let mutualCount: Int
    var id: String { profile.id }
}

/// One `friends_of_friends` row: a public profile plus its mutual count.
private nonisolated struct FriendOfFriendRow: Decodable, Sendable {
    let profile: RemoteProfile
    let mutualCount: Int

    enum CodingKeys: String, CodingKey { case mutualCount = "mutual_count" }

    init(from decoder: Decoder) throws {
        profile = try RemoteProfile(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mutualCount = (try? c.decode(Int.self, forKey: .mutualCount)) ?? 0
    }
}

/// A stranger's current season, as Discover's preview shows it.
nonisolated struct SeasonGlimpse: Decodable, Sendable, Hashable {
    let userId: String
    let seasonName: String?
    let seasonStartDate: String?
    let seasonLengthDays: Int?

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case seasonName = "season_name"
        case seasonStartDate = "season_start_date"
        case seasonLengthDays = "season_length_days"
    }

    /// 1-based day of the season, clamped to its length.
    var currentDay: Int? {
        guard let raw = seasonStartDate else { return nil }
        let start = SyncDates.parse(raw)
        guard start != .distantPast else { return nil }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: Date())).day ?? 0
        let day = max(1, days + 1)
        if let length = seasonLengthDays, length > 0 { return min(day, length) }
        return day
    }
}

@Observable
@MainActor
final class DiscoverService {
    var suggestions: [DiscoverSuggestion] = []
    var isLoading = false
    var hasLoaded = false

    /// Live as-you-type search over all profiles, local to the Discover
    /// surface so it never clobbers the Friends page's results.
    var searchResults: [RemoteProfile] = []
    var isSearching = false

    /// Opted-in people roughly in the user's coarse area.
    var nearby: [DiscoverSuggestion] = []

    /// The columns every discover read pulls — includes the opt-in
    /// Near-you area so rows can whisper "Near Austin".
    static let profileColumns = "id, name, username, avatar_url, header_url, area_key, area_name"

    /// How many newest-member profiles to pull as the long tail behind
    /// the friends-of-friends tier.
    private static let newestLimit = 60

    /// Rebuild the suggestion list.
    ///
    /// - Parameters:
    ///   - myUserId: the signed-in account (always excluded).
    ///   - friendIds: accepted friends (excluded, and the seed for the
    ///     friends-of-friends tier).
    ///   - excludedIds: anyone else to hide — pending requests in either
    ///     direction.
    func load(myUserId: String, friendIds: [String], excludedIds: Set<String>) async {
        isLoading = true
        defer {
            isLoading = false
            hasLoaded = true
        }

        var hidden = excludedIds
        hidden.insert(myUserId)
        hidden.formUnion(friendIds)

        do {
            // Tier 1 — friends of friends, counted by how many of my
            // friends each candidate shares. The friendships policy only
            // shows me my own edges, so the server counts them
            // (`friends_of_friends`) and returns public columns only.
            var mutualCounts: [String: Int] = [:]
            var profilesById: [String: RemoteProfile] = [:]
            if !friendIds.isEmpty {
                let rows: [FriendOfFriendRow] = try await supabase
                    .rpc("friends_of_friends")
                    .execute()
                    .value
                for row in rows where !hidden.contains(row.profile.id) {
                    mutualCounts[row.profile.id] = row.mutualCount
                    profilesById[row.profile.id] = row.profile
                }
            }

            // Tier 2 — the newest accounts on the app.
            let newest: [RemoteProfile] = try await supabase
                .from("profiles")
                .select(Self.profileColumns)
                .order("created_at", ascending: false)
                .limit(Self.newestLimit)
                .execute()
                .value

            for profile in newest where profilesById[profile.id] == nil {
                profilesById[profile.id] = profile
            }

            // Assemble: mutuals first (most shared friends, then name),
            // then everyone else newest-first.
            let mutualTier = mutualCounts
                .compactMap { id, count in
                    profilesById[id].map { DiscoverSuggestion(profile: $0, mutualCount: count) }
                }
                .sorted {
                    if $0.mutualCount != $1.mutualCount { return $0.mutualCount > $1.mutualCount }
                    return $0.profile.displayName
                        .localizedCaseInsensitiveCompare($1.profile.displayName) == .orderedAscending
                }

            let newestTier = newest
                .filter { !hidden.contains($0.id) && mutualCounts[$0.id] == nil }
                .map { DiscoverSuggestion(profile: $0, mutualCount: 0) }

            var assembled = mutualTier + newestTier
            // Blocks are asymmetric client-side (a "they blocked me" edge
            // is invisible by design) — the definer RPC strips those
            // candidates server-side so neither side ever surfaces.
            if let visible = await visibleAfterBlocks(assembled.map(\.id)) {
                assembled = assembled.filter { visible.contains($0.id) }
            }
            suggestions = assembled
        } catch {
            // Quiet failure — discovery is an enhancement, never a blocker.
            Log.discover.error("load failed: \(error)")
        }
    }

    /// The subset of `ids` with no block in either direction, resolved
    /// server-side. Returns nil on failure (callers fail open — the
    /// block still holds everywhere it's enforced by RLS).
    private func visibleAfterBlocks(_ ids: [String]) async -> Set<String>? {
        guard !ids.isEmpty else { return [] }
        do {
            let visible: [String] = try await supabase
                .rpc("filter_not_blocked", params: ["candidate_ids": ids])
                .execute()
                .value
            return Set(visible)
        } catch {
            Log.discover.error("block filter failed: \(error)")
            return nil
        }
    }

    /// Convenience: rebuild suggestions from an already-loaded friend
    /// graph, deriving the exclusion set (pending either way) from it.
    func refresh(myUserId: String, graph: FriendGraphService) async {
        var excluded = Set(graph.incoming.map(\.profile.id))
        excluded.formUnion(graph.outgoing.map(\.profile.id))
        await load(
            myUserId: myUserId,
            friendIds: graph.friends.map(\.id),
            excludedIds: excluded
        )
    }

    // MARK: - Profile preview

    /// The current season of someone you haven't added: name and day
    /// only, through `discover_season_glimpses` (season cards themselves
    /// stay friends-only).
    func seasonGlimpse(of profileId: String) async -> SeasonGlimpse? {
        do {
            let rows: [SeasonGlimpse] = try await supabase
                .rpc("discover_season_glimpses", params: ["target_ids": [profileId]])
                .execute()
                .value
            return rows.first
        } catch {
            Log.discover.error("season glimpse failed: \(error)")
            return nil
        }
    }

    // MARK: - Live search

    /// Case-insensitive as-you-type search across @username and name,
    /// plus exact-email lookup — all server-side via the `search_people`
    /// definer RPC, which never returns email addresses and excludes
    /// blocks in both directions.
    func search(query rawQuery: String, myUserId: String) async {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            searchResults = []
            return
        }
        isSearching = true
        defer { isSearching = false }
        do {
            let results: [RemoteProfile] = try await supabase
                .rpc("search_people", params: ["q": trimmed])
                .execute()
                .value
            searchResults = results.filter { $0.id != myUserId }
        } catch {
            Log.discover.error("search failed: \(error)")
        }
    }

    // MARK: - Near you

    /// Pull opted-in people in (or adjacent to) the user's coarse area.
    /// Pass nil to clear the section (Near you off).
    func refreshNearby(myUserId: String, graph: FriendGraphService, areaKey: String?) async {
        guard let areaKey else {
            nearby = []
            return
        }
        var hidden = Set(graph.incoming.map(\.profile.id))
        hidden.formUnion(graph.outgoing.map(\.profile.id))
        hidden.formUnion(graph.friends.map(\.id))
        hidden.insert(myUserId)
        do {
            let rows: [RemoteProfile] = try await supabase
                .from("profiles")
                .select(Self.profileColumns)
                .in("area_key", values: AreaGrid.neighborKeys(of: areaKey))
                .limit(40)
                .execute()
                .value
            var visibleRows = rows.filter { !hidden.contains($0.id) }
            if let visible = await visibleAfterBlocks(visibleRows.map(\.id)) {
                visibleRows = visibleRows.filter { visible.contains($0.id) }
            }
            nearby = visibleRows
                .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
                .map { DiscoverSuggestion(profile: $0, mutualCount: 0) }
        } catch {
            Log.discover.error("nearby failed: \(error)")
        }
    }
}
