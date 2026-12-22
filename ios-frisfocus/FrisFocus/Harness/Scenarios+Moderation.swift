//
//  Scenarios+Moderation.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for moderation (VISION §23).
//
//  `moderation` is the friends world (Maya, Jun and Ola are friends, Maya
//  posted a story an hour ago, Bo is someone I blocked) with one more
//  thing: I have muted Ola. So the Blocked and muted page has one person
//  in each list. The empty page is the plain `home` scenario.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let moderation: [HarnessScenario] = [
        HarnessScenario(
            name: "moderation",
            signedIn: true,
            seedBackend: { b in
                seedFriendsWorld(b, nearYou: false)
                b.insert("mutes", [["muter_id": TestHarness.meId, "muted_id": HarnessFixtures.ola.id]])
            },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: installFriendsHandlers
        ),
    ]
}
#endif
