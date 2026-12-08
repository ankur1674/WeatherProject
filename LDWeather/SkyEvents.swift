import Foundation

// MARK: - NIGHT SKY EVENTS
// Meteor showers, lunar eclipses and auroras that BOTH people can see from their
// own city. Meteor showers and eclipses are pure astronomy (no network); aurora
// chances come from NOAA's free 3-day Kp forecast (see AuroraForecast).
//
// "Both can see it" means, for each city on its own:
//   • meteor shower — a dark hour (Sun below −12°) on the peak night with the radiant
//     at least 15° up
//   • lunar eclipse — the Moon is up (and the Sun down) within an hour of greatest eclipse
//   • aurora        — a dark forecast slot where the predicted Kp reaches that city's
//     geomagnetic latitude

struct SkyEvent: Identifiable, Equatable {
    enum Kind: String { case meteor, eclipse, aurora }

    let kind: Kind
    /// Stable per event (also used for notification ids).
    let key: String
    let title: String
    /// One short line about the event itself, e.g. "Up to 150 an hour at its peak".
    let detail: String
    /// Best moment to look, for each person.
    let myTime: Date
    let herTime: Date
    /// Fraction of the Moon lit at my best time (0–1).
    let moonLit: Double
    /// True when a bright Moon is up and will wash out fainter meteors.
    let moonInTheWay: Bool
    /// Clear or mostly clear in the forecast; nil when the forecast doesn't reach that far.
    let myClear: Bool?
    let herClear: Bool?

    var id: String { key }
    var clearForBoth: Bool { myClear == true && herClear == true }

    var icon: String {
        switch kind {
        case .meteor:  return "sparkles"
        case .eclipse: return "moonphase.full.moon"
        case .aurora:  return "wind"
        }
    }
}

/// One 3-hour slot of NOAA's planetary Kp forecast.
struct KpSlot: Codable, Equatable {
    let start: Date
    let kp: Double
}

enum SkyEvents {

    // MARK: Catalogues

    struct Shower {
        let name: String
        let month: Int, day: Int      // peak date (UTC); shifts by about a day year to year
        let raDeg: Double, decDeg: Double
        let zhr: Int                  // meteors an hour at peak under ideal skies
    }

    /// The major annual showers (IMO working list).
    static let showers: [Shower] = [
        Shower(name: "Quadrantid",    month: 1,  day: 4,  raDeg: 230, decDeg: 49,  zhr: 110),
        Shower(name: "Lyrid",         month: 4,  day: 22, raDeg: 271, decDeg: 34,  zhr: 18),
        Shower(name: "Eta Aquariid",  month: 5,  day: 6,  raDeg: 338, decDeg: -1,  zhr: 50),
        Shower(name: "Perseid",       month: 8,  day: 13, raDeg: 48,  decDeg: 58,  zhr: 100),
        Shower(name: "Orionid",       month: 10, day: 21, raDeg: 95,  decDeg: 16,  zhr: 20),
        Shower(name: "Leonid",        month: 11, day: 17, raDeg: 153, decDeg: 22,  zhr: 15),
        Shower(name: "Geminid",       month: 12, day: 14, raDeg: 112, decDeg: 33,  zhr: 150),
    ]

    struct Eclipse {
        let greatest: Date            // greatest eclipse, UTC
        let total: Bool
        let umbralMagnitude: Double
    }

    /// Partial and total lunar eclipses 2027–2030 (NASA / EclipseWise, Fred Espenak).
    /// Penumbral-only eclipses are left out: the shading is too faint to notice.
    static let eclipses: [Eclipse] = [
        Eclipse(greatest: utc(2028, 1, 12, 4, 14),   total: false, umbralMagnitude: 0.066),
        Eclipse(greatest: utc(2028, 7, 6, 18, 20),   total: false, umbralMagnitude: 0.389),
        Eclipse(greatest: utc(2028, 12, 31, 16, 52), total: true,  umbralMagnitude: 1.246),
        Eclipse(greatest: utc(2029, 6, 26, 3, 22),   total: true,  umbralMagnitude: 1.844),
        Eclipse(greatest: utc(2029, 12, 20, 22, 42), total: true,  umbralMagnitude: 1.117),
        Eclipse(greatest: utc(2030, 6, 15, 18, 33),  total: false, umbralMagnitude: 0.503),
    ]

    // MARK: Upcoming

