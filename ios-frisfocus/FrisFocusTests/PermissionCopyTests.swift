//
//  PermissionCopyTests.swift
//  FrisFocusTests
//
//  REQ-123: when camera, microphone or photo-save permission is off and
//  that feature is used, a plain explanation with Open Settings shows.
//  The authorization client is injected (the simulator's real answers
//  can't be set from a unit test); every surface that meets a denial
//  (the camera, both voice-memo recorders, the note composers' mic, the
//  editor's camera-roll save) asks `PermissionGate` / shows
//  `PermissionDenial`.
//

import XCTest
import UIKit
@testable import FrisFocus

final class PermissionCopyTests: XCTestCase {

    private func gate(_ answer: PermissionStatus) -> PermissionGate {
        PermissionGate { _ in answer }
    }

    func testDeniedStates() {
        let settings = URL(string: UIApplication.openSettingsURLString)

        for feature in PermissionFeature.allCases {
            // Turned off (by the person, or restricted by the device).
            for off in [PermissionStatus.denied, .restricted] {
                let denial = gate(off).denial(for: feature)
                XCTAssertNotNil(denial, "\(feature) \(off) explains itself")
                guard let denial else { continue }
                XCTAssertEqual(denial.feature, feature)
                XCTAssertEqual(denial.actionTitle, "Open Settings")
                XCTAssertEqual(denial.settingsURL, settings, "the action goes to the app's Settings page")
                XCTAssertFalse(denial.title.isEmpty)
                XCTAssertTrue(denial.message.contains("Settings"), "\(feature): says where to turn it on")
                XCTAssertTrue(denial.message.contains("FrisFocus"), "\(feature): says who needs it")

                // Plain and calm: no blame, no jargon, no alarm.
                let words = (denial.title + " " + denial.message).lowercased()
                for harsh in ["error", "fail", "denied", "must", "!", "permission denied", "unauthorized", "avfoundation"] {
                    XCTAssertFalse(words.contains(harsh), "\(feature) copy avoids “\(harsh)”: \(words)")
                }
            }

            // Allowed, or not yet asked: nothing to explain (the system asks).
            XCTAssertNil(gate(.granted).denial(for: feature))
            XCTAssertNil(gate(.notDetermined).denial(for: feature))
        }

        // Each feature says what IT is for.
        XCTAssertTrue(PermissionDenial.camera.message.contains("camera"))
        XCTAssertTrue(PermissionDenial.microphone.message.contains("voice memos"))
        XCTAssertTrue(PermissionDenial.photoSave.message.contains("camera roll"))
        XCTAssertEqual(Set(PermissionFeature.allCases.map { PermissionDenial.for($0).message }).count, 3)

        // A gate answers per feature: only the one that's off explains.
        let micOnly = PermissionGate { $0 == .microphone ? .denied : .granted }
        XCTAssertNil(micOnly.denial(for: .camera))
        XCTAssertEqual(micOnly.denial(for: .microphone), .microphone)
        XCTAssertNil(micOnly.denial(for: .photoSave))

        // The photo-save outcome the editor gets maps to the same copy.
        XCTAssertEqual(PermissionDenial.for(.photoSave), .photoSave)
    }
}
