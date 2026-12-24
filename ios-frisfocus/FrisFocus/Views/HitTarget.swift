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

    /// Lays a full-screen composition out as designed when it fits, and
    /// lets it scroll when large text makes it taller than the screen, so
    /// nothing is squeezed, truncated or pushed out of reach.
    func scrollsWhenTall() -> some View { modifier(ScrollsWhenTall()) }
}

/// The close control in a sheet's navigation bar. The system bar does not
/// grow its text with Dynamic Type, so "Done" is the checkmark glyph (its
/// accessibility label is still "Done"); other titles stay as text.
struct NavCloseButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if title == "Done" {
                Image(systemName: "checkmark")
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityLabel("Done")
            } else {
                Text(title)
                    .font(.sans(17, weight: .regular))
                    .foregroundStyle(Theme.textPrimary)
            }
        }
    }
}

private struct ScrollsWhenTall: ViewModifier {
    func body(content: Content) -> some View {
        GeometryReader { geo in
            ScrollView {
                content.frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
