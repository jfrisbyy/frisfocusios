//
//  ContentView.swift
//  FrisFocus
//
//  Root container. Reads the Store from environment, kicks off the
//  day-rollover housekeeping on appear and whenever the scene returns
//  to `.active` (so a user who left the app open overnight rolls over
//  cleanly when they tap back in).
//
//  Presents the ONE onboarding cover (FirstRunIntroView) whenever the
//  flow needs to run: a brand-new install, resumed post-commit beats,
//  or the forever fork-landing for any authenticated person with no
//  season. The real home is unreachable without a session + a season.
//
//  No OS permission dialogs at startup — notifications are offered via
//  a soft prime card only after something deliverable actually arrives.
//

import Combine
import SwiftUI

/// An invite link's target, wrapped so it can drive a `.sheet(item:)`.
private struct InviteTarget: Identifiable {
    let id: String
}

struct ContentView: View {
    @Environment(Store.self) private var store
    @Environment(AuthManager.self) private var auth
    @Environment(ProfileStore.self) private var profileStore
    @Environment(ModerationService.self) private var moderation
    @Environment(NotificationManager.self) private var notifications
    @Environment(CadenceLinkService.self) private var cadence
    @Environment(MessageGraphService.self) private var messageGraph
    @Environment(GoldenHourService.self) private var goldenHour
    @Environment(SocialSyncService.self) private var socialSync
    @Environment(FriendGraphService.self) private var friendGraph
    @Environment(NotesSyncService.self) private var notesSync
    @Environment(SeasonSyncService.self) private var seasonSync
    @Environment(ProofLibrarySyncService.self) private var proofLibrarySync
    @Environment(WalkthroughManager.self) private var walkthrough
    @Environment(\.scenePhase) private var scenePhase

    @State private var pendingInvite: InviteTarget?
    @State private var showProfileSheet: Bool = false
    /// The finished pact whose closing is on screen, if any.
    @State private var closingPact: Pact?
    /// Runs the day rollover the moment the local day changes while open.
    @State private var dayWatcher = DayRolloverWatcher()
    @State private var presentedClosingPactID: UUID?
    @State private var showSeasonSetupFromComplete: Bool = false
    @State private var showExitDemoDialog: Bool = false
    /// The cloud restore gets a bounded wait (8 s, as after a sign-in).
    /// Offline it can't finish for a minute or more, and the fork, whose
    /// quick path needs no network at all, must not wait on it.
    @State private var restoreWaitElapsed: Bool = false

    /// True when a signed-in account has finished (or exhausted) its
    /// cloud restore and still has no season — the fork is the landing,
    /// forever, for this state.
    private var forkLandingActive: Bool {
        auth.user != nil
            && store.appMode == .clean
            && store.needsSeasonSetup
            && ((seasonSync.hasAttemptedRestore && !seasonSync.isRestoring) || restoreWaitElapsed)
    }

    /// True while the onboarding flow should cover the home. The setter
    /// is a no-op — the cover only dismisses when the underlying state
    /// resolves (a season exists, or the seam beats complete).
    private var introBinding: Binding<Bool> {
        Binding(
            get: { store.needsFirstRunIntro || store.accountSeamActive || forkLandingActive },
            set: { _ in }
        )
    }

    /// The account's season is still coming down from the cloud: nothing
    /// is on the phone yet, or the person built something while it was
    /// out (a slow restore). Shown until the restore resolves.
    private var showsCloudRestoreBanner: Bool {
        auth.user != nil
            && seasonSync.isRestoring
            && store.appMode != .demo
            && (store.currentSeason.name.isEmpty || seasonSync.restoringUnderLocalWork)
    }

    /// The honest moment for the notification offer: signed in, on the
    /// live home, OS dialog never shown, offer never declined, and
    /// something push-worthy has actually arrived.
    private var shouldOfferNotificationPrime: Bool {
        notifications.shouldOfferPrime(
            onLiveHome: onLiveHome,
            hasDeliverable: NotificationManager.hasDeliverable(store: store, incomingRequests: friendGraph.incoming.count)
        )
    }

