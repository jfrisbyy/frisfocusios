//
//  AppAppearance.swift
//  FrisFocus
//
//  The two rules every screen lives under, in one place so they can be
//  tested: the app is always light (the sky and paper palette is drawn
//  for it), and type grows with the person's setting but stops at
//  accessibility2 so the largest sizes still read instead of shattering
//  the layout.
//

import SwiftUI

enum AppAppearance {
    /// Always light, whatever the system is set to.
    static let colorScheme: ColorScheme = .light
    /// Info.plist `UIUserInterfaceStyle` value that pins UIKit chrome
    /// (alerts, sheets, keyboards) light too.
    static let plistInterfaceStyle = "Light"
    /// Largest Dynamic Type size the app lays out for.
    static let largestTypeSize: DynamicTypeSize = .accessibility2
    static let typeRange: ClosedRange<DynamicTypeSize> = DynamicTypeSize.xSmall...DynamicTypeSize.accessibility2

    /// The size the app actually renders at for a system setting.
    static func effectiveTypeSize(for system: DynamicTypeSize) -> DynamicTypeSize {
        min(system, largestTypeSize)
    }
}

extension View {
    /// Applies the app-wide appearance rules.
    func appAppearance() -> some View {
        preferredColorScheme(AppAppearance.colorScheme)
            .dynamicTypeSize(AppAppearance.typeRange)
    }
}
