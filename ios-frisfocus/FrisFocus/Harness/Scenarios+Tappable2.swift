//
//  Scenarios+Tappable2.swift
//  FrisFocus
//
//  DEBUG ONLY. More starting states for "every person is tappable"
//  (VISION §24), part two.
//
//  `tappableStranger`: `tappableCrowd` (six people), plus Wren Ashby, who is in
//  Morning Pages but is not my friend: her photo opens a limited profile.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let wren: Person = ("00000000-0000-4000-8000-0000000003a2", "Wren Ashby", "wren")

    static let tappable2: [HarnessScenario] = [
        HarnessScenario(
            name: "tappableStranger",
            signedIn: true,
            seedBackend: { b in
                let f = HarnessFixtures.self
                seedCrowd(b, withClip: false)
                b.insert("profiles", [f.profile(wren.id, wren.name, wren.handle)])
                b.insert("circle_members", [
                    ["circle_id": f.circleId, "user_id": wren.id, "role": "member"],
                ])
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
    ]
}
#endif
