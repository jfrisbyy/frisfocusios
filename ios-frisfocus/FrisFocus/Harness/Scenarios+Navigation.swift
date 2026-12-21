//
//  Scenarios+Navigation.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the app-shell tests (VISION §4): the
//  pill's badges need unread messages and a waiting friend request.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let samRivera = (id: "00000000-0000-4000-8000-0000000000b1", name: "Sam Rivera", handle: "samr")

    static let navigation: [HarnessScenario] = [
        // Social, plus two unread messages from Maya and a friend request
        // from Sam the person hasn't looked at yet.
        HarnessScenario(
            name: "navigation",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                HarnessFixtures.seedFriends(b)
                HarnessFixtures.seedCircle(b)
                b.insert("profiles", [HarnessFixtures.profile(samRivera.id, samRivera.name, samRivera.handle)])
                b.insert("friend_requests", [[
                    "id": "00000000-0000-4000-8000-0000000000f1",
                    "requester_id": samRivera.id,
                    "addressee_id": TestHarness.meId,
                    "status": "pending",
                    "created_at": StubBackend.iso(Date().addingTimeInterval(-3_600)),
                ]])
                let maya = HarnessFixtures.maya.id
                b.insert("direct_messages", [
                    [
                        "id": "00000000-0000-4000-8000-0000000000d1",
                        "sender_id": maya, "recipient_id": TestHarness.meId,
                        "kind": "text", "body": "Saw your sunrise — nice.",
                        "created_at": StubBackend.iso(Date().addingTimeInterval(-1_800)),
                    ],
                    [
                        "id": "00000000-0000-4000-8000-0000000000d2",
                        "sender_id": maya, "recipient_id": TestHarness.meId,
                        "kind": "text", "body": "Pages tomorrow?",
                        "created_at": StubBackend.iso(Date().addingTimeInterval(-900)),
                    ],
                ])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
    ]
}
#endif
