import SwiftUI
import Contacts
import ContactsUI
import WeatherKit
import SpriteKit
import MapKit
import Combine
import ActivityKit
import LinkPresentation
import Charts
import UIKit
import CoreLocation
import StoreKit
import UserNotifications

// MARK: - SUNRISE SYNC BAR (merged into sun arc section)
struct SunriseSyncBar: View {
    let mySunrise: TimeInterval
    let mySunset: TimeInterval
    let herSunrise: TimeInterval
    let herSunset: TimeInterval
    let myOffset: Int
    let herOffset: Int
    let myName: String
    let partnerName: String
    let myAccent: Color
    let partnerAccent: Color

    private func localHour(_ unix: TimeInterval, tz: Int) -> Double {
        let localUnix = unix + Double(tz)
        let secondsInDay = localUnix.truncatingRemainder(dividingBy: 86400)
        return max(0, secondsInDay / 3600)
    }

    private var mySetH:   Double { localHour(mySunset,  tz: myOffset) }
    private var herSetH:  Double { localHour(herSunset, tz: herOffset) }

    private var now: TimeInterval { Date().timeIntervalSince1970 }
    private var myInDaylight:  Bool { now >= mySunrise && now < mySunset }
    private var herInDaylight: Bool { now >= herSunrise && now < herSunset }
    private var sunsetDiffMins: Int { Int(abs(mySetH - herSetH) * 60) }

    private var nowH:   Double { localHour(now, tz: myOffset) }
    private var nowHer: Double { localHour(now, tz: herOffset) }

    private var myGoldenStart:  Double { mySetH  - 0.75 }
    private var herGoldenStart: Double { herSetH - 0.75 }

    private var myInGolden:  Bool { myInDaylight  && nowH   >= myGoldenStart  && nowH   < mySetH }
    private var herInGolden: Bool { herInDaylight && nowHer >= herGoldenStart && nowHer < herSetH }

    private var goldenMessage: String? {
        if myInGolden && herInGolden { return "Golden hour for both of you — perfect selfie light ✨" }
        if myInGolden  { return "Golden hour in your city — perfect light for photos 📸" }
        if herInGolden { return "Golden hour for \(partnerName) right now ✨" }
        let myMinsToGolden  = myInDaylight  ? Int((myGoldenStart  - nowH)   * 60) : -1
        let herMinsToGolden = herInDaylight ? Int((herGoldenStart - nowHer) * 60) : -1
        if myMinsToGolden  > 0 && myMinsToGolden  <= 30 { return "Golden hour in \(myMinsToGolden)m in your city 🌅" }
        if herMinsToGolden > 0 && herMinsToGolden <= 30 { return "Golden hour in \(herMinsToGolden)m for \(partnerName) 🌅" }
        return nil
    }

    private var syncMessage: String {
        if myInDaylight && herInDaylight {
            if sunsetDiffMins <= 15 { return "Watching the same sunset" }
            return "Both under the sun right now"
        }
        if !myInDaylight && !herInDaylight { return "Both under the stars tonight" }
        if myInDaylight { return "\(partnerName)'s stars, your sunshine" }
        return "Your stars, \(partnerName)'s sunshine"
    }

    private var syncIcon: String {
        if myInDaylight && herInDaylight {
            return sunsetDiffMins <= 15 ? "sunset.fill" : "sun.max.fill"
        }
        if !myInDaylight && !herInDaylight { return "moon.stars.fill" }
        return "circle.lefthalf.filled"
    }

    var body: some View {
        VStack(spacing: 8) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5)
                .padding(.horizontal, 20)

            // Golden hour banner — only shown when relevant
            if let golden = goldenMessage {
                HStack(spacing: 6) {
                    Image(systemName: "camera.aperture")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.sunGold)
                    Text(golden)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(.sunGold.opacity(0.9))
                }
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(Color.sunGold.opacity(0.10))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.sunGold.opacity(0.25), lineWidth: 1))
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }

            // Sync message — always shown
            HStack(spacing: 5) {
                Image(systemName: syncIcon)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.sunGold.opacity(0.7))
                Text(syncMessage)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.64))
                    .italic()
            }
            .padding(.bottom, 12)
        }
    }
}

