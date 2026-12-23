//
//  HitTarget.swift
//  FrisFocus
//
//  Small controls (a "?" glyph, a text link) still get a 44 x 44 pt target,
//  the size Apple's accessibility audit asks for.
//

import SwiftUI

extension View {
    /// Grows the tappable area to at least 44 x 44 pt.
    func minimumTapTarget(alignment: Alignment = .center) -> some View {
        frame(minWidth: 44, minHeight: 44, alignment: alignment)
            .contentShape(Rectangle())
    }
}
