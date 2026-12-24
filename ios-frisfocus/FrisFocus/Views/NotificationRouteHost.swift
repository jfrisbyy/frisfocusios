//
//  NotificationRouteHost.swift
//  FrisFocus
//
//  The destination for a tapped push. Presented full-screen from the app
//  shell whenever `NotificationManager.pendingRoute` is set, it routes the
//  four push kinds onto their exact surfaces:
//
//   • thread  → the Proofs inbox opened straight into that person's 1:1.
//   • friends → the Friends screen.
//   • circles → the shared-circles list.
//   • circle  → one circle's detail (loaded behind a brief spinner so it
//               never flashes a "missing" state on a cold open).
//
//  It's a dedicated host rather than threading state through the account
//  hub's nested navigation — cleaner, and each surface keeps its own
//  realtime + dismissal behaviour.
//

import SwiftUI

struct NotificationRouteHost: View {
    let route: DeepLinkRoute
    let myUserId: String

    @Environment(\.dismiss) private var dismiss
    @Environment(Store.self) private var store
    @Environment(AuthManager.self) private var auth
    @Environment(ModerationService.self) private var moderation

    var body: some View {
        switch route {
        case .thread(let peerId, let messageId):
            // The inbox owns its own header + close button (dismisses the
            // cover) and opens the thread itself via `initialPeerId`. A
            // proof push also carries the message id so the thread can
            // drop straight into the full-screen player.
            ProofsInboxView(initialPeerId: peerId, initialMessageId: messageId)
                .environment(store)
                .environment(auth)
                .environment(moderation)

        case .friends:
            NavigationStack {
                FriendsView()
                    .toolbar { doneButton }
            }
            .environment(auth)
            .environment(moderation)

        case .circles:
            NavigationStack {
                SharedCirclesListView()
                    .toolbar { doneButton }
            }
            .environment(auth)

        case .circle(let circleId):
            if let uuid = UUID(uuidString: circleId) {
                CircleRoomLoader(circleId: uuid) { dismiss() }
                    .environment(auth)
            } else {
                RouteFallbackView(message: "This circle link is no longer valid.") { dismiss() }
            }

        case .golden(let circleId):
            // Golden Hour notifications land on the golden surface itself:
            // the countdown camera while live, the wall during the hour,
            // and only the residue card after — never a story or thread.
            if let uuid = UUID(uuidString: circleId) {
                GoldenHourHostView(circleId: uuid)
                    .environment(auth)
            } else {
                RouteFallbackView(message: "This Golden Hour link is no longer valid.") { dismiss() }
            }

        case .event(let eventId):
            // A planned event (or its reminder) opens that event's page.
            if let uuid = UUID(uuidString: eventId), store.event(by: uuid) != nil {
                CircleEventDetailView(eventId: uuid)
                    .environment(store)
            } else {
                RouteFallbackView(message: "This event was removed.") { dismiss() }
            }

        case .milestone(let milestoneId):
            // A target-week nudge lands directly on that milestone's page.
            if let uuid = UUID(uuidString: milestoneId),
               store.milestone(by: uuid) != nil {
                NavigationStack {
                    MilestoneDetailView(milestoneId: uuid)
                        .toolbar { doneButton }
                }
                .environment(store)
            } else {
                RouteFallbackView(message: "This milestone was completed or removed.") { dismiss() }
            }

        case .stories:
            // A like or comment on the user's story — open their own
            // tape, where the engagement lives.
            // On a cold open the tape may still be syncing down; wait
            // for it briefly rather than opening an empty player.
            MyStoriesRouteLoader { dismiss() }
                .environment(store)

        case .pacts:
            // A pact was proposed or accepted — the pacts list carries
            // both, with the detail one tap away. Opened on its own, its
            // way out reads Done and closes back to where the person was.
            NavigationStack {
                PactsListView(closeTitle: "Done")
            }
            .environment(store)

        case .pact(let pactId):
            // The push named its pact: land inside it, with the list one
            // step back, and Done on the list closing the whole thing.
            NavigationStack {
                PactsListView(closeTitle: "Done", openPactId: UUID(uuidString: pactId))
            }
            .environment(store)

        case .home, .grove:
            // These land on the home itself; the tap is consumed before
            // presentation. Defensive: if one ever reaches here, close.
            Theme.warmWheat
                .ignoresSafeArea()
                .onAppear { dismiss() }
        }
    }

    private var doneButton: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Done") { dismiss() }
                .foregroundStyle(Theme.textPrimary)
        }
    }
}

// MARK: - My stories

/// The `stories` route: my own tape, once it has arrived.
private struct MyStoriesRouteLoader: View {
    let onClose: () -> Void
    @Environment(Store.self) private var store
    @State private var gaveUp = false

    var body: some View {
        if !store.activeMyStories.isEmpty {
            StoryPlayerView(mode: .mine)
        } else if gaveUp {
            RouteFallbackView(message: "Your story has ended. Likes and comments stay in Recent activity.", onClose: onClose)
        } else {
            ZStack {
                Color.black.ignoresSafeArea()
                ProgressView().tint(.white)
            }
            .task {
                try? await Task.sleep(for: .seconds(8))
                gaveUp = true
            }
        }
    }
}

// MARK: - Fallback

/// A calm "nothing to show" state with a Done button, for malformed or
/// vanished deep-link targets.
struct RouteFallbackView: View {
    let message: String
    let onClose: () -> Void

    var body: some View {
        ZStack {
            Theme.warmWheat.ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "bell.slash")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Theme.textTertiary)
                Text("Nothing to open")
                    .font(.serif(19, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                Text(message)
                    .font(.sans(13, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button(action: onClose) {
                    Text("Done")
                        .font(.sans(14, weight: .semibold))
                        .foregroundStyle(Theme.textCream)
                        .padding(.horizontal, 22)
                        .frame(minHeight: 44)
                        .background(Theme.textPrimary)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .padding(40)
        }
    }
}
