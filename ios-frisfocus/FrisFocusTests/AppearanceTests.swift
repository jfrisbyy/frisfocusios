import SwiftUI
import XCTest
@testable import FrisFocus

final class AppearanceTests: XCTestCase {
    func testLightModeAndTypeCap() {
        // Always light, and the shipped Info.plist pins UIKit chrome light.
        XCTAssertEqual(AppAppearance.colorScheme, .light)
        XCTAssertEqual(
            Bundle.main.object(forInfoDictionaryKey: "UIUserInterfaceStyle") as? String,
            AppAppearance.plistInterfaceStyle
        )
        // Type follows the system up to accessibility2, then stops.
        XCTAssertEqual(AppAppearance.largestTypeSize, .accessibility2)
        XCTAssertEqual(AppAppearance.effectiveTypeSize(for: .large), .large)
        XCTAssertEqual(AppAppearance.effectiveTypeSize(for: .accessibility1), .accessibility1)
        XCTAssertEqual(AppAppearance.effectiveTypeSize(for: .accessibility2), .accessibility2)
        XCTAssertEqual(AppAppearance.effectiveTypeSize(for: .accessibility3), .accessibility2)
        XCTAssertEqual(AppAppearance.effectiveTypeSize(for: .accessibility5), .accessibility2)
        XCTAssertTrue(AppAppearance.typeRange.contains(.accessibility2))
        XCTAssertFalse(AppAppearance.typeRange.contains(.accessibility3))
    }

    // MARK: G-361 (REQ-294): Theme fonts keep their faces

    /// The Theme fonts are system fonts addressed by design, never by a
    /// face name: the hidden system faces (".SFUI-…", ".NewYork-…") don't
    /// resolve through UIFont(name:), and a Font.custom on them silently
    /// falls back to the default sans, flattening every serif headline.
    func testThemeFontsResolve() throws {
        // The serif design resolves to the system serif, distinct from sans.
        let sans = UIFont.systemFont(ofSize: 17)
        let serifDescriptor = try XCTUnwrap(sans.fontDescriptor.withDesign(.serif))
        let serif = UIFont(descriptor: serifDescriptor, size: 17)
        XCTAssertNotEqual(sans.familyName, serif.familyName, "serif and sans must be different faces")
        XCTAssertTrue(serif.familyName.localizedCaseInsensitiveContains("Serif") || serif.familyName.localizedCaseInsensitiveContains("York"),
                      "serif design resolves to \(serif.familyName)")

        // Theme builds them that way: system(size:weight:design:), no named faces.
        let theme = try String(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("FrisFocus/Theme.swift"), encoding: .utf8)
        let fontBlock = try XCTUnwrap(theme.components(separatedBy: "extension Font {").dropFirst().first)
        XCTAssertTrue(fontBlock.contains("design: .serif"), "serif() and serifItalic() use the serif design")
        XCTAssertTrue(fontBlock.contains("design: .default"), "sans() uses the default design")
        XCTAssertFalse(fontBlock.contains(".custom("), "Theme fonts must not use Font.custom with a system face name")
        XCTAssertFalse(fontBlock.contains("fontName"), "Theme fonts must not be addressed by face name")
    }
}
