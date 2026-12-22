//
//  Scenarios+Proofs.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for proofs and messages (VISION §19).
//
//  `proofs` is `social` (friends Maya, Jun, Ola) plus Rae, a friend I've
//  never messaged, and three conversations:
//   • Maya — my note "See you at the pool?" (she read it), then her photo
//            proof "First light" ten minutes ago, unread.
//   • Jun  — my photo proof two hours ago, which he opened.
//   • Ola  — twenty notes over the last days, the newest mine and read.
//  The message window is 12 rows, so Ola's oldest notes are only reached
//  through "Load earlier messages".
//
//  `proofsSlowUpload` is `proofs` with every upload into the proofs
//  bucket held for four seconds, so a send's progress is on screen.
//

#if DEBUG
import Foundation
import UIKit

extension HarnessExtraScenarios {
    static let rae: Person = ("00000000-0000-4000-8000-0000000001f1", "Rae Lin", "rae")
    static let mayaProofId = "00000000-0000-4000-8000-0000000001d1"

    private static func minutesAgo(_ m: Double) -> String { StubBackend.iso(Date().addingTimeInterval(-m * 60)) }

    private static func proofPath(_ other: String, _ name: String) -> String {
        "\(min(TestHarness.meId, other))/\(max(TestHarness.meId, other))/\(name).jpg"
    }

    static func seedProofsWorld(_ b: StubBackend) {
        let f = HarnessFixtures.self
        let me = TestHarness.meId
        f.seedMe(b)
        f.seedFriends(b)
        f.seedCircle(b)
        b.insert("profiles", [f.profile(rae.id, rae.name, rae.handle)])
        b.insert("friendships", [["user_a": min(me, rae.id), "user_b": max(me, rae.id)]])

        let still = HarnessMedia.still(size: CGSize(width: 360, height: 640)).jpegData(compressionQuality: 0.7) ?? Data()
        let mayaPath = proofPath(f.maya.id, "first-light")
        let junPath = proofPath(f.jun.id, "long-run")
        b.putBlob("proofs", mayaPath, still)
        b.putBlob("proofs", junPath, still)

        var rows: [HarnessFixtures.Row] = [
            ["id": "00000000-0000-4000-8000-0000000001d0", "sender_id": me, "recipient_id": f.maya.id,
             "kind": "note", "body": "See you at the pool?", "created_at": minutesAgo(40), "read_at": minutesAgo(30)],
            ["id": mayaProofId, "sender_id": f.maya.id, "recipient_id": me, "kind": "proof",
             "media_path": mayaPath, "media_kind": "photo", "body": "First light", "created_at": minutesAgo(10)],
            ["id": "00000000-0000-4000-8000-0000000001e0", "sender_id": me, "recipient_id": f.jun.id,
             "kind": "proof", "media_path": junPath, "media_kind": "photo", "created_at": minutesAgo(120),
             "read_at": minutesAgo(100), "watched_at": minutesAgo(100)],
        ]
        for i in 1...20 {
            let mine = i % 2 == 0
            rows.append([
                "id": String(format: "00000000-0000-4000-8000-0000000002%02d", i),
                "sender_id": mine ? me : f.ola.id, "recipient_id": mine ? f.ola.id : me,
                "kind": "note", "body": "Ola note \(i)",
                "created_at": minutesAgo(Double(60 * 72 - i * 60)),
                "read_at": minutesAgo(Double(60 * 72 - i * 60 - 1)),
            ])
        }
        b.insert("direct_messages", rows)
    }

    private static func proofsHandlers(slowUploads: Bool) -> (StubBackend) -> Void {
        { b in
            HarnessFixtures.installDefaultHandlers(b)
            MessageGraphService.recentPageSize = 12
            MessageGraphService.olderPageSize = 30
            if slowUploads { b.delay("storage:proofs", seconds: 4) }
        }
    }

    static let proofs: [HarnessScenario] = [
        HarnessScenario(
            name: "proofs",
            signedIn: true,
            seedBackend: seedProofsWorld,
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: proofsHandlers(slowUploads: false)
        ),
        HarnessScenario(
            name: "proofsSlowUpload",
            signedIn: true,
            seedBackend: seedProofsWorld,
            seedLocal: { HarnessFixtures.seedHome() },
            installHandlers: proofsHandlers(slowUploads: true)
        ),
    ]
}
#endif
