//
//  GoldenHourFixture.swift
//  FrisFocusTests
//
//  A GoldenHourService holding circles as `load` would leave them, for
//  rules that don't need the network, plus small time helpers.
//

import XCTest
@testable import FrisFocus

@MainActor
enum GoldenFixture {
    static func profile(_ id: String, _ name: String) -> RemoteProfile {
        let json = #"{"id":"\#(id)","name":"\#(name)"}"#
        return try! JSONDecoder().decode(RemoteProfile.self, from: Data(json.utf8))
    }

    /// One enabled circle.
    static func settings(_ id: UUID, _ mode: GoldenHourMode, minute: Int = 20 * 60,
                         tz: String = "America/Chicago") -> GoldenHourSettings {
        GoldenHourSettings(circleId: id, enabled: true, mode: mode, fireMinute: minute, timeZone: tz)
    }

    static func service(_ circles: [(id: UUID, name: String, settings: GoldenHourSettings, members: [String])]) -> GoldenHourService {
        let service = GoldenHourService()
        service.circles = circles.map { c in
            GoldenCircle(id: c.id, name: c.name,
                         members: c.members.map { profile($0, $0.capitalized) },
                         settings: c.settings)
        }
        service.settingsByCircle = Dictionary(uniqueKeysWithValues: circles.map { ($0.id, $0.settings) })
        return service
    }

    static func post(_ circleId: UUID, day: String, user: String, firedAt: Date, postedAt: Date? = nil) -> GoldenHourPost {
        GoldenHourPost(id: UUID(), circleId: circleId, day: day, userId: user, mediaPath: "\(circleId)/\(day)/\(user).jpg",
                       mediaKind: .photo, mediaDuration: nil, firedAt: firedAt,
                       postedAt: postedAt ?? firedAt.addingTimeInterval(60), secondsToSpare: 240)
    }

    /// An instant given as wall-clock time in a zone.
    static func instant(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0, tz: String) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: tz)!
        return cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }
}
