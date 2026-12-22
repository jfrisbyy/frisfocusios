//
//  ThreadPresenceService.swift
//  FrisFocus
//
//  Live presence for a 1:1 thread, carried by Supabase Realtime
//  presence. Both participants join a per-pair PRIVATE channel (ids
//  sorted so they resolve the same room, `thread:<a>:<b>`) and track a
//  tiny state blob — whether they're in the thread, typing, or watching
//  a proof full-screen. The channel is private, so Realtime checks the
//  `realtime.messages` policies before letting anyone in: only the two
//  people the topic names (and not across a block) may join or track
//  (backend/migrations/*_thread_presence_channel_auth.sql).
//
//  The thread UI reads `friendStatus` / `friendLine` to render "here
//  now", an animated typing indicator, or "watching your proof" — the
//  cues that make the app feel alive. Everything is fire-and-forget;
//  presence failures are silent and never block messaging.
//

import Foundation
import Supabase

// MARK: - Status

/// What a participant is doing in the thread right now.
nonisolated enum ThreadPresenceStatus: String, Sendable {
    case here
    case typing
    case watching
}

/// The state blob each participant tracks on the presence channel.
nonisolated struct ThreadPresenceState: Codable, Sendable, Equatable {
    let userId: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case status
        case userId = "user_id"
    }
}

// MARK: - Service

@Observable
@MainActor
final class ThreadPresenceService {
    /// The friend's live status, or nil when they're not in the thread.
    var friendStatus: ThreadPresenceStatus?
    /// What I'm broadcasting right now.
    private(set) var myStatus: ThreadPresenceStatus = .here

    var friendIsHere: Bool { friendStatus != nil }
    var friendIsTyping: Bool { friendStatus == .typing }
    var friendIsWatching: Bool { friendStatus == .watching }

    /// The thread header's eyebrow: the quiet cue that someone is on
    /// the other end right now.
    var friendLine: String {
        switch friendStatus {
        case .typing: return "TYPING\u{2026}"
        case .watching: return "WATCHING YOUR PROOF"
        case .here: return "HERE NOW"
        case nil: return "PRIVATELY"
        }
    }

    /// The state blob I track — what the other phone receives.
    var myState: ThreadPresenceState { ThreadPresenceState(userId: myUserId, status: myStatus.rawValue) }

    /// How long after the last keystroke "typing" falls back to "here".
    @ObservationIgnored var typingPause: Duration = .seconds(3.5)

    @ObservationIgnored private var channel: RealtimeChannelV2?
    @ObservationIgnored private var listenTask: Task<Void, Never>?
    @ObservationIgnored private var typingResetTask: Task<Void, Never>?
    @ObservationIgnored private var myUserId: String = ""
    @ObservationIgnored private var friendId: String = ""

    /// The pair's channel topic. Ids are sorted so both phones join the
    /// same room; the server's channel policy parses this exact shape.
    nonisolated static func topic(_ one: String, _ other: String) -> String {
        "thread:\(min(one, other)):\(max(one, other))"
    }

    // MARK: Lifecycle

    /// Bind this service to one pair without opening a channel.
    func prepare(myUserId: String, friendId: String) {
        self.myUserId = myUserId
        self.friendId = friendId
    }

    /// Join the pair's private presence room and start tracking. Idempotent.
    func start(myUserId: String, friendId: String) async {
        guard channel == nil, !myUserId.isEmpty, !friendId.isEmpty else { return }
        prepare(myUserId: myUserId, friendId: friendId)

        let ch = supabase.channel(Self.topic(myUserId, friendId)) {
            $0.isPrivate = true
            $0.presence.key = myUserId
        }
        channel = ch

        // The stream must be created before subscribing.
        let stream = ch.presenceChange()
        listenTask = Task { [weak self] in
            for await change in stream {
                if Task.isCancelled { break }
                self?.apply(change)
            }
        }

        // A private channel is authorized with the person's own JWT.
        await supabase.realtimeV2.setAuth()
        await ch.subscribe()
        track(.here)
    }

    /// Leave the room and clear all state. Safe to call repeatedly.
    func stop() {
        listenTask?.cancel()
        listenTask = nil
        typingResetTask?.cancel()
        typingResetTask = nil
        if let ch = channel {
            Task {
                await ch.untrack()
                await supabase.removeChannel(ch)
            }
        }
        channel = nil
        friendStatus = nil
        myStatus = .here
    }

    // MARK: My state

    /// Call on every keystroke. Tracks "typing" once, then quietly
    /// falls back to "here" a pause after the last edit.
    func noteTyping() {
        typingResetTask?.cancel()
        if myStatus != .typing { track(.typing) }
        let pause = typingPause
        typingResetTask = Task { [weak self] in
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            self?.track(.here)
        }
    }

    /// Call right after a message goes out — drops typing immediately.
    func noteSent() {
        typingResetTask?.cancel()
        typingResetTask = nil
        track(.here)
    }

    /// Flag that the user is watching a proof full-screen (the sender
    /// sees "watching your proof" live in the thread).
    func setWatching(_ watching: Bool) {
        track(watching ? .watching : .here)
    }

    // MARK: Receiving

    /// Fold one presence diff into the friend's status — the single
    /// handler every channel event goes through. Leaves are applied
    /// first so a re-track (leave + join pair) lands on the new state.
    /// Only the friend this thread is with counts.
    func receive(joins: [ThreadPresenceState], leaves: [ThreadPresenceState]) {
        for leave in leaves where leave.userId == friendId {
            friendStatus = nil
        }
        for join in joins where join.userId == friendId {
            friendStatus = ThreadPresenceStatus(rawValue: join.status) ?? .here
        }
    }

    // MARK: Internals

    private func track(_ status: ThreadPresenceStatus) {
        myStatus = status
        guard let channel else { return }
        let state = myState
        Task { try? await channel.track(state) }
    }

    private func apply(_ action: any PresenceAction) {
        let leaves = (try? action.decodeLeaves(as: ThreadPresenceState.self)) ?? []
        let joins = (try? action.decodeJoins(as: ThreadPresenceState.self)) ?? []
        receive(joins: joins, leaves: leaves)
    }
}
