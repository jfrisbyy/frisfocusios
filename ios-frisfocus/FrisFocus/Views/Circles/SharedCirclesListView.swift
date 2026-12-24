//
//  SharedCirclesListView.swift
//  FrisFocus
//
//  The real shared-circles hub, reached from the account screen right
//  beside Friends. Lists every circle the signed-in user belongs to,
//  backed by `CircleGraphService` (Supabase) — so it syncs across every
//  device and updates live while the screen is open.
//
//  Design mirrors `FriendsView`: warm-wheat page, paper-cream cards. The
//  page owns both the circle graph and a friend graph (the friend list
//  feeds the create picker, and lets the empty state nudge the user to
//  add a friend first when they have none).
//

import SwiftUI
import UIKit

struct SharedCirclesListView: View {
    @Environment(AuthManager.self) private var auth
    @State private var service = CircleGraphService()
    @State private var friendService = FriendGraphService()
    @State private var showCreate = false

    private var myId: String? { auth.user?.id }

    var body: some View {
        @Bindable var service = service

        ZStack {
            Theme.warmWheat.ignoresSafeArea()
            content
        }
        #if DEBUG
        .harnessServerProbe()
        #endif
        .navigationTitle("Circles")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.warmWheat, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .task { await liveRefresh() }
        .onDisappear { service.stopRealtime() }
        .refreshable { await reloadOnce() }
        .fullScreenCover(isPresented: $showCreate) {
            CreateSharedCircleView(
                service: service,
                friends: friendService.friends,
                myUserId: myId ?? ""
            )
        }
        .alert("Something went wrong", isPresented: $service.showError) {
            Button("OK") { }
        } message: {
            Text(service.errorMessage ?? "Please try again.")
        }
    }

