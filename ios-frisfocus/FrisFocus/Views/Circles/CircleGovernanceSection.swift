//
//  CircleGovernanceSection.swift
//  FrisFocus
//
//  The synced governance pieces of a circle room (VISION §15):
//   • a time-boxed circle whose window ended: a calm note, and for the
//     owner "Extend two weeks" / "Start again";
//   • owner/admin: "Members can propose tasks" and the ideas queue
//     (approve / not now);
//   • members, while proposals are on: "Suggest a task".
//  Every action writes to the server through CircleGraphService, so the
//  other members' devices show the same thing on refresh.
//

import SwiftUI

struct CircleGovernanceSection: View {
    let service: CircleGraphService
    let circleId: UUID
    let myUserId: String

    @State private var showSuggest = false
    @State private var suggestion = ""

    private var circle: SharedCircle? { service.circles.first { $0.id == circleId } }

    var body: some View {
        if let circle {
            VStack(alignment: .leading, spacing: 18) {
                if circle.isClosed() { closedCard(circle) }
                if circle.canManageTasks(myUserId) {
                    proposalsCard(circle)
                } else if circle.membersCanPropose, circle.kind.hasSharedList, !circle.isClosed() {
                    suggestButton
                }
            }
            .alert("Suggest a task", isPresented: $showSuggest) {
                TextField("e.g. Stretch for ten minutes", text: $suggestion)
                Button("Send") {
                    let title = suggestion
                    suggestion = ""
                    Task { await service.proposeTask(circleId: circleId, title: title, myUserId: myUserId) }
                }
                Button("Cancel", role: .cancel) { suggestion = "" }
            } message: {
                Text("The owner or an admin adds it to the shared list.")
            }
        }
    }

    // MARK: Closed window

    private func closedCard(_ circle: SharedCircle) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("This circle's window has closed")
                .font(.serif(17, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
            Text("Everything you did together stays in Our story.")
                .font(.sans(13, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
            if circle.ownerId == myUserId {
                HStack(spacing: 10) {
                    pill("Extend two weeks", id: "circleRoom.extend") {
                        Task { await service.extendWindow(circleId: circleId, days: 14, myUserId: myUserId) }
                    }
                    pill("Start again", id: "circleRoom.restart") {
                        Task { await service.restartWindow(circleId: circleId, myUserId: myUserId) }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous).fill(Color.white.opacity(0.6)))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("circleRoom.closed")
    }

    // MARK: Proposals (owner / admin)

    private func proposalsCard(_ circle: SharedCircle) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(
                get: { circle.membersCanPropose },
                set: { on in Task { await service.setMembersCanPropose(circleId: circleId, on, myUserId: myUserId) } }
            )) {
                Text("Members can propose tasks")
                    .font(.sans(14, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
            }
            .tint(circle.kind.tint)
            .accessibilityIdentifier("circleRoom.proposals")

            if !circle.taskRequests.isEmpty {
                Text("TASK IDEAS")
                    .font(.sans(10, weight: .medium))
                    .tracking(2)
                    .foregroundStyle(Theme.textPrimary.opacity(0.55))
                ForEach(circle.taskRequests) { request in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(request.title)
                                .font(.sans(14, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                            Text("from \(circle.profile(request.requesterId)?.displayName ?? "a member")")
                                .font(.sans(12, weight: .regular))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Button("Not now") {
                            Task { await service.rejectTaskRequest(request, myUserId: myUserId) }
                        }
                        .font(.sans(13, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityLabel("Not now: \(request.title)")
                        Button("Add") {
                            Task { await service.approveTaskRequest(request, myUserId: myUserId) }
                        }
                        .font(.sans(13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityLabel("Add \(request.title)")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous).fill(Color.white.opacity(0.6)))
    }

    private var suggestButton: some View {
        pill("Suggest a task", id: "circleRoom.suggest") { showSuggest = true }
    }

    private func pill(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.sans(13, weight: .semibold))
                .foregroundStyle(Theme.textCream)
                .padding(.horizontal, 16)
                .frame(minHeight: 38)
                .background(Capsule().fill(Theme.textPrimary))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}