// MARK: - SUN ARC
// SkyArcView: shows sun arc during the day, moon arc at night — animated crossfade at transition
struct SunArcView: View {
    var title: String
    var accentColor: Color
    var sunrise: TimeInterval
    var sunset: TimeInterval
    var timezoneOffset: Int
    // Moon data (from daily[0])
    var moonrise: TimeInterval
    var moonset: TimeInterval
    var moonPhase: Double   // 0–1 from API
    var nextSunrise: TimeInterval  // daily[1].sunrise for countdown

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            SkyArcContent(
                title: title,
                accentColor: accentColor,
                sunrise: sunrise,
                sunset: sunset,
                moonrise: moonrise,
                moonset: moonset,
                moonPhase: moonPhase,
                nextSunrise: nextSunrise,
                timezoneOffset: timezoneOffset,
                now: context.date.timeIntervalSince1970
            )
        }
    }
}

struct SkyArcContent: View {
    var title: String
    var accentColor: Color
    var sunrise: TimeInterval
    var sunset: TimeInterval
    var moonrise: TimeInterval
    var moonset: TimeInterval
    var moonPhase: Double
    var nextSunrise: TimeInterval
    var timezoneOffset: Int
    var now: TimeInterval

    // Derived
    private var isNight: Bool {
        now >= sunset || now < sunrise
    }

    // Sun progress 0–1 across the day
    private var sunProgress: Double {
        let total = sunset - sunrise
        guard total > 0 else { return 0 }
        return max(0, min(1, (now - sunrise) / total))
    }

    // Moon progress 0–1 across the VISIBLE night window.
    // Two cases:
    //   A) now >= sunset  → night just started (evening), window is sunset → nextSunrise
    //   B) now < sunrise  → we're in the tail of last night, window is prevSunset → sunrise
    private var moonProgress: Double {
        if now >= sunset {
            // Evening: night window = sunset → nextSunrise
            let nightEnd   = nextSunrise > sunset ? nextSunrise : sunset + 43200
            let nightTotal = nightEnd - sunset
            guard nightTotal > 0 else { return 0 }
            return max(0, min(1, (now - sunset) / nightTotal))
        } else if now < sunrise {
            // Pre-dawn: night started at yesterday's sunset
            // Estimate yesterday's sunset as today's sunset minus ~24h
            let prevSunset = sunset - 86400
            let nightTotal = sunrise - prevSunset
            guard nightTotal > 0 else { return 0 }
            return max(0, min(1, (now - prevSunset) / nightTotal))
        }
        return 0
    }

    // Illumination from moon_phase (0=new, 0.5=full, 1=new)
    private var illumination: Int {
        let x = moonPhase <= 0.5 ? moonPhase * 2 : (1 - moonPhase) * 2
        return Int(x * 100)
    }

    // Moon phase SF Symbol
    private var moonIcon: String {
        switch moonPhase {
        case 0..<0.03, 0.97...1:  return "moonphase.new.moon"
        case 0.03..<0.22:         return "moonphase.waxing.crescent"
        case 0.22..<0.28:         return "moonphase.first.quarter"
        case 0.28..<0.47:         return "moonphase.waxing.gibbous"
        case 0.47..<0.53:         return "moonphase.full.moon"
        case 0.53..<0.72:         return "moonphase.waning.gibbous"
        case 0.72..<0.78:         return "moonphase.last.quarter"
        default:                   return "moonphase.waning.crescent"
        }
    }

