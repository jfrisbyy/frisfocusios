//
//  SunSky.swift
//  FrisFocus
//
//  A pure value that captures everything about "where the sun is and how
//  the sky looks right now". Built from the current time + optional
//  device coordinate. Views can re-create it on every render — there's
//  no internal state and no notification mechanism.
//
//  Day progress runs 0 at sunrise → 1 at sunset. Before sunrise or after
//  sunset we clamp, so the sky reads as dawn or dusk respectively.
//

import CoreLocation
import Foundation
import SwiftUI

struct SunSky {
    /// Current device time. Drives both palette and sun position.
    let currentTime: Date

    /// Sunrise / sunset for `currentTime`. Real if a coordinate was
    /// available; otherwise the 6:30 / 20:30 fallback for this day.
    let sunrise: Date
    let sunset: Date

    /// Whether the times came from real geo data or the fallback.
    let usesRealCoordinate: Bool

    // MARK: - Factories

    /// Build a SunSky for the given time, using the coordinate if
    /// available. Silently falls back to fixed 6:30 / 20:30 on failure.
    static func make(now: Date, coordinate: CLLocationCoordinate2D?, timeZone: TimeZone = .current) -> SunSky {
        let (sunrise, sunset, real) = sunTimes(now: now, coordinate: coordinate, timeZone: timeZone)
        return SunSky(
            currentTime: now,
            sunrise: sunrise,
            sunset: sunset,
            usesRealCoordinate: real
        )
    }

    /// The fixed day used whenever real times aren't available.
    static let fallbackSunrise = (hour: 6, minute: 30)
    static let fallbackSunset = (hour: 20, minute: 30)

    /// Sunrise and sunset for the local day of `now`: real (NOAA) times
    /// when a coordinate is known and the sun rises and sets there that
    /// day; otherwise 6:30 / 20:30 (location denied, not yet known, or a
    /// polar day / night).
    static func sunTimes(
        now: Date,
        coordinate: CLLocationCoordinate2D?,
        timeZone: TimeZone = .current
    ) -> (sunrise: Date, sunset: Date, real: Bool) {
        if let coord = coordinate,
           let result = SolarCalculator.sunriseSunset(
            for: now,
            latitude: coord.latitude,
            longitude: coord.longitude,
            timeZone: timeZone
           ),
           isSane(sunrise: result.sunrise, sunset: result.sunset) {
            return (result.sunrise, result.sunset, true)
        }

        // Fallback: 6:30 AM → 8:30 PM local for the same calendar day.
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let day = cal.dateComponents([.year, .month, .day], from: now)

        var rise = day
        rise.hour = fallbackSunrise.hour
        rise.minute = fallbackSunrise.minute

        var set = day
        set.hour = fallbackSunset.hour
        set.minute = fallbackSunset.minute

        let sunrise = cal.date(from: rise) ?? now
        let sunset = cal.date(from: set) ?? now.addingTimeInterval(14 * 3600)
        return (sunrise, sunset, false)
    }

    /// Guards against a degenerate geo result (sunset before sunrise, or
    /// an impossible day length) freezing the sky — if the calculator
    /// ever produces one, callers fall back to the fixed times instead.
    private static func isSane(sunrise: Date, sunset: Date) -> Bool {
        let span = sunset.timeIntervalSince(sunrise)
        return span > 2 * 3600 && span < 23 * 3600
    }

    // MARK: - Day progress

    /// 0 at sunrise, 1 at sunset. Clamped before sunrise and after sunset
    /// so the sky reads as dawn / dusk respectively.
    var dayProgress: Double {
        let span = sunset.timeIntervalSince(sunrise)
        guard span > 0 else { return 0.5 }
        let elapsed = currentTime.timeIntervalSince(sunrise)
        return max(0.0, min(1.0, elapsed / span))
    }

    /// How often the home re-reads the clock and repaints the sky.
    static let refreshInterval: TimeInterval = 60
    /// After sunset the dusk sky settles into night over this long.
    static let duskFade: TimeInterval = 60 * 60
    /// Before sunrise the night sky lifts toward dawn over this long.
    static let dawnLead: TimeInterval = 45 * 60

    /// 0 through the day; ramps to 1 in the hour after sunset, holds
    /// through the night, and lifts back to 0 over the 45 minutes
    /// before sunrise.
    var nightness: Double {
        if currentTime >= sunset {
            return max(0, min(1, currentTime.timeIntervalSince(sunset) / Self.duskFade))
        }
        if currentTime < sunrise {
            return max(0, min(1, sunrise.timeIntervalSince(currentTime) / Self.dawnLead))
        }
        return 0
    }

    /// Stars and the moon belong to the night only.
    var starsOpacity: Double { nightness }
    var moonOpacity: Double { nightness }

    /// The palette interpolated to this exact moment: dawn, mid-morning,
    /// afternoon and dusk across the day, then night.
    var palette: SkyPalette {
        let day = SkyPalette.interpolated(progress: dayProgress)
        let night = nightness
        return night > 0 ? SkyPalette.lerp(day, .night, t: night) : day
    }

    // MARK: - Sun position

    /// Returns the sun's center position inside a Sun-zone frame of the
    /// given size.
    ///
    /// The sweep is intentionally wide so the sun visibly drifts across
    /// the sky as the day progresses:
    ///   x: ~8 % from left at sunrise → ~92 % at sunset (linear)
    ///   y: parabolic — low at sunrise/sunset, high at midday
    ///
    /// At midday the peak is pulled to a comfortable mid-upper position
    /// where the entire disc sits inside the visible Sun zone (clear of
    /// the Dynamic Island / status bar) while still leaving the score
    /// headline below it unobstructed. The score is nudged down at
    /// midday by `SunZoneView` so the two never collide.
    func sunPosition(in size: CGSize) -> CGPoint {
        let progress = dayProgress

        let xMin: CGFloat = size.width * 0.08
        let xMax: CGFloat = size.width * 0.92
        let x = xMin + (xMax - xMin) * CGFloat(progress)

        let yLow: CGFloat = size.height * 0.82
        let yHigh: CGFloat = size.height * 0.30
        let arcLift = sin(progress * .pi)
        let y = yLow - (yLow - yHigh) * CGFloat(arcLift)

        return CGPoint(x: x, y: y)
    }

    /// How close we are to solar noon — 0 at sunrise/sunset, 1 at midday.
    /// Matches `sin(dayProgress * π)`, the same curve that drives the
    /// sun's vertical position, so views can blend behaviour with the
    /// sun's height in the sky.
    var middayProximity: Double {
        sin(dayProgress * .pi)
    }
}

// MARK: - Environment

private struct SunSkyEnvironmentKey: EnvironmentKey {
    static let defaultValue: SunSky = .make(now: Date(), coordinate: nil)
}

extension EnvironmentValues {
    /// The current SunSky, propagated from HomeView to every Sun-zone
    /// child so they don't all need to recompute the palette themselves.
    var sunSky: SunSky {
        get { self[SunSkyEnvironmentKey.self] }
        set { self[SunSkyEnvironmentKey.self] = newValue }
    }
}
