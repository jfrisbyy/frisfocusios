//
//  CircleGraphService+Governance.swift
//  FrisFocus
//
//  The parts of a circle that used to live on one device and now sync
//  (VISION §15 "governance must sync"): "Members can propose tasks", the
//  task-request queue, the chapter timeline behind "Our story", blocking
//  inside a shared circle, and a time-boxed circle's window (closing,
//  extending, restarting). Every write goes to the server; RLS keeps the
//  writes to the owner or an admin and the reads to members.
//

import Foundation
import Supabase

// MARK: - Models

/// A member's proposed shared task, waiting on an owner or admin.
struct SharedTaskRequest: Identifiable, Hashable {
    let id: UUID
    let circleId: UUID
    let requesterId: String
    let title: String
    let createdAt: Date?
}

/// One stretch of a circle's life in "Our story". Nothing is ever deleted:
/// a chapter only gains an end and an outcome.
struct SharedCircleChapter: Identifiable, Hashable {
    enum Outcome: String { case ongoing, completed, setAside = "set_aside", returned }

    let id: UUID
    let circleId: UUID
    let layers: [String]
    let title: String
    let detail: String?
    let outcome: Outcome
    let startedAt: Date?
    let endedAt: Date?
    let actorId: String?

    var isCurrent: Bool { endedAt == nil }
    var outcomeLabel: String {
        switch outcome {
        case .ongoing: return "Now"
        case .completed: return "Completed"
        case .setAside: return "Set aside"
        case .returned: return "Returned"
        }
    }
}

extension SharedCircle {
    /// A time-boxed circle whose end date has passed takes no new
    /// check-offs, contributions or clips; it stays readable.
    func isClosed(now: Date = Date()) -> Bool {
        guard !isOngoing, let endDate else { return false }
        return endDate <= now
    }

    /// Members whose presence and progress I can see (blocks hidden).
    var visibleMembers: [RemoteProfile] { members.filter { !hiddenMemberIds.contains($0.id) } }

    /// Days each member kept during the circle's window: distinct local
    /// days with at least one check-off or contribution.
    func daysKept(userId: String) -> Int {
        Set(completions.filter { $0.userId == userId }.map(\.completedOn)).count
    }
}

// MARK: - Wire rows

private nonisolated struct TaskRequestRow: Codable, Sendable {
    let id: UUID
    let circleId: UUID
    let requesterId: String
    let title: String
    let status: String
    let createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, status
        case circleId = "circle_id"
        case requesterId = "requester_id"
        case createdAt = "created_at"
    }
}

private nonisolated struct TaskRequestInsert: Encodable, Sendable {
    let circleId: String
    let requesterId: String
    let title: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case title, status
        case circleId = "circle_id"
        case requesterId = "requester_id"
    }
}

private nonisolated struct RequestAnswer: Encodable, Sendable {
    let status: String
    let respondedAt: String

    enum CodingKeys: String, CodingKey {
        case status
        case respondedAt = "responded_at"
    }
}

private nonisolated struct ChapterRow: Codable, Sendable {
    let id: UUID
    let circleId: UUID
    let layers: [String]?
    let title: String
    let detail: String?
    let outcome: String?
    let startedAt: String?
    let endedAt: String?
    let actorId: String?

    enum CodingKeys: String, CodingKey {
        case id, layers, title, detail, outcome
        case circleId = "circle_id"
        case startedAt = "started_at"
        case endedAt = "ended_at"
        case actorId = "actor_id"
    }
}

private nonisolated struct ChapterInsert: Encodable, Sendable {
    let circleId: String
    let layers: [String]
    let title: String
    let detail: String?
    let outcome: String
    let startedAt: String
    let actorId: String
    var endedAt: String? = nil

    enum CodingKeys: String, CodingKey {
        case layers, title, detail, outcome
        case circleId = "circle_id"
        case startedAt = "started_at"
        case actorId = "actor_id"
        case endedAt = "ended_at"
    }
}

private nonisolated struct ChapterClose: Encodable, Sendable {
    let endedAt: String
    let outcome: String

    enum CodingKeys: String, CodingKey {
        case outcome
        case endedAt = "ended_at"
    }
}

private nonisolated struct ProposalsUpdate: Encodable, Sendable {
    let membersCanPropose: Bool
    enum CodingKeys: String, CodingKey { case membersCanPropose = "members_can_propose" }
}

