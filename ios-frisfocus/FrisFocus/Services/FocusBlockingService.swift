//
//  FocusBlockingService.swift
//  FrisFocus
//
//  Real iPhone app-blocking for focus sessions, built on Apple's Screen
//  Time stack (FamilyControls + ManagedSettings). While a focus block —
//  solo or grove — is running, the apps/categories the user hand-picked
//  through Apple's official picker are shielded: opening one shows the
//  system block screen instead. When the block ends (timer, early quit,
//  or unexpected teardown) the shield is always lifted.
//
//  Apple gates real blocking behind the Family Controls entitlement, so
//  OS-level shielding only takes effect on a real device with the
//  approved entitlement. In the simulator the same flow runs but Apple
//  can't actually shield other apps — the UI labels that honestly.
//
//  Every call into Apple goes through `ScreenTimeControlling`, so what
//  the app decides for each authorization state (and that the shield
//  always comes off) is tested without Apple's authorization.
//

import Foundation
import SwiftUI
import FamilyControls
import ManagedSettings

/// The one place the app touches Apple's Screen Time stack. Everything
/// the app decides lives in `FocusBlockingService`; this seam only asks
/// the OS. Production uses `LiveScreenTime`.
@MainActor
protocol ScreenTimeControlling: AnyObject {
    /// What the system says right now.
    var authorizationStatus: FocusBlockingService.AuthStatus { get }
    /// Ask Apple for individual Screen Time access. Throws Apple's error.
    func requestAuthorization() async throws
    /// How many apps / categories / sites a selection holds.
    func itemCount(in selection: FamilyActivitySelection) -> Int
    /// Shield everything in the selection.
    func applyShield(_ selection: FamilyActivitySelection)
    /// Lift every shield this app ever set.
    func clearShield()
}

/// The real Screen Time stack (FamilyControls + ManagedSettings).
@MainActor
final class LiveScreenTime: ScreenTimeControlling {
    /// A private named store so our shield never collides with another
    /// app's Screen Time configuration.
    private let managedStore = ManagedSettingsStore(named: .init("frisfocusFocus"))

    var authorizationStatus: FocusBlockingService.AuthStatus {
        #if targetEnvironment(simulator)
        // Apple never shows the Screen Time prompt in the simulator.
        return .unavailable
        #else
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: return .approved
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
        #endif
    }

    func requestAuthorization() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
    }

    func itemCount(in selection: FamilyActivitySelection) -> Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    func applyShield(_ selection: FamilyActivitySelection) {
        managedStore.shield.applications = selection.applicationTokens.isEmpty
            ? nil : selection.applicationTokens
        managedStore.shield.applicationCategories = selection.categoryTokens.isEmpty
            ? nil : .specific(selection.categoryTokens)
        managedStore.shield.webDomains = selection.webDomainTokens.isEmpty
            ? nil : selection.webDomainTokens
    }

    func clearShield() {
        managedStore.shield.applications = nil
        managedStore.shield.applicationCategories = nil
        managedStore.shield.webDomains = nil
        managedStore.clearAllSettings()
    }
}

/// App-wide service that owns the focus blocklist + applies/removes the
/// OS shield around a focus session. Injected via the environment.
@Observable
@MainActor
final class FocusBlockingService {
    static let shared: FocusBlockingService = {
        #if DEBUG
        if let harness = HarnessScreenTime.installedForUITest() {
            return FocusBlockingService(backend: harness)
        }
        #endif
        return FocusBlockingService(backend: LiveScreenTime())
    }()

    /// Where authorization currently stands. Drives the explainer /
    /// permission prompt and whether real shielding can take effect.
    enum AuthStatus: String, Equatable {
        /// Never asked.
        case notDetermined
        /// Approved — real shielding works on device.
        case approved
        /// User declined Screen Time access.
        case denied
        /// Family Controls can't run here (e.g. the simulator). The
        /// product flow still works; real shielding takes effect on
        /// a physical iPhone.
        case unavailable
    }

