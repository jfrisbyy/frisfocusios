//
//  CircleWorkSection.swift
//  FrisFocus
//
//  A parallel circle's shared list inside the one synced room (VISION
//  §15): "The work" — check off, hold to link a task to one of your own
//  season tasks or add it to the circle's story — with a Today / Overall
//  toggle, and "The circle today", each member's done of total.
//
//  It reads the Store's mirror of the server circle (same id, fed by
//  SocialSyncService), whose check-offs write straight back to the server.
//

import SwiftUI

struct CircleWorkSection: View {
    @Environment(Store.self) private var store
    let circle: FFCircle
    /// A closed window takes no new check-offs.
    var isClosed: Bool = false

    @State private var scope: CircleScope = .today
    @State private var linking: CircleTask?
    @State private var storyTask: CircleTask?

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 8) {
                chip(.today, "Today")
                chip(.overall, "Overall")
            }
            CircleSharedTasksSection(
                circle: circle,
                scope: scope,
                onLinkTap: { linking = $0 },
                onAddToStory: { storyTask = $0 }
            )
            .disabled(isClosed)
            CircleMemberProgressSection(circle: circle, scope: scope)
        }
        .sheet(item: $linking) { task in
            TaskLinkingPickerView(circleId: circle.id, circleTaskId: task.id)
                .environment(store)
        }
        .fullScreenCover(item: $storyTask) { task in
            CaptureView(mode: .circleClip(circle: circle, task: task))
                .environment(store)
        }
    }

    private func chip(_ value: CircleScope, _ label: String) -> some View {
        let on = scope == value
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { scope = value }
        } label: {
            Text(label)
                .font(.sans(12, weight: on ? .semibold : .regular))
                .foregroundStyle(on ? Theme.textCream : Theme.textPrimary.opacity(0.7))
                .padding(.horizontal, 14)
                .frame(minHeight: 30)
                .background(Capsule().fill(on ? Theme.textPrimary : Theme.textPrimary.opacity(0.06)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("circleWork.scope.\(label.lowercased())")
    }
}
