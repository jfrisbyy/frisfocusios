//
//  Scenarios+Profile.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for My profile, Edit profile, Header
//  Studio and Account & settings (VISION §14a), a fixed position for
//  Near you (`-FFStubLocation`; the simulator has no GPS to grant), and
//  the probe fields that let a UI test read what the stub server saved.
//

#if DEBUG
import Foundation
import CoreLocation
import UIKit

extension HarnessExtraScenarios {
    static let profile: [HarnessScenario] = [
        // `home` with Maya in the directory, so her @username is taken; the
        // person who edits their profile. Photos come from `-FFStubPhotos`.
        HarnessScenario(
            name: "profileEdit",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                b.insert("profiles", [HarnessFixtures.profile(HarnessFixtures.maya.id, HarnessFixtures.maya.name,
                                                              HarnessFixtures.maya.handle)])
            },
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: { b in
                HarnessFixtures.installDefaultHandlers(b)
                // Hold the @username availability check so "checking" can be seen.
                b.onRoute { r, _ in
                    if r.method == "GET", r.path.hasSuffix("/rest/v1/profiles"),
                       r.query["username"]?.hasPrefix("ilike.") == true { Thread.sleep(forTimeInterval: 2) }
                    return nil
                }
            }
        ),
        // A person with a story up: the avatar opens it.
        HarnessScenario(
            name: "profileStories",
            signedIn: true,
            seedBackend: { b in
                HarnessFixtures.seedMe(b)
                seedMyStory(b)
            },
            seedLocal: { HarnessFixtures.seedHome() }
        ),
        // A first day: nothing logged yet, so no "days shown up".
        HarnessScenario(
            name: "profileNewDay",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: {
                HarnessFixtures.seedHome()
                let store = Store()
                store.logEntries = []
                store.flushPendingSaves()
            }
        ),
    ]
}

/// A fixed position under the UI harness (`-FFStubLocation`).
enum HarnessLocation {
    static var fix: CLLocationCoordinate2D? {
        guard TestHarness.isUITest, TestHarness.arguments.contains("-FFStubLocation") else { return nil }
        return CLLocationCoordinate2D(latitude: 40.7128, longitude: -74.0060)
    }
}

/// What the stub server holds for the signed-in person's profile and the
/// avatars bucket, for the profile UI tests.
enum HarnessProfileProbe {
    static func extras() -> [String: Any] {
        let b = StubBackend.shared
        let me = StubBackend.norm(TestHarness.meId)
        let row = b.rows("profiles").first { StubBackend.norm(StubBackend.str($0["id"])) == me }
        let phone = b.rows("contact_keys").first { StubBackend.norm(StubBackend.str($0["user_id"])) == me }
        let objects = b.blobPaths("avatars").map { path -> [String: Any] in
            var entry: [String: Any] = ["path": path]
            if let data = b.blob("avatars", path), let image = decode(data) {
                entry["width"] = Int(image.size.width)
                entry["height"] = Int(image.size.height)
            }
            return entry
        }
        return [
            "profileServer": [
                "name": row?["name"] ?? NSNull(),
                "username": row?["username"] ?? NSNull(),
                "avatarUrl": row?["avatar_url"] ?? NSNull(),
                "headerUrl": row?["header_url"] ?? NSNull(),
                "areaKey": row?["area_key"] ?? NSNull(),
                "phone": phone?["phone"] ?? NSNull(),
                "avatarObjects": objects,
            ] as [String: Any],
        ]
    }

    /// The JPEG inside a stored upload (the storage client wraps it in multipart).
    private static func decode(_ data: Data) -> UIImage? {
        let soi = Data([0xFF, 0xD8, 0xFF])
        guard let start = data.range(of: soi)?.lowerBound else { return UIImage(data: data) }
        return UIImage(data: data.subdata(in: start..<data.endIndex))
    }
}
#endif
