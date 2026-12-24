//
//  SharedCircleComponents.swift
//  FrisFocus
//
//  Shared UI building blocks for the real, Supabase-backed shared
//  circles (`CircleGraphService` / `SharedCircle`). This file only
//  ever speaks `RemoteProfile` + `CircleKind`.
//

import SwiftUI

// MARK: - Kind styling

extension CircleKind {
    /// Short human label used on list cards and the create chooser.
    var shortLabel: String {
        switch self {
        case .witness: return "Just present"
        case .parallel: return "Same list"
        case .collective: return "One number"
        case .hybrid: return "List + number"
        }
    }

    /// Uppercase eyebrow shown in the detail hero.
    var eyebrow: String {
        switch self {
        case .witness: return "WITNESS CIRCLE"
        case .parallel: return "PARALLEL CIRCLE"
        case .collective: return "COLLECTIVE CIRCLE"
        case .hybrid: return "HYBRID CIRCLE"
        }
    }

    /// One-line description of how the shape works, used in the chooser.
    var blurb: String {
        switch self {
        case .witness: return "Just be in the room together — everyone keeps their own goals."
        case .parallel: return "A shared checklist — each person works their own copy each day."
        case .collective: return "One shared target you build toward together — miles, plunges, pages."
        case .hybrid: return "Two goals at once — a shared list and a shared number, side by side."
        }
    }

    /// Accent tint — violet for "same list", green for "one number",
    /// warm amber/gold for the presence-only witness circle, teal for
    /// the two-goal hybrid.
    var tint: Color {
        switch self {
        case .witness: return Color(hex: 0xC2922F)
        case .parallel: return Color(hex: 0x7F77DD)
        case .collective: return Color(hex: 0x639922)
        case .hybrid: return Color(hex: 0x3F8E8E)
        }
    }

    /// Darker variant legible on a 15% wash of `tint`.
    var tintDark: Color {
        switch self {
        case .witness: return Color(hex: 0x6E4E12)
        case .parallel: return Color(hex: 0x4A3F9E)
        case .collective: return Color(hex: 0x3B6D11)
        case .hybrid: return Color(hex: 0x245A5A)
        }
    }

    /// Night-sky hero gradient stops (matches the seeded detail's cue:
    /// violet night for parallel, forest night for collective, warm
    /// amber night for witness, deep teal night for hybrid).
    var heroColors: [Color] {
        switch self {
        case .witness:
            return [Color(hex: 0x241B0C), Color(hex: 0x3E2F12), Color(hex: 0x6B5220)]
        case .parallel:
            return [Color(hex: 0x1A1830), Color(hex: 0x3A2F48), Color(hex: 0x6B4D52)]
        case .collective:
            return [Color(hex: 0x13251A), Color(hex: 0x1F4030), Color(hex: 0x3B6D4A)]
        case .hybrid:
            return [Color(hex: 0x0F2228), Color(hex: 0x1C3D43), Color(hex: 0x356E6E)]
        }
    }
}

// MARK: - Number formatting

/// Render a contribution/target value without a trailing `.0`, but keep
/// one decimal when the value isn't whole (e.g. `12.5`).
func circleNumber(_ value: Double) -> String {
    if value.rounded() == value { return String(Int(value)) }
    return String(format: "%.1f", value)
}

// MARK: - Avatar

/// A circular avatar for a `RemoteProfile`: their photo when available,
/// otherwise an initials disc. `highlight` paints the gold "you" ring;
/// `onDark` switches the hairline ring colour for night-sky heroes.
struct RemoteCircleAvatar: View {
    let profile: RemoteProfile?
    var size: CGFloat = 44
    var highlight: Bool = false
    var onDark: Bool = false