    // Time until next sunrise
    private var sunriseCountdown: String {
        let target = now < sunrise ? sunrise : nextSunrise
        let secs = target - now
        guard secs > 0 else { return "Sunrise now" }
        let h = Int(secs / 3600)
        let m = Int((secs.truncatingRemainder(dividingBy: 3600)) / 60)
        if h > 0 { return "☀️ in \(h)h \(m)m" }
        return "☀️ in \(m)m"
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.64))

            // Arc — taller for more visual presence
            GeometryReader { geo in
                ZStack {
                    // Day arc — fades out at night
                    SunArcShape(progress: sunProgress, accentColor: accentColor)
                        .opacity(isNight ? 0 : 1)
                        .animation(.easeInOut(duration: 0.8), value: isNight)

                    // Moon arc — fades in at night
                    MoonArcShape(progress: moonProgress, phase: moonPhase, moonIcon: moonIcon)
                        .opacity(isNight ? 1 : 0)
                        .animation(.easeInOut(duration: 0.8), value: isNight)
                }
            }
            .frame(height: 56)

            // Labels
            if isNight {
                HStack {
                    Text(fmtTime(sunset))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.7))
                    Spacer()
                    Text("\(illumination)% lit")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundColor(Color(red: 0.75, green: 0.88, blue: 1.00).opacity(0.85))
                    Spacer()
                    Text(sunriseCountdown)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.7))
                }
                .padding(.horizontal, 10)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.6), value: isNight)
            } else {
                HStack {
                    Label(fmtTime(sunrise), systemImage: "sunrise.fill")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(Color(red: 1.0, green: 0.75, blue: 0.35).opacity(0.9))
                    Spacer()
                    Label(fmtTime(sunset), systemImage: "sunset.fill")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(Color(red: 1.0, green: 0.55, blue: 0.25).opacity(0.9))
                }
                .padding(.horizontal, 10)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.6), value: isNight)
            }
        }
    }

    private func fmtTime(_ t: TimeInterval) -> String {
        Fmt.get(format: "h:mm a", tz: timezoneOffset).string(from: Date(timeIntervalSince1970: t))
    }
}

// MARK: - SUN ARC SHAPE
// Gradient arc: amber at horizon → gold at peak → accent at the other horizon
// Sun body with radial glow, scales with progress (brightest at noon)
private struct SunArcShape: View {
    var progress: Double
    var accentColor: Color

    // Colour along the arc by position 0–1
    // 0 = left horizon (sunrise), 0.5 = apex (noon), 1 = right horizon (sunset)
    private func arcColor(at t: Double) -> Color {
        if t < 0.15 || t > 0.85 {
            return Color(red: 1.0, green: 0.55, blue: 0.20) // horizon amber
        }
        if t < 0.35 || t > 0.65 {
            return Color(red: 1.0, green: 0.80, blue: 0.30) // mid-morning/afternoon gold
        }
        return Color(red: 1.0, green: 0.92, blue: 0.50)     // noon pale yellow
    }

    var body: some View {
        GeometryReader { geo in
            let w   = geo.size.width
            let h   = geo.size.height
            let r   = min(w / 2, h * 0.95)
            let cx  = w / 2
            let cy  = h
            let angle = Double.pi + (progress * Double.pi)
            let sunX  = cx + CGFloat(cos(angle)) * r
            let sunY  = cy + CGFloat(sin(angle)) * r

            // Glow intensity — brightest near noon (progress ~0.5)
            let glowOpacity = 0.08 + 0.10 * sin(progress * Double.pi)
            let sunSize: CGFloat = 16 + 4 * CGFloat(sin(progress * Double.pi))

            ZStack {
                // Track — soft dashed
                Path { p in
                    p.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                             startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                }
                .stroke(style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                .foregroundColor(.white.opacity(0.12))

                // Horizon glow blobs at start and end
                Circle()
                    .fill(Color(red: 1.0, green: 0.55, blue: 0.20).opacity(0.10))
                    .frame(width: 28, height: 28)
                    .blur(radius: 8)
                    .position(x: cx - r, y: cy)
                Circle()
                    .fill(Color(red: 1.0, green: 0.40, blue: 0.15).opacity(0.08))
                    .frame(width: 28, height: 28)
                    .blur(radius: 8)
                    .position(x: cx + r, y: cy)

                // Gradient progress arc — drawn as segments
                ForEach(0..<40, id: \.self) { i in
                    let t0 = Double(i)     / 40.0
                    let t1 = Double(i + 1) / 40.0
                    // Only draw up to current progress
                    if t0 < progress {
                        let a0 = 180.0 + t0 * 180.0
                        let a1 = 180.0 + min(t1, progress) * 180.0
                        Path { p in
                            p.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                                     startAngle: .degrees(a0), endAngle: .degrees(a1), clockwise: false)
                        }
                        .stroke(arcColor(at: (t0 + t1) / 2),
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .opacity(0.45 + 0.20 * sin((t0 + t1) / 2 * Double.pi))
                    }
                }

                // Sun glow
                Circle()
                    .fill(Color(red: 1.0, green: 0.85, blue: 0.30).opacity(glowOpacity))
                    .frame(width: sunSize * 2.2, height: sunSize * 2.2)
                    .blur(radius: 10)
                    .position(x: sunX, y: sunY)

                // Sun body
                Image(systemName: "sun.max.fill")
                    .font(.system(size: sunSize, weight: .medium))
                    .symbolRenderingMode(.multicolor)
                    .shadow(color: Color(red: 1.0, green: 0.85, blue: 0.3).opacity(0.25), radius: 4)
                    .position(x: sunX, y: sunY)
            }
        }
    }
}

// MARK: - MOON ARC SHAPE
// Soft moonlight blue arc, phase-accurate moon illustration, star glow at night
private struct MoonArcShape: View {
    var progress:  Double
    var phase:     Double
    var moonIcon:  String

