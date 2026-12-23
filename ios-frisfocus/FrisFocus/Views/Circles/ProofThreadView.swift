//
//  ProofThreadView.swift
//  FrisFocus
//
//  The real, private 1:1 thread between the signed-in user and one
//  actual friend — backed by Supabase (`MessageGraphService`) and
//  updating live. A calm way to share a real moment (a proof) or a
//  quiet note with one person.
//
//  Notes (text) and proofs (media) are both `DirectMessage`s; they
//  render together in one stream — notes as bubbles, proofs as quiet
//  pills. Sending a note writes a text row; "Send a proof" opens the
//  capture flow wired straight to this friend through the service's
//  private storage.
//

import SwiftUI
import UIKit

struct ProofThreadView: View {
    @Environment(Store.self) private var store
    @Environment(AuthManager.self) private var auth
    @Environment(ModerationService.self) private var moderation
    @Environment(SocialSyncService.self) private var socialSync
    @Environment(\.dismiss) private var dismiss

    let friend: RemoteProfile
    /// Shared with the inbox so realtime + optimistic state stay in sync.
    let message: MessageGraphService
    let myUserId: String
    /// A push-delivered message id. When it resolves to an incoming
    /// proof, the thread opens it in the full-screen player right away.
    var initialProofMessageId: String? = nil

    @State private var draft: String = ""
    @FocusState private var composerFocused: Bool
    @State private var showCapture: Bool = false
    /// The proof open full-screen in the player, if any.
    @State private var playerProof: DirectMessage?
    @State private var reportTarget: ReportTarget?
    /// The friend's profile page, opened by tapping their photo or name
    /// in the header (or inside the proof player).
    @State private var profileFriend: Friend?
    /// Live presence for this pair — here / typing / watching cues.
    @State private var presence = ThreadPresenceService()
    /// Zoom-transition namespace: the player grows out of the exact
    /// proof pill that was tapped and shrinks back into it on close.
    @Namespace private var proofZoom

    private var thread: [DirectMessage] {
        message.thread(withFriendId: friend.id, myUserId: myUserId)
    }

    /// The local mirror of this person — the doorway to their profile
    /// hub. Nil only when the social mirror hasn't resolved them yet.
    private var localFriend: Friend? {
        store.friend(by: socialSync.localId(forRemote: friend.id))
    }

    /// My newest delivered message — the one that carries the receipt
    /// line (Sent → Seen / Opened), exactly like Messages.
    private var receiptMessageId: UUID? {
        thread.last { $0.isMine(myUserId) && !message.isPending($0.id) && !message.isFailed($0.id) }?.id
    }

    /// The receipt label for one of my messages, or nil when it isn't
    /// the receipt carrier.
    private func receipt(for item: DirectMessage) -> String? {
        guard item.id == receiptMessageId else { return nil }
        return item.receiptLabel
    }