private nonisolated struct HeaderUpdate: Encodable, Sendable {
    let headerUrl: String?
    enum CodingKeys: String, CodingKey { case headerUrl = "header_url" }
}

private nonisolated struct WindowUpdate: Encodable, Sendable {
    let timeframeKind: String
    let endDate: String
    enum CodingKeys: String, CodingKey {
        case timeframeKind = "timeframe_kind"
        case endDate = "end_date"
    }
}

private nonisolated struct NewTaskInsert: Encodable, Sendable {
    let circleId: String
    let title: String
    let position: Int
    enum CodingKeys: String, CodingKey {
        case title, position
        case circleId = "circle_id"
    }
}

private nonisolated struct BlockFilterParams: Encodable, Sendable {
    let candidateIds: [String]
    enum CodingKeys: String, CodingKey { case candidateIds = "candidate_ids" }
}

// MARK: - Service

extension CircleGraphService {

    /// Layer names stored on a chapter, list before number.
    static func layerNames(_ kind: CircleKind) -> [String] {
        kind.objectives.map { $0 == .sharedList ? "sharedList" : "sharedNumber" }
    }

    static func chapterTitle(_ kind: CircleKind, taskTitles: [String], unit: String?, target: Double?) -> (String, String?) {
        switch kind {
        case .witness: return ("Just present", "Everyone kept their own goals")
        case .parallel:
            let titles = taskTitles.filter { !$0.isEmpty }
            return ("Shared list", titles.isEmpty ? "A shared checklist" : titles.prefix(3).joined(separator: " · "))
        case .collective:
            if let target, target > 0, let unit, !unit.isEmpty { return ("Shared number", "\(circleNumber(target)) \(unit)") }
            return ("Shared number", "One number, together")
        case .hybrid: return ("Two goals", "A shared list and a shared number")
        }
    }

    /// Adds the synced governance state and applies blocks to freshly
    /// loaded circles. Called at the end of `load`.
    func withGovernance(_ loaded: [SharedCircle], circleIds: [String], myUserId: String) async throws -> [SharedCircle] {
        guard !circleIds.isEmpty else { return loaded }
        async let requestsReq: [TaskRequestRow] = supabase
            .from("circle_task_requests")
            .select("id, circle_id, requester_id, title, status, created_at")
            .in("circle_id", values: circleIds)
            .eq("status", value: "pending")
            .order("created_at", ascending: true)
            .execute().value
        async let chaptersReq: [ChapterRow] = supabase
            .from("circle_chapters")
            .select("id, circle_id, layers, title, detail, outcome, started_at, ended_at, actor_id")
            .in("circle_id", values: circleIds)
            .order("started_at", ascending: true)
            .execute().value
        let others = Array(Set(loaded.flatMap { $0.members.map(\.id) }).subtracting([myUserId])).sorted()
        async let visibleReq: [String] = others.isEmpty ? [] : supabase
            .rpc("filter_not_blocked", params: BlockFilterParams(candidateIds: others))
            .execute().value
        let requests = try await requestsReq
        let chapters = try await chaptersReq
        let visible = Set((try? await visibleReq) ?? others)
        let hidden = Set(others).subtracting(visible)

        return loaded.map { circle in
            var c = circle
            c.taskRequests = requests.filter { $0.circleId == c.id }.map {
                SharedTaskRequest(id: $0.id, circleId: $0.circleId, requesterId: $0.requesterId,
                                  title: $0.title, createdAt: Self.parseDate($0.createdAt))
            }
            let rows = chapters.filter { $0.circleId == c.id }.map {
                SharedCircleChapter(
                    id: $0.id, circleId: $0.circleId, layers: $0.layers ?? [], title: $0.title, detail: $0.detail,
                    outcome: SharedCircleChapter.Outcome(rawValue: $0.outcome ?? "ongoing") ?? .ongoing,
                    startedAt: Self.parseDate($0.startedAt), endedAt: Self.parseDate($0.endedAt), actorId: $0.actorId
                )
            }
            if rows.isEmpty {
                // A circle from before chapters synced still has a beginning.
                let (title, detail) = Self.chapterTitle(c.kind, taskTitles: c.sortedTasks.map(\.title),
                                                        unit: c.collectiveUnit, target: c.collectiveTarget)
                c.chapters = [SharedCircleChapter(id: c.id, circleId: c.id, layers: Self.layerNames(c.kind), title: title,
                                                  detail: detail, outcome: .ongoing, startedAt: c.createdAt,
                                                  endedAt: nil, actorId: c.ownerId)]
            } else {
                c.chapters = rows
            }
            let hiddenHere = hidden.intersection(c.members.map(\.id))
            c.hiddenMemberIds = hiddenHere
            c.completions.removeAll { hiddenHere.contains($0.userId) }
            c.contributions.removeAll { hiddenHere.contains($0.userId) }
            return c
        }
    }

