import Foundation

// Local, keyless moon calculations — replaces the OpenWeather moon fields
// (moon_phase, moonrise, moonset) so weather can come from keyless sources.
//
// Phase uses the synodic month from a known new-moon epoch (exact to well under
// a day). Rise/set sample the Moon's altitude across the day and interpolate the
// horizon crossings (Meeus low-precision position; accurate to a few minutes).
enum MoonMath {
    private static let synodic = 29.530588853        // mean synodic month (days)
    private static let refNewMoon = 947182440.0      // 2000-01-06 18:14 UTC, a known new moon (epoch seconds)

    /// Illuminated phase in the OpenWeather convention:
    /// 0 & 1 = new, 0.25 = first quarter, 0.5 = full, 0.75 = last quarter.
    static func phase(at date: Date = Date()) -> Double {
        let days = (date.timeIntervalSince1970 - refNewMoon) / 86_400.0
        var p = (days / synodic).truncatingRemainder(dividingBy: 1)
        if p < 0 { p += 1 }
        return p
    }

    /// (moonrise, moonset) as epoch seconds for the UTC calendar day containing `date`,
    /// at the given location. Either may be nil (the Moon can skip a rise or set on a day).
    static func riseSet(lat: Double, lon: Double, date: Date = Date()) -> (rise: TimeInterval?, set: TimeInterval?) {
        // Start of the UTC day
        let dayStart = floor(date.timeIntervalSince1970 / 86_400) * 86_400
        let h0 = 0.125 * .pi / 180        // target altitude at rise/set (parallax + refraction), radians

        var rise: TimeInterval?, set: TimeInterval?
        var prevAlt = altitude(lat: lat, lon: lon, epoch: dayStart) - h0
        let step = 600.0                  // 10-minute sampling
        var t = dayStart + step
        while t <= dayStart + 86_400 {
            let alt = altitude(lat: lat, lon: lon, epoch: t) - h0
            if prevAlt < 0, alt >= 0, rise == nil {            // crossing upward → rise
                rise = interpolateCrossing(lat: lat, lon: lon, t0: t - step, t1: t, h0: h0)
            } else if prevAlt >= 0, alt < 0, set == nil {      // crossing downward → set
                set = interpolateCrossing(lat: lat, lon: lon, t0: t - step, t1: t, h0: h0)
            }
            prevAlt = alt
            t += step
        }
        return (rise, set)
    }

    /// Moon altitude above the horizon in degrees.
    static func altitudeDegrees(lat: Double, lon: Double, at date: Date) -> Double {
        altitude(lat: lat, lon: lon, epoch: date.timeIntervalSince1970) * 180 / .pi
    }

    /// SF Symbol for a phase in the OpenWeather convention (0 new, 0.5 full).
    static func symbolName(phase: Double) -> String {
        switch phase {
        case 0..<0.03, 0.97...1:  return "moonphase.new.moon"
        case 0.03..<0.22:         return "moonphase.waxing.crescent"
        case 0.22..<0.28:         return "moonphase.first.quarter"
        case 0.28..<0.47:         return "moonphase.waxing.gibbous"
        case 0.47..<0.53:         return "moonphase.full.moon"
        case 0.53..<0.72:         return "moonphase.waning.gibbous"
        case 0.72..<0.78:         return "moonphase.last.quarter"
        default:                  return "moonphase.waning.crescent"
        }
    }

    /// Fraction of the disc lit (0 = new, 1 = full).
    static func illumination(at date: Date = Date()) -> Double {
        (1 - cos(2 * .pi * phase(at: date))) / 2
    }

    // MARK: - Position

    // Refine a bracketed crossing with a few bisection steps.
    private static func interpolateCrossing(lat: Double, lon: Double, t0: TimeInterval, t1: TimeInterval, h0: Double) -> TimeInterval {
        var lo = t0, hi = t1
        for _ in 0..<8 {
            let mid = (lo + hi) / 2
            if (altitude(lat: lat, lon: lon, epoch: lo) - h0) * (altitude(lat: lat, lon: lon, epoch: mid) - h0) <= 0 {
                hi = mid
            } else {
                lo = mid
            }
        }
        return (lo + hi) / 2
    }

    /// Moon altitude (radians) at a location and time.
    private static func altitude(lat: Double, lon: Double, epoch: TimeInterval) -> Double {
        let d = julianDay(epoch) - 2451545.0            // days since J2000.0
        let (ra, dec) = equatorial(d: d)
        let gmst = 280.16 + 360.9856235 * d             // Greenwich mean sidereal time (deg)
        let lst = (gmst + lon) * .pi / 180              // local sidereal time (rad)
        let ha = lst - ra                               // hour angle (rad)
        let latR = lat * .pi / 180
        return asin(sin(latR) * sin(dec) + cos(latR) * cos(dec) * cos(ha))
    }

    // Low-precision geocentric equatorial coordinates of the Moon (radians).
    private static func equatorial(d: Double) -> (ra: Double, dec: Double) {
        let deg = Double.pi / 180
        // Fundamental arguments (degrees)
        let L = 218.316 + 13.176396 * d                 // mean longitude
        let M = 134.963 + 13.064993 * d                 // mean anomaly
        let F = 93.272 + 13.229350 * d                  // argument of latitude
        // Ecliptic longitude, latitude (degrees)
        let lambda = L + 6.289 * sin(M * deg)
        let beta   = 5.128 * sin(F * deg)
        let lamR = lambda * deg, betR = beta * deg
        let obl = 23.4397 * deg                         // obliquity of the ecliptic
        let ra = atan2(sin(lamR) * cos(obl) - tan(betR) * sin(obl), cos(lamR))
        let dec = asin(sin(betR) * cos(obl) + cos(betR) * sin(obl) * sin(lamR))
        return (ra, dec)
    }

    private static func julianDay(_ epoch: TimeInterval) -> Double {
        epoch / 86_400.0 + 2440587.5
    }
}
