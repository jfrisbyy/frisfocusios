//
//  ProofAttachTests.swift
//  FrisFocusTests
//
//  VISION §19 attaching a proof to the record: one composed proof can be
//  kept on tasks (pinned for today), to-dos, notes and milestones at
//  once, and whatever it is already pinned to (a task or to-do whose
//  sticker is on the card) arrives ticked and locked. The real Store
//  writes the media files; the picker's ticks are `ProofAttachSelection`,
//  the state ProofAttachPickerSheet renders.
//

import XCTest
import UIKit
@testable import FrisFocus

@MainActor
final class ProofAttachTests: StubTestCase {
    private var store: Store!
    private var task: FFTask!
    private var otherTask: FFTask!
    private var todo: Todo!
    private var note: Note!
    private var milestone: Milestone!

    override func setUp() {
        super.setUp()
        MainActor.assumeIsolated { makeRecord() }
    }

    private func makeRecord() {
        store = FocusFixture.store()
        store.proofPins = []
        task = FFTask(title: "Lift", category: .fitness, pointValue: 5, pinSchedule: .daily)
        otherTask = FFTask(title: "Stretch", category: .fitness, pointValue: 2, pinSchedule: .daily)
        store.tasks = [task, otherTask]
        todo = Todo(title: "Return the library book", dueDate: Date(), pointValue: 3)
        store.todos = [todo]
        note = Note(body: "Morning pages, day four")
        store.notes = []
        store.addNote(note)
        milestone = store.addMilestone(title: "Finish the record", pointValue: 100, pointsPerStep: false)
    }

    private func proof() -> ComposedProofMedia {
        .photo(HarnessMedia.still(size: CGSize(width: 90, height: 160)).jpegData(compressionQuality: 0.8)!)
    }

    private func fileExists(_ url: URL?) -> Bool {
        guard let url else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    private var milestoneProofs: [MilestoneAttachment] {
        store.currentSeason.milestones.first { $0.id == milestone.id }?.attachments.filter(\.isProof) ?? []
    }

    private var noteProofs: [NotePhoto] {
        store.notes.first { $0.id == note.id }?.photos.filter(\.isProof) ?? []
    }

    /// One proof, kept on a task, a to-do, a note and a milestone in one
    /// save: each holds its own copy of the media, the task and to-do pins
    /// are for today, and the camera roll writes nothing to the record.
    func testAttachDestinations() throws {
        var picker = ProofAttachSelection()
        let targets: [ProofAttachTarget] = [.task(task.id), .todo(todo.id), .note(note.id), .milestone(milestone.id), .cameraRoll]
        for target in targets { picker.toggle(target) }
        XCTAssertEqual(picker.newTargets, Set(targets))

        let media = proof()
        var saved = 0
        for target in picker.newTargets where store.attachProof(media, to: target) { saved += 1 }
        XCTAssertEqual(saved, 4, "four record destinations hold it; the camera roll is Photos' job")

        let today = Date()
        let taskPins = store.proofPins(forTaskId: task.id, on: today)
        XCTAssertEqual(taskPins.count, 1, "the task holds it for today")
        XCTAssertTrue(fileExists(taskPins.first?.url))
        XCTAssertTrue(store.proofPins(forTaskId: otherTask.id, on: today).isEmpty, "an unticked task holds nothing")
        XCTAssertTrue(store.proofPins(forTaskId: task.id, on: today.addingTimeInterval(86_400)).isEmpty, "the pin is for today only")

        let todoPins = store.proofPins(forTodoId: todo.id, on: today)
        XCTAssertEqual(todoPins.count, 1, "the to-do holds it")
        XCTAssertTrue(fileExists(todoPins.first?.url))

        XCTAssertEqual(noteProofs.count, 1, "the note holds it, as a proof")
        XCTAssertEqual(milestoneProofs.count, 1, "the milestone's journey holds it, as a proof")
        XCTAssertTrue(fileExists(milestoneProofs.first?.url))

        // Every destination got its own file.
        let files = [taskPins.first?.filename, todoPins.first?.filename, noteProofs.first?.filename, milestoneProofs.first?.filename].compactMap { $0 }
        XCTAssertEqual(Set(files).count, 4)

        // A destination that's gone holds nothing and says so.
        XCTAssertFalse(store.attachProof(media, to: .milestone(UUID())))
        XCTAssertFalse(store.attachProof(media, to: .note(UUID())))

        // It all survives a relaunch.
        store.flushPendingSaves()
        let reopened = Store()
        XCTAssertEqual(reopened.proofPins(forTaskId: task.id, on: today).count, 1)
        XCTAssertEqual(reopened.proofPins(forTodoId: todo.id, on: today).count, 1)
        XCTAssertEqual(reopened.notes.first { $0.id == note.id }?.photos.filter(\.isProof).count, 1)
        XCTAssertEqual(reopened.currentSeason.milestones.first { $0.id == milestone.id }?.attachments.filter(\.isProof).count, 1)
    }

    /// A proof whose card carries the task's and the to-do's stickers is
    /// already pinned to both: the picker shows them ticked and locked, a
    /// tap can't untick them, and saving writes only what was added, so
    /// nothing is pinned twice.
    func testPrePinnedLocked() throws {
        let media = proof()
        // The sticker auto-pin already wrote these (CaptureReviewView does this on post).
        XCTAssertTrue(store.attachProof(media, to: .task(task.id)))
        XCTAssertTrue(store.attachProof(media, to: .todo(todo.id)))
        let pinned: Set<ProofAttachTarget> = [.task(task.id), .todo(todo.id)]

        var picker = ProofAttachSelection(alreadyAttached: pinned)
        XCTAssertTrue(picker.isSelected(.task(task.id)) && picker.isSelected(.todo(todo.id)), "pinned items arrive ticked")
        XCTAssertTrue(picker.isLocked(.task(task.id)) && picker.isLocked(.todo(todo.id)), "and locked")
        XCTAssertFalse(picker.isLocked(.note(note.id)))
        XCTAssertTrue(picker.newTargets.isEmpty, "nothing new to save yet")

        // Tapping a locked row does nothing.
        picker.toggle(.task(task.id))
        picker.toggle(.todo(todo.id))
        XCTAssertTrue(picker.isSelected(.task(task.id)) && picker.isSelected(.todo(todo.id)), "a locked tick can't be removed")

        // Add more; an ordinary tick still toggles.
        picker.toggle(.note(note.id))
        picker.toggle(.task(otherTask.id))
        picker.toggle(.task(otherTask.id))
        picker.toggle(.milestone(milestone.id))
        XCTAssertEqual(picker.newTargets, [.note(note.id), .milestone(milestone.id)])
        XCTAssertEqual(picker.selected, pinned.union([.note(note.id), .milestone(milestone.id)]), "the sheet hands back every tick")

        for target in picker.newTargets { XCTAssertTrue(store.attachProof(media, to: target)) }

        let today = Date()
        XCTAssertEqual(store.proofPins(forTaskId: task.id, on: today).count, 1, "the pre-pinned task was not pinned twice")
        XCTAssertEqual(store.proofPins(forTodoId: todo.id, on: today).count, 1, "the pre-pinned to-do was not pinned twice")
        XCTAssertTrue(store.proofPins(forTaskId: otherTask.id, on: today).isEmpty, "the unticked task holds nothing")
        XCTAssertEqual(noteProofs.count, 1)
        XCTAssertEqual(milestoneProofs.count, 1)
    }
}