    var body: some View {
        ZStack {
            if let url = profile?.photoURL {
                CachedImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: { disc }
            } else {
                disc
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay { ring }
    }

    private var disc: some View {
        ZStack {
            Theme.textPrimary
            Text(profile?.initials ?? "?")
                .font(.sans(size * 0.36, weight: .semibold))
                .foregroundStyle(Theme.textCream)
        }
    }

    @ViewBuilder
    private var ring: some View {
        if highlight {
            Circle().strokeBorder(
                LinearGradient(
                    colors: [Theme.sunWarm, Theme.sunOuter],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.8
            )
        } else {
            Circle().strokeBorder(
                onDark ? Theme.textCream.opacity(0.85) : Theme.textPrimary.opacity(0.08),
                lineWidth: onDark ? 1.2 : 1
            )
        }
    }
}

// MARK: - Overlapping member stack

/// Overlapping disc stack used on list cards and the detail hero. The
/// signed-in user gets the gold ring; the tail closes with a soft `+N`.
struct RemoteCircleAvatarStack: View {
    @Environment(Store.self) private var store
    @Environment(SocialSyncService.self) private var socialSync

    let members: [RemoteProfile]
    let myUserId: String
    var maxVisible: Int = 4
    var diameter: CGFloat = 26
    var onDark: Bool = true
    /// Each fully visible photo opens that person and "+N" opens a members
    /// list (VISION §24). Off where the stack sits inside another control.
    var interactive: Bool = true

    @State private var profileTarget: ProfileTarget?
    @State private var showMembers = false
    /// Chosen in the members list; opened once the sheet has gone.
    @State private var pendingTarget: ProfileTarget?

    private func target(for member: RemoteProfile) -> ProfileTarget? {
        socialSync.profileTarget(for: member, store: store)
    }

    var body: some View {
        let visible = Array(members.prefix(maxVisible))
        let remainder = max(0, members.count - visible.count)

        HStack(spacing: -7) {
            ForEach(visible) { member in
                memberAvatar(member)
            }
            if remainder > 0 {
                if interactive {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showMembers = true
                    } label: {
                        overflowPill(remainder)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Show all \(members.count) members")
                    .accessibilityIdentifier("avatarStack.more")
                } else {
                    overflowPill(remainder)
                }
            }
        }
        .sheet(isPresented: $showMembers, onDismiss: {
            if let pendingTarget {
                self.pendingTarget = nil
                profileTarget = pendingTarget
            }
        }) {
            MemberListSheet(
                memberIds: members.map { socialSync.localId(forRemote: $0.id) },
                limited: Dictionary(members.map { (socialSync.localId(forRemote: $0.id), $0) },
                                    uniquingKeysWith: { a, _ in a }),
                names: Dictionary(members.map { (socialSync.localId(forRemote: $0.id), $0.displayName) },
                                  uniquingKeysWith: { a, _ in a })
            ) { target in
                pendingTarget = target
                showMembers = false
            }
            .environment(store)
        }
        .profileDestination($profileTarget, store: store)
    }

    @ViewBuilder
    private func memberAvatar(_ member: RemoteProfile) -> some View {
        let disc = RemoteCircleAvatar(
            profile: member,
            size: diameter,
            highlight: member.id == myUserId,
            onDark: onDark
        )
        if interactive, let target = target(for: member) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                profileTarget = target
            } label: { disc }
            .buttonStyle(.plain)
            .accessibilityLabel(member.id == myUserId ? "Open your profile" : "Open \(member.displayName)'s profile")
        } else {
            disc
        }
    }

    private func overflowPill(_ remainder: Int) -> some View {
        ZStack {
            Circle().fill(onDark ? Theme.textCream.opacity(0.16) : Theme.textPrimary.opacity(0.08))
            Text("+\(remainder)")
                .font(.sans(diameter * 0.36, weight: .semibold))
                .foregroundStyle(onDark ? Theme.textCream.opacity(0.9) : Theme.textPrimary.opacity(0.7))
        }
        .frame(width: diameter, height: diameter)
        .overlay(
            Circle().strokeBorder(
                onDark ? Theme.textCream.opacity(0.5) : Theme.textPrimary.opacity(0.12),
                lineWidth: 0.8
            )
        )
    }
}

// MARK: - Animated progress bar (collective circles)

/// A rounded, animated fill bar used for collective circle progress and
/// the per-member share rows.
struct CircleProgressBar: View {
    /// 0...1.
    let fraction: Double
    var tint: Color = Theme.alertGreen
    var height: CGFloat = 12
    var track: Color = Theme.textPrimary.opacity(0.08)

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous).fill(track)
                Capsule(style: .continuous)
                    .fill(tint)
                    .frame(width: max(0, min(1, fraction)) * proxy.size.width)
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: fraction)
    }
}