    /// Events both cities can see, soonest first. Empty when the two cities are effectively the same place.
    /// - Parameters:
    ///   - kp: NOAA Kp forecast slots (may be empty: no aurora events then).
    ///   - myClear/herClear: cloud check for a moment (nil when the forecast doesn't reach it).
    static func upcoming(myLat: Double, myLon: Double, herLat: Double, herLon: Double,
                         kp: [KpSlot],
                         myClear: (Date) -> Bool?, herClear: (Date) -> Bool?,
                         from now: Date = Date(), days: Double = 120) -> [SkyEvent] {
        guard !(herLat == 0 && herLon == 0),
              haversineKm(lat1: myLat, lon1: myLon, lat2: herLat, lon2: herLon) > 50 else { return [] }
        let horizon = now.addingTimeInterval(days * 86_400)
        var events: [SkyEvent] = []

        // Meteor showers — this year's and next year's peaks
        let year = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: now).year ?? 2026
        for y in [year, year + 1] {
            for s in showers {
                let peak = utc(y, s.month, s.day, 6, 0)
                guard peak.addingTimeInterval(18 * 3600) > now, peak < horizon else { continue }
                guard let mine = bestMeteorTime(s, lat: myLat, lon: myLon, around: peak, after: now),
                      let hers = bestMeteorTime(s, lat: herLat, lon: herLon, around: peak, after: now) else { continue }
                let lit = MoonMath.illumination(at: mine)
                let moonUp = MoonMath.altitudeDegrees(lat: myLat, lon: myLon, at: mine) > 0
                events.append(SkyEvent(
                    kind: .meteor, key: "meteor-\(s.name)-\(y)",
                    title: "\(s.name) meteor shower",
                    detail: "Up to \(s.zhr) an hour at its peak, under dark skies",
                    myTime: mine, herTime: hers, moonLit: lit, moonInTheWay: moonUp && lit > 0.5,
                    myClear: myClear(mine), herClear: herClear(hers)))
            }
        }

        // Lunar eclipses
        for e in eclipses where e.greatest.addingTimeInterval(3600) > now && e.greatest < horizon {
            guard let mine = eclipseViewTime(e, lat: myLat, lon: myLon, after: now),
                  let hers = eclipseViewTime(e, lat: herLat, lon: herLon, after: now) else { continue }
            let pct = Int((min(e.umbralMagnitude, 1) * 100).rounded())
            events.append(SkyEvent(
                kind: .eclipse, key: "eclipse-\(Int(e.greatest.timeIntervalSince1970))",
                title: e.total ? "Total lunar eclipse" : "Partial lunar eclipse",
                detail: e.total ? "The Moon turns a deep red while it's in Earth's shadow"
                                : "Earth's shadow covers about \(pct)% of the Moon",
                myTime: mine, herTime: hers, moonLit: 1, moonInTheWay: false,
                myClear: myClear(mine), herClear: herClear(hers)))
        }

        // Aurora — first forecast slot where both cities are dark and inside the oval
        if let a = auroraEvent(kp: kp, myLat: myLat, myLon: myLon, herLat: herLat, herLon: herLon, now: now) {
            events.append(SkyEvent(
                kind: .aurora, key: "aurora-\(Int(a.slot.start.timeIntervalSince1970))",
                title: "Aurora chance in both cities",
                detail: "Geomagnetic storm forecast (Kp \(String(format: "%.0f", a.slot.kp.rounded(.down)))). Look \(myLat < 0 ? "south" : "north"), away from city lights",
                myTime: a.mine, herTime: a.hers,
                moonLit: MoonMath.illumination(at: a.mine), moonInTheWay: false,
                myClear: myClear(a.mine), herClear: herClear(a.hers)))
        }

