import Foundation
import SwiftUI

// MARK: - SAME SKY MOMENTS
// Finds upcoming windows when both people share something in the sky:
//   • moon      — the Moon is up and it's dark in both cities
//   • golden    — golden hour in both cities at once (both sunsets or both sunrises)
//   • opposite  — one person's sunset is the other's sunrise
// Pure astronomy (no network), checked against the hourly forecast for clouds.

struct SkyMoment: Identifiable, Equatable {
    enum Kind: String { case moon, golden, opposite }

    let kind: Kind
    let start: Date
    let end: Date
    /// Golden/opposite: true when *my* sun is setting.
    let mySunSetting: Bool
    /// Moon only: fraction of the disc lit (0–1).
    let moonLit: Double
    /// nil when the forecast doesn't reach this far.
    let myClear: Bool?
    let herClear: Bool?

    var id: String { "\(kind.rawValue)-\(Int(start.timeIntervalSince1970))" }
    var clearForBoth: Bool { myClear == true && herClear == true }
    func isActive(at now: Date = Date()) -> Bool { start <= now && now < end }

    var icon: String {
        switch kind {
        case .moon:     return "moon.stars.fill"
        case .golden:   return mySunSetting ? "sunset.fill" : "sunrise.fill"
        case .opposite: return "sun.horizon.fill"
        }
    }

    func title(partner: String) -> String {
        let theirs = partner.isEmpty || partner == "Them" || partner == "them" ? "their" : "\(partner)'s"
        switch kind {
        case .moon:
            return "Moon up for you both"
        case .golden:
            return mySunSetting ? "Sunset together" : "Sunrise together"
        case .opposite:
            return mySunSetting ? "Your sunset, \(theirs) sunrise" : "Your sunrise, \(theirs) sunset"
        }
    }
}

enum SkyMoments {
    private static let step: TimeInterval = 5 * 60

    /// Moments overlapping [now, now + hours]. Empty when the two cities are effectively the same place.
    static func upcoming(myLat: Double, myLon: Double, herLat: Double, herLon: Double,
                         myHourly: [HourlyWeather], herHourly: [HourlyWeather],
                         from now: Date = Date(), hours: Double = 36) -> [SkyMoment] {
        guard !(herLat == 0 && herLon == 0),
              haversineKm(lat1: myLat, lon1: myLon, lat2: herLat, lon2: herLon) > 50 else { return [] }

        // Classify each 5-minute sample, then merge consecutive samples into windows.
        struct Sample { let kind: SkyMoment.Kind?; let mySetting: Bool }
        func classify(_ t: Date) -> Sample {
            let mySun  = SunMath.altitudeDegrees(lat: myLat,  lon: myLon,  at: t)
            let herSun = SunMath.altitudeDegrees(lat: herLat, lon: herLon, at: t)
            if mySun < -6 && herSun < -6 {
                let up = MoonMath.altitudeDegrees(lat: myLat,  lon: myLon,  at: t) > 5
                      && MoonMath.altitudeDegrees(lat: herLat, lon: herLon, at: t) > 5
                return Sample(kind: up ? .moon : nil, mySetting: false)
            }
            let golden: ClosedRange<Double> = -2...6
            guard golden.contains(mySun), golden.contains(herSun) else { return Sample(kind: nil, mySetting: false) }
            let later = t.addingTimeInterval(step)
            let mySetting  = SunMath.altitudeDegrees(lat: myLat,  lon: myLon,  at: later) < mySun
            let herSetting = SunMath.altitudeDegrees(lat: herLat, lon: herLon, at: later) < herSun
            return Sample(kind: mySetting == herSetting ? .golden : .opposite, mySetting: mySetting)
        }

        var moments: [SkyMoment] = []
        var runStart: Date?
        var runSample: Sample?
        let end = now.addingTimeInterval(hours * 3600)
        var t = now
        while t <= end {
            let s = classify(t)
            if s.kind != runSample?.kind || s.mySetting != runSample?.mySetting {
                if let rs = runStart, let r = runSample, let kind = r.kind {
                    if let m = makeMoment(kind: kind, start: rs, end: t, mySetting: r.mySetting,
                                          myHourly: myHourly, herHourly: herHourly) {
                        moments.append(m)
                    }
                }
                runStart = s.kind == nil ? nil : t
                runSample = s
            }
            t = t.addingTimeInterval(step)
        }
        if let rs = runStart, let r = runSample, let kind = r.kind,
           let m = makeMoment(kind: kind, start: rs, end: t, mySetting: r.mySetting,
                              myHourly: myHourly, herHourly: herHourly) {
            moments.append(m)
        }
        return moments
    }

