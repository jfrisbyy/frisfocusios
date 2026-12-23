//
//  CreateSharedCircleView.swift
//  FrisFocus
//
//  The real "start a circle" flow for the account hub. Name it, choose
//  how it works (parallel = everyone runs the same daily list,
//  collective = everyone adds to one number), pick the real friends in
//  it, define the shared list or the shared target, set the window —
//  then it's created in Supabase via `CircleGraphService` and the list
//  refreshes. Calm moonlit hero to match the app's night-sky surfaces.
//

import SwiftUI
import UIKit

struct CreateSharedCircleView: View {
    @Environment(\.dismiss) private var dismiss

    let service: CircleGraphService
    let friends: [RemoteProfile]
    let myUserId: String
    /// Called with the new circle's id once it exists (the presenter
    /// opens its room).
    var onCreated: ((UUID) -> Void)? = nil

    /// One editable shared-task row. A stable id keeps TextField
    /// identity steady across add/remove (never index-based).
    private struct TaskDraft: Identifiable, Equatable {
        let id = UUID()
        var text: String
    }

    @State private var name: String = ""
    @State private var kind: CircleKind = .parallel
    @State private var selectedFriendIds: Set<String> = []
    @State private var tasks: [TaskDraft] = [TaskDraft(text: ""), TaskDraft(text: "")]
    @State private var targetText: String = ""
    @State private var unitText: String = ""
    @State private var timeframe: TimeframeChoice = .thirtyDays
    @State private var isCreating = false

    // Visibility — private (invite only) is the default; public circles
    // land in the Discover directory with an owner-chosen join rule.
    @State private var isPublic: Bool = false
    @State private var requiresApproval: Bool = false
    @State private var descriptionText: String = ""

    enum TimeframeChoice: Hashable, CaseIterable, Identifiable {
        case ongoing, twoWeeks, thirtyDays, sixtyDays
        var id: Self { self }
        var label: String {
            switch self {
            case .ongoing: return "Ongoing"
            case .twoWeeks: return "2 weeks"
            case .thirtyDays: return "30 days"
            case .sixtyDays: return "60 days"
            }
        }
        var days: Int? {
            switch self {
            case .ongoing: return nil
            case .twoWeeks: return 14
            case .thirtyDays: return 30
            case .sixtyDays: return 60
            }
        }
    }

    // MARK: - Derived