    /// Why the last authorization request failed — in plain words plus
    /// Apple's raw error code, so the true cause is always visible
    /// instead of the app silently giving up.
    struct AuthFailure: Equatable {
        /// Plain-language explanation shown to the user.
        let message: String
        /// Apple's raw error code, for the small diagnostic line.
        let rawCode: String
        /// Whether retrying in-app can plausibly succeed.
        let canRetry: Bool
        /// Whether the fix lives in the Settings app (iCloud / Screen Time).
        let suggestsSettings: Bool
    }

    /// What the block list says for the current authorization state, and
    /// the one thing the person can do next.
    struct Guidance: Equatable {
        enum NextStep: Equatable {
            /// Ask Apple for Screen Time access (after the explainer).
            case askApple
            /// Open Apple's picker.
            case chooseApps
            /// The switch lives in Settings › Screen Time.
            case openSettings
            /// Nothing to do on this device; focus still works.
            case none
        }
        let headline: String
        let help: String
        let nextStep: NextStep
        /// The button for the next step; nil when there is none.
        let actionTitle: String?
    }

    /// What tapping "choose apps" leads to.
    enum ChooseOutcome: Equatable {
        /// First time: the explainer comes before Apple's prompt.
        case showExplainer
        /// Approval held: open Apple's picker.
        case showPicker
        /// Apple refused; `lastFailure` says why.
        case showFailure
        /// Denied earlier: the fix is in Settings.
        case openSettings
        /// Nothing can happen on this device.
        case nothing
    }

    private(set) var authStatus: AuthStatus = .notDetermined
    /// Set whenever the most recent authorization request failed on a
    /// real device. Cleared on the next attempt or success.
    private(set) var lastFailure: AuthFailure?
    /// True while a shield is actively applied to the chosen apps.
    private(set) var isShielding = false
    /// How many distinct things are currently in the blocklist.
    private(set) var blockedItemCount: Int = 0
    /// Whether the user wants blocking on for their sessions. Persisted.
    var isEnabled: Bool = true {
        didSet { defaults.set(isEnabled, forKey: enabledKey) }
    }
    /// Whether the first-run Screen Time explainer has been shown.
    private(set) var hasSeenExplainer: Bool = false

    @ObservationIgnored let backend: ScreenTimeControlling
    @ObservationIgnored private let defaults: UserDefaults
    private let selectionKey = "focusBlock.selection.v1"
    private let enabledKey = "focusBlock.enabled.v1"
    static let explainerKey = "focusBlock.explainerSeen.v1"

    /// The user's chosen apps / categories / web domains to silence.
    /// Codable, persisted between launches.
    var selection = FamilyActivitySelection() {
        didSet {
            saveSelection()
            refreshSelectionCount()
        }
    }

    init(backend: ScreenTimeControlling, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.defaults = defaults
        isEnabled = defaults.object(forKey: enabledKey) as? Bool ?? true
        hasSeenExplainer = defaults.bool(forKey: Self.explainerKey)
        loadSelection()
        refreshSelectionCount()
        refreshAuthStatus()
    }

    // MARK: - Selection summary

    /// Re-read how many things the selection holds.
    func refreshSelectionCount() {
        blockedItemCount = backend.itemCount(in: selection)
    }

    var hasSelection: Bool { blockedItemCount > 0 }

    /// Whether real OS-level shielding can actually take effect here.
    var canBlockForReal: Bool { authStatus == .approved }

    /// Short line for the focus setup / running screens.
    var summaryLine: String {
        guard isEnabled, hasSelection else { return "No apps silenced" }
        let n = blockedItemCount
        return "\(n) \(n == 1 ? "thing" : "things") silenced"
    }

    /// True when the user has apps to silence but hasn't yet granted the
    /// Screen Time approval needed to actually block them.
    var needsPermission: Bool {
        isEnabled && hasSelection && authStatus == .notDetermined
    }