    private static func makeMoment(kind: SkyMoment.Kind, start: Date, end: Date, mySetting: Bool,
                                   myHourly: [HourlyWeather], herHourly: [HourlyWeather]) -> SkyMoment? {
        let minLength: TimeInterval = kind == .moon ? 20 * 60 : 10 * 60
        guard end.timeIntervalSince(start) >= minLength else { return nil }
        let mid = start.addingTimeInterval(end.timeIntervalSince(start) / 2)
        let lit = kind == .moon ? MoonMath.illumination(at: mid) : 0
        // A sliver of moon isn't worth pointing out
        if kind == .moon && lit < 0.15 { return nil }
        return SkyMoment(kind: kind, start: start, end: end, mySunSetting: mySetting, moonLit: lit,
                         myClear: isClear(myHourly, at: mid), herClear: isClear(herHourly, at: mid))
    }

    /// Clear or mostly clear in the forecast hour nearest `date`; nil if the forecast doesn't cover it.
    static func isClear(_ hourly: [HourlyWeather], at date: Date) -> Bool? {
        let t = date.timeIntervalSince1970
        guard let h = hourly.min(by: { abs($0.dt - t) < abs($1.dt - t) }), abs(h.dt - t) <= 3600,
              let icon = h.weather.first?.icon else { return nil }
        return icon.hasPrefix("01") || icon.hasPrefix("02")
    }
}

// MARK: - SUN POSITION
// Low-precision solar position (accurate to ~0.1°), plenty for golden-hour windows.
enum SunMath {
    static func altitudeDegrees(lat: Double, lon: Double, at date: Date) -> Double {
        let deg = Double.pi / 180
        let d = date.timeIntervalSince1970 / 86_400 + 2440587.5 - 2451545.0   // days since J2000.0
        let g = (357.529 + 0.98560028 * d) * deg                              // mean anomaly
        let q = 280.459 + 0.98564736 * d                                      // mean longitude
        let L = (q + 1.915 * sin(g) + 0.020 * sin(2 * g)) * deg               // ecliptic longitude
        let e = (23.439 - 0.00000036 * d) * deg                               // obliquity
        let ra  = atan2(cos(e) * sin(L), cos(L))
        let dec = asin(sin(e) * sin(L))
        let gmst = (280.46061837 + 360.98564736629 * d) * deg
        let ha = gmst + lon * deg - ra
        let latR = lat * deg
        return asin(sin(latR) * sin(dec) + cos(latR) * cos(dec) * cos(ha)) / deg
    }
}

// MARK: - SAME SKY CARD
struct SameSkyCard: View {
    let moments:       [SkyMoment]
    let partnerName:   String
    let herCity:       String
    let herTimeZone:   TimeZone
    let myAccent:      Color
    let partnerAccent: Color

    @AppStorage("use24HourClock") private var use24h = false

    private let gold = Color(red: 1.0, green: 0.80, blue: 0.45)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(gold)
                Text("SAME SKY")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
                    .tracking(0.5)
                Spacer()
                Text("Next 36 hours")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.3))
            }

            if moments.isEmpty {
                Text("No shared sky moments coming up. When the Moon or golden hour lines up for you both, it'll show here.")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(moments.prefix(3).enumerated()), id: \.element.id) { i, m in
                    if i > 0 { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5) }
                    row(m)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [gold.opacity(0.10), partnerAccent.opacity(0.08)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func row(_ m: SkyMoment) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(gold.opacity(0.15)).frame(width: 36, height: 36)
                Image(systemName: m.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(gold)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(m.title(partner: partnerName))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if m.isActive() {
                        Text("NOW")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(.black)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(gold).clipShape(Capsule())
                    }
                }
                Text(timeLine(m))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                Text(skyLine(m))
                    .font(.system(size: 11, weight: .regular, design: .rounded))
                    .foregroundColor(m.clearForBoth ? Color(red: 0.55, green: 0.9, blue: 0.65) : .white.opacity(0.4))
            }
            Spacer(minLength: 0)
        }
    }

    private func timeLine(_ m: SkyMoment) -> String {
        let mine = DateFormatter()
        mine.dateFormat = use24h ? "HH:mm" : "h:mm a"
        let theirs = DateFormatter()
        theirs.dateFormat = mine.dateFormat
        theirs.timeZone = herTimeZone
        let day = Calendar.current.isDateInToday(m.start) ? "" :
                  Calendar.current.isDateInTomorrow(m.start) ? "Tomorrow " : ""
        let sameZone = herTimeZone.secondsFromGMT(for: m.start) == TimeZone.current.secondsFromGMT(for: m.start)
        let base = "\(day)\(mine.string(from: m.start))–\(mine.string(from: m.end))"
        return sameZone ? base : "\(base) · \(theirs.string(from: m.start)) in \(herCity)"
    }

    private func skyLine(_ m: SkyMoment) -> String {
        var parts: [String] = []
        if m.kind == .moon { parts.append("\(Int((m.moonLit * 100).rounded()))% lit") }
        switch (m.myClear, m.herClear) {
        case (true, true):   parts.append("Clear in both cities")
        case (false, true):  parts.append("Clouds may hide it for you")
        case (true, false):  parts.append("Clouds may hide it in \(herCity)")
        case (false, false): parts.append("Cloudy in both cities")
        default:             break
        }
        return parts.joined(separator: " · ")
    }
}
