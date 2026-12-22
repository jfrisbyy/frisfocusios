//
//  Store+SeasonCard.swift
//  FrisFocus
//
//  Small season edits that friends see on the season card (VISION §12).
//  Each writes through the season slice, so season sync republishes the
//  card on the next flush.
//

import Foundation

extension Store {
    /// Rename the season being lived. A blank name is ignored: a season
    /// always has a name once it has begun.
    func renameSeason(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != currentSeason.name else { return }
        currentSeason.name = trimmed
        persistAll()
    }
}
