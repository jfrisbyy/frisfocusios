//
//  OfflineNote.swift
//  FrisFocus
//
//  The calm line social surfaces and the season conversation show while
//  the phone has no network (VISION §28). It says what will happen, not
//  what went wrong: nothing turns red, and it clears the moment the
//  connection returns.
//

import SwiftUI

struct OfflineNote: View {
    private var connectivity: ConnectivityMonitor { .shared }

    var body: some View {
        if connectivity.isOffline {
            HStack(spacing: 8) {
                Image(systemName: "wifi.slash")
                    .font(.system(size: 12, weight: .medium))
                Text(ConnectivityMonitor.offlineLine)
                    .font(.sans(12.5, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .background(Theme.textPrimary.opacity(0.04))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(ConnectivityMonitor.offlineLine)
            .accessibilityIdentifier("offline.note")
            .transition(.opacity)
        }
    }
}

extension View {
    /// Shows the offline line at the top while the phone is offline.
    func offlineNote() -> some View {
        safeAreaInset(edge: .top, spacing: 0) { OfflineNote() }
    }
}
