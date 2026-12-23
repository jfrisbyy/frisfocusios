//
//  SunSkyTests.swift
//  FrisFocusTests
//
//  REQ-331: the sky follows the time of day. The palette moves through
//  dawn, mid-morning, afternoon and dusk, settles into night, stars and
//  the moon appear only at night, and the home repaints every 60 s.
//

import SwiftUI
import UIKit
import XCTest
@testable import FrisFocus

final class SunSkyTests: XCTestCase {

    private let tz = TimeZone(identifier: "UTC")!

    /// With no location the day runs 6:30 to 20:30, so 10:00 is a quarter
    /// of the way and 15:36 is 65 %.
    private func sky(_ hour: Int, _ minute: Int = 0) -> SunSky {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let now = cal.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: hour, minute: minute))!
        return SunSky.make(now: now, coordinate: nil, timeZone: tz)
    }

    private func rgb(_ color: Color) -> [Double] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return [Double(r), Double(g), Double(b)]
    }

    private func colors(_ p: SkyPalette) -> [Double] {
        let all: [Color] = p.skyStops + [p.sunCore, p.sunWarm, p.sunOuter, p.halo, p.mountainShadow,
                                         p.ridgeFar, p.ridgeMid, p.ridgeNear, p.foregroundBand]
        return all.flatMap(rgb)
    }

    private func distance(_ a: SkyPalette, _ b: SkyPalette) -> Double {
        zip(colors(a), colors(b)).map { ($0 - $1) * ($0 - $1) }.reduce(0, +).squareRoot()
    }

    func testPaletteByTime() {
        // The keyframes land at their times.
        XCTAssertLessThan(distance(sky(6, 30).palette, .dawn), 0.05, "sunrise is dawn")
        XCTAssertLessThan(distance(sky(10, 0).palette, .midMorning), 0.05, "10 AM is mid-morning")
        XCTAssertLessThan(distance(sky(15, 36).palette, .afternoon), 0.05, "mid-afternoon")
        XCTAssertLessThan(distance(sky(20, 30).palette, .dusk), 0.05, "sunset is dusk")
        XCTAssertLessThan(distance(sky(23, 30).palette, .night), 0.05, "late evening is night")
        XCTAssertLessThan(distance(sky(3, 0).palette, .night), 0.05, "before dawn is night")

        // In between, the palette is a true blend: nearer to each end than
        // the ends are to each other, and not equal to either.
        let blends: [(SunSky, SkyPalette, SkyPalette)] = [
            (sky(8, 15), .dawn, .midMorning),
            (sky(12, 48), .midMorning, .afternoon),
            (sky(18, 3), .afternoon, .dusk),
            (sky(21, 0), .dusk, .night),
            (sky(6, 0), .night, .dawn),
        ]
        for (moment, from, to) in blends {
            let mix = moment.palette
            let whole = distance(from, to)
            XCTAssertGreaterThan(distance(mix, from), 0.01)
            XCTAssertGreaterThan(distance(mix, to), 0.01)
            XCTAssertLessThan(distance(mix, from), whole, "\(moment.currentTime) is past the start")
            XCTAssertLessThan(distance(mix, to), whole, "\(moment.currentTime) is short of the end")
        }

        // Stars and the moon: night only.
        for day in [sky(6, 30), sky(8, 15), sky(10, 0), sky(12, 48), sky(15, 36), sky(18, 3), sky(20, 30)] {
            XCTAssertEqual(day.starsOpacity, 0, "no stars at \(day.currentTime)")
            XCTAssertEqual(day.moonOpacity, 0, "no moon at \(day.currentTime)")
        }
        for night in [sky(22, 0), sky(23, 30), sky(1, 0), sky(3, 0)] {
            XCTAssertEqual(night.starsOpacity, 1, accuracy: 0.001, "stars at \(night.currentTime)")
            XCTAssertEqual(night.moonOpacity, 1, accuracy: 0.001, "moon at \(night.currentTime)")
        }
        XCTAssertGreaterThan(sky(21, 0).starsOpacity, 0, "they fade in after dusk")
        XCTAssertLessThan(sky(21, 0).starsOpacity, 1)
    }

    func testRefreshInterval() {
        XCTAssertEqual(SunSky.refreshInterval, 60, "the home repaints the sky every 60 s")

        // One tick later the sky has actually moved.
        let now = sky(12, 0)
        let next = SunSky.make(now: now.currentTime.addingTimeInterval(SunSky.refreshInterval),
                               coordinate: nil, timeZone: tz)
        XCTAssertGreaterThan(next.dayProgress, now.dayProgress)
        XCTAssertGreaterThan(distance(now.palette, next.palette), 0)
    }
}
