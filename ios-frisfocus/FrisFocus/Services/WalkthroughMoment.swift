//
//  WalkthroughMoment.swift
//  FrisFocus
//
//  The moments that teach. Each concept lesson (VISION §4) has exactly one
//  trigger, and the surfaces report the moment rather than picking a
//  lesson: the mapping from "what just happened" to "which lesson, if any"
//  lives here, in one place, so no moment can raise someone else's lesson.
//

import Foundation

nonisolated enum WalkthroughMoment: Equatable {
    /// Today's plan moved: `done` of `total` complete.
    case planProgress(done: Int, total: Int)
    /// Today's plan shows a point value for the first time.
    case pointsOnScreen
    /// The People page, with this many real friends on it.
    case friendsListed(count: Int)
    /// A read can be asked for in Needs You.
    case readAvailable
    /// The share surface was reached.
    case shareOpened
    /// A proof from someone is waiting, unopened, in the inbox.
    case incomingProofWaiting
    /// A Golden Hour went live.
    case goldenHourLive
    /// A circle room resolved and the person is standing in it.
    case circleEntered
    /// Someone else's story is there to watch.
    case friendStoryWatchable
    /// The person chose where their own post goes.
    case postDestinationChosen
    /// A cheer to the person is on screen.
    case cheerReceived
    /// A pact's page opened.
    case pactOpened
    /// The safety menu was used on someone else's content.
    case safetyMenuUsed
    /// Home opened on this day of the season.
    case seasonDayOpened(Int)
    /// The stats tab opened, this far in, with this many logged days.
    case statsOpened(seasonDay: Int, loggedDays: Int)

    /// The lesson this moment teaches, if it is meaningful yet.
    var lesson: WalkthroughLesson? {
        switch self {
        case .planProgress(let done, let total):
            guard total > 0 else { return nil }
            if done >= total { return .fullDay }
            return done >= 2 ? .dayShape : nil
        case .pointsOnScreen: return .pointsPrivate
        case .friendsListed(let count): return count > 0 ? .peoplePrivacy : nil
        case .readAvailable: return .theRead
        case .shareOpened: return .shareAttribution
        case .incomingProofWaiting: return .firstProof
        case .goldenHourLive: return .goldenHourWindow
        case .circleEntered: return .firstCircle
        case .friendStoryWatchable: return .storiesExpire
        case .postDestinationChosen: return .whoSeesThis
        case .cheerReceived: return .cheersAreTheReply
        case .pactOpened: return .pactShape
        case .safetyMenuUsed: return .safetyTools
        case .seasonDayOpened(let day): return day >= 2 ? .tomorrowStartsNew : nil
        case .statsOpened(let day, let logged): return day >= 7 && logged >= 4 ? .weekShape : nil
        }
    }
}

extension WalkthroughManager {
    /// Report a moment. Returns the lesson to present now, already holding
    /// the floor, or nil: not meaningful yet, already seen, the tour is
    /// running, another lesson is up, or this session's teaching is spent.
    func respond(to moment: WalkthroughMoment) -> WalkthroughLesson? {
        guard let lesson = moment.lesson, claim(lesson) else { return nil }
        return lesson
    }
}