    // MARK: Chapters

    func recordFoundingChapter(circleId: UUID, kind: CircleKind, taskTitles: [String], unit: String?, target: Double?, myUserId: String) async throws {
        let (title, detail) = Self.chapterTitle(kind, taskTitles: taskTitles, unit: unit, target: target)
        try await supabase.from("circle_chapters").insert(ChapterInsert(
            circleId: circleId.uuidString, layers: Self.layerNames(kind), title: title, detail: detail,
            outcome: "ongoing", startedAt: Self.isoString(Date()), actorId: myUserId
        )).execute()
    }

    /// Closes the current chapter (completed / set aside / returned) and
    /// opens one for the new shape. Nothing is deleted.
    func recordLayerChapter(before: SharedCircle, to kind: CircleKind, unit: String?, target: Double?, myUserId: String) async throws {
        guard before.kind != kind else { return }
        let now = Self.isoString(Date())
        let outcome: SharedCircleChapter.Outcome
        if before.kind == .witness {
            outcome = .returned
        } else if before.kind.hasSharedNumber, let t = before.collectiveTarget, t > 0, before.contributionTotal >= t {
            outcome = .completed
        } else {
            outcome = .setAside
        }
        if let current = before.chapters.last(where: { $0.isCurrent }), current.id != before.id {
            try await supabase.from("circle_chapters")
                .update(ChapterClose(endedAt: now, outcome: outcome.rawValue))
                .eq("id", value: current.id.uuidString)
                .execute()
        } else {
            // The founding chapter was only implied; write it down closed.
            let (title, detail) = Self.chapterTitle(before.kind, taskTitles: before.sortedTasks.map(\.title),
                                                    unit: before.collectiveUnit, target: before.collectiveTarget)
            try await supabase.from("circle_chapters").insert(ChapterInsert(
                circleId: before.id.uuidString, layers: Self.layerNames(before.kind), title: title, detail: detail,
                outcome: outcome.rawValue, startedAt: Self.isoString(before.createdAt ?? Date()), actorId: before.ownerId,
                endedAt: now
            )).execute()
        }
        let (title, detail) = Self.chapterTitle(kind, taskTitles: before.sortedTasks.map(\.title),
                                                unit: unit ?? before.collectiveUnit, target: target ?? before.collectiveTarget)
        try await supabase.from("circle_chapters").insert(ChapterInsert(
            circleId: before.id.uuidString, layers: Self.layerNames(kind), title: title, detail: detail,
            outcome: "ongoing", startedAt: now, actorId: myUserId
        )).execute()
    }

    // MARK: Proposals

    /// Owner/admin: turn "Members can propose tasks" on or off for everyone.
    func setMembersCanPropose(circleId: UUID, _ on: Bool, myUserId: String) async {
        guard canManage(circleId, myUserId) else {
            fail("Only the circle's owner or an admin can change that.", CircleGovernanceError.notPermitted)
            return
        }
        do {
            try await supabase.from("circles")
                .update(ProposalsUpdate(membersCanPropose: on))
                .eq("id", value: circleId.uuidString)
                .execute()
            await load(myUserId: myUserId)
        } catch {
            fail("Couldn't change that setting.", error)
        }
    }

