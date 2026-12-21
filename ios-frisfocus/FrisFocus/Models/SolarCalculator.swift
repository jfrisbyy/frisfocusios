//
//  SolarCalculator.swift
//  FrisFocus
//
//  Pure-math sunrise / sunset times for a given coordinate and date,
//  using the NOAA solar calculator equations (Jean Meeus, "Astronomical
//  Algorithms"; the same math as NOAA's online Solar Calculator). Good to
//  well under a minute at ordinary latitudes, which is plenty for
//  choosing where to paint the sun.
//
//  Returns nil for polar days/nights where the sun never rises or never
//  sets — callers fall back to fixed 6:30 / 20:30 in that case.
//

import Foundation

nonisolated enum SolarCalculator {

    /// Sun's centre 0.833° below the horizon at rise/set (refraction plus
    /// the solar semi-diameter), as NOAA uses.
    private static let officialZenith: Double = 90.833

    /// Sunrise and sunset on the local calendar day of `date` in
    /// `timeZone` (the device's by default). Returns nil when the sun
    /// doesn't rise or set that day at this latitude.
    static func sunriseSunset(
        for date: Date,
        latitude: Double,
        longitude: Double,
        timeZone: TimeZone = .current
    ) -> (sunrise: Date, sunset: Date)? {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = timeZone
        let day = local.dateComponents([.year, .month, .day], from: date)
        guard let y = day.year, let m = day.month, let d = day.day else { return nil }

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        // 0h UT on the same calendar date; events are minutes from here
        // (negative or past 1440 when the local day straddles UTC days).
        guard let midnightUT = utc.date(from: DateComponents(year: y, month: m, day: d)) else { return nil }
        let jd = julianDay(year: y, month: m, day: d)

        guard let riseMin = eventMinutesUTC(rising: true, jd: jd, latitude: latitude, longitude: longitude),
              let setMin = eventMinutesUTC(rising: false, jd: jd, latitude: latitude, longitude: longitude)
        else { return nil }

        let sunrise = midnightUT.addingTimeInterval(riseMin * 60)
        let sunset = midnightUT.addingTimeInterval(setMin * 60)
        guard sunset > sunrise else { return nil }
        return (sunrise, sunset)
    }

    // MARK: - NOAA equations

    /// Minutes after 0h UT of `jd` at which the sun rises or sets, refined
    /// once at the event's own instant. nil in polar day / night.
    private static func eventMinutesUTC(rising: Bool, jd: Double, latitude: Double, longitude: Double) -> Double? {
        guard let first = eventMinutes(rising: rising, at: jd, jd0: jd, latitude: latitude, longitude: longitude) else {
            return nil
        }
        var minutes = first
        for _ in 0..<2 {
            guard let refined = eventMinutes(rising: rising, at: jd + minutes / 1440.0, jd0: jd,
                                             latitude: latitude, longitude: longitude) else { return nil }
            minutes = refined
        }
        return minutes
    }

    private static func eventMinutes(rising: Bool, at jd: Double, jd0: Double, latitude: Double, longitude: Double) -> Double? {
        let t = julianCentury(jd)
        let eqTime = equationOfTime(t)
        let declination = sunDeclination(t)
        guard var hourAngle = hourAngleSunrise(latitude: latitude, declination: declination) else { return nil }
        if !rising { hourAngle = -hourAngle }
        let delta = longitude + hourAngle.degrees
        return 720 - 4 * delta - eqTime
    }

    static func julianDay(year: Int, month: Int, day: Int) -> Double {
        var y = year, m = month
        if m <= 2 { y -= 1; m += 12 }
        let a = floor(Double(y) / 100)
        let b = 2 - a + floor(a / 4)
        return floor(365.25 * Double(y + 4716)) + floor(30.6001 * Double(m + 1)) + Double(day) + b - 1524.5
    }

    private static func julianCentury(_ jd: Double) -> Double { (jd - 2451545.0) / 36525.0 }

    private static func geomMeanLongSun(_ t: Double) -> Double {
        var l0 = 280.46646 + t * (36000.76983 + t * 0.0003032)
        l0 = l0.truncatingRemainder(dividingBy: 360)
        return l0 < 0 ? l0 + 360 : l0
    }

    private static func geomMeanAnomalySun(_ t: Double) -> Double {
        357.52911 + t * (35999.05029 - 0.0001537 * t)
    }

    private static func eccentricityEarthOrbit(_ t: Double) -> Double {
        0.016708634 - t * (0.000042037 + 0.0000001267 * t)
    }

    private static func sunEqOfCenter(_ t: Double) -> Double {
        let m = geomMeanAnomalySun(t).radians
        return sin(m) * (1.914602 - t * (0.004817 + 0.000014 * t))
            + sin(2 * m) * (0.019993 - 0.000101 * t)
            + sin(3 * m) * 0.000289
    }

    private static func sunApparentLong(_ t: Double) -> Double {
        let trueLong = geomMeanLongSun(t) + sunEqOfCenter(t)
        let omega = 125.04 - 1934.136 * t
        return trueLong - 0.00569 - 0.00478 * sin(omega.radians)
    }

    private static func obliquityCorrection(_ t: Double) -> Double {
        let seconds = 21.448 - t * (46.8150 + t * (0.00059 - t * 0.001813))
        let e0 = 23.0 + (26.0 + seconds / 60.0) / 60.0
        let omega = 125.04 - 1934.136 * t
        return e0 + 0.00256 * cos(omega.radians)
    }

    private static func sunDeclination(_ t: Double) -> Double {
        let e = obliquityCorrection(t).radians
        let lambda = sunApparentLong(t).radians
        return asin(sin(e) * sin(lambda)).degrees
    }

    /// Equation of time in minutes.
    private static func equationOfTime(_ t: Double) -> Double {
        let epsilon = obliquityCorrection(t).radians
        let l0 = geomMeanLongSun(t).radians
        let e = eccentricityEarthOrbit(t)
        let m = geomMeanAnomalySun(t).radians
        var y = tan(epsilon / 2)
        y *= y
        let eTime = y * sin(2 * l0)
            - 2 * e * sin(m)
            + 4 * e * y * sin(m) * cos(2 * l0)
            - 0.5 * y * y * sin(4 * l0)
            - 1.25 * e * e * sin(2 * m)
        return eTime.degrees * 4
    }

    /// Hour angle of sunrise in radians; nil when the sun stays above or
    /// below the horizon all day.
    private static func hourAngleSunrise(latitude: Double, declination: Double) -> Double? {
        let lat = latitude.radians
        let dec = declination.radians
        let arg = cos(officialZenith.radians) / (cos(lat) * cos(dec)) - tan(lat) * tan(dec)
        guard arg >= -1, arg <= 1 else { return nil }
        return acos(arg)
    }
}

// MARK: - Angle helpers

nonisolated private extension Double {
    var radians: Double { self * .pi / 180.0 }
    var degrees: Double { self * 180.0 / .pi }
}
