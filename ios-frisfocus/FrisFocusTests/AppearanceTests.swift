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
}