        return events.sorted { $0.myTime < $1.myTime }
    }

    // MARK: Meteor visibility

    /// Darkest-sky moment with the radiant highest, within ±24 h of the peak. nil if never ≥15° up in the dark.
    static func bestMeteorTime(_ s: Shower, lat: Double, lon: Double, around peak: Date, after now: Date) -> Date? {
        var best: (t: Date, score: Double)?
        var t = max(peak.addingTimeInterval(-24 * 3600), now)
        let end = peak.addingTimeInterval(24 * 3600)
        while t <= end {
            if SunMath.altitudeDegrees(lat: lat, lon: lon, at: t) < -12 {
                let alt = altitude(raDeg: s.raDeg, decDeg: s.decDeg, lat: lat, lon: lon, at: t)
                // Prefer the night nearest the peak: a small penalty for distance from it
                let score = alt - abs(t.timeIntervalSince(peak)) / 3600 * 0.5
                if alt >= 15, score > (best.map { $0.score } ?? -.infinity) { best = (t, score) }
            }
            t = t.addingTimeInterval(15 * 60)
        }
        return best?.t
    }

    // MARK: Eclipse visibility

    /// Moment nearest greatest eclipse (±1 h) when the Moon is up and the Sun is down.
    static func eclipseViewTime(_ e: Eclipse, lat: Double, lon: Double, after now: Date) -> Date? {
        let offsets: [TimeInterval] = [0, -600, 600, -1200, 1200, -1800, 1800, -2400, 2400, -3000, 3000, -3600, 3600]
        for o in offsets {
            let t = e.greatest.addingTimeInterval(o)
            guard t > now else { continue }
            if MoonMath.altitudeDegrees(lat: lat, lon: lon, at: t) > 3,
               SunMath.altitudeDegrees(lat: lat, lon: lon, at: t) < -6 { return t }
        }
        return nil
    }

    // MARK: Aurora visibility

    /// Rough equatorward edge of where aurora can be seen (low on the horizon), in geomagnetic latitude.
    static func auroraBoundary(kp: Double) -> Double { 66 - 2.3 * kp }

    /// Geomagnetic (dipole) latitude. Pole position from IGRF-14 for 2025.
    static func geomagneticLatitude(lat: Double, lon: Double) -> Double {
        let deg = Double.pi / 180
        let poleLat = 80.8 * deg, poleLon = -72.8 * deg
        let la = lat * deg, lo = lon * deg
        let s = sin(la) * sin(poleLat) + cos(la) * cos(poleLat) * cos(lo - poleLon)
        return asin(max(-1, min(1, s))) / deg
    }

    static func canSeeAurora(kp: Double, lat: Double, lon: Double) -> Bool {
        kp >= 4 && abs(geomagneticLatitude(lat: lat, lon: lon)) >= auroraBoundary(kp: kp)
    }

    private static func auroraEvent(kp: [KpSlot], myLat: Double, myLon: Double, herLat: Double, herLon: Double,
                                    now: Date) -> (slot: KpSlot, mine: Date, hers: Date)? {
        for slot in kp.sorted(by: { $0.start < $1.start }) {
            let end = slot.start.addingTimeInterval(3 * 3600)
            guard end > now,
                  canSeeAurora(kp: slot.kp, lat: myLat, lon: myLon),
                  canSeeAurora(kp: slot.kp, lat: herLat, lon: herLon) else { continue }
            // A dark moment inside the slot for each city
            func dark(_ lat: Double, _ lon: Double) -> Date? {
                var t = max(slot.start, now)
                while t < end {
                    if SunMath.altitudeDegrees(lat: lat, lon: lon, at: t) < -12 { return t }
                    t = t.addingTimeInterval(15 * 60)
                }
                return nil
            }
            if let m = dark(myLat, myLon), let h = dark(herLat, herLon) { return (slot, m, h) }
        }
        return nil
    }

    // MARK: Astronomy helpers

    /// Altitude (degrees) of a fixed point on the sky (J2000 RA/Dec) at a place and time.
    static func altitude(raDeg: Double, decDeg: Double, lat: Double, lon: Double, at date: Date) -> Double {
        let deg = Double.pi / 180
        let d = date.timeIntervalSince1970 / 86_400 + 2440587.5 - 2451545.0
        let gmst = 280.46061837 + 360.98564736629 * d
        let ha = (gmst + lon - raDeg) * deg
        let latR = lat * deg, dec = decDeg * deg
        return asin(sin(latR) * sin(dec) + cos(latR) * cos(dec) * cos(ha)) / deg
    }

    static func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date {
        var c = DateComponents()
        c.year = y; c.month = m; c.day = d; c.hour = h; c.minute = min
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal.date(from: c) ?? Date.distantPast
    }
}

// MARK: - AURORA FORECAST (NOAA SWPC, free, no key)
// Products changed from header-row arrays to objects in March 2026; both are parsed.
enum AuroraForecast {
    private static let url = URL(string: "https://services.swpc.noaa.gov/products/noaa-planetary-k-index-forecast.json")!
    private static let cacheKey = "auroraKpCache"
    private static let cacheTimeKey = "auroraKpCacheTime"

    /// Forecast slots, cached for 3 hours. Returns the cache (or empty) when offline.
    static func slots() async -> [KpSlot] {
        let ud = UserDefaults.standard
        let cached = (ud.data(forKey: cacheKey)).flatMap { try? JSONDecoder().decode([KpSlot].self, from: $0) } ?? []
        if Date().timeIntervalSince1970 - ud.double(forKey: cacheTimeKey) < 3 * 3600, !cached.isEmpty { return cached }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 15
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return cached }
            let fresh = parse(data)
            guard !fresh.isEmpty else { return cached }
            if let enc = try? JSONEncoder().encode(fresh) { ud.set(enc, forKey: cacheKey) }
            ud.set(Date().timeIntervalSince1970, forKey: cacheTimeKey)
            return fresh
        } catch {
            return cached
        }
    }

    static func parse(_ data: Data) -> [KpSlot] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return [] }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        func date(_ s: String) -> Date? {
            for fmt in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss'Z'"] {
                f.dateFormat = fmt
                if let d = f.date(from: s) { return d }
            }
            return nil
        }
        func number(_ v: Any?) -> Double? {
            if let n = v as? NSNumber { return n.doubleValue }
            if let s = v as? String { return Double(s) }
            return nil
        }
        var out: [KpSlot] = []
        for row in json {
            if let obj = row as? [String: Any] {
                // New format: {"time_tag": "...", "kp": 2.67, "observed": "predicted", ...}
                if let t = (obj["time_tag"] as? String).flatMap(date), let kp = number(obj["kp"]) {
                    out.append(KpSlot(start: t, kp: kp))
                }
            } else if let arr = row as? [Any], arr.count >= 2 {
                // Old format: header row, then ["2026-12-08 00:00:00", "2.67", "observed", null]
                if let t = (arr[0] as? String).flatMap(date), let kp = number(arr[1]) {
                    out.append(KpSlot(start: t, kp: kp))
                }
            }
        }
        return out
    }
}
