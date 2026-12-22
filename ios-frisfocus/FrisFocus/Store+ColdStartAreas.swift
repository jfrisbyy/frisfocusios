//
//  Store+ColdStartAreas.swift
//  FrisFocus
//
//  A quick-path direction the person named themselves ("Something else")
//  commits as its own season area: its cards share one category that no
//  library direction on the board is using, renamed to their words.
//

import Foundation

extension Store {
    /// Own-direction name → the category its tasks commit under. A name
    /// with no free category left keeps its cards' own groupings.
    static func coldStartOwnAreas(for board: [ColdStartFinalTask]) -> [String: Category] {
        var used = Set(board.filter { $0.ownDirection == nil }.map(\.lifeArea.appCategory))
        // Quietest-first: categories the library board rarely reaches.
        let preference: [Category] = [.learning, .people, .creative, .apartment, .spiritual, .health, .work, .fitness]
        var out: [String: Category] = [:]
        for name in board.compactMap(\.ownDirection) where out[name] == nil {
            guard let free = preference.first(where: { !used.contains($0) }) else { continue }
            used.insert(free)
            out[name] = free
        }
        return out
    }
}
