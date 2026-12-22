//
//  WalkthroughLessonTests.swift
//  FrisFocusTests
//
//  REQ-384: each of the 16 concept lessons fires on its own trigger, the
//  first time that trigger happens, and that moment raises that lesson and
//  no other. Surfaces report moments (`WalkthroughManager.respond(to:)`);
//  these tests drive the same calls the surfaces make.
//

import XCTest
@testable import FrisFocus

@MainActor
final class WalkthroughLessonTests: XCTestCase {

    /// The moment each lesson's surface reports, at the point it means something.
    private static let triggers: [(WalkthroughMoment, WalkthroughLesson)] = [
        (.planProgress(done: 2, total: 5), .dayShape),
        (.planProgress(done: 5, total: 5), .fullDay),
        (.pointsOnScreen, .pointsPrivate),
        (.friendsListed(count: 1), .peoplePrivacy),
        (.readAvailable, .theRead),
        (.shareOpened, .shareAttribution),
        (.incomingProofWaiting, .firstProof),
        (.goldenHourLive, .goldenHourWindow),
        (.circleEntered, .firstCircle),
        (.friendStoryWatchable, .storiesExpire),
        (.postDestinationChosen, .whoSeesThis),
        (.cheerReceived, .cheersAreTheReply),
        (.pactOpened, .pactShape),
        (.safetyMenuUsed, .safetyTools),
        (.seasonDayOpened(2), .tomorrowStartsNew),
        (.statsOpened(seasonDay: 7, loggedDays: 4), .weekShape),
    ]

    private var phoneCount = 0
    /// A fresh install's storage.
    private func phone() -> UserDefaults {
        phoneCount += 1
        let suite = "frisfocus.tests.lessons.\(name).\(phoneCount)"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        return UserDefaults(suiteName: suite)!
    }

    /// The trigger shows `expected` and only it; before the trigger is
    /// meaningful (`notYet`) nothing shows; once seen it never fires again.
    private func assertTrigger(
        _ moment: WalkthroughMoment,
        fires expected: WalkthroughLesson,
        notYet: [WalkthroughMoment] = [],
        file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertEqual(WalkthroughLesson.all.count, 16, file: file, line: line)

        for early in notYet {
            let w = WalkthroughManager(defaults: phone())
            XCTAssertNil(w.respond(to: early), "\(early) is not \(expected.id)'s moment yet", file: file, line: line)
            XCTAssertNil(w.presenting, file: file, line: line)
        }

        // The first time it happens: that lesson, holding the floor.
        let storage = phone()
        let w = WalkthroughManager(defaults: storage)
        let shown = w.respond(to: moment)
        XCTAssertEqual(shown?.id, expected.id, "\(moment) shows \(expected.id)", file: file, line: line)
        XCTAssertEqual(w.presenting, expected.id, file: file, line: line)
        guard let shown else { return }

        // Only that lesson: dismissing it records exactly it as seen.
        w.markSeen(shown)
        w.release(shown)
        XCTAssertEqual(w.seen, [expected.id], "only \(expected.id) was shown", file: file, line: line)

        // No other lesson's trigger raises this one, and this trigger raises
        // nothing else.
        for (other, lesson) in Self.triggers where lesson.id != expected.id {
            XCTAssertNotEqual(other.lesson?.id, expected.id, "\(other) must not raise \(expected.id)", file: file, line: line)
        }

        // Only the first time: on a later launch of the same phone the same
        // moment shows nothing.
        let later = WalkthroughManager(defaults: storage)
        XCTAssertNil(later.respond(to: moment), "\(expected.id) fires once", file: file, line: line)
        XCTAssertNil(later.presenting, file: file, line: line)

        // During the mechanics tour, nothing interrupts.
        let touring = WalkthroughManager(defaults: phone())
        touring.replayMechanicsTour(startsAtPinning: false, includesQuantity: false)
        XCTAssertNil(touring.respond(to: moment), "no lesson during the tour", file: file, line: line)
    }

    func testDayShapeTrigger() {
        assertTrigger(.planProgress(done: 2, total: 5), fires: .dayShape,
                      notYet: [.planProgress(done: 0, total: 5), .planProgress(done: 1, total: 5), .planProgress(done: 0, total: 0)])
    }

    func testFullDayTrigger() {
        assertTrigger(.planProgress(done: 5, total: 5), fires: .fullDay,
                      notYet: [.planProgress(done: 0, total: 0)])
        // A full day is the full-day lesson, never the day-shape one.
        XCTAssertEqual(WalkthroughMoment.planProgress(done: 3, total: 3).lesson?.id, "fullDay")
    }

    func testPointsPrivateTrigger() {
        assertTrigger(.pointsOnScreen, fires: .pointsPrivate)
    }

    func testPeoplePrivacyTrigger() {
        assertTrigger(.friendsListed(count: 1), fires: .peoplePrivacy, notYet: [.friendsListed(count: 0)])
    }

    func testTheReadTrigger() {
        assertTrigger(.readAvailable, fires: .theRead)
    }

    func testShareAttributionTrigger() {
        assertTrigger(.shareOpened, fires: .shareAttribution)
    }

    func testFirstProofTrigger() {
        assertTrigger(.incomingProofWaiting, fires: .firstProof)
    }

    func testGoldenHourWindowTrigger() {
        assertTrigger(.goldenHourLive, fires: .goldenHourWindow)
    }

    func testFirstCircleTrigger() {
        assertTrigger(.circleEntered, fires: .firstCircle)
    }

    func testStoriesExpireTrigger() {
        assertTrigger(.friendStoryWatchable, fires: .storiesExpire)
    }

    func testWhoSeesThisTrigger() {
        assertTrigger(.postDestinationChosen, fires: .whoSeesThis)
    }

    func testCheersAreTheReplyTrigger() {
        assertTrigger(.cheerReceived, fires: .cheersAreTheReply)
    }

    func testPactShapeTrigger() {
        assertTrigger(.pactOpened, fires: .pactShape)
    }

    func testSafetyToolsTrigger() {
        assertTrigger(.safetyMenuUsed, fires: .safetyTools)
    }

    func testTomorrowStartsNewTrigger() {
        assertTrigger(.seasonDayOpened(2), fires: .tomorrowStartsNew, notYet: [.seasonDayOpened(1), .seasonDayOpened(0)])
    }

    func testWeekShapeTrigger() {
        assertTrigger(.statsOpened(seasonDay: 7, loggedDays: 4), fires: .weekShape,
                      notYet: [.statsOpened(seasonDay: 6, loggedDays: 6), .statsOpened(seasonDay: 9, loggedDays: 3)])
    }
}
