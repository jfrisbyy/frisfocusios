//
//  CircleClosingCard.swift
//  FrisFocus
//
//  REQ-389, VISION §15: when a time-boxed circle's window ends, the next
//  time a member opens the app a closing card shows each member's days
//  kept, side by side, in name order — no ranking, no winner — once.
//
//  `.circleClosingCard()` sits on the app root. It loads the person's
//  circles, picks the oldest closed window they haven't seen a card for,
//  and remembers each card it showed so it never repeats.
//

import SwiftUI

enum CircleClosingSeen {
    static let key = "circles.closingCardsSeen.v1"

    static func seen(_ defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: key) ?? [])
    }

    static func mark(_ id: UUID, _ defaults: UserDefaults = .standard) {
        var all = seen(defaults)
        all.insert(id.uuidString.lowercased())
        defaults.set(Array(all).sorted(), forKey: key)
    }

    /// The next closed window to mark, oldest first; nil when none is due.
    static func next(in circles: [SharedCircle], now: Date = Date(), defaults: UserDefaults = .standard) -> SharedCircle? {
        let done = seen(defaults)
        return circles
            .filter { $0.isClosed(now: now) && !done.contains($0.id.uuidString.lowercased()) }
            .sorted { ($0.endDate ?? .distantPast) < ($1.endDate ?? .distantPast) }
            .first
    }
}

struct CircleClosingCardModifier: ViewModifier {
    @Environment(AuthManager.self) private var auth
    @State private var service = CircleGraphService()
    @State private var showing: SharedCircle?

    func body(content: Content) -> some View {
        content
            .task(id: auth.user?.id) { await check() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                Task { await check() }
            }
            .sheet(item: $showing, onDismiss: {
                Task { await check() }
            }) { circle in
                CircleClosingCardView(circle: circle)
                    .onAppear { CircleClosingSeen.mark(circle.id) }
                    .presentationDetents([.medium, .large])
            }
    }

    private func check() async {
        guard showing == nil, let me = auth.user?.id else { return }
        await service.load(myUserId: me)
        showing = CircleClosingSeen.next(in: service.circles)
    }
}

extension View {
    func circleClosingCard() -> some View { modifier(CircleClosingCardModifier()) }
}

struct CircleClosingCardView: View {
    @Environment(\.dismiss) private var dismiss
    let circle: SharedCircle

    /// Name order, never by count.
    private var people: [RemoteProfile] {
        circle.visibleMembers.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("\(circle.name.uppercased()) · WINDOW CLOSED")
                .font(.sans(10, weight: .medium))
                .tracking(2)
                .foregroundStyle(Theme.textPrimary.opacity(0.55))
            Text("You kept this together")
                .font(.serif(24, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(people) { person in
                        let days = circle.daysKept(userId: person.id)
                        VStack(spacing: 8) {
                            RemoteCircleAvatar(profile: person, size: 44)
                            Text(person.displayName)
                                .font(.sans(13, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                                .oneLine()
                            Text("\(days) day\(days == 1 ? "" : "s") kept")
                                .font(.sans(12, weight: .regular))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .frame(width: 110)
                        .padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous).fill(Color.white.opacity(0.6)))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(person.displayName), \(days) day\(days == 1 ? "" : "s") kept")
                        .accessibilityIdentifier("closingCard.member")
                    }
                }
            }
            Text("It stays in Our story.")
                .font(.serifItalic(13, weight: .regular))
                .foregroundStyle(Theme.textPrimary.opacity(0.6))
            Button {
                dismiss()
            } label: {
                Text("Close")
                    .font(.sans(15, weight: .semibold))
                    .foregroundStyle(Theme.textCream)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                    .background(Capsule().fill(Theme.textPrimary))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("closingCard.close")
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.warmWheat)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("closingCard")
    }
}
