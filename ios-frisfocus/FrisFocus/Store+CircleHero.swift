//
//  Store+CircleHero.swift
//  FrisFocus
//
//  What a circle's hero needs from the Store mirror (VISION §15): the
//  task "Add to story" tags — the last one I finished in that circle.
//

import Foundation

extension Store {
    /// The circle task I finished most recently (latest day; on the same
    /// day, the one checked off last), or nil when I haven't finished any.
    func latestFinishedCircleTask(circleId: UUID) -> CircleTask? {
        guard let circle = circle(by: circleId) else { return nil }
        let mine = circleTaskCompletions.enumerated().filter { _, c in
            c.circleId == circleId && c.memberId == currentUserId
                && circle.tasks.contains { $0.id == c.circleTaskId }
        }
        guard let last = mine.max(by: { a, b in
            a.element.date != b.element.date ? a.element.date < b.element.date : a.offset < b.offset
        }) else { return nil }
        return circle.tasks.first { $0.id == last.element.circleTaskId }
    }
}
