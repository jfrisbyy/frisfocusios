//
//  Scenarios+Sun.swift
//  FrisFocus
//
//  DEBUG ONLY. Starting states for the Sun zone and time machine tests.
//

#if DEBUG
import Foundation
import UIKit

extension HarnessExtraScenarios {
    static let sun: [HarnessScenario] = [
        // Home, plus a full yesterday: a task done with a photo proof, a
        // to-do done, a milestone step checked and a note written.
        HarnessScenario(
            name: "timeMachine",
            signedIn: true,
            seedBackend: { HarnessFixtures.seedMe($0) },
            seedLocal: { HarnessFixtures.seedTimeMachine() }
        ),
    ]
}

extension HarnessFixtures {
    static let timeMachineTask = "Morning pages"
    static let timeMachineTodo = "Post the demo to the band"
    static let timeMachineStep = "Rough mix of track two"
    static let timeMachineNote = "Yesterday the bridge finally landed."

    @MainActor
    static func seedTimeMachine() {
        seedHome()
        let store = Store()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        let at = { (h: Int) in cal.date(bySettingHour: h, minute: 0, second: 0, of: yesterday)! }

        let task = FFTask(title: timeMachineTask, category: .creative, pointValue: 10, pinSchedule: .daily)
        store.tasks.append(task)
        // A second daily task, left undone yesterday: the one a test edits.
        store.tasks.append(FFTask(title: "Evening stretch", category: .fitness, pointValue: 6, pinSchedule: .daily))

        let todo = Todo(title: timeMachineTodo, dueDate: at(12), pointValue: 3, isCompleted: true, completedAt: at(15))
        store.todos.append(todo)

        var season = store.currentSeason
        var step = MilestoneStep(title: timeMachineStep, orderIndex: 0)
        step.completedDate = at(17)
        season.milestones[0].steps = [step]
        store.currentSeason = season
        let milestoneId = season.milestones[0].id

        store.logEntries.append(contentsOf: [
            LogEntry(date: at(8), taskId: task.id, pointsEarned: 10, entryType: .completed, title: task.title),
            LogEntry(date: at(15), todoId: todo.id, pointsEarned: 3, entryType: .completed, title: todo.title),
            LogEntry(date: at(17), milestoneId: milestoneId, milestoneStepId: step.id, pointsEarned: 0, entryType: .milestoneStep),
        ])

        // A real photo on disk, pinned to yesterday's task.
        let filename = "harness-proof-yesterday.jpg"
        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { ctx in
                UIColor.orange.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            }
            try? image.jpegData(compressionQuality: 0.8)?.write(to: docs.appendingPathComponent(filename))
        }
        store.proofPins.append(ProofPin(date: yesterday, taskId: task.id, filename: filename, createdAt: at(8)))

        store.addNote(Note(createdAt: at(21), body: timeMachineNote))
        store.flushPendingSaves()
    }
}
#endif
