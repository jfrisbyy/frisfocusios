//
//  Scenarios+Library.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting state for the proof library tests (VISION §20):
//  home with five archived proofs tied to different things and sent to
//  different places.
//

#if DEBUG
import Foundation

extension HarnessExtraScenarios {
    static let library: [HarnessScenario] = [
        // Home plus a library of five proofs:
        //   • "Lift — push day" task: one kept only, one sent to a friend
        //   • a note: kept only
        //   • the milestone "Finish 3 demos": sent to a circle
        //   • nothing in particular: kept only
        HarnessScenario(
            name: "library",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedProofLibrary() }
        ),
    ]
}

extension HarnessFixtures {
    @MainActor
    static func seedProofLibrary() {
        seedHome()
        let store = Store()
        let now = Date()
        func ago(_ days: Int) -> Date { now.addingTimeInterval(-Double(days) * 86_400) }
        let task = store.tasks.first { $0.title == "Lift — push day" } ?? store.tasks[0]
        let note = Note(body: "Grandma's recipe card")
        store.notes.append(note)
        let milestone = store.currentSeason.milestones[0]

        func item(_ n: Int, _ days: Int, links: ProofLibraryLinks = .init(),
                  sentTo: [ProofShareDestination] = []) -> ProofLibraryItem {
            var it = ProofLibraryItem(filename: "proof-lib-harness-\(n).jpg",
                                      links: links, sharedTo: sentTo)
            it.createdAt = ago(days)
            return it
        }
        store.proofLibrary = [
            item(1, 1, links: ProofLibraryLinks(taskId: task.id)),
            item(2, 2, links: ProofLibraryLinks(taskId: task.id), sentTo: [.friend]),
            item(3, 3, links: ProofLibraryLinks(noteId: note.id)),
            item(4, 4, links: ProofLibraryLinks(milestoneId: milestone.id), sentTo: [.circle]),
            item(5, 5),
        ]
        store.flushPendingSaves()
    }
}
#endif