    var body: some View {
        ZStack {
            Theme.warmWheat.ignoresSafeArea()

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, Theme.pageHorizontalPadding)
                    .padding(.top, 18)
                    .padding(.bottom, 10)

                Divider().overlay(Theme.textPrimary.opacity(0.08))

                if thread.isEmpty {
                    emptyState
                } else {
                    threadScroll
                }

                composer
            }
        }
        .offlineNote()
        .fullScreenCover(isPresented: $showCapture) {
            CaptureView(
                mode: .generalPost,
                liveProofRecipientName: friend.displayName,
                onSendLiveProof: { data, isVideo, duration, caption in
                    // Hand off as soon as the pill is in the thread, so
                    // the upload's progress shows there, not behind the camera.
                    return message.startProofSend(
                        to: friend.id,
                        data: data,
                        mediaKind: isVideo ? .video : .photo,
                        durationSeconds: duration,
                        caption: caption,
                        myUserId: myUserId
                    )
                }
            )
            .environment(store)
        }
        .fullScreenCover(item: $playerProof) { proof in
            ProofPlayerView(
                proof: proof,
                friend: friend,
                message: message,
                myUserId: myUserId,
                presence: presence,
                onOpenProfile: localFriend == nil ? nil : {
                    // Let the player's dismissal finish before raising
                    // the profile cover so the transitions don't fight.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                        openProfile()
                    }
                }
            )
            .navigationTransition(.zoom(sourceID: "proof-\(proof.id.uuidString)", in: proofZoom))
            .environment(auth)
            .environment(moderation)
        }
        .fullScreenCover(item: $profileFriend) { local in
            FriendDetailView(friend: local)
                .environment(store)
                .environment(auth)
                .environment(moderation)
                .environment(socialSync)
        }
        .sheet(item: $reportTarget) { target in
            ReportSheet(
                reportedUserId: target.reportedUserId,
                messageId: target.messageId,
                subjectName: target.subjectName
            )
            .environment(auth)
            .environment(moderation)
        }
        .onAppear {
            // While this thread is on screen, realtime arrivals from this
            // friend are stamped read the moment they land.
            message.activeThreadFriendId = friend.id
            Task { await message.markThreadRead(withFriendId: friend.id, myUserId: myUserId) }
            openInitialProofIfNeeded()
        }
        .task { await presence.start(myUserId: myUserId, friendId: friend.id) }
        .onDisappear {
            if message.activeThreadFriendId == friend.id {
                message.activeThreadFriendId = nil
            }
            presence.stop()
        }
    }

    /// If a tapped push pointed at a specific incoming proof, open it in
    /// the player once the thread has settled on screen.
    private func openInitialProofIfNeeded() {
        guard let raw = initialProofMessageId, let id = UUID(uuidString: raw) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
            guard playerProof == nil,
                  let proof = thread.first(where: { $0.id == id }),
                  proof.isProof,
                  !proof.isMine(myUserId) else { return }
            playerProof = proof
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                openProfile()
            } label: {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        RemoteAvatarView(profile: friend, size: 40)
                        if presence.friendIsHere {
                            Circle()
                                .fill(Theme.alertGreen)
                                .frame(width: 11, height: 11)
                                .overlay(Circle().strokeBorder(Theme.warmWheat, lineWidth: 2))
                                .motionTransition(.scale.combined(with: .opacity))
                        }
                    }
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: presence.friendIsHere)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(presenceEyebrow)
                            .font(.sans(9, weight: .medium))
                            .tracking(2)
                            .foregroundStyle(presenceEyebrowColor)
                            .contentTransition(.opacity)
                            .animation(.easeInOut(duration: 0.2), value: presenceEyebrow)
                        Text(friend.displayName)
                            .font(.serif(20, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(localFriend == nil)
            .accessibilityLabel("Open \(friend.displayName)'s profile")

            Spacer()

            Menu {
                Button {
                    reportTarget = ReportTarget(reportedUserId: friend.id, messageId: nil, subjectName: friend.displayName)
                } label: {
                    Label("Report", systemImage: "flag")
                }
                Button(role: .destructive) {
                    UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                    Task {
                        await moderation.block(friend.id, myUserId: myUserId)
                        dismiss()
                    }
                } label: {
                    Label("Block \(friend.displayName)", systemImage: "hand.raised")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary.opacity(0.7))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.textPrimary.opacity(0.06)))
                    .contentShape(Circle())
            }
            .accessibilityLabel("More options")

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary.opacity(0.7))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.textPrimary.opacity(0.06)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
    }

    /// The eyebrow doubles as a live presence line — the quiet cue
    /// that someone is on the other end right now.
    private var presenceEyebrow: String { presence.friendLine }

    private var presenceEyebrowColor: Color {
        presence.friendIsHere ? Theme.alertGreen : Theme.textPrimary.opacity(0.5)
    }

    // MARK: - Thread

    private var threadScroll: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 14) {
                    if !thread.isEmpty, message.canLoadOlder(withFriendId: friend.id) {
                        loadEarlierControl
                    }

                    ForEach(thread) { item in
                        ProofThreadBubble(
                            message: item,
                            friend: friend,
                            isMine: item.isMine(myUserId),
                            isPending: message.isPending(item.id),
                            isFailed: message.isFailed(item.id),
                            uploadProgress: (message.isPending(item.id) && item.isProof) ? message.uploadProgress : nil,
                            receipt: item.isMine(myUserId) ? receipt(for: item) : nil,
                            zoomNamespace: proofZoom,
                            storyReply: storyReplyContext(for: item),
                            onOpenProof: { openProof(item) },
                            onReplyWithProof: { replyWithProof() },
                            onRetry: { retrySend(item) },
                            onDiscardFailed: { discardFailed(item) },
                            onUnsend: (item.isMine(myUserId) && !message.isPending(item.id) && !message.isFailed(item.id)) ? {
                                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                                Task { await message.unsend(item, myUserId: myUserId) }
                            } : nil,
                            onReport: item.isMine(myUserId) ? nil : {
                                reportTarget = ReportTarget(reportedUserId: friend.id, messageId: item.id, subjectName: friend.displayName)
                            }
                        )
                        .id(item.id)
                        .motionTransition(.asymmetric(
                            insertion: .scale(scale: 0.65, anchor: item.isMine(myUserId) ? .bottomTrailing : .bottomLeading)
                                .combined(with: .opacity),
                            removal: .opacity
                        ))
                    }

                    if presence.friendIsTyping {
                        TypingIndicatorBubble(accent: friend.signatureColor)
                            .motionTransition(.asymmetric(
                                insertion: .scale(scale: 0.7, anchor: .bottomLeading).combined(with: .opacity),
                                removal: .opacity
                            ))
                    }

                    Color.clear.frame(height: 4).id(bottomAnchor)
                }
                .padding(.horizontal, Theme.pageHorizontalPadding)
                .padding(.top, 16)
                .padding(.bottom, 12)
                .animation(.spring(response: 0.34, dampingFraction: 0.78), value: thread.map(\.id))
                .animation(.spring(response: 0.34, dampingFraction: 0.78), value: presence.friendIsTyping)
            }
            .onAppear { scrollToBottom(proxy) }
            // Follow only *new* messages to the bottom — older pages
            // prepending up top must never yank the scroll position.
            .onChange(of: thread.last?.id) { _, _ in
                withAnimation(.easeOut(duration: 0.25)) { scrollToBottom(proxy) }
            }
            .onChange(of: presence.friendIsTyping) { _, isTyping in
                if isTyping {
                    withAnimation(.easeOut(duration: 0.25)) { scrollToBottom(proxy) }
                }
            }
        }
    }

    /// A quiet "load earlier" affordance at the top of the thread —
    /// history streams in pages instead of loading everything up front.
    private var loadEarlierControl: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            Task { await message.loadOlderMessages(withFriendId: friend.id, myUserId: myUserId) }
        } label: {
            HStack(spacing: 7) {
                if message.isLoadingOlder {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Theme.textPrimary.opacity(0.6))
                } else {
                    Image(systemName: "arrow.up.circle")
                        .font(.sans(12, weight: .semibold))
                }
                Text(message.isLoadingOlder ? "Loading…" : "Load earlier messages")
                    .font(.sans(12, weight: .medium))
            }
            .foregroundStyle(Theme.textPrimary.opacity(0.55))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.55)))
            .overlay(Capsule(style: .continuous).strokeBorder(Theme.textPrimary.opacity(0.08), lineWidth: 0.5))
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(message.isLoadingOlder)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 2)
        .accessibilityLabel("Load earlier messages")
    }

    private let bottomAnchor = "thread.bottom"

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        proxy.scrollTo(bottomAnchor, anchor: .bottom)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            ZStack {
                Circle().fill(friend.signatureColor.opacity(0.14))
                    .frame(width: 64, height: 64)
                Image(systemName: "paperplane")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(friend.signatureColor.opacity(0.85))
            }
            Text("Just you two")
                .font(.serif(19, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
            Text("Send \(friend.displayName) a proof of a real moment, or a quiet note.")
                .font(.sans(13, weight: .regular))
                .foregroundStyle(Theme.textPrimary.opacity(0.6))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 44)
            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Composer

    private var composer: some View {
        HStack(spacing: 10) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showCapture = true
            } label: {
                Image(systemName: "camera.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textCream)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Theme.textPrimary))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Send a proof to \(friend.displayName)")

            HStack(spacing: 8) {
                TextField(
                    "",
                    text: $draft,
                    prompt: Text("Message \(friend.displayName)…")
                        .foregroundColor(Theme.textPrimary.opacity(0.45)),
                    axis: .horizontal
                )
                .font(.sans(14, weight: .regular))
                .foregroundStyle(Theme.textPrimary)
                .tint(friend.signatureColor)
                .focused($composerFocused)
                .submitLabel(.send)
                .onSubmit(sendNote)
                .onChange(of: draft) { _, newValue in
                    // Broadcast typing while the user composes; the
                    // service quietly falls back to "here" after a pause.
                    if !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        presence.noteTyping()
                    }
                }

                if !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(action: sendNote) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 24, weight: .regular))
                            .foregroundStyle(friend.signatureColor)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Send")
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.7))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Theme.textPrimary.opacity(0.12), lineWidth: 0.5)
            )
        }
        .padding(.horizontal, Theme.pageHorizontalPadding)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .background(
            Theme.warmWheat
                .overlay(Rectangle().fill(Theme.textPrimary.opacity(0.06)).frame(height: 0.5), alignment: .top)
        )
    }

    private func sendNote() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        draft = ""
        presence.noteSent()
        Task { await message.sendNote(to: friend.id, text: trimmed, myUserId: myUserId) }
    }

    /// Open the tapped proof full-screen. The player marks an incoming
    /// proof watched as it plays, flipping its pill to "Reply with a
    /// proof"; an own proof simply replays.
    private func openProof(_ proof: DirectMessage) {
        guard proof.isProof else { return }
        // A failed proof has no uploaded media — its tap means "retry".
        if message.isFailed(proof.id) {
            retrySend(proof)
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        playerProof = proof
    }

    /// Re-attempt a failed send right where it sits in the thread.
    private func retrySend(_ item: DirectMessage) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task { await message.retrySend(item.id, myUserId: myUserId) }
    }

    /// Throw a failed send away (long-press → Delete on its retry line).
    private func discardFailed(_ item: DirectMessage) {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        withAnimation(.easeOut(duration: 0.2)) {
            message.discardFailed(item.id)
        }
    }

    /// Fire the camera at this friend to send a proof back — the
    /// deliberate, opt-in reply (the player never opens it for you).
    private func replyWithProof() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showCapture = true
    }

    /// Open this person's profile hub, when the social mirror knows them.
    private func openProfile() {
        guard let local = localFriend else { return }
        profileFriend = local
    }

    /// Context for a note that replied to a story: the quiet line above
    /// the bubble, plus a local thumbnail while the story is still live.
    /// An expired story keeps the line but loses the thumb — the memory
    /// of the reply outlives the tape, like Snapchat.
    private func storyReplyContext(for item: DirectMessage) -> StoryReplyContext? {
        guard let storyId = item.storyPostId else { return nil }
        let line = item.isMine(myUserId) ? "You replied to their story" : "Replied to your story"
        guard let post = store.storyPosts.first(where: { $0.id == storyId }),
              let mediaId = post.mediaId,
              let media = store.mediaAssets.first(where: { $0.id == mediaId }),
              let url = media.resolvedLocalURL,
              media.type == .photo else {
            return StoryReplyContext(line: line, thumbURL: nil)
        }
        return StoryReplyContext(line: line, thumbURL: url)
    }
}