    /// Signed in, past onboarding, on a real season's home.
    private var onLiveHome: Bool {
        auth.user != nil
            && store.appMode == .clean
            && !store.needsFirstRunIntro
            && !store.accountSeamActive
            && !forkLandingActive
            && !store.needsSeasonSetup
    }

    var body: some View {
        @Bindable var store = store
        return HomeView(showProfileSheet: $showProfileSheet)
            #if DEBUG
            .harnessProbe()
            .harnessPerfProbe()
            #endif
            // Quiet top-of-home layers: cloud-restore state, the demo
            // marker, and the soft notification prime card.
            .overlay(alignment: .top) {
                VStack(spacing: 8) {
                    if !store.unreadableDataKeys.isEmpty {
                        UnreadableDataBanner {
                            store.acknowledgeUnreadableData()
                        }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if showsCloudRestoreBanner {
                        CloudRestoreBanner()
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if store.appMode == .demo {
                        DemoModePill { showExitDemoDialog = true }
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if shouldOfferNotificationPrime {
                        NotificationPrimeCard(
                            onAccept: { Task { await notifications.acceptPrime() } },
                            onDecline: { notifications.declinePrime() }
                        )
                        // Below Home's activity-glance row, which sits at
                        // this same height on the right and would
                        // otherwise be covered (and untappable).
                        .padding(.top, 112)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                // Clear the sun zone's header row. Every card in this
                // stack is full width, so at the old 4pt offset the
                // restore banner, the demo pill, and the notification
                // prime card each sat directly on top of the profile
                // avatar — swallowing its taps outright for as long as
                // they were on screen.
                .padding(.top, HomeView.sunHeaderBandHeight + 4)
                .animation(.easeInOut(duration: 0.3), value: shouldOfferNotificationPrime)
            }
            // One presenter above home/social navigation AND root banners.
            .profileQuickCard(isPresented: $showProfileSheet)
            .animation(.easeInOut(duration: 0.3), value: store.appMode)
            .animation(.easeInOut(duration: 0.3), value: seasonSync.isRestoring)
            .confirmationDialog(
                "Leave the demo?",
                isPresented: $showExitDemoDialog,
                titleVisibility: .visible
            ) {
                Button("Exit demo and start for real") {
                    store.exitDemoToFlow()
                }
                Button("Keep exploring", role: .cancel) {}
            } message: {
                Text("Every sample row is wiped. You'll pick your own path next — nothing here follows you.")
            }
            // The one onboarding cover — non-dismissible; it resolves
            // itself when a season exists and the seam beats finish.
            .fullScreenCover(isPresented: introBinding, onDismiss: {
                // A fresh season was just built — teach the core gestures
                // interactively before the person starts tracking.
                // (Returning sign-ins restoring a season skip this.)
                if store.coldStartCoaching {
                    startMechanicsTourIfFresh()
                }
                // The cover is fully gone: an invite that waited behind it
                // opens now.
                retryHeldInvite(after: .milliseconds(1200))
            }) {
                // A cold launch with restorable credentials: hold a calm
                // "restoring" cover instead of flashing the welcome
                // buttons while the silent session restore is in flight.
                Group {
                    if auth.isLoading && auth.hasRestorableSession {
                        AccountRestoreCover()
                    } else {
                        FirstRunIntroView()
                    }
                }
                // The restore is app-wide news: a slow one lets the flow
                // go on without it, so it shows over onboarding too.
                .overlay(alignment: .top) {
                    if showsCloudRestoreBanner {
                        CloudRestoreBanner()
                            .padding(.top, 8)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .animation(.easeInOut(duration: 0.3), value: seasonSync.isRestoring)
                .interactiveDismissDisabled(true)
                #if DEBUG
                .harnessProbe("harnessCoverProbe")
                #endif
                // A link opened while onboarding is up is held here (the
                // cover is what is on screen to receive it).
                #if DEBUG
            // UI tests: another person acted on the stub server; catch up
            // the way a realtime change does.
            .onReceive(NotificationCenter.default.publisher(for: HarnessServerEvents.didChange)) { _ in
                if let myId = auth.user?.id { Task { await friendGraph.load(myUserId: myId) } }
            }
            #endif
            .onOpenURL { url in
                    if let link = IncomingLink(url: url), case .addFriend = link { handleIncomingURL(url) }
                }
            }
            .sheet(isPresented: $store.showCarryForwardPrompt) {
                CarryForwardPromptView(candidates: store.carryForwardCandidates)
                    .environment(store)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.hidden)
            }
            .alert(store.seasonCompleteReason.title, isPresented: $store.showSeasonCompletePrompt) {
                Button("Start the next season") {
                    showSeasonSetupFromComplete = true
                }
                Button("Keep going", role: .cancel) {}
            } message: {
                Text(store.seasonCompleteReason.message(seasonName: store.currentSeason.name))
            }
            .fullScreenCover(isPresented: $showSeasonSetupFromComplete) {
                SeasonSetupFlowView()
            }
            .environment(store)
            .task {
                try? await Task.sleep(for: .seconds(8))
                restoreWaitElapsed = true
            }
            #if DEBUG
            // UI tests: another person acted on the stub server; catch up
            // the way a realtime change does.
            .onReceive(NotificationCenter.default.publisher(for: HarnessServerEvents.didChange)) { _ in
                if let myId = auth.user?.id { Task { await friendGraph.load(myUserId: myId) } }
            }
            #endif
            .onOpenURL { url in
                #if DEBUG
                // UI tests only: a tapped push's payload, or a hosted link
                // iOS would hand over as a universal link, delivered to the
                // same handlers a real tap or link uses.
                if let payload = HarnessLinks.pushPayload(from: url) {
                    notifications.handleTap(userInfo: payload)
                    return
                }
                if let forwarded = HarnessLinks.forwardedURL(from: url) {
                    handleIncomingURL(forwarded)
                    return
                }
                #endif
                handleIncomingURL(url)
            }
            // The cover came down (a season landed after sign-in): an
            // invite that waited behind it can open now. A beat later, so
            // it doesn't race the cover's own exit.
            .onChange(of: introActive) { _, active in
                guard !active else { return }
                retryHeldInvite(after: .milliseconds(700))
            }
            // A concept lesson may hold the floor when the invite is ready
            // (one sheet at a time); the invite follows once it closes.
            .onChange(of: walkthrough.presenting) { _, now in
                if now == nil { retryHeldInvite(after: .milliseconds(600)) }
            }
            .sheet(item: $pendingInvite) { target in
                AddFriendLinkView(userId: target.id)
                    .environment(auth)
                    // Shown to a signed-in person: the invite is spent.
                    .onAppear {
                        if auth.user != nil { UserDefaults.standard.removeObject(forKey: Self.heldInviteKey) }
                    }
                    .onDisappear {
                        if auth.user != nil { UserDefaults.standard.removeObject(forKey: Self.heldInviteKey) }
                    }
            }
            // A pact's window closing is the one moment in this app with
            // a real ending, and it used to pass in silence. Raised here
            // rather than inside the pact page because the whole problem
            // is that nobody goes back to a pact after it ends.
            .sheet(item: $closingPact, onDismiss: {
                // Acknowledge whichever closing was showing, then pick up
                // the next one — someone back after two weeks away may
                // have more than one window to close, and they should
                // arrive one at a time, oldest first.
                if let id = presentedClosingPactID { store.acknowledgePactClosing(id) }
                presentedClosingPactID = nil
                closingPact = store.pactAwaitingClosing
            }) { pact in
                PactClosingView(pact: pact)
                    .environment(store)
                    .onAppear { presentedClosingPactID = pact.id }
            }
            // A time-boxed circle's window closing gets the same moment.
            .circleClosingCard()
            // Re-runs on leaving the demo too: the sync services refuse a
            // demo store, so a person who signed in from inside the demo
            // starts syncing only once the sample life is gone.
            .task(id: "\(auth.user?.id ?? "")|\(store.appMode == .demo)") {
                // Keep the user's own editable profile (custom name,
                // @username, photo) in sync with who is signed in, and tell
                // the notification manager who owns this device's token.
                if let myId = auth.user?.id {
                    Log.app.sensitive("startup: signed in as user=\(myId) — loading account data")
                    notifications.setUserId(myId)
                    // A session exists, so anything the funnel recorded
                    // before sign-in can finally go up.
                    DiagnosticsService.shared.setSignedIn(true)
                    DiagnosticsService.shared.record(.signedIn)
                    // Teaching progress belongs to the person, not the
                    // handset: without this a new phone replays the whole
                    // tour to someone who has used the app for months.
                    walkthrough.setUserId(myId)
                    // Replay an invite link that arrived before sign-in —
                    // the inviter's profile reopens with a live Add control.
                    releaseHeldInvite()
                    // Independent service loads run concurrently — the
                    // app reaches first interactivity in one round-trip
                    // instead of six stacked ones. Realtime subscriptions
                    // attach right after each load lands.
                    async let proofLoad: Void = proofLibrarySync.start(myUserId: myId, store: store)
                    async let messagesLoad: Void = messageGraph.load(myUserId: myId)
                    async let friendsLoad: Void = friendGraph.load(myUserId: myId)
                    async let goldenLoad: Void = goldenHour.load(myUserId: myId)
                    async let profileLoad: Void = profileStore.load(myUserId: myId)
                    async let blocksLoad: Void = moderation.loadBlocks(myUserId: myId)
                    _ = await (messagesLoad, friendsLoad, goldenLoad, profileLoad, blocksLoad)
                    messageGraph.startRealtime(myUserId: myId)
                    friendGraph.startRealtime(myUserId: myId)
                    goldenHour.startRealtime(myUserId: myId)
                    // The full social mirror: friends, stories, cheers,
                    // pacts, circles, and grove presence — synced into
                    // the Store and kept live over realtime. Runs after
                    // blocks so hidden/blocked content filters on ingest.
                    await socialSync.start(myUserId: myId, store: store)
                    // Private journal sync: notes, folders, tags, and
                    // their media follow the account — offline-first.
                    await notesSync.start(myUserId: myId, store: store)
                    // Private season sync: season, tasks, score history,
                    // and milestones follow the account too.
                    await seasonSync.start(myUserId: myId, store: store)
                    // The proof archive follows the account too. Rows go
                    // up on any connection; the media waits for a
                    // connection worth spending.
                    await proofLoad
                    // NO permission prompt here — the soft prime card on
                    // the home owns that moment, and only after something
                    // deliverable has actually arrived.
                    await notifications.refreshPrimeEligibility()
                    // Esengo link: refresh entitlements + silently credit
                    // any outcomes Cadence recorded while we were away.
                    await cadence.refresh(myUserId: myId)
                    await cadence.sync(into: store, myUserId: myId)
                } else {
                    Log.app.debug("startup: NO signed-in session (auth.user is nil) — nothing to load; app will look empty until sign-in")
                    notifications.setUserId(nil)
                    walkthrough.setUserId(nil)
                    DiagnosticsService.shared.setSignedIn(false)
                    messageGraph.stopRealtime()
                    friendGraph.stopRealtime()
                    goldenHour.clear()
                    profileStore.clear()
                    moderation.clear()
                    socialSync.stop()
                    notesSync.stop()
                    seasonSync.stop()
                    proofLibrarySync.stop()
                    await cadence.refresh(myUserId: nil)
                }
            }
            .onAppear {
                Log.app.debug("Tasks: \(store.tasks.count), To-dos: \(store.todos.count), Notes: \(store.notes.count), LogEntries: \(store.logEntries.count)")
                // MetricKit hands over the *previous* run's crashes and
                // hangs, so this has to be subscribed before anything
                // else can go wrong in this one.
                DiagnosticsService.shared.start()
                // The day's rollover (penalties, floors, templates, pacts,
                // carry-forward, reminders, widget, milestone nudges,
                // leftover shield): once per local day, whichever of
                // launch / foreground / midnight comes first.
                store.runDayRollover()
                store.checkSeasonEndDate()
                if closingPact == nil { closingPact = store.pactAwaitingClosing }
                // Safety net: if no focus block is running, make sure no
                // app shield was left applied by a previous crash/kill.
                FocusBlockingService.shared.liftLeftoverShield(for: store)
                // True midnight watcher: iOS posts NSCalendarDayChanged the
                // moment the local day changes (midnight, timezone, DST).
                // With the app open overnight the day rolls on the spot
                // instead of waiting for a background/foreground hop.
                dayWatcher.start(store: store) { _ in
                    store.checkSeasonEndDate()
                    if closingPact == nil { closingPact = store.pactAwaitingClosing }
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    store.runDayRollover()
                    store.checkSeasonEndDate()
                    if closingPact == nil { closingPact = store.pactAwaitingClosing }
                    // A network hiccup at launch may have left the app
                    // signed out with valid tokens still stored — retry
                    // the silent restore now that we're back.
                    Task { await auth.retryRestoreIfNeeded() }
                    // Keep a long-lived session fresh: refresh the access
                    // token before it expires mid-use.
                    Task { await auth.refreshSessionIfExpiringSoon() }
                    // Re-check Screen Time approval on every return — the
                    // user may have granted access in Settings or signed
                    // into iCloud while away; the UI updates immediately.
                    FocusBlockingService.shared.refreshAuthStatus()
                    // The user is looking at the app — the icon badge
                    // shouldn't keep nagging about things they can now see.
                    NotificationManager.clearBadge()
                    // The prime card's eligibility may have changed in
                    // Settings while away.
                    Task { await notifications.refreshPrimeEligibility() }
                    if let myId = auth.user?.id {
                        Task { await cadence.sync(into: store, myUserId: myId) }
                        // Catch up on anything that arrived while the
                        // socket was suspended in the background.
                        Task { await messageGraph.load(myUserId: myId) }
                        Task { await proofLibrarySync.refresh() }
                        Task { await friendGraph.load(myUserId: myId) }
                        // Re-resolve today's Golden Hour moment (a turns-mode
                        // pick may have landed) and refresh the alerts.
                        Task { await goldenHour.load(myUserId: myId) }
                        // Catch up the social mirror.
                        Task { await socialSync.refreshAll() }
                        // Catch up the journal: pull remote edits and
                        // flush anything queued while offline.
                        Task {
                            await notesSync.pullRemote()
                            await notesSync.flushNow()
                        }
                        // Catch up the season the same way.
                        Task {
                            await seasonSync.pullRemote()
                            await seasonSync.flushNow()
                        }
                    }
                } else if newPhase == .background || newPhase == .inactive {
                    // Safety net: flush any debounced, not-yet-written
                    // saves before iOS can suspend or kill the process.
                    store.flushPendingSaves()
                    // Push the just-written season/journal slices to the
                    // account now too, so a season created right before
                    // closing the app reaches the cloud immediately rather
                    // than waiting for the next foreground. Queued slices
                    // still persist locally, so this is best-effort.
                    if auth.user?.id != nil {
                        Task { await seasonSync.flushNow() }
                        Task { await notesSync.flushNow() }
                    }
                }
            }
    }
}

// MARK: - Incoming links

extension ContentView {
    /// Where an invite waits until it can be shown: signed out, or while
    /// the onboarding cover is up. Survives a relaunch.
    fileprivate static let heldInviteKey = "pendingInviteUserId"

    /// True while the onboarding cover is up (nothing can present over it).
    fileprivate var introActive: Bool { introBinding.wrappedValue }

    /// A URL the app was opened with (VISION §4 deep links).
    fileprivate func handleIncomingURL(_ url: URL) {
        guard let link = IncomingLink(url: url) else { return }
        switch link {
        case .addFriend(let userId):
            // Self-invites are ignored outright.
            if let me = auth.user?.id, AccountIds.same(me, userId) { return }
            UserDefaults.standard.set(userId, forKey: Self.heldInviteKey)
            releaseHeldInvite()
        case .today:
            notifications.pendingRoute = nil
            pendingInvite = nil
            showProfileSheet = false
            store.viewingDay = nil
            NotificationCenter.default.post(name: .frisFocusReturnToToday, object: nil)
        }
    }

    /// A sheet asked for while the cover was up never presented; ask
    /// again once there is room for it. (Cleared on its own turn first, or
    /// SwiftUI sees no change.)
    fileprivate func retryHeldInvite(after delay: Duration = .milliseconds(250)) {
        guard UserDefaults.standard.string(forKey: Self.heldInviteKey) != nil else { return }
        Task {
            try? await Task.sleep(for: delay)
            // The cover's own exit can still be settling when it reports
            // gone, and a presentation asked for then is silently
            // dropped. The key clears the moment the sheet really
            // appears, so keep asking until it does (briefly).
            for _ in 0..<10 {
                guard auth.user != nil, !introActive,
                      UserDefaults.standard.string(forKey: Self.heldInviteKey) != nil else { return }
                pendingInvite = nil
                try? await Task.sleep(for: .milliseconds(150))
                releaseHeldInvite()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// Open a held invite once there is a home to open it over. Signed
    /// out, the sheet itself offers sign-in, and the invite stays held so
    /// it still opens after a sign-in that happens elsewhere.
    fileprivate func releaseHeldInvite() {
        guard !introActive,
              let held = UserDefaults.standard.string(forKey: Self.heldInviteKey) else { return }
        if let me = auth.user?.id, AccountIds.same(me, held) {
            UserDefaults.standard.removeObject(forKey: Self.heldInviteKey)
            return
        }
        // The key is only cleared once the sheet has actually appeared,
        // so a presentation that couldn't happen yet is retried.
        if pendingInvite?.id != held { pendingInvite = InviteTarget(id: held) }
    }
}

/// Account ids arrive in whatever case the link was written in.
private enum AccountIds {
    static func same(_ a: String, _ b: String) -> Bool { a.lowercased() == b.lowercased() }
}

extension Notification.Name {
    /// `frisfocus://today`: Home closes what it has open and shows today.
    static let frisFocusReturnToToday = Notification.Name("frisFocusReturnToToday")
}

// MARK: - Mechanics tour kickoff

extension ContentView {
    /// Launch the Layer-A guided tour for a brand-new user who just
    /// built a season (either path). A fresh season's tasks live on the
    /// board UNPINNED — Today's Plan starts empty — so the tour opens
    /// with the pin lesson and teaches the whole loop: build the day,
    /// do the work, set the rhythm, meet the agenda.
    fileprivate func startMechanicsTourIfFresh() {
        // A completely empty board (every setup page skipped) has
        // nothing to practice on — the plan's own "add" affordance and
        // the coach banner lead instead; the tour stays available later.
        let hasBoard = !store.tasks.isEmpty
        let hasPlan = !store.todaysPlan.isEmpty
        guard hasBoard || hasPlan else { return }
        let hasQuantity = store.todaysPlan.contains { item in
            if case .task(let task) = item { return task.requiresQuantityLogging }
            return false
        }
        walkthrough.startMechanicsTour(
            startsAtPinning: !hasPlan,
            includesQuantity: hasQuantity
        )
    }
}

// MARK: - Demo marker

/// The always-visible sandbox marker: this is a sample life, and the
/// door out is one tap away. Tapping it confirms, wipes every sample
/// row, and routes back into the real flow at the fork.
private struct DemoModePill: View {
    let onExit: () -> Void

    var body: some View {
        Button(action: onExit) {
            HStack(spacing: 9) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                Text("Demo — a sample life")
                    .font(.sans(12.5, weight: .semibold))
                Text("Exit")
                    .font(.sans(12.5, weight: .bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.textPrimary.opacity(0.1)))
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Theme.sunWarm.opacity(0.55), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        // Reads exactly what it shows; the hint carries the explanation.
        .accessibilityLabel("Demo — a sample life · Exit")
        .accessibilityHint("Sample data only. Tap to leave the demo and start for real.")
        .accessibilityIdentifier("demo.pill")
    }
}

// MARK: - Notification prime card

/// The soft pre-permission offer — shown only once something
/// deliverable has actually arrived, and only while the OS dialog has
/// never been shown. An explicit yes is required before the one system
/// dialog; "No thanks" is respected for good (settings keeps a toggle).
private struct NotificationPrimeCard: View {
    let onAccept: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Theme.sunWarm.opacity(0.22))
                        .frame(width: 34, height: 34)
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.sunWarm)
                }
                Text("Want a quiet note when your people cheer you? No nags, ever — that's a promise.")
                    .font(.sans(13, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Button(action: onAccept) {
                    Text("Yes, quietly")
                        .font(.sans(13.5, weight: .semibold))
                        .foregroundStyle(Theme.textCream)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Theme.textPrimary))
                }
                .buttonStyle(.plain)

                Button(action: onDecline) {
                    Text("No thanks")
                        .font(.sans(13.5, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.paperCream)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.sunWarm.opacity(0.4), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.14), radius: 12, y: 5)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Account restore states

/// Full-screen cover shown during a cold launch while stored
/// credentials are being silently restored — in place of the welcome
/// intro, which would otherwise flash for returning users.
private struct AccountRestoreCover: View {
    var body: some View {
        ZStack {
            Theme.warmWheat.ignoresSafeArea()
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(Theme.textPrimary)
                        .frame(width: 76, height: 76)
                        .overlay(Circle().stroke(Theme.sunWarm, lineWidth: 2))
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 32, weight: .regular))
                        .foregroundStyle(Theme.sunWarm)
                }
                .shadow(color: .black.opacity(0.12), radius: 10, x: 0, y: 4)

                VStack(spacing: 8) {
                    Text("Restoring your account…")
                        .font(.serif(22, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Signing you back in and gathering your season.")
                        .font(.sans(13, weight: .regular))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                ProgressView()
                    .tint(Theme.textPrimary)
                    .padding(.top, 6)
            }
            .padding(40)
        }
    }
}

/// Quiet top pill while a signed-in account's season is still coming
/// down from the cloud — the moment data lands, it disappears.
/// Shown when a slice of the person's own data would not decode on this
/// launch.
///
/// Without it a failed decode is completely silent: `loadArray` returns
/// nil, the season and the tasks are simply absent, and the app comes up
/// looking brand new while the real bytes sit under a recovery key nobody
/// reads. Someone would reasonably conclude their life's record had been
/// deleted. Saying so plainly is the difference between a bug and a
/// betrayal — and it warns them off re-entering everything, which is what
/// would actually overwrite the recoverable copy.
private struct UnreadableDataBanner: View {
    let onAcknowledge: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.sunOuter)
            Text("Some of your history didn't load. It's still saved — don't re-enter it yet.")
                .font(.sans(12.5, weight: .semibold))
                .foregroundStyle(Theme.textPrimary.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onAcknowledge) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary.opacity(0.45))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.leading, 14)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Theme.sunOuter.opacity(0.5), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Some of your history didn't load. It is still saved. Don't re-enter it yet.")
    }
}

private struct CloudRestoreBanner: View {
    var body: some View {
        HStack(spacing: 9) {
            ProgressView()
                .controlSize(.small)
                .tint(Theme.textPrimary)
            Text("Restoring your season from your account…")
                .font(.sans(12.5, weight: .semibold))
                .foregroundStyle(Theme.textPrimary.opacity(0.8))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Theme.sunWarm.opacity(0.45), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Restoring your season from your account")
        .accessibilityIdentifier("cloudRestoreBanner")
    }
}

#Preview {
    ContentView()
        .environment(Store())
}
