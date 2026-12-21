//
//  SolarCalculatorTests.swift
//  FrisFocusTests
//
//  REQ-060: the sun's arc runs between real sunrise and sunset (NOAA),
//  falling back to 6:30 / 20:30 when location is denied, unknown or polar.
//
//  Reference times are the NOAA Solar Calculator's (computed with the
//  NOAA equations as implemented by the `astral` package; e.g. New York
//  on the 2026 June solstice: 05:25 / 20:30 EDT; London on the December
//  solstice: 08:04 / 15:53 GMT).
//

import CoreLocation
import XCTest
@testable import FrisFocus

final class SolarCalculatorTests: XCTestCase {

    private struct Case {
        let name: String
        let lat: Double
        let lon: Double
        let tz: String
        let y: Int, m: Int, d: Int
        let rise: (Int, Int, Int)
        let set: (Int, Int, Int)
    }

    private let cases: [Case] = [
        Case(name: "New York", lat: 40.7128, lon: -74.0060, tz: "America/New_York", y: 2026, m: 6, d: 21,
             rise: (5, 25, 17), set: (20, 30, 29)),
        Case(name: "London", lat: 51.5074, lon: -0.1278, tz: "Europe/London", y: 2026, m: 12, d: 21,
             rise: (8, 4, 6), set: (15, 53, 3)),
        Case(name: "Sydney", lat: -33.8688, lon: 151.2093, tz: "Australia/Sydney", y: 2026, m: 3, d: 20,
             rise: (6, 58, 9), set: (19, 6, 43)),
        Case(name: "Tokyo", lat: 35.6762, lon: 139.6503, tz: "Asia/Tokyo", y: 2026, m: 9, d: 23,
             rise: (5, 29, 57), set: (17, 37, 19)),
        Case(name: "Quito", lat: -0.1807, lon: -78.4678, tz: "America/Guayaquil", y: 2026, m: 1, d: 15,
             rise: (6, 19, 36), set: (18, 27, 6)),
        Case(name: "Reykjavik", lat: 64.1466, lon: -21.9426, tz: "Atlantic/Reykjavik", y: 2026, m: 6, d: 1,
             rise: (3, 23, 50), set: (23, 29, 39)),
        // The day clocks fall back: the day is 25 hours long.
        Case(name: "Los Angeles", lat: 34.0522, lon: -118.2437, tz: "America/Los_Angeles", y: 2026, m: 11, d: 1,
             rise: (6, 12, 55), set: (16, 59, 39)),
        Case(name: "Auckland", lat: -36.8485, lon: 174.7633, tz: "Pacific/Auckland", y: 2026, m: 12, d: 21,
             rise: (5, 58, 15), set: (20, 39, 19)),
    ]

    private func local(_ c: Case, _ hms: (Int, Int, Int)) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: c.tz)!
        return cal.date(from: DateComponents(year: c.y, month: c.m, day: c.d, hour: hms.0, minute: hms.1, second: hms.2))!
    }

    func testKnownLocations() throws {
        for c in cases {
            let tz = try XCTUnwrap(TimeZone(identifier: c.tz))
            // Ask from several moments of the local day; the answer is the same day's events.
            for hour in [0, 9, 13, 23] {
                let asked = local(c, (hour, 30, 0))
                let result = try XCTUnwrap(
                    SolarCalculator.sunriseSunset(for: asked, latitude: c.lat, longitude: c.lon, timeZone: tz),
                    "\(c.name) has a sunrise and sunset")
                XCTAssertEqual(result.sunrise.timeIntervalSince(local(c, c.rise)), 0, accuracy: 120,
                               "\(c.name) sunrise asked at \(hour):30")
                XCTAssertEqual(result.sunset.timeIntervalSince(local(c, c.set)), 0, accuracy: 120,
                               "\(c.name) sunset asked at \(hour):30")
            }

            // The sky uses those real times, and the sun sits mid-arc at solar noon-ish.
            let noon = local(c, (12, 0, 0))
            let sky = SunSky.make(now: noon, coordinate: CLLocationCoordinate2D(latitude: c.lat, longitude: c.lon), timeZone: tz)
            XCTAssertTrue(sky.usesRealCoordinate, c.name)
            XCTAssertEqual(sky.sunrise.timeIntervalSince(local(c, c.rise)), 0, accuracy: 120, c.name)
            XCTAssertEqual(sky.sunset.timeIntervalSince(local(c, c.set)), 0, accuracy: 120, c.name)
            XCTAssertEqual(SunSky.make(now: local(c, c.rise), coordinate: CLLocationCoordinate2D(latitude: c.lat, longitude: c.lon), timeZone: tz).dayProgress,
                           0, accuracy: 0.01, "\(c.name): the sun starts its arc at sunrise")
            XCTAssertEqual(SunSky.make(now: local(c, c.set), coordinate: CLLocationCoordinate2D(latitude: c.lat, longitude: c.lon), timeZone: tz).dayProgress,
                           1, accuracy: 0.01, "\(c.name): and ends it at sunset")
        }
    }

    func testFallbackTimes() throws {
        let tz = try XCTUnwrap(TimeZone(identifier: "Europe/Oslo"))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        func at(_ m: Int, _ d: Int, _ h: Int) -> Date {
            cal.date(from: DateComponents(year: 2026, month: m, day: d, hour: h))!
        }
        func assertFallback(_ sky: SunSky, _ day: Date, _ why: String, file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertFalse(sky.usesRealCoordinate, why, file: file, line: line)
            let rise = cal.dateComponents([.year, .month, .day, .hour, .minute], from: sky.sunrise)
            let set = cal.dateComponents([.year, .month, .day, .hour, .minute], from: sky.sunset)
            let d = cal.dateComponents([.year, .month, .day], from: day)
            XCTAssertEqual([rise.year, rise.month, rise.day, rise.hour, rise.minute], [d.year, d.month, d.day, 6, 30], why, file: file, line: line)
            XCTAssertEqual([set.year, set.month, set.day, set.hour, set.minute], [d.year, d.month, d.day, 20, 30], why, file: file, line: line)
        }

        // Location denied or not yet known: no coordinate.
        let ordinary = at(4, 14, 15)
        assertFallback(SunSky.make(now: ordinary, coordinate: nil, timeZone: tz), ordinary, "no coordinate")

        // Polar night and polar day in Tromsø: the sun never rises / never sets.
        let tromso = CLLocationCoordinate2D(latitude: 69.6492, longitude: 18.9553)
        let polarNight = at(12, 21, 12)
        let polarDay = at(6, 21, 12)
        XCTAssertNil(SolarCalculator.sunriseSunset(for: polarNight, latitude: tromso.latitude, longitude: tromso.longitude, timeZone: tz))
        XCTAssertNil(SolarCalculator.sunriseSunset(for: polarDay, latitude: tromso.latitude, longitude: tromso.longitude, timeZone: tz))
        assertFallback(SunSky.make(now: polarNight, coordinate: tromso, timeZone: tz), polarNight, "polar night")
        assertFallback(SunSky.make(now: polarDay, coordinate: tromso, timeZone: tz), polarDay, "polar day")

        // The fallback day still moves the sun: mid-way at 13:30.
        XCTAssertEqual(SunSky.make(now: at(4, 14, 13).addingTimeInterval(30 * 60), coordinate: nil, timeZone: tz).dayProgress,
                       0.5, accuracy: 0.001)

        // An ordinary Tromsø spring day is real again.
        XCTAssertTrue(SunSky.make(now: ordinary, coordinate: tromso, timeZone: tz).usesRealCoordinate)
    }
}
