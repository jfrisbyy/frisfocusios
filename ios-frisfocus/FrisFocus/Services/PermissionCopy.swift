//
//  PermissionCopy.swift
//  FrisFocus
//
//  What the app says when the camera, the microphone or saving to
//  Photos has been turned off for it (VISION §10). Each denial explains
//  in plain words what the feature needs and offers Open Settings; none
//  of them scolds or reads like an error.
//
//  `PermissionGate` asks an authorization client which features are
//  off. Production reads AVFoundation / PhotoKit; tests inject answers.
//

import AVFoundation
import Photos
import SwiftUI
import UIKit

/// A feature that needs a permission.
enum PermissionFeature: String, CaseIterable {
    case camera, microphone, photoSave
}

/// Where a permission stands, flattened across the three frameworks.
enum PermissionStatus: Equatable {
    case notDetermined, granted, denied, restricted
}

/// The words and the way out for one denied feature.
struct PermissionDenial: Equatable, Identifiable {
    let feature: PermissionFeature
    let title: String
    let message: String
    let actionTitle: String

    var id: String { feature.rawValue }

    /// The app's own page in Settings.
    var settingsURL: URL? { URL(string: UIApplication.openSettingsURLString) }

    static let camera = PermissionDenial(
        feature: .camera,
        title: "Camera access is off",
        message: "FrisFocus uses the camera to take a photo or a short clip of your day. You can turn it on in Settings.",
        actionTitle: "Open Settings"
    )

    static let microphone = PermissionDenial(
        feature: .microphone,
        title: "Microphone access is off",
        message: "FrisFocus uses the microphone to record voice memos. You can turn it on in Settings.",
        actionTitle: "Open Settings"
    )

    static let photoSave = PermissionDenial(
        feature: .photoSave,
        title: "Saving to Photos is off",
        message: "To keep this in your camera roll, FrisFocus needs permission to add to your photos. You can turn it on in Settings.",
        actionTitle: "Open Settings"
    )

    static func `for`(_ feature: PermissionFeature) -> PermissionDenial {
        switch feature {
        case .camera: return .camera
        case .microphone: return .microphone
        case .photoSave: return .photoSave
        }
    }

    /// Opens the app's page in Settings.
    @MainActor
    func openSettings() {
        guard let settingsURL else { return }
        UIApplication.shared.open(settingsURL)
    }
}

/// Answers "is this feature turned off?"
struct PermissionGate {
    var status: (PermissionFeature) -> PermissionStatus

    /// The explanation to show, or nil when the feature may be used (or
    /// the system has yet to ask).
    func denial(for feature: PermissionFeature) -> PermissionDenial? {
        switch status(feature) {
        case .denied, .restricted: return .for(feature)
        case .granted, .notDetermined: return nil
        }
    }

    /// The device's real answers.
    static let live = PermissionGate { feature in
        switch feature {
        case .camera:
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: return .granted
            case .denied: return .denied
            case .restricted: return .restricted
            default: return .notDetermined
            }
        case .microphone:
            switch AVAudioApplication.shared.recordPermission {
            case .granted: return .granted
            case .denied: return .denied
            default: return .notDetermined
            }
        case .photoSave:
            switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
            case .authorized, .limited: return .granted
            case .denied: return .denied
            case .restricted: return .restricted
            default: return .notDetermined
            }
        }
    }
}

/// The inline explanation used where a denied feature was reached (the
/// voice memo recorders). Amber, never red.
struct PermissionDeniedNote: View {
    let denial: PermissionDenial

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 11))
                Text(denial.title)
                    .font(.sans(13, weight: .medium))
            }
            .foregroundStyle(Theme.alertAmber)
            Text(denial.message)
                .font(.sans(12, weight: .regular))
                .foregroundStyle(Theme.textPrimary.opacity(0.6))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12)
            Button(action: denial.openSettings) {
                Text(denial.actionTitle)
                    .font(.sans(12, weight: .semibold))
                    .foregroundStyle(Theme.alertAmber)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .overlay(
                        Capsule().strokeBorder(Theme.alertAmber.opacity(0.4), lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("permissionDenied.\(denial.feature.rawValue)")
    }
}
