//
//  GoldenHourService+Rules.swift
//  FrisFocus
//
//  The rules Golden Hour's surfaces read (VISION §17), kept as plain
//  functions of the loaded state and a clock so they can be proven:
//  which screen the host shows, which moment drives the gold orb, the
//  circle's streak, the turns-mode secret, and the strict camera.
//

import Foundation
import UserNotifications

/// What the Golden Hour host shows for one circle right now.
enum GoldenHostScreen: Equatable {
    /// Attendance + streak, never media (before the moment, after the hour, or off).
    case residue
    /// The strict 5-minute camera (live, and I haven't posted).
    case camera
    /// The shared wall (live and posted, or the viewing hour).
    case wall
}

extension GoldenHourService {
    /// The wall clock Golden Hour reads — fixed under the DEBUG harness.
    nonisolated static func clock() -> Date {
        #if DEBUG
        if let fixed = HarnessClock.now { return fixed }
        #endif
        return Date()
    }

    /// Where local Golden Hour notifications are scheduled; tests swap in
    /// a stand-in for the system center.
    static var center: NotificationScheduling = UNUserNotificationCenter.current()

    // MARK: Host routing

    func hostScreen(circleId: UUID, userId: String, now: Date = GoldenHourService.clock()) -> GoldenHostScreen {
        guard let moment = currentMoment(for: circleId, now: now) else { return .residue }
        switch moment.phase(at: now) {
        case .live:
            return post(circleId: circleId, day: moment.day, userId: userId) != nil ? .wall : .camera
        case .viewing:
            return .wall
        case .upcoming, .over:
            return .residue
        }
    }

    // MARK: The gold orb

    /// The one moment the gold orb reflects across every circle: live
    /// first (the window closing soonest), then an open wall, then today's
    /// next moment still to come (soonest first). Nil when there is none.
    func mostUrgent(now: Date = GoldenHourService.clock()) -> (moment: GoldenHourMoment, phase: GoldenHourPhase)? {
        var byPhase: [GoldenHourPhase: [GoldenHourMoment]] = [:]
        for circle in circles {
            guard let m = currentMoment(for: circle.id, now: now) else { continue }
            byPhase[m.phase(at: now), default: []].append(m)
        }
        if let m = byPhase[.live]?.min(by: { $0.captureClosesAt < $1.captureClosesAt }) { return (m, .live) }
        if let m = byPhase[.viewing]?.min(by: { $0.wallClosesAt < $1.wallClosesAt }) { return (m, .viewing) }
        if let m = byPhase[.upcoming]?.min(by: { $0.fireAt < $1.fireAt }) { return (m, .upcoming) }
        return nil
    }

    // MARK: Attendance and streaks

    /// Consecutive days the circle showed up — at least one member posted —
    /// ending today when today already has a post. A day whose hour is
    /// over with nobody there ends the run; today still in play doesn't.
    func circleStreak(circleId: UUID, now: Date = GoldenHourService.clock()) -> Int {
        guard let settings = settingsByCircle[circleId] else { return 0 }
        let tz = TimeZone(identifier: settings.timeZone) ?? .current
        let days = Set(posts.filter { $0.circleId == circleId }.map(\.day))
        let today = GoldenHourSchedule.dayKey(for: now, timeZone: tz)
        var offset = 0
        if !days.contains(today) {
            if let m = currentMoment(for: circleId, now: now), m.day == today, m.phase(at: now) == .over {
                return 0
            }
            offset = 1
        }
        var count = 0
        while days.contains(GoldenHourSchedule.dayKey(for: now.addingTimeInterval(TimeInterval(-offset * 86_400)), timeZone: tz)) {
            count += 1
            offset += 1
        }
        return count
    }

    // MARK: Turns mode

    /// True when this person is today's picker and hasn't picked yet —
    /// the only member who is asked.
    func isAskedToPick(circleId: UUID, userId: String, now: Date = GoldenHourService.clock()) -> Bool {
        guard todaysPicker(for: circleId, now: now)?.id == userId else { return false }
        return !hasPickToday(for: circleId, now: now)
    }

    /// Today's picked time as this viewer may see it: the picker always;
    /// everyone else only once it has fired.
    func visiblePickMinute(circleId: UUID, viewer: String, now: Date = GoldenHourService.clock()) -> Int? {
        guard let settings = settingsByCircle[circleId], settings.mode == .turns else { return nil }
        let tz = TimeZone(identifier: settings.timeZone) ?? .current
        let day = GoldenHourSchedule.dayKey(for: now, timeZone: tz)
        guard let pick = picks["\(circleId.uuidString)#\(day)"] else { return nil }
        if pick.pickerId == viewer { return pick.fireMinute }
        guard let fire = GoldenHourSchedule.fireDate(day: day, minute: pick.fireMinute, timeZone: tz),
              now >= fire else { return nil }
        return pick.fireMinute
    }

    /// Record a pick read from the server (or made on this device).
    func setPick(_ pick: GoldenHourPick) {
        picks["\(pick.circleId.uuidString)#\(pick.day)"] = pick
    }
}

// MARK: - The strict camera

/// The Golden Hour camera's rules: tap for a photo, hold for a clip of at
/// most 10 s, no editor, and nothing after the 5-minute window.
enum GoldenCapture {
    static let maxClipSeconds: Double = 10
    /// A press shorter than this is a tap (a photo); longer starts a clip.
    static let holdThreshold: TimeInterval = 0.22
    /// What the shutter says once the window has shut. Calm, not a verdict.
    static let closedCopy = "The window has closed. Tomorrow's hour is yours."

    enum Shot: Equatable {
        case photo
        case clip(seconds: Double)
    }

    /// What a press of this length produces.
    static func shot(forPressOf seconds: TimeInterval) -> Shot {
        seconds < holdThreshold ? .photo : .clip(seconds: min(seconds, maxClipSeconds))
    }

    enum Shutter: Equatable {
        case open(remaining: TimeInterval)
        case closed(copy: String)
    }

    /// The shutter at `now`: open inside the 5 minutes from fire, closed after.
    static func shutter(for moment: GoldenHourMoment, now: Date) -> Shutter {
        guard now >= moment.fireAt, now < moment.captureClosesAt else { return .closed(copy: closedCopy) }
        return .open(remaining: moment.captureClosesAt.timeIntervalSince(now))
    }
}
