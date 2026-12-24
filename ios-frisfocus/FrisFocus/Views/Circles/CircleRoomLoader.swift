//
//  CircleRoomLoader.swift
//  FrisFocus
//
//  The one way into a circle. The Friends page, a friend's profile,
//  Profile → Circles and a tapped push all land here, so every circle is
//  the same synced room with the same abilities (VISION §15).
//
//  It loads the circle into a fresh `CircleGraphService` behind a brief
//  spinner, so a cold open never flashes a "missing" state, then shows
//  `CircleRoomView`. A circle the person can no longer see (left, removed
//  or deleted) gets a calm "no longer available" state with a way back.
//

import SwiftUI

struct CircleRoomLoader: View {
    let circleId: UUID
    /// The line under "This circle is no longer available".
    var missingMessage: String = "You may have left this circle, or it was deleted."
    /// Closes whatever presented the room. Defaults to `dismiss`.
    var onClose: (() -> Void)? = nil

    @Environment(AuthManager.self) private var auth
    @Environment(\.dismiss) private var dismiss

    @State private var service = CircleGraphService()
    @State private var didLoad = false

    private var myUserId: String { auth.user?.id ?? "" }
    private var circleLoaded: Bool { service.circles.contains { $0.id == circleId } }

    var body: some View {
        ZStack {
            Theme.warmWheat.ignoresSafeArea()
            if circleLoaded {
                CircleRoomView(service: service, circleId: circleId, myUserId: myUserId)
            } else if didLoad {
                CircleUnavailableView(message: missingMessage) { close() }
            } else {
                ProgressView()
                    .tint(Theme.textPrimary)
                    .accessibilityIdentifier("circleRoom.loading")
            }
        }
        .task(id: circleId) {
            guard !myUserId.isEmpty else { didLoad = true; return }
            await service.load(myUserId: myUserId)
            didLoad = true
        }
        .onDisappear { service.stopRealtime() }
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }
}

/// "This circle is no longer available" with Back to circles.
struct CircleUnavailableView: View {
    let message: String
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "circle.dashed")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.textTertiary)
            Text("This circle is no longer available")
                .font(.serif(19, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.sans(13, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            Button(action: onBack) {
                Text("Back to circles")
                    .font(.sans(14, weight: .semibold))
                    .foregroundStyle(Theme.textCream)
                    .padding(.horizontal, 22)
                    .frame(minHeight: 44)
                    .background(Theme.textPrimary)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("circleRoom.backToCircles")
        }
        .padding(40)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("circleRoom.unavailable")
    }
}
