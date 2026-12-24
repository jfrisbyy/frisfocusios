//
//  LimitedProfileView.swift
//  FrisFocus
//
//  What you see of someone who isn't a friend yet (VISION §24): their
//  name, @handle, the circles you share, and Add friend. Nothing of
//  their day, season or story: that opens only once they are a friend.
//  Opened over whatever you were doing; Close returns you there.
//

import SwiftUI
import UIKit

struct LimitedProfileView: View {
    @Environment(Store.self) private var store
    @Environment(AuthManager.self) private var auth
    @Environment(SocialSyncService.self) private var socialSync
    @Environment(FriendGraphService.self) private var friendGraph
    @Environment(\.dismiss) private var dismiss

    let profile: RemoteProfile

    @State private var isSending = false

    private var myId: String? { auth.user?.id }

    private var relationship: FriendRelationship {
        myId.map { friendGraph.relationship(to: profile.id, myUserId: $0) } ?? .none
    }

    private var sharedCircles: [FFCircle] {
        store.sharedCircles(withFriendId: socialSync.localId(forRemote: profile.id))
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Theme.warmWheat.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 14) {
                    avatar
                        .padding(.top, 70)

                    Text(profile.displayName)
                        .font(.serif(28, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("limitedProfile.name")

                    if let handle = profile.handle {
                        Text(handle)
                            .font(.sans(14, weight: .regular))
                            .foregroundStyle(Theme.textPrimary.opacity(0.55))
                            .accessibilityIdentifier("limitedProfile.handle")
                    }

                    circlesBlock
                        .padding(.top, 8)

                    actionPill
                        .padding(.top, 6)

                    Text("Their day and season open up once you're friends.")
                        .font(.serifItalic(13, weight: .regular))
                        .foregroundStyle(Theme.textPrimary.opacity(0.5))
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
                .padding(.horizontal, Theme.pageHorizontalPadding)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity)
            }

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary.opacity(0.7))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 12)
            .padding(.top, 10)
            .accessibilityLabel("Close profile")
            .accessibilityIdentifier("limitedProfile.close")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("limitedProfile.page")
    }

    private var avatar: some View {
        ZStack {
            if let url = profile.photoURL {
                CachedImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    initialsDisc
                }
            } else {
                initialsDisc
            }
        }
        .frame(width: 92, height: 92)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.textPrimary.opacity(0.12), lineWidth: 1))
    }

    private var initialsDisc: some View {
        ZStack {
            Color(hex: RemoteIDMapper.accentHex(forRemoteId: profile.id))
            Text(profile.initials)
                .font(.serif(32, weight: .medium))
                .foregroundStyle(Theme.textCream)
        }
    }

    @ViewBuilder
    private var circlesBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CIRCLES IN COMMON")
                .font(.sans(10, weight: .semibold))
                .tracking(1.8)
                .foregroundStyle(Theme.textPrimary.opacity(0.5))
            if sharedCircles.isEmpty {
                Text("No circles in common yet.")
                    .font(.sans(14, weight: .regular))
                    .foregroundStyle(Theme.textSecondary)
            } else {
                ForEach(sharedCircles) { circle in
                    HStack(spacing: 10) {
                        Image(systemName: "circle.hexagongrid")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.textPrimary.opacity(0.45))
                        Text(circle.name)
                            .font(.sans(15, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                            .fill(Color.white.opacity(0.6))
                    )
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Circle in common: \(circle.name)")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var actionPill: some View {
        switch relationship {
        case .none:
            IdentityPill(title: "Add friend", icon: "person.badge.plus", filled: true, isWorking: isSending) {
                guard let myId, !isSending else { return }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                isSending = true
                Task {
                    await friendGraph.sendRequest(to: profile, myUserId: myId)
                    isSending = false
                }
            }
            .accessibilityIdentifier("limitedProfile.add")
        case .requestSent:
            IdentityPill(title: "Request sent", icon: "checkmark", filled: false) { }
                .allowsHitTesting(false)
        case .friends:
            IdentityPill(title: "Friends", icon: "person.2.fill", filled: false) { }
                .allowsHitTesting(false)
        case .requestReceived:
            IdentityPill(title: "Accept", icon: "person.badge.plus", filled: true) {
                guard let myId, let request = friendGraph.incoming.first(where: { $0.profile.id == profile.id }) else { return }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                Task { await friendGraph.accept(request, myUserId: myId) }
            }
        case .isMe:
            EmptyView()
        }
    }
}