    @ViewBuilder
    private var content: some View {
        if auth.user == nil {
            signedOut
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    intro
                    if !service.invitations.isEmpty { invitationsSection }
                    startButton
                    discoverLink

                    if service.isLoading && service.circles.isEmpty {
                        ProgressView()
                            .tint(Theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    } else if service.circles.isEmpty {
                        emptyState
                    } else {
                        ForEach(service.circles) { circle in
                            NavigationLink {
                                CircleRoomView(
                                    service: service,
                                    circleId: circle.id,
                                    myUserId: myId ?? ""
                                )
                            } label: {
                                CircleCard(circle: circle, myUserId: myId ?? "")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 44)
            }
        }
    }

    // MARK: - Invitations

    private var invitationsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("INVITATIONS")
                    .font(.sans(11, weight: .semibold))
                    .tracking(1.5)
                    .foregroundStyle(Theme.textPrimary.opacity(0.5))
                Text("\(service.invitations.count)")
                    .font(.sans(10, weight: .bold))
                    .foregroundStyle(Theme.textCream)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Theme.sunWarm))
            }
            ForEach(service.invitations) { invite in
                invitationCard(invite)
            }
        }
    }

    private func invitationCard(_ invite: CircleInvitation) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                RemoteAvatarView(profile: invite.inviter, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(invite.circleName)
                        .font(.serif(17, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                        .oneLine()
                    Text("\(invite.inviter.displayName) invited you · \(inviteGoalCaption(invite))")
                        .font(.sans(12, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .oneLine()
                }
                Spacer(minLength: 4)
            }
            HStack(spacing: 10) {
                Button {
                    guard let myId else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    Task { await service.declineInvitation(invite, myUserId: myId) }
                } label: {
                    Text("Decline")
                        .font(.sans(14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary.opacity(0.7))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(Theme.textPrimary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Decline \(invite.circleName)")

                Button {
                    guard let myId else { return }
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    Task { await service.acceptInvitation(invite, myUserId: myId) }
                } label: {
                    Text("Join circle")
                        .font(.sans(14, weight: .semibold))
                        .foregroundStyle(Theme.textCream)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(Theme.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Join \(invite.circleName)")
            }
        }
        .padding(14)
        .background(Theme.paperCream)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Theme.sunWarm.opacity(0.35), lineWidth: 1)
        )
    }

    private func inviteGoalCaption(_ invite: CircleInvitation) -> String {
        switch invite.kind {
        case .witness:
            return "just present"
        case .parallel:
            return "shared list"
        case .collective:
            if let target = invite.collectiveTarget {
                let unit = invite.collectiveUnit ?? ""
                return "\(circleNumber(target)) \(unit)".trimmingCharacters(in: .whitespaces)
            }
            return invite.collectiveUnit ?? "shared goal"
        case .hybrid:
            return "list + number"
        }
    }

    // MARK: - Header

    private var intro: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("SHARED GOALS")
                .font(.sans(11, weight: .semibold))
                .tracking(1.5)
                .foregroundStyle(Theme.textPrimary.opacity(0.5))
            Text("Circles you run together with real friends.")
                .font(.sans(12, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var startButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showCreate = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                Text("Start a circle")
                    .font(.sans(15, weight: .semibold))
            }
            .foregroundStyle(Theme.textCream)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 52)
            .background(Theme.textPrimary)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    /// Quiet secondary entry into the public-circles directory.
    private var discoverLink: some View {
        NavigationLink {
            DiscoverCirclesView()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "sparkle.magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                Text("Discover public circles")
                    .font(.sans(14, weight: .medium))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .opacity(0.5)
            }
            .foregroundStyle(Theme.textPrimary.opacity(0.7))
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Theme.paperCream.opacity(0.7))
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Discover public circles")
    }

    // MARK: - Empty / signed-out states

    private var emptyState: some View {
        let hasFriends = !friendService.friends.isEmpty
        return VStack(spacing: 10) {
            Image(systemName: hasFriends ? "circle.hexagongrid" : "person.2")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.textTertiary)
            Text(hasFriends ? "No circles yet — start one with a friend" : "Add a friend first")
                .font(.serif(19, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
            Text(hasFriends
                 ? "Start a circle to chase a goal together — a shared daily list or one number you build toward."
                 : "Circles run with the friends you add by email. Add someone, then start your first circle together.")
                .font(.sans(13, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .padding(.horizontal, 22)
        .background(Theme.paperCream.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.top, 6)
    }

    private var signedOut: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.textTertiary)
            Text("Sign in to share circles")
                .font(.serif(19, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(40)
    }

    // MARK: - Live refresh

    /// Initial load, then a live Realtime subscription so a friend's
    /// check-off or contribution lands without a manual refresh. The
    /// detail screen reads from this same `service` (and re-arms the
    /// subscription itself), so the pushed detail stays live too.
    private func liveRefresh() async {
        guard let myId else { return }
        await service.load(myUserId: myId)
        await friendService.load(myUserId: myId)
        service.startRealtime(myUserId: myId)
    }

    private func reloadOnce() async {
        guard let myId else { return }
        await service.load(myUserId: myId)
        await friendService.load(myUserId: myId)
    }
}

// MARK: - Circle card

private struct CircleCard: View {
    let circle: SharedCircle
    let myUserId: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let url = circle.headerURL {
                headerBanner(url)
            }

            VStack(alignment: .leading, spacing: 12) {
                if circle.headerURL == nil {
                    titleRow
                }

                HStack(spacing: 10) {
                    RemoteCircleAvatarStack(
                        members: circle.members,
                        myUserId: myUserId,
                        maxVisible: 4,
                        diameter: 26,
                        onDark: false
                    )
                    Text(membershipCaption)
                        .font(.sans(12, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .oneLine()
                    Spacer(minLength: 6)
                }

                progressRow
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.paperCream)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var titleRow: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(circle.name)
                .font(.serif(18, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            kindChip
        }
    }

    /// The circle's shared header photo as a banner across the top of
    /// the card — name and kind sit on a soft scrim so they stay
    /// readable on any picture.
    private func headerBanner(_ url: URL) -> some View {
        Theme.textPrimary.opacity(0.08)
            .frame(height: 112)
            .overlay {
                CachedImage(url: url) { image in
                    image.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Theme.textPrimary.opacity(0.08)
                }
                .allowsHitTesting(false)
            }
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: Color.black.opacity(0.18), location: 0.55),
                        .init(color: Color.black.opacity(0.52), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                HStack(alignment: .bottom, spacing: 10) {
                    Text(circle.name)
                        .font(.serif(18, weight: .medium))
                        .foregroundStyle(Theme.textCream)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    Spacer(minLength: 8)
                    bannerKindChip
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }
            .clipped()
            .accessibilityHidden(true)
    }

    private var kindChip: some View {
        Text(circle.kind.shortLabel)
            .font(.sans(11, weight: .semibold))
            .foregroundStyle(circle.kind.tintDark)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(circle.kind.tint.opacity(0.16))
            .clipShape(Capsule())
    }

    /// Kind chip variant legible on the photo banner.
    private var bannerKindChip: some View {
        Text(circle.kind.shortLabel)
            .font(.sans(11, weight: .semibold))
            .foregroundStyle(Theme.textCream)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.black.opacity(0.38)))
            .overlay(Capsule().strokeBorder(Theme.textCream.opacity(0.3), lineWidth: 0.5))
    }

    private var membershipCaption: String {
        let count = circle.members.count
        return count == 1 ? "just you" : "\(count) people"
    }

    @ViewBuilder
    private var progressRow: some View {
        if circle.kind == .witness {
            HStack(spacing: 8) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(CircleKind.witness.tint)
                Text("Just present together")
                    .font(.sans(13, weight: .medium))
                    .foregroundStyle(Theme.textPrimary.opacity(0.7))
                Spacer()
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if circle.kind.hasSharedList { listLine }
                if circle.kind.hasSharedNumber { numberLine }
            }
        }
    }

    private var listLine: some View {
        let dayKey = CircleGraphService.dayKey()
        let done = circle.todayCount(userId: myUserId, on: dayKey)
        let total = circle.tasks.count
        return HStack(spacing: 8) {
            Image(systemName: "checklist")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(CircleKind.parallel.tintDark)
            Text(total == 0 ? "No tasks yet" : "You \(done)/\(total) today")
                .font(.sans(13, weight: .medium))
                .foregroundStyle(Theme.textPrimary.opacity(0.75))
                .monospacedDigit()
            Spacer()
        }
    }

    private var numberLine: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "number")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(CircleKind.collective.tintDark)
                Text("\(circleNumber(circle.contributionTotal))")
                    .font(.sans(13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                if let target = circle.collectiveTarget {
                    Text("/ \(circleNumber(target)) \(circle.collectiveUnit ?? "")")
                        .font(.sans(13, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                } else if let unit = circle.collectiveUnit {
                    Text(unit)
                        .font(.sans(13, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
            }
            if circle.collectiveTarget != nil {
                CircleProgressBar(fraction: circle.collectiveFraction, tint: CircleKind.collective.tint, height: 8)
            }
        }
    }
}