    private let moonBlue = Color(red: 0.68, green: 0.82, blue: 1.00)

    // Illumination 0–1
    private var illumination: Double {
        phase <= 0.5 ? phase * 2 : (1 - phase) * 2
    }

    var body: some View {
        GeometryReader { geo in
            let w      = geo.size.width
            let h      = geo.size.height
            let r      = min(w / 2, h * 0.95)
            let cx     = w / 2
            let cy     = h
            let angle  = Double.pi + (progress * Double.pi)
            let moonX  = cx + CGFloat(cos(angle)) * r
            let moonY  = cy + CGFloat(sin(angle)) * r
            let glowOp = 0.06 + 0.12 * illumination * sin(progress * Double.pi)
            let moonSize: CGFloat = 15 + 3 * CGFloat(illumination)

            ZStack {
                // Track
                Path { p in
                    p.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                             startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                }
                .stroke(style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                .foregroundColor(.white.opacity(0.08))

                // Horizon stars
                ForEach([(cx - r, cy), (cx + r, cy)], id: \.0) { sx, sy in
                    Circle()
                        .fill(moonBlue.opacity(0.15))
                        .frame(width: 20, height: 20)
                        .blur(radius: 5)
                        .position(x: sx, y: sy)
                }

                // Progress arc — moonlight blue gradient fading toward horizon
                ForEach(0..<40, id: \.self) { i in
                    let t0 = Double(i)     / 40.0
                    let t1 = Double(i + 1) / 40.0
                    if t0 < progress {
                        let a0 = 180.0 + t0 * 180.0
                        let a1 = 180.0 + min(t1, progress) * 180.0
                        let alpha = 0.15 + 0.28 * sin((t0 + t1) / 2 * Double.pi) * illumination
                        Path { p in
                            p.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                                     startAngle: .degrees(a0), endAngle: .degrees(a1), clockwise: false)
                        }
                        .stroke(moonBlue.opacity(alpha),
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                }

                // Moon glow
                Circle()
                    .fill(moonBlue.opacity(glowOp))
                    .frame(width: moonSize * 2.2, height: moonSize * 2.2)
                    .blur(radius: 10)
                    .position(x: moonX, y: moonY)

                // Moon phase icon
                Image(systemName: moonIcon)
                    .font(.system(size: moonSize, weight: .medium))
                    .foregroundColor(Color(red: 0.90, green: 0.94, blue: 1.00))
                    .shadow(color: moonBlue.opacity(0.25), radius: 4)
                    .position(x: moonX, y: moonY)
            }
        }
    }
}

// MARK: - SKY DETAIL SHEET
struct SkyDetailSheet: View {
    let daily: [DailyWeather]
    let timezoneOffset: Int
    let personName: String
    let cityName: String
    let accentColor: Color

    @Environment(\.dismiss) private var dismiss

    private var today: DailyWeather? { daily.first }

    private func fmt(_ t: TimeInterval, format: String = "h:mm a") -> String {
        Fmt.get(format: format, tz: timezoneOffset).string(from: Date(timeIntervalSince1970: t))
    }

    private func dayLength(_ d: DailyWeather) -> String {
        guard let sr = d.sunrise, let ss = d.sunset, ss > sr else { return "—" }
        let secs = Int(ss - sr)
        return "\(secs / 3600)h \((secs % 3600) / 60)m"
    }

    private func dayLengthSecs(_ d: DailyWeather) -> Double {
        guard let sr = d.sunrise, let ss = d.sunset, ss > sr else { return 0 }
        return ss - sr
    }

    private func solarNoon(_ d: DailyWeather) -> String {
        guard let sr = d.sunrise, let ss = d.sunset else { return "—" }
        return fmt((sr + ss) / 2)
    }

    private func goldenHourStart(_ d: DailyWeather) -> String {
        guard let ss = d.sunset else { return "—" }
        return fmt(ss - 2700)   // 45 min before sunset
    }

    private func moonPhaseName(_ phase: Double) -> String {
        switch phase {
        case 0..<0.03, 0.97...1: return "New Moon"
        case 0.03..<0.22:        return "Waxing Crescent"
        case 0.22..<0.28:        return "First Quarter"
        case 0.28..<0.47:        return "Waxing Gibbous"
        case 0.47..<0.53:        return "Full Moon"
        case 0.53..<0.72:        return "Waning Gibbous"
        case 0.72..<0.78:        return "Last Quarter"
        default:                  return "Waning Crescent"
        }
    }

    private func moonIcon(_ phase: Double) -> String {
        switch phase {
        case 0..<0.03, 0.97...1: return "moonphase.new.moon"
        case 0.03..<0.22:        return "moonphase.waxing.crescent"
        case 0.22..<0.28:        return "moonphase.first.quarter"
        case 0.28..<0.47:        return "moonphase.waxing.gibbous"
        case 0.47..<0.53:        return "moonphase.full.moon"
        case 0.53..<0.72:        return "moonphase.waning.gibbous"
        case 0.72..<0.78:        return "moonphase.last.quarter"
        default:                  return "moonphase.waning.crescent"
        }
    }

    private func moonIllumination(_ phase: Double) -> Int {
        Int((phase <= 0.5 ? phase * 2 : (1 - phase) * 2) * 100)
    }

    private func weekdayLabel(_ t: TimeInterval) -> String {
        Fmt.get(format: "EEE", tz: timezoneOffset).string(from: Date(timeIntervalSince1970: t))
    }

    // Max day length across the visible days, for proportional bar scaling
    private var maxDayLength: Double {
        daily.prefix(5).compactMap { d -> Double? in
            guard let sr = d.sunrise, let ss = d.sunset, ss > sr else { return nil }
            return ss - sr
        }.max() ?? 1
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.appBG, Color.appBGDeep],
                startPoint: .top, endPoint: .bottom
            ).ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    // Header
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(personName.uppercased())'S SKY")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .foregroundColor(accentColor)
                                .tracking(1)
                            Text(cityName)
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                        }
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(.white.opacity(0.58))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 24)