/// The story a note replied to, resolved for rendering.
struct StoryReplyContext: Equatable {
    let line: String
    let thumbURL: URL?
}

// MARK: - Bubble

private struct ProofThreadBubble: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let message: DirectMessage
    let friend: RemoteProfile
    let isMine: Bool
    var isPending: Bool = false
    /// True when this send failed — renders the inline "Tap to retry".
    var isFailed: Bool = false
    /// Live byte progress (0...1) while this proof's media uploads.
    var uploadProgress: Double? = nil
    /// "Sent" / "Seen" / "Opened" — carried only by my newest delivered
    /// message, updating live as the friend reads or watches.
    var receipt: String? = nil
    var zoomNamespace: Namespace.ID? = nil
    /// Set when this note replied to a story — renders the quiet
    /// context line (+ thumbnail while the story lives) above the bubble.
    var storyReply: StoryReplyContext? = nil
    let onOpenProof: () -> Void
    let onReplyWithProof: () -> Void
    var onRetry: () -> Void = {}
    var onDiscardFailed: () -> Void = {}
    /// Long-press → Unsend, on my own delivered messages only.
    var onUnsend: (() -> Void)? = nil
    /// Long-press → Report, on the friend's messages — files against
    /// this exact message, not just the person.
    var onReport: (() -> Void)? = nil

    private var accent: Color { friend.signatureColor }

    var body: some View {
        HStack {
            if isMine { Spacer(minLength: 48) }

            VStack(alignment: isMine ? .trailing : .leading, spacing: 5) {
                if let storyReply {
                    storyReplyLine(storyReply)
                }
                if message.isProof {
                    proofPill
                        .zoomSource(id: "proof-\(message.id.uuidString)", in: zoomNamespace)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: message.isWatched)
                } else {
                    messageBubble
                }
                if isFailed {
                    // The send failed — it stays in the thread with an
                    // explicit retry instead of silently vanishing.
                    Button(action: onRetry) {
                        HStack(spacing: 5) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.sans(11, weight: .semibold))
                            Text(DirectMessageSendState.failedLine)
                                .font(.sans(11, weight: .semibold))
                        }
                        .foregroundStyle(Theme.alertRed)
                        .padding(.horizontal, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive, action: onDiscardFailed) {
                            Label("Delete message", systemImage: "trash")
                        }
                    }
                    .accessibilityLabel("Message not sent. Tap to retry.")
                } else if isPending, let uploadProgress {
                    // Real byte-level upload progress — never a frozen spinner.
                    HStack(spacing: 6) {
                        ProgressView(value: min(1, max(0, uploadProgress)))
                            .progressViewStyle(.linear)
                            .tint(accent)
                            .frame(width: 72)
                        Text("\(Int(min(1, max(0, uploadProgress)) * 100))%")
                            .font(.sans(10, weight: .medium))
                            .foregroundStyle(Theme.textPrimary.opacity(0.5))
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 4)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Uploading")
                    .accessibilityValue("\(Int(min(1, max(0, uploadProgress)) * 100))%")
                    .accessibilityIdentifier("proof.uploadProgress")
                } else if isPending {
                    Text("sending\u{2026}")
                        .font(.sans(10, weight: .regular))
                        .foregroundStyle(Theme.textPrimary.opacity(0.4))
                        .padding(.horizontal, 4)
                        .contentTransition(.opacity)
                } else if let receipt {
                    // The receipt line: Sent → Seen / Opened, live.
                    HStack(spacing: 4) {
                        if receipt != "Sent" {
                            Image(systemName: receipt == "Opened" ? "play.circle.fill" : "checkmark.circle.fill")
                                .font(.sans(9, weight: .semibold))
                        }
                        Text("\(receipt) \u{00B7} \(ProofThreadFormat.elapsed(from: message.createdAt))")
                            .font(.sans(10, weight: receipt == "Sent" ? .regular : .medium))
                    }
                    .foregroundStyle(receipt == "Sent" ? Theme.textPrimary.opacity(0.4) : Theme.textPrimary.opacity(0.55))
                    .padding(.horizontal, 4)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: receipt)
                    .accessibilityLabel("\(receipt)")
                } else {
                    Text(ProofThreadFormat.elapsed(from: message.createdAt))
                        .font(.sans(10, weight: .regular))
                        .foregroundStyle(Theme.textPrimary.opacity(0.4))
                        .padding(.horizontal, 4)
                        .contentTransition(.opacity)
                }
            }
            .opacity(isPending ? 0.7 : 1)
            .animation(.easeOut(duration: 0.2), value: isPending)
            .animation(.easeOut(duration: 0.2), value: isFailed)
            .contextMenu {
                if let onUnsend {
                    Button(role: .destructive, action: onUnsend) {
                        Label("Unsend", systemImage: "arrow.uturn.backward")
                    }
                }
                if let onReport {
                    Button(action: onReport) {
                        Label("Report", systemImage: "flag")
                    }
                }
            }

            if !isMine { Spacer(minLength: 48) }
        }
    }

    /// "↩ Replied to your story" with a small thumbnail while the story
    /// is still live — the Snapchat-style reply anchor.
    private func storyReplyLine(_ context: StoryReplyContext) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "arrowshape.turn.up.left")
                .font(.sans(9, weight: .semibold))
            Text(context.line)
                .font(.sans(10.5, weight: .medium))
            if let url = context.thumbURL {
                StoryReplyThumb(url: url)
            }
        }
        .foregroundStyle(Theme.textPrimary.opacity(0.45))
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(context.line)
    }

    @ViewBuilder
    private var messageBubble: some View {
        let body = message.body ?? ""
        if let reaction = ProofReaction.match(body) {
            // A landed one-tap reaction — the glyph, big and bubble-less,
            // in the app's one icon language.
            Image(systemName: reaction.symbol)
                .font(.system(size: 38, weight: .semibold))
                .foregroundStyle(reaction.tint)
                .padding(.horizontal, 2)
                .padding(.vertical, 2)
                .accessibilityLabel(reaction.label)
        } else if body.isEmojiOnlyMessage {
            // A bare emoji message renders big and bubble-less — the
            // burst that landed in the thread.
            Text(body)
                .font(.system(size: 44))
                .padding(.horizontal, 2)
        } else {
            Text(body)
                .font(.sans(15, weight: .regular))
                .foregroundStyle(isMine ? Theme.textCream : Theme.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(isMine ? Theme.textPrimary : Color.white.opacity(0.85))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Theme.textPrimary.opacity(isMine ? 0 : 0.08), lineWidth: 0.5)
                )
        }
    }

    // MARK: - Proof pill
    //
    // The proof's media is never shown inline — only a quiet marker.
    // Tapping a received proof opens the full-screen player; once
    // watched, the line flips into a "Reply with a proof" button. Your
    // own proofs stay tappable to re-watch.

    @ViewBuilder
    private var proofPill: some View {
        if isMine {
            proofChip(
                icon: "checkmark.seal.fill",
                title: "You sent a proof",
                tint: Theme.textCream,
                background: Theme.textPrimary,
                bordered: false,
                action: onOpenProof
            )
            .accessibilityLabel("You sent a proof. Tap to watch again.")
        } else if !message.isWatched {
            proofChip(
                icon: "camera.fill",
                title: "\(friend.displayName) sent a proof",
                subtitle: "Tap to view",
                tint: Theme.textPrimary,
                background: Color.white.opacity(0.85),
                bordered: true,
                showChevron: true,
                accentDot: true,
                action: onOpenProof
            )
            .accessibilityLabel("\(friend.displayName) sent a proof. Tap to view.")
        } else {
            proofChip(
                icon: "arrowshape.turn.up.left.fill",
                title: "Reply with a proof",
                tint: Theme.textCream,
                background: accent,
                bordered: false,
                action: onReplyWithProof
            )
            .accessibilityLabel("Reply to \(friend.displayName) with a proof")
        }
    }

    private func proofChip(
        icon: String,
        title: String,
        subtitle: String? = nil,
        tint: Color,
        background: Color,
        bordered: Bool,
        showChevron: Bool = false,
        accentDot: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                ZStack {
                    Image(systemName: icon)
                        .font(.sans(13, weight: .semibold))
                        .foregroundStyle(tint)
                    if accentDot {
                        Circle()
                            .fill(accent)
                            .frame(width: 6, height: 6)
                            .offset(x: 9, y: -8)
                    }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.sans(14, weight: .semibold))
                        .foregroundStyle(tint)
                    if let subtitle {
                        Text(subtitle)
                            .font(.sans(11, weight: .regular))
                            .foregroundStyle(tint.opacity(0.7))
                    }
                }
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.sans(11, weight: .semibold))
                        .foregroundStyle(tint.opacity(0.4))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.textPrimary.opacity(bordered ? 0.08 : 0), lineWidth: 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Story reply thumb

