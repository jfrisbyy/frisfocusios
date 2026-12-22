//
//  Scenarios+QuickPath.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the end of onboarding (VISION §2.8–9):
//  a season just committed and the people card up, with someone to find
//  by username.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let quickPath: [HarnessScenario] = [
        // Signed in, a season just committed, the people card showing
        // (the persisted post-commit beat). @maya can be found by name.
        HarnessScenario(
            name: "peopleCard",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                let m = HarnessFixtures.maya
                b.insert("profiles", [HarnessFixtures.profile(m.id, m.name, m.handle)])
            },
            seedLocal: {
                HarnessFixtures.seedHome()
                UserDefaults.standard.set("people", forKey: "onboarding.seamPhase")
            },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                // Name / @handle search over the stub's profiles.
                b.onRPC("search_people") { args, userId, backend in
                    let q = ((args["q"] as? String) ?? "").lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "@ "))
                    let hits = backend.rows("profiles").filter { row in
                        guard StubBackend.norm(StubBackend.str(row["id"])) != StubBackend.norm(userId ?? "") else { return false }
                        let name = ((row["name"] as? String) ?? "").lowercased()
                        let handle = ((row["username"] as? String) ?? "").lowercased()
                        return !q.isEmpty && (name.contains(q) || handle.contains(q))
                    }
                    return .json(hits.map { ["id": $0["id"] ?? "", "name": $0["name"] ?? "", "username": $0["username"] ?? ""] })
                }
            }
        ),
    ]
}
#endif