                    // TODAY highlights
                    if let d = today {
                        VStack(spacing: 10) {
                            sectionLabel("TODAY", icon: "sun.max.fill")

                            HStack(spacing: 10) {
                                statTile(icon: "hourglass", label: "Day Length", value: dayLength(d), accent: accentColor)
                                statTile(icon: "sun.min.fill", label: "Solar Noon", value: solarNoon(d), accent: accentColor)
                                statTile(icon: "camera.aperture", label: "Golden Hour", value: goldenHourStart(d), accent: Color.sunGold)
                            }

                            HStack(spacing: 10) {
                                if let sr = d.sunrise {
                                    statTile(icon: "sunrise.fill", label: "Sunrise", value: fmt(sr), accent: Color(red: 1.0, green: 0.75, blue: 0.35))
                                }
                                if let ss = d.sunset {
                                    statTile(icon: "sunset.fill", label: "Sunset", value: fmt(ss), accent: Color(red: 1.0, green: 0.50, blue: 0.20))
                                }
                                if let ss = d.sunset {
                                    statTile(icon: "moon.stars.fill", label: "Blue Hour", value: fmt(ss + 1800), accent: Color(red: 0.55, green: 0.70, blue: 1.0))
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }

                    // MOON section
                    if let d = today, let phase = d.moon_phase {
                        VStack(spacing: 10) {
                            sectionLabel("TONIGHT'S MOON", icon: "moon.stars.fill")

                            HStack(spacing: 16) {
                                Image(systemName: moonIcon(phase))
                                    .font(.system(size: 44))
                                    .foregroundColor(Color(red: 0.85, green: 0.92, blue: 1.0))
                                    .frame(width: 64)

                                VStack(alignment: .leading, spacing: 6) {
                                    Text(moonPhaseName(phase))
                                        .font(.system(size: 18, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                    Text("\(moonIllumination(phase))% illuminated")
                                        .font(.system(size: 13, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.7))

                                    HStack(spacing: 12) {
                                        if let mr = d.moonrise, mr > 0 {
                                            Label(fmt(mr), systemImage: "moon.fill")
                                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                                .foregroundColor(Color(red: 0.68, green: 0.82, blue: 1.0).opacity(0.85))
                                        }
                                        if let ms = d.moonset, ms > 0 {
                                            Label(fmt(ms), systemImage: "moon")
                                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                                .foregroundColor(.white.opacity(0.64))
                                        }
                                    }
                                }
                                Spacer()
                            }
                            .padding(16)
                            .background(.ultraThinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(Color(red: 0.68, green: 0.82, blue: 1.0).opacity(0.15), lineWidth: 1))
                        }
                        .padding(.horizontal, 20)
                    }

                    // NEXT DAYS
                    let upcomingDays = Array(daily.prefix(5))
                    if upcomingDays.count > 1 {
                        VStack(spacing: 10) {
                            sectionLabel("NEXT \(upcomingDays.count - 1) DAYS", icon: "calendar")

                            VStack(spacing: 2) {
                                ForEach(Array(upcomingDays.enumerated()), id: \.offset) { idx, d in
                                    dayRow(d, isToday: idx == 0)
                                    if idx < upcomingDays.count - 1 {
                                        Divider()
                                            .background(Color.white.opacity(0.06))
                                            .padding(.horizontal, 12)
                                    }
                                }
                            }
                            .background(.ultraThinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(Color.white.opacity(0.10), lineWidth: 1))
                        }
                        .padding(.horizontal, 20)
                    }

                    Spacer(minLength: 40)
                }
            }
        }
    }

    @ViewBuilder
    private func dayRow(_ d: DailyWeather, isToday: Bool) -> some View {
        let label = isToday ? "Today" : weekdayLabel(d.dt)
        let lenSecs = dayLengthSecs(d)
        let barRatio = maxDayLength > 0 ? lenSecs / maxDayLength : 0
        let phase = d.moon_phase ?? 0

        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 13, weight: isToday ? .bold : .medium, design: .rounded))
                .foregroundColor(isToday ? .white : .white.opacity(0.65))
                .frame(width: 44, alignment: .leading)