    private var cleanedTasks: [String] {
        tasks
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var targetValue: Double? {
        Double(targetText.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private var canCreate: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              // A public circle can start with just the owner — members
              // arrive through Discover. Private circles need invitees.
              (!selectedFriendIds.isEmpty || isPublic) else { return false }
        switch kind {
        case .witness:
            return true
        case .parallel:
            return !cleanedTasks.isEmpty
        case .collective:
            return (targetValue ?? 0) > 0
                && !unitText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .hybrid:
            return !cleanedTasks.isEmpty
                && (targetValue ?? 0) > 0
                && !unitText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                hero

                VStack(alignment: .leading, spacing: 22) {
                    nameSection
                    typeSection
                    withSection
                    if kind.hasSharedList {
                        tasksSection
                    }
                    if kind.hasSharedNumber {
                        targetSection
                    }
                    durationSection
                    visibilitySection
                    createSection
                }
                .padding(.horizontal, Theme.pageHorizontalPadding)
                .padding(.top, 22)
                .padding(.bottom, 36)
            }
        }
        .background(Theme.warmWheat)
        .ignoresSafeArea(edges: .top)
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Hero

    @ViewBuilder
    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [Color(hex: 0x1A1830), Color(hex: 0x2A2438), Color(hex: 0x5A4868)],
                startPoint: .top,
                endPoint: .bottom
            )

            HStack {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    dismiss()
                } label: {
                    Text("Cancel")
                        .font(.sans(15, weight: .regular))
                        .foregroundStyle(Theme.textCream)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
            }
            .padding(.top, 56)
            .padding(.horizontal, Theme.pageHorizontalPadding)
            .frame(maxHeight: .infinity, alignment: .top)

            VStack(alignment: .leading, spacing: 6) {
                Text("START A CIRCLE")
                    .font(.sans(10, weight: .medium))
                    .tracking(2)
                    .foregroundStyle(Theme.textCream.opacity(0.75))
                Text("A goal, shared")
                    .font(.serif(26, weight: .medium))
                    .foregroundStyle(Theme.textCream)
            }
            .padding(.horizontal, Theme.pageHorizontalPadding)
            .padding(.bottom, 18)
        }
        .frame(height: 190)
        .clipped()
    }

    // MARK: - Name

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionEyebrow("NAME IT")
            TextField("e.g. Run a 5K", text: $name)
                .accessibilityIdentifier("createCircle.name")
                .font(.sans(15, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .tint(Theme.textPrimary)
                .padding(.vertical, 14)
                .padding(.horizontal, 14)
                .background(fieldBackground)
        }
    }

    // MARK: - Type

    private var typeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionEyebrow("HOW IT WORKS")
            VStack(spacing: 8) {
                typeRow(
                    .parallel,
                    title: "Everyone runs the same list",
                    blurb: "A shared checklist — each person works their own copy each day."
                )
                typeRow(
                    .collective,
                    title: "Everyone adds to one number",
                    blurb: "One shared target you build toward together — miles, plunges, pages."
                )
                typeRow(
                    .hybrid,
                    title: "Both — a list and a number",
                    blurb: "A shared checklist and one shared target, side by side."
                )
                typeRow(
                    .witness,
                    title: "Just be present together",
                    blurb: "No shared goal — everyone keeps their own. A calm room you're in together. Add a goal anytime."
                )
            }
        }
    }

    private func typeRow(_ value: CircleKind, title: String, blurb: String) -> some View {
        let isSelected = kind == value
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeInOut(duration: 0.18)) { kind = value }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .strokeBorder(
                            isSelected ? value.tint : Theme.textPrimary.opacity(0.3),
                            lineWidth: isSelected ? 6 : 1.6
                        )
                        .frame(width: 22, height: 22)
                }
                .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.sans(15, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                    Text(blurb)
                        .font(.sans(12, weight: .regular))
                        .foregroundStyle(Theme.textPrimary.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .fill(Color.white.opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? value.tint.opacity(0.55) : Theme.textPrimary.opacity(0.08),
                        lineWidth: isSelected ? 1.4 : 0.5
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("createCircle.kind.\(value.rawValue)")
    }

    // MARK: - Members

    private var withSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionEyebrow(selectedFriendIds.isEmpty ? "INVITE" : "INVITE · \(selectedFriendIds.count) PICKED")
            if friends.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("No friends yet — add someone right here, and invite them once they accept.")
                        .font(.serifItalic(14, weight: .regular))
                        .foregroundStyle(Theme.textPrimary.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                    PeopleSuggestionsCard(palette: .parchment, maxCount: 3)
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(friends) { friend in
                        friendRow(friend)
                    }
                }
            }
        }
    }

    private func friendRow(_ friend: RemoteProfile) -> some View {
        let isSelected = selectedFriendIds.contains(friend.id)
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if isSelected { selectedFriendIds.remove(friend.id) }
            else { selectedFriendIds.insert(friend.id) }
        } label: {
            HStack(spacing: 12) {
                RemoteCircleAvatar(profile: friend, size: 34)
                Text(friend.displayName)
                    .font(.sans(15, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer()
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isSelected ? kind.tint : Color.clear)
                        .frame(width: 22, height: 22)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(isSelected ? Color.clear : Theme.textPrimary.opacity(0.25), lineWidth: 1.4)
                        )
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.sans(11, weight: .bold))
                            .foregroundStyle(Theme.textCream)
                    }
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .fill(Color.white.opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? kind.tint.opacity(0.55) : Theme.textPrimary.opacity(0.08),
                        lineWidth: isSelected ? 1.4 : 0.5
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Invite \(friend.displayName)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Parallel tasks

    private var tasksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionEyebrow("THE SHARED LIST")
            VStack(spacing: 8) {
                ForEach($tasks) { $task in
                    taskRow($task)
                }
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    tasks.append(TaskDraft(text: ""))
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus").font(.sans(12, weight: .semibold))
                        Text("Add a shared task").font(.sans(13, weight: .regular))
                    }
                    .foregroundStyle(Theme.textPrimary.opacity(0.6))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                            .strokeBorder(
                                Theme.textPrimary.opacity(0.22),
                                style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                            )
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func taskRow(_ task: Binding<TaskDraft>) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(kind.tint.opacity(0.7))
                .frame(width: 8, height: 8)
            TextField("e.g. Run a mile", text: task.text)
                .accessibilityIdentifier("createCircle.task")
                .font(.sans(14, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .tint(Theme.textPrimary)
            if tasks.count > 1 {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    tasks.removeAll { $0.id == task.wrappedValue.id }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.sans(16, weight: .regular))
                        .foregroundStyle(Theme.textPrimary.opacity(0.3))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove task")
            }
        }
        .padding(.vertical, 13)
        .padding(.horizontal, 14)
        .background(fieldBackground)
    }

    // MARK: - Collective target

    private var targetSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionEyebrow("THE TARGET")
            HStack(spacing: 10) {
                TextField("1000", text: $targetText)
                    .accessibilityIdentifier("createCircle.target")
                    .font(.sans(15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .tint(Theme.textPrimary)
                    .keyboardType(.numberPad)
                    .frame(width: 96)
                    .padding(.vertical, 14)
                    .padding(.horizontal, 14)
                    .background(fieldBackground)

                TextField("miles, plunges, pages…", text: $unitText)
                    .accessibilityIdentifier("createCircle.unit")
                    .font(.sans(15, weight: .regular))
                    .foregroundStyle(Theme.textPrimary)
                    .tint(Theme.textPrimary)
                    .padding(.vertical, 14)
                    .padding(.horizontal, 14)
                    .background(fieldBackground)
            }
            Text("Everyone's contributions add up toward this number.")
                .font(.sans(12, weight: .regular))
                .foregroundStyle(Theme.textPrimary.opacity(0.5))
        }
    }

    // MARK: - Duration

    private var durationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionEyebrow("FOR HOW LONG")
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    durationChip(.ongoing)
                    durationChip(.twoWeeks)
                }
                HStack(spacing: 10) {
                    durationChip(.thirtyDays)
                    durationChip(.sixtyDays)
                }
            }
        }
    }

    private func durationChip(_ choice: TimeframeChoice) -> some View {
        let isSelected = timeframe == choice
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeInOut(duration: 0.18)) { timeframe = choice }
        } label: {
            Text(choice.label)
                .font(.sans(13, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Theme.textCream : Theme.textPrimary.opacity(0.75))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? Theme.textPrimary : Theme.textPrimary.opacity(0.06))
                )
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Visibility

    private var visibilitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionEyebrow("WHO CAN FIND IT")
            VStack(spacing: 8) {
                visibilityRow(
                    isPublicChoice: false,
                    icon: "lock.fill",
                    title: "Private",
                    blurb: "Invite only — the circle never appears in Discover."
                )
                visibilityRow(
                    isPublicChoice: true,
                    icon: "globe",
                    title: "Public",
                    blurb: "Anyone can find it in Discover and join."
                )
            }

            if isPublic {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        joinRuleChip(approval: false, label: "Open — anyone joins")
                        joinRuleChip(approval: true, label: "Approval — ask first")
                    }

                    TextField("A line about the circle (shown in Discover)", text: $descriptionText, axis: .vertical)
                        .font(.sans(14, weight: .regular))
                        .foregroundStyle(Theme.textPrimary)
                        .tint(Theme.textPrimary)
                        .lineLimit(2...4)
                        .padding(.vertical, 13)
                        .padding(.horizontal, 14)
                        .background(fieldBackground)
                }
                .motionTransition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isPublic)
    }

    private func visibilityRow(isPublicChoice: Bool, icon: String, title: String, blurb: String) -> some View {
        let isSelected = isPublic == isPublicChoice
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeInOut(duration: 0.18)) { isPublic = isPublicChoice }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .strokeBorder(
                            isSelected ? Theme.sunShadow : Theme.textPrimary.opacity(0.3),
                            lineWidth: isSelected ? 6 : 1.6
                        )
                        .frame(width: 22, height: 22)
                }
                .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: icon)
                            .font(.sans(11, weight: .semibold))
                            .foregroundStyle(isSelected ? Theme.sunShadow : Theme.textPrimary.opacity(0.45))
                        Text(title)
                            .font(.sans(15, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Text(blurb)
                        .font(.sans(12, weight: .regular))
                        .foregroundStyle(Theme.textPrimary.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .fill(Color.white.opacity(0.65))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? Theme.sunShadow.opacity(0.5) : Theme.textPrimary.opacity(0.08),
                        lineWidth: isSelected ? 1.4 : 0.5
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func joinRuleChip(approval: Bool, label: String) -> some View {
        let isSelected = requiresApproval == approval
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeInOut(duration: 0.18)) { requiresApproval = approval }
        } label: {
            Text(label)
                .font(.sans(12.5, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Theme.textCream : Theme.textPrimary.opacity(0.75))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? Theme.textPrimary : Theme.textPrimary.opacity(0.06))
                )
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Create

    private var createSection: some View {
        VStack(spacing: 10) {
            Button {
                Task { await create() }
            } label: {
                Group {
                    if isCreating {
                        ProgressView().tint(Theme.textCream)
                    } else {
                        Text("Create the circle")
                            .font(.sans(15, weight: .semibold))
                            .foregroundStyle(Theme.textCream)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                        .fill(canCreate ? Theme.textPrimary : Theme.textPrimary.opacity(0.35))
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canCreate || isCreating)
            .accessibilityLabel("Create the circle")
            .accessibilityIdentifier("createCircle.create")

            Text(isPublic
                 ? "You're the owner. The circle will appear in Discover — friends you pick still get a direct invite."
                 : "You're the owner. The friends you pick get an invite to join — you can invite more anytime.")
                .font(.serifItalic(13, weight: .regular))
                .foregroundStyle(Theme.textPrimary.opacity(0.6))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Shared chrome

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
            .fill(Color.white.opacity(0.75))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .strokeBorder(Theme.textPrimary.opacity(0.1), lineWidth: 0.5)
            )
    }

    private func sectionEyebrow(_ text: String) -> some View {
        Text(text)
            .font(.sans(10, weight: .medium))
            .tracking(2)
            .foregroundStyle(Theme.textPrimary.opacity(0.55))
    }

    private func create() async {
        guard canCreate, !isCreating else { return }
        isCreating = true
        defer { isCreating = false }

        let endDate: Date?
        if let days = timeframe.days {
            endDate = Calendar.current.date(byAdding: .day, value: days, to: Date())
        } else {
            endDate = nil
        }

        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let ok = await service.createCircle(
            name: name,
            kind: kind,
            isOngoing: timeframe.days == nil,
            endDate: endDate,
            taskTitles: kind.hasSharedList ? cleanedTasks : [],
            collectiveUnit: kind.hasSharedNumber ? unitText : nil,
            collectiveTarget: kind.hasSharedNumber ? targetValue : nil,
            memberIds: Array(selectedFriendIds),
            myUserId: myUserId,
            visibility: isPublic ? "public" : "private",
            joinRule: (isPublic && requiresApproval) ? "approval" : "open",
            description: isPublic ? descriptionText : nil
        )
        if ok {
            let created = service.lastCreatedCircleId
            dismiss()
            if let created { onCreated?(created) }
        }
    }
}