    /// Plain-language help and the right next step for each state.
    var guidance: Guidance {
        switch authStatus {
        case .notDetermined:
            return Guidance(
                headline: "Screen Time needs a yes first",
                help: "To silence apps during a focus block, FrisFocus asks Apple once for Screen Time access. Then you pick the apps in Apple's own list. FrisFocus never sees which apps you choose.",
                nextStep: .askApple,
                actionTitle: "Allow app blocking"
            )
        case .approved:
            return Guidance(
                headline: hasSelection ? summaryLine : "Ready to silence apps",
                help: "Pick the apps that pull you away. While a focus block runs, opening one shows a quiet block screen instead.",
                nextStep: .chooseApps,
                actionTitle: hasSelection ? "Edit silenced apps" : "Choose apps to silence"
            )
        case .denied:
            return Guidance(
                headline: "Screen Time access is off",
                help: "FrisFocus was told no earlier, so it can't silence apps. You can turn it on in Settings › Screen Time, then come back here.",
                nextStep: .openSettings,
                actionTitle: "Open Settings"
            )
        case .unavailable:
            return Guidance(
                headline: "App blocking runs on your iPhone",
                help: "This device can't use Screen Time, so other apps stay as they are. Your focus block still works the same way.",
                nextStep: .none,
                actionTitle: nil
            )
        }
    }

    /// Ensure we hold Screen Time approval before a session begins —
    /// asks once if it's never been requested. Safe to call anytime;
    /// no-op when already approved, denied, or unavailable.
    func ensureAuthorizedForSessionStart() async {
        guard isEnabled, hasSelection else { return }
        if authStatus == .notDetermined {
            await requestAuthorization()
        }
    }

    // MARK: - Choosing apps

    /// The person tapped the next-step button on the block list. The
    /// first time, the explainer comes before Apple's prompt and picker.
    func beginChoosingApps() async -> ChooseOutcome {
        refreshAuthStatus()
        switch authStatus {
        case .unavailable:
            return .nothing
        case .denied:
            return .openSettings
        case .notDetermined, .approved:
            if !hasSeenExplainer { return .showExplainer }
            if authStatus == .approved { return .showPicker }
            let granted = await requestAuthorization()
            if granted { return .showPicker }
            if lastFailure != nil { return .showFailure }
            return authStatus == .denied ? .openSettings : .nothing
        }
    }

    /// The person read the explainer and chose to go on.
    func acknowledgeExplainer() {
        hasSeenExplainer = true
        defaults.set(true, forKey: Self.explainerKey)
    }

    // MARK: - Authorization

    func refreshAuthStatus() {
        authStatus = backend.authorizationStatus
    }

    /// Asks for Screen Time access. Safe to call repeatedly: on a real
    /// iPhone a failure never permanently disables blocking; it records
    /// a plain-language `lastFailure` and stays retryable.
    /// - Returns: `true` when approval is held after the request.
    @discardableResult
    func requestAuthorization() async -> Bool {
        refreshAuthStatus()
        guard authStatus != .unavailable else { return false }
        lastFailure = nil
        do {
            try await backend.requestAuthorization()
            refreshAuthStatus()
            return authStatus == .approved
        } catch {
            Log.focusBlocking.error("authorization failed: \(error)")
            lastFailure = Self.classify(error)
            // Re-read the system status (it may now be .denied); the
            // user can always try again.
            refreshAuthStatus()
            return false
        }
    }