            // Day length bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.07)).frame(height: 5)
                    Capsule()
                        .fill(LinearGradient(colors: [accentColor.opacity(0.5), accentColor], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * barRatio, height: 5)
                }
            }
            .frame(height: 5)

            Text(dayLength(d))
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.64))
                .frame(width: 52, alignment: .trailing)

            if let sr = d.sunrise {
                Text(fmt(sr, format: "h:mm"))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundColor(Color(red: 1.0, green: 0.75, blue: 0.35).opacity(0.8))
                    .frame(width: 38, alignment: .center)
            }
            if let ss = d.sunset {
                Text(fmt(ss, format: "h:mm"))
                    .font(.system(size: 11, design: .rounded))
                    .foregroundColor(Color(red: 1.0, green: 0.50, blue: 0.20).opacity(0.8))
                    .frame(width: 38, alignment: .center)
            }

            Image(systemName: moonIcon(phase))
                .font(.system(size: 14))
                .foregroundColor(Color(red: 0.85, green: 0.92, blue: 1.0).opacity(0.7))
                .frame(width: 22, alignment: .center)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func statTile(icon: String, label: String, value: String, accent: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(accent)
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.64))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(accent.opacity(0.15), lineWidth: 1))
    }

    private func sectionLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white.opacity(0.61))
            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.61))
                .tracking(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
