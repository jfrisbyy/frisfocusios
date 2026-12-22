//
//  Scenarios+Events.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for circle events (VISION §16): the
//  `social` circle "Morning Pages" (me as owner, Maya), with or without
//  an event 40 minutes away that Maya planned and is going to.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let sunriseRunId = "00000000-0000-4000-8000-0000000007e1"

    static func seedSunriseRun(_ b: StubBackend) {
        let f = HarnessFixtures.self
        let start = Date().addingTimeInterval(40 * 60)
        b.insert("circle_events", [[
            "id": sunriseRunId, "circle_id": f.circleId, "series_id": sunriseRunId,
            "creator_id": f.maya.id, "title": "Sunrise run", "details": NSNull(), "location": "Riverside",
            "start_at": StubBackend.iso(start), "end_at": StubBackend.iso(start.addingTimeInterval(3_600)),
            "linked_circle_task_id": NSNull(), "repeat_frequency": "none", "repeat_weekdays": [Int](),
            "repeat_end_date": NSNull(), "repeat_end_count": NSNull(), "reminder_minutes": 30,
            "created_at": StubBackend.iso(Date().addingTimeInterval(-3_600)),
        ]])
        b.insert("circle_event_rsvps", [[
            "id": "00000000-0000-4000-8000-0000000007f1", "event_id": sunriseRunId,
            "user_id": f.maya.id, "status": "going", "updated_at": StubBackend.iso(Date()),
        ]])
    }

    static let events: [HarnessScenario] = [
        // `social`, and nothing planned yet.
        HarnessScenario(
            name: "eventsEmpty",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // `social`, plus Maya's "Sunrise run" in 40 minutes.
        HarnessScenario(
            name: "events",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
                seedSunriseRun(b)
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
    ]
}
#endif
