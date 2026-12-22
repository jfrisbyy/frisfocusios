//
//  FocusBlockListView.swift
//  FrisFocus
//
//  Picks which apps / categories to silence during a focus block. Wraps
//  Apple's official `FamilyActivityPicker` (the only way to choose real
//  apps — their tokens are opaque and can't be built by hand) behind the
//  app's warm paper aesthetic. Each Screen Time state gets plain-language
//  help and its one next step, and the first time the person goes to
//  choose apps a short explainer comes before Apple's prompt and picker.
//

import SwiftUI
import FamilyControls

struct FocusBlockListView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(FocusBlockingService.self) private var blocking

    @State private var showPicker = false
    @State private var showExplainer = false
    @State private var showAuthFailure = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    statusCard
                    nextStepButton
                    footnote
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .navigationTitle("Silence apps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.sans(13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
            }
            .onAppear { blocking.refreshAuthStatus() }
            .modifier(AppPickerPresenter(isPresented: $showPicker))
            .sheet(isPresented: $showExplainer) {
                ScreenTimeExplainer(
                    onContinue: {
                        blocking.acknowledgeExplainer()
                        showExplainer = false
                        // Apple's prompt waits until the sheet has gone.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { performNextStep() }
                    },
                    onNotNow: { showExplainer = false }
                )
                .presentationDetents([.medium, .large])
            }
            .alert("Screen Time approval failed", isPresented: $showAuthFailure) {
                authFailureActions
            } message: {
                Text(failureText)
            }
            #if DEBUG
            .focusHarnessProbe()
            #endif
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var statusCard: some View {
        @Bindable var b = blocking
        let guidance = blocking.guidance
        VStack(alignment: .leading, spacing: 12) {
            if blocking.authStatus == .approved {
                HStack {
                    Text("BLOCKING")
                        .font(.sans(10, weight: .semibold))
                        .tracking(1.8)
                        .foregroundStyle(Theme.textPrimary.opacity(0.5))
                    Spacer()
                    Toggle("", isOn: $b.isEnabled)
                        .labelsHidden()
                        .tint(Theme.alertGreen)
                }
                Divider().opacity(0.4)
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: blocking.hasSelection ? "hand.raised.fill" : "hand.raised")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(blocking.hasSelection ? Theme.alertGreen : Theme.textPrimary.opacity(0.4))
                VStack(alignment: .leading, spacing: 6) {
                    Text(guidance.headline)
                        .font(.serif(17, weight: .regular))
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityIdentifier("blockListHeadline")
                    Text(guidance.help)
                        .font(.serifItalic(14))
                        .foregroundStyle(Theme.textPrimary.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("blockListHelp")
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.warmWheat)
        )
    }

    @ViewBuilder
    private var nextStepButton: some View {
        if let title = blocking.guidance.actionTitle {
            Button(action: performNextStep) {
                Text(title)
                    .font(.sans(15, weight: .semibold))
                    .foregroundStyle(Theme.warmWheat)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Theme.textPrimary)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("blockListNextStep")
        }
    }

    @ViewBuilder
    private var footnote: some View {
        Text("Locking or sleeping your phone never costs a leaf. Only leaving FrisFocus does.")
            .font(.serifItalic(12))
            .foregroundStyle(Theme.textPrimary.opacity(0.5))
    }

    @ViewBuilder
    private var authFailureActions: some View {
        let failure: FocusBlockingService.AuthFailure? = blocking.lastFailure
        if failure?.canRetry ?? true {
            Button("Try Again") { performNextStep() }
        }
        if failure?.suggestsSettings ?? false {
            Button("Open Settings") { openSettings() }
        }
        Button("Not Now", role: .cancel) {}
    }

    private var failureText: String {
        guard let failure = blocking.lastFailure else {
            return "Apple refused the Screen Time request. Please try again."
        }
        return "\(failure.message)\n\nApple's error: \(failure.rawCode)"
    }

    // MARK: - Actions

    /// The explainer (first time), then Apple's prompt, then the picker.
    private func performNextStep() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task {
            switch await blocking.beginChoosingApps() {
            case .showExplainer: showExplainer = true
            case .showPicker: showPicker = true
            case .showFailure: showAuthFailure = true
            case .openSettings: openSettings()
            case .nothing: break
            }
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

/// Apple's picker, or the UI-test stand-in when the harness drives Screen Time.
private struct AppPickerPresenter: ViewModifier {
    @Environment(FocusBlockingService.self) private var blocking
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        #if DEBUG
        if blocking.backend is HarnessScreenTime {
            content.sheet(isPresented: $isPresented) { HarnessAppPicker() }
        } else {
            live(content)
        }
        #else
        live(content)
        #endif
    }

    private func live(_ content: Content) -> some View {
        @Bindable var b = blocking
        return content.familyActivityPicker(isPresented: $isPresented, selection: $b.selection)
    }
}

/// The first-run explainer: what happens next, before Apple asks.
struct ScreenTimeExplainer: View {
    let onContinue: () -> Void
    let onNotNow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Before Apple asks")
                .font(.serif(24, weight: .regular))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityIdentifier("screenTimeExplainer")
            point("hand.raised", "Apple will ask if FrisFocus may use Screen Time. That's what lets a focus block silence apps.")
            point("eye.slash", "You pick the apps in Apple's own list. FrisFocus never sees which ones you chose.")
            point("leaf", "The silence lifts the moment your focus block ends, however it ends.")
            Spacer(minLength: 0)
            Button(action: onContinue) {
                Text("Continue")
                    .font(.sans(15, weight: .semibold))
                    .foregroundStyle(Theme.warmWheat)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Theme.textPrimary)
                    )
            }
            .buttonStyle(.plain)
            Button("Not now", action: onNotNow)
                .font(.sans(13))
                .foregroundStyle(Theme.textPrimary.opacity(0.6))
                .frame(maxWidth: .infinity)
        }
        .padding(24)
        .background(Theme.warmWheat.opacity(0.4).ignoresSafeArea())
        #if DEBUG
        .focusHarnessProbe()
        #endif
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.alertGreen)
                .frame(width: 22)
            Text(text)
                .font(.serifItalic(15))
                .foregroundStyle(Theme.textPrimary.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
