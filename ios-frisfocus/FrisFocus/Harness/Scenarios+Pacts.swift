//
//  Scenarios+Pacts.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for Pacts (VISION §18), plus what the
//  server probe reports about them.
//
//  `pacts`: `social` (Maya, Jun, Ola are friends; Morning Pages) plus one
//  active 10-day pact with Jun, "Morning run", started two days ago: I kept
//  1 day, Jun kept 2. A UI test can relaunch with `-FFActAs <id>` to see the
//  same server as Maya (or anyone).
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let junPactId = "00000000-0000-4000-8000-0000000007b1"
    static let junPactTaskId = "00000000-0000-4000-8000-0000000007b2"

    static func seedJunPact(_ b: StubBackend) {
        let f = HarnessFixtures.self
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func day(_ n: Int) -> String { SyncDates.dayKey(cal.date(byAdding: .day, value: n, to: today)!) }
        b.insert("pacts", [[
            "id": junPactId, "proposer_id": TestHarness.meId, "partner_id": f.jun.id,
            "title": "Morning run", "duration_days": 10, "status": "active",
            "start_date": day(-2), "end_date": day(8),
            "created_at": StubBackend.iso(Date().addingTimeInterval(-3 * 86_400)),
        ]])
        b.insert("pact_tasks", [["id": junPactTaskId, "pact_id": junPactId, "title": "Run 2k", "position": 0]])
        b.insert("pact_completions", [
            ["pact_id": junPactId, "task_id": junPactTaskId, "user_id": TestHarness.meId, "completed_on": day(-2)],
            ["pact_id": junPactId, "task_id": junPactTaskId, "user_id": f.jun.id, "completed_on": day(-2)],
            ["pact_id": junPactId, "task_id": junPactTaskId, "user_id": f.jun.id, "completed_on": day(-1)],
        ])
    }

    static let pacts: [HarnessScenario] = [
        HarnessScenario(
            name: "pacts",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
                seedJunPact(b)
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
    ]
}

/// What the server holds about pacts, for the server probe.
enum HarnessPactsProbe {
    private static func s(_ v: Any?) -> String { StubBackend.norm(StubBackend.str(v)) ?? "" }

    static func entries(_ b: StubBackend) -> [String: Any] {
        [
            // "title|status|proposer|partner|days"
            "pacts": b.rows("pacts").map { p in
                [StubBackend.str(p["title"]) ?? "", StubBackend.str(p["status"]) ?? "",
                 s(p["proposer_id"]), s(p["partner_id"]), StubBackend.str(p["duration_days"]) ?? ""]
                    .joined(separator: "|")
            }.sorted(),
            "pactTasks": b.rows("pact_tasks").compactMap { StubBackend.str($0["title"]) }.sorted(),
            // Each push asked of send-push this launch: "type|recipient|preview".
            "pushes": b.requests.filter { $0.path.hasSuffix("/functions/v1/send-push") }.compactMap { r -> String? in
                guard let body = r.bodyJSON as? [String: Any] else { return nil }
                return [StubBackend.str(body["type"]) ?? "", s(body["recipientId"]), StubBackend.str(body["preview"]) ?? ""]
                    .joined(separator: "|")
            },
        ]
    }
}
#endif