    /// A member proposes a shared task (only while proposals are on).
    @discardableResult
    func proposeTask(circleId: UUID, title: String, myUserId: String) async -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let circle = circles.first(where: { $0.id == circleId }) else { return false }
        guard circle.membersCanPropose || circle.canManageTasks(myUserId) else {
            fail("This circle isn't taking task ideas right now.", CircleGovernanceError.notPermitted)
            return false
        }
        do {
            try await supabase.from("circle_task_requests")
                .insert(TaskRequestInsert(circleId: circleId.uuidString, requesterId: myUserId, title: trimmed, status: "pending"))
                .execute()
            await load(myUserId: myUserId)
            return true
        } catch {
            fail("Couldn't send your idea.", error)
            return false
        }
    }

    /// Owner/admin: approve a proposal — it joins the shared list.
    func approveTaskRequest(_ request: SharedTaskRequest, myUserId: String) async {
        guard canManage(request.circleId, myUserId) else {
            fail("Only the circle's owner or an admin can approve ideas.", CircleGovernanceError.notPermitted)
            return
        }
        do {
            let position = circles.first { $0.id == request.circleId }?.tasks.count ?? 0
            try await supabase.from("circle_tasks")
                .insert(NewTaskInsert(circleId: request.circleId.uuidString, title: request.title, position: position))
                .execute()
            try await supabase.from("circle_task_requests")
                .update(RequestAnswer(status: "approved", respondedAt: Self.isoString(Date())))
                .eq("id", value: request.id.uuidString)
                .execute()
            await load(myUserId: myUserId)
        } catch {
            fail("Couldn't approve that idea.", error)
        }
    }

    /// Owner/admin: pass on a proposal.
    func rejectTaskRequest(_ request: SharedTaskRequest, myUserId: String) async {
        guard canManage(request.circleId, myUserId) else {
            fail("Only the circle's owner or an admin can answer ideas.", CircleGovernanceError.notPermitted)
            return
        }
        do {
            try await supabase.from("circle_task_requests")
                .update(RequestAnswer(status: "rejected", respondedAt: Self.isoString(Date())))
                .eq("id", value: request.id.uuidString)
                .execute()
            await load(myUserId: myUserId)
        } catch {
            fail("Couldn't answer that idea.", error)
        }
    }

    // MARK: Header photo

    /// Owner/admin: set (or clear) the shared header photo.
    func setHeaderPhoto(circleId: UUID, url: String?, myUserId: String) async {
        guard canManage(circleId, myUserId) else {
            fail("Only the circle's owner or an admin can change the photo.", CircleGovernanceError.notPermitted)
            return
        }
        do {
            try await supabase.from("circles")
                .update(HeaderUpdate(headerUrl: url))
                .eq("id", value: circleId.uuidString)
                .execute()
            await load(myUserId: myUserId)
        } catch {
            fail("Couldn't change the photo.", error)
        }
    }

    // MARK: Window

    /// Refuses a check-off or contribution once a time-boxed circle's
    /// window has ended (the database refuses it too).
    func refuseIfClosed(_ circleId: UUID) -> Bool {
        guard let circle = circles.first(where: { $0.id == circleId }), circle.isClosed() else { return false }
        errorMessage = "This circle's window has closed. It stays in Our story."
        showError = true
        return true
    }

    /// Owner: move the end date out — the circle reopens for everyone.
    func extendWindow(circleId: UUID, days: Int, myUserId: String) async {
        guard let circle = circles.first(where: { $0.id == circleId }), circle.ownerId == myUserId else {
            fail("Only the circle's owner can extend it.", CircleGovernanceError.notPermitted)
            return
        }
        let base = max(circle.endDate ?? Date(), Date())
        let newEnd = Calendar.current.date(byAdding: .day, value: days, to: base) ?? base
        await writeWindow(circleId: circleId, end: newEnd, myUserId: myUserId)
    }

    /// Owner: start the same-length window again from today.
    func restartWindow(circleId: UUID, myUserId: String) async {
        guard let circle = circles.first(where: { $0.id == circleId }), circle.ownerId == myUserId else {
            fail("Only the circle's owner can restart it.", CircleGovernanceError.notPermitted)
            return
        }
        var length = 14
        if let end = circle.endDate, let start = circle.createdAt {
            length = max(1, Calendar.current.dateComponents([.day], from: start, to: end).day ?? 14)
        }
        let newEnd = Calendar.current.date(byAdding: .day, value: length, to: Date()) ?? Date()
        await writeWindow(circleId: circleId, end: newEnd, myUserId: myUserId)
    }

    private func writeWindow(circleId: UUID, end: Date, myUserId: String) async {
        do {
            try await supabase.from("circles")
                .update(WindowUpdate(timeframeKind: "time_boxed", endDate: Self.isoString(end)))
                .eq("id", value: circleId.uuidString)
                .execute()
            notifyCircleMembers(circleId: circleId, kind: .circleMode, preview: nil, myUserId: myUserId)
            await load(myUserId: myUserId)
        } catch {
            fail("Couldn't change the circle's dates.", error)
        }
    }

    private func canManage(_ circleId: UUID, _ myUserId: String) -> Bool {
        circles.first { $0.id == circleId }?.canManageTasks(myUserId) ?? false
    }
}