    /// Translates Apple's Family Controls errors into plain words that
    /// the user can act on, keeping the raw code visible for diagnosis.
    private static func classify(_ error: Error) -> AuthFailure {
        if let fcError = error as? FamilyControlsError {
            switch fcError {
            case .invalidAccountType:
                return AuthFailure(
                    message: "This iPhone isn't signed into iCloud (or the signed-in account can't use Screen Time). Sign into iCloud in Settings, then try again.",
                    rawCode: "invalidAccountType",
                    canRetry: true,
                    suggestsSettings: true
                )
            case .authorizationCanceled:
                return AuthFailure(
                    message: "The approval was dismissed before it finished. Tap Try Again and choose Allow when Apple asks.",
                    rawCode: "authorizationCanceled",
                    canRetry: true,
                    suggestsSettings: false
                )
            case .authenticationMethodUnavailable:
                return AuthFailure(
                    message: "This iPhone has no passcode set. Apple requires a device passcode (or Face ID) before Screen Time access can be granted — set one in Settings, then try again.",
                    rawCode: "authenticationMethodUnavailable",
                    canRetry: true,
                    suggestsSettings: true
                )
            case .networkError:
                return AuthFailure(
                    message: "Apple couldn't be reached to confirm Screen Time access. Check your connection and try again.",
                    rawCode: "networkError",
                    canRetry: true,
                    suggestsSettings: false
                )
            case .restricted:
                return AuthFailure(
                    message: "Screen Time restrictions on this iPhone prevent FrisFocus from blocking apps. Check Settings › Screen Time.",
                    rawCode: "restricted",
                    canRetry: false,
                    suggestsSettings: true
                )
            case .authorizationConflict:
                return AuthFailure(
                    message: "Another app or profile already controls Screen Time on this iPhone, so FrisFocus can't take it over.",
                    rawCode: "authorizationConflict",
                    canRetry: false,
                    suggestsSettings: true
                )
            case .invalidArgument, .unavailable:
                return AuthFailure(
                    message: "This build of FrisFocus doesn't carry Apple's Family Controls approval in its signing, so iOS refuses the request. That's a one-time approval on the developer account — not a bug in the app.",
                    rawCode: String(describing: fcError),
                    canRetry: true,
                    suggestsSettings: false
                )
            @unknown default:
                break
            }
        }
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && ns.code == 4099 {
            // XPC connection to Apple's Family Controls agent was refused —
            // the installed build's signature lacks the Family Controls
            // entitlement. Fixed by signing with a profile that carries it
            // and reinstalling; no in-app retry can succeed on this build.
            return AuthFailure(
                message: "This installed build was signed without Family Controls, so iOS refuses the request before Apple can even ask you. Install the latest build of FrisFocus (the signing has been fixed), then try again.",
                rawCode: "\(ns.domain) \(ns.code)",
                canRetry: false,
                suggestsSettings: false
            )
        }
        return AuthFailure(
            message: "Apple refused the Screen Time request. If this keeps happening, the installed build may be missing Apple's Family Controls signing approval.",
            rawCode: "\(ns.domain) \(ns.code)",
            canRetry: true,
            suggestsSettings: false
        )
    }

    // MARK: - Shielding

    /// Apply the shield for the duration of a focus block. No-op when
    /// disabled, empty, or unauthorized (the running screen still shows
    /// the silenced-apps summary).
    func beginShielding() {
        guard isEnabled, hasSelection else { return }
        refreshAuthStatus()
        guard canBlockForReal else { return }
        backend.applyShield(selection)
        isShielding = true
    }

    /// Always-safe teardown — lifts every shield this app set. Called on
    /// session end, early quit, and as a guard on app launch so nothing
    /// is ever left locked by accident.
    func endShielding() {
        backend.clearShield()
        isShielding = false
    }

    /// Launch / new-day safety net: if no focus block is running, no
    /// shield may remain (a kill mid-block leaves Apple's shield up, and
    /// the in-memory session does not survive the kill).
    func liftLeftoverShield(for store: Store) {
        if store.activeFocusSession == nil && store.activeSharedFocusBlock == nil {
            endShielding()
        }
    }

    // MARK: - Persistence

    private func loadSelection() {
        guard let data = defaults.data(forKey: selectionKey) else { return }
        if let decoded = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) {
            selection = decoded
        }
    }

    private func saveSelection() {
        if let data = try? JSONEncoder().encode(selection) {
            defaults.set(data, forKey: selectionKey)
        }
    }
}