/// A tiny 9:16 thumbnail of the story a note replied to, decoded
/// off-main at thumbnail size so thread rows stay light.
private struct StoryReplyThumb: View {
    let url: URL

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Theme.textPrimary.opacity(0.08))
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
        }
        .frame(width: 18, height: 28)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .task(id: url) {
            let target = url
            image = await Task.detached(priority: .utility) { () -> UIImage? in
                guard let data = try? Data(contentsOf: target),
                      let full = UIImage(data: data) else { return nil }
                return await full.byPreparingThumbnail(ofSize: CGSize(width: 54, height: 84))
            }.value
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Typing indicator

/// The classic three-dot "someone is typing" bubble, tinted with the
/// friend's signature color and bouncing on a gentle stagger.
private struct TypingIndicatorBubble: View {
    let accent: Color

    @State private var bouncing: Bool = false

    var body: some View {
        HStack {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(accent.opacity(0.75))
                        .frame(width: 7, height: 7)
                        .offset(y: bouncing ? -4 : 1)
                        .motionRepeating(
                            .easeInOut(duration: 0.45)
                                .repeatForever(autoreverses: true)
                                .delay(Double(index) * 0.14),
                            value: bouncing
                        )
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 13)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.85))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Theme.textPrimary.opacity(0.08), lineWidth: 0.5)
            )

            Spacer(minLength: 48)
        }
        .onAppear { bouncing = true }
        .accessibilityLabel("Typing")
    }
}

// MARK: - Emoji-only detection

extension String {
    /// True for a short, pure-emoji message ("\u{2764}\u{FE0F}", "\u{1F525}\u{1F525}") — rendered big
    /// and bubble-less in the thread, like a landed reaction.
    var isEmojiOnlyMessage: Bool {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 3 else { return false }
        guard trimmed.rangeOfCharacter(from: .alphanumerics) == nil else { return false }
        for scalar in trimmed.unicodeScalars {
            switch scalar.value {
            case 0xFE0F, 0x200D, 0x20E3:
                continue // variation selector / ZWJ / combining keycap
            default:
                if !scalar.properties.isEmoji { return false }
            }
        }
        return true
    }
}

// MARK: - Formatting

enum ProofThreadFormat {
    static func elapsed(from date: Date) -> String {
        let seconds = Int(Date().timeIntervalSince(date))
        if seconds < 60 { return "just now" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m ago" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h ago" }
        let days = hours / 24
        return days == 1 ? "yesterday" : "\(days)d ago"
    }
}
