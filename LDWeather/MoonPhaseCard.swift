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

// MARK: - MOON PHASE CARD
struct MoonPhaseCard: View {
    @AppStorage(Relation.storeKey) private var relationRaw = Relation.partner.rawValue
    private var relation: Relation { Relation(rawValue: relationRaw) ?? .partner }
    let myPhase:     Double
    let herPhase:    Double
    let myName:      String
    let partnerName: String
    let myCity:      String
    let herCity:     String
    let myAccent:      Color
    let partnerAccent: Color
    // Array of (unix timestamp, moon_phase) for each forecast day
    let myDailyPhases: [(dt: TimeInterval, phase: Double)]
    // Current weather icons — used for visibility condition
    let myWeatherIcon: String
    let herWeatherIcon: String

    // MARK: - Computed properties

    private func phaseName(_ p: Double) -> String {
        switch p {
        case 0..<0.03, 0.97...1.0: return "New Moon"
        case 0.03..<0.22:          return "Waxing Crescent"
        case 0.22..<0.28:          return "First Quarter"
        case 0.28..<0.47:          return "Waxing Gibbous"
        case 0.47..<0.53:          return "Full Moon"
        case 0.53..<0.72:          return "Waning Gibbous"
        case 0.72..<0.78:          return "Last Quarter"
        default:                   return "Waning Crescent"
        }
    }

    private func illumination(_ p: Double) -> Int {
        Int((p <= 0.5 ? p * 2 : (1 - p) * 2) * 100)
    }

    private func daysToFullMoon(_ p: Double) -> Int {
        let cycle = 29.53059
        let remaining = p <= 0.5 ? 0.5 - p : 1.0 - p + 0.5
        return max(0, Int((remaining * cycle).rounded()))
    }

    private var isSameMoon: Bool { abs(myPhase - herPhase) < 0.06 }
    private var isFullMoon: Bool { myPhase > 0.47 && myPhase < 0.53 }
    private var isNewMoon:  Bool { myPhase < 0.03 || myPhase > 0.97 }

    // MARK: Visibility condition — works for any icon + illumination %
    private func visibilityInfo(for icon: String, lit: Int) -> (label: String, shortLabel: String, sfIcon: String, color: Color) {
        if icon.contains("11") {
            return ("Storm obscures moon", "Storm", "cloud.bolt.fill", Color(red: 0.7, green: 0.6, blue: 1.0))
        }
        if icon.contains("09") || icon.contains("10") {
            return ("Rain — poor visibility", "Rain", "cloud.rain.fill", Color(red: 0.5, green: 0.7, blue: 1.0))
        }
        if icon.contains("50") {
            return ("Fog — reduced visibility", "Foggy", "cloud.fog.fill", .white.opacity(0.6))
        }
        if icon.contains("04") || icon.contains("03") {
            return ("Clouds blocking view", "Cloudy", "cloud.fill", .white.opacity(0.5))
        }
        if icon.contains("02") {
            return ("Partly clear tonight", "Partly clear", "cloud.moon.fill", Color(red: 0.8, green: 0.85, blue: 1.0))
        }
        if lit < 10 {
            return ("New moon — dark skies", "New moon", "moon.fill", Color(red: 0.6, green: 0.65, blue: 0.9))
        }
        if lit >= 90 && icon.hasSuffix("n") {
            return ("Best viewing tonight", "Best viewing", "moon.stars.fill", Color(red: 1.0, green: 0.95, blue: 0.6))
        }
        if icon.hasSuffix("n") {
            return ("Clear skies — visible", "Clear", "sparkles", Color(red: 0.75, green: 0.85, blue: 1.0))
        }
        return ("Moon rises tonight", "Tonight", "moon.fill", Color(red: 0.68, green: 0.72, blue: 1.0))
    }

    // MARK: Phase milestone timeline
    // Returns up to 4 upcoming milestone dates by scanning forward from current phase
    // using the lunar cycle math (29.53 days per cycle)
    private struct PhaseMilestone {
        let name: String
        let icon: String
        let daysAway: Int
        let date: Date
        let isCurrent: Bool
    }

    private var phaseMilestones: [PhaseMilestone] {
        let cycle = 29.53059
        let today = Date()
        let milestones: [(threshold: Double, name: String, icon: String)] = [
            (0.0,  "New Moon",      "moonphase.new.moon"),
            (0.25, "First Quarter", "moonphase.first.quarter"),
            (0.5,  "Full Moon",     "moonphase.full.moon"),
            (0.75, "Last Quarter",  "moonphase.last.quarter"),
        ]

        var results: [PhaseMilestone] = []

        for m in milestones {
            var foundDate: Date? = nil

            // --- Pass 1: scan the API daily forecast for a phase crossing ---
            // The moon_phase value normally increases 0→1 across the cycle,
            // but wraps near 0/1 (new moon). We handle the wrap by detecting
            // a large jump backwards (>0.5) as a cycle boundary.
            if myDailyPhases.count >= 2 {
                for i in 0..<(myDailyPhases.count - 1) {
                    let pA = myDailyPhases[i].phase
                    let pB = myDailyPhases[i + 1].phase
                    let tA = myDailyPhases[i].dt
                    let tB = myDailyPhases[i + 1].dt

                    // Normalise for wrap: if pB < pA by more than 0.5, pB has
                    // wrapped around — treat it as pB + 1.0 for crossing math
                    let pBnorm = pB < pA - 0.5 ? pB + 1.0 : pB

                    // Also normalise the threshold for wrap scenarios
                    let threshNorm = m.threshold < pA - 0.5 ? m.threshold + 1.0 : m.threshold

                    // Check if threshold lies between pA and pBnorm
                    guard pA <= threshNorm && threshNorm <= pBnorm, pBnorm > pA else { continue }

                    // Linear interpolation between the two days
                    let frac = (threshNorm - pA) / (pBnorm - pA)
                    let crossingUnix = tA + frac * (tB - tA)
                    foundDate = Date(timeIntervalSince1970: crossingUnix)
                    break
                }
            }

            // --- Pass 2: fall back to cycle-math for milestones beyond the forecast window ---
            if foundDate == nil {
                var diff = m.threshold - myPhase
                if diff < 0 { diff += 1.0 }
                let days = diff * cycle
                foundDate = Calendar.current.date(byAdding: .second,
                                                   value: Int(days * 86400),
                                                   to: today)
            }

            let date = foundDate ?? today
            let daysAway = Calendar.current.dateComponents([.day], from: today, to: date).day ?? 0
            let isCurrent = daysAway == 0

            results.append(PhaseMilestone(
                name: m.name, icon: m.icon,
                daysAway: max(0, daysAway),
                date: date,
                isCurrent: isCurrent
            ))
        }

        return results.sorted { $0.daysAway < $1.daysAway }
    }

    @ViewBuilder
    private func visibilityRow(name: String, city: String, vis: (label: String, shortLabel: String, sfIcon: String, color: Color), accent: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: vis.sfIcon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(accent)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundColor(accent)
                Text(vis.label)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.85))
            }
            Spacer()
            Text(city)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.58))
                .lineLimit(1)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(accent.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(accent.opacity(0.15), lineWidth: 1))
    }

    private func dateLabel(_ date: Date, daysAway: Int) -> String {
        if daysAway == 0 { return "Today" }
        if daysAway == 1 { return "Tomorrow" }
        let f = DateFormatter()
        f.dateFormat = "MMM d"
        return f.string(from: date)
    }

    private var romanticCopy: String {
        if isSameMoon && isFullMoon {
            return "You're both under the same full moon. Step outside — \(partnerName) is watching it too."
        }
        if isSameMoon && isNewMoon {
            return "A new moon for both of you. New beginnings, shared intentions."
        }
        if isSameMoon {
            return "Same moon, different cities. \(myName) & \(partnerName) sharing the same \(phaseName(myPhase).lowercased()) tonight."
        }
        return "\(myName) sees a \(phaseName(myPhase).lowercased()) while \(partnerName) has a \(phaseName(herPhase).lowercased()). \(relation == .partner ? "Different skies, same love." : "Different skies, still connected.")"
    }

    @State private var showDetails = false

    // MARK: - Body

    var body: some View {
        let moonColor = Color(red: 0.68, green: 0.72, blue: 1.0)
        let days = daysToFullMoon(myPhase)
        let myLit  = illumination(myPhase)
        let herLit = illumination(herPhase)
        let myVis  = visibilityInfo(for: myWeatherIcon,  lit: myLit)
        let herVis = visibilityInfo(for: herWeatherIcon, lit: herLit)
        let milestones = phaseMilestones

        VStack(alignment: .leading, spacing: 16) {

            // Header
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(moonColor)
                    Text("TONIGHT'S MOON")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundColor(.white.opacity(0.7))
                        .tracking(1.5)
                }
                Spacer()
                if isFullMoon {
                    Text("🌕 Full Moon")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundColor(Color(red:1,green:0.95,blue:0.6))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Color(red:1,green:0.92,blue:0.3).opacity(0.18))
                        .clipShape(Capsule())
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: "moon.fill")
                            .font(.system(size: 9))
                            .foregroundColor(moonColor)
                        Text(days == 1 ? "Full moon tomorrow" : "Full moon in \(days) days")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundColor(moonColor.opacity(0.9))
                    }
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(moonColor.opacity(0.12))
                    .clipShape(Capsule())
                }
            }

            // Animated moons side by side with illumination %
            HStack(spacing: 0) {
                VStack(spacing: 8) {
                    MoonIllustration(phase: myPhase, size: 72, color: myAccent)
                    Text(phaseName(myPhase))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(myAccent)
                    Text(myCity.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(.white.opacity(0.61))
                    // Illumination pill
                    HStack(spacing: 3) {
                        Image(systemName: "circle.lefthalf.filled")
                            .font(.system(size: 8))
                        Text("\(myLit)% lit")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                    }
                    .foregroundColor(myAccent.opacity(0.85))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(myAccent.opacity(0.12))
                    .clipShape(Capsule())
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 6) {
                    if isSameMoon {
                        Image(systemName: relation.matchIcon)
                            .foregroundColor(partnerAccent)
                            .font(.system(size: 16))
                        Text("same moon")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(partnerAccent.opacity(0.8))
                            .multilineTextAlignment(.center)
                    } else {
                        Image(systemName: "arrow.left.arrow.right")
                            .foregroundColor(.white.opacity(0.15))
                            .font(.system(size: 13))
                    }
                }
                .frame(width: 56)

                VStack(spacing: 8) {
                    MoonIllustration(phase: herPhase, size: 72, color: partnerAccent)
                    Text(phaseName(herPhase))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(partnerAccent)
                    Text(herCity.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(.white.opacity(0.61))
                    HStack(spacing: 3) {
                        Image(systemName: "circle.lefthalf.filled")
                            .font(.system(size: 8))
                        Text("\(herLit)% lit")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                    }
                    .foregroundColor(partnerAccent.opacity(0.85))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(partnerAccent.opacity(0.12))
                    .clipShape(Capsule())
                }
                .frame(maxWidth: .infinity)
            }

            // Collapsible: split visibility pill + phase milestones
            VStack(spacing: 0) {
                // Split pill — always visible, tap to expand
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        showDetails.toggle()
                    }
                }) {
                    HStack(spacing: 0) {
                        // My side
                        HStack(spacing: 5) {
                            Image(systemName: myVis.sfIcon)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(myAccent)
                            Text(myVis.shortLabel)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundColor(.white.opacity(0.88))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)

                        // Divider
                        Rectangle()
                            .fill(Color.white.opacity(0.1))
                            .frame(width: 1, height: 20)

                        // Partner side
                        HStack(spacing: 5) {
                            Image(systemName: herVis.sfIcon)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(partnerAccent)
                            Text(herVis.shortLabel)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundColor(.white.opacity(0.88))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)

                        // Chevron
                        Image(systemName: showDetails ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white.opacity(0.58))
                            .padding(.leading, 8)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1))
                }
                .buttonStyle(.plain)

                // Expanded content
                if showDetails {
                    VStack(alignment: .leading, spacing: 10) {
                        // Full visibility rows
                        visibilityRow(name: myName, city: myCity, vis: myVis, accent: myAccent)
                        visibilityRow(name: partnerName, city: herCity, vis: herVis, accent: partnerAccent)

                        // Phase milestone timeline
                        VStack(alignment: .leading, spacing: 8) {
                            Text("UPCOMING PHASES")
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundColor(.white.opacity(0.58))
                                .tracking(1)
                                .padding(.top, 4)

                            HStack(spacing: 0) {
                                ForEach(milestones.indices, id: \.self) { i in
                                    let m = milestones[i]
                                    VStack(spacing: 5) {
                                        ZStack {
                                            Circle()
                                                .fill(m.isCurrent ? moonColor.opacity(0.2) : Color.white.opacity(0.05))
                                                .frame(width: 36, height: 36)
                                            Image(systemName: m.icon)
                                                .font(.system(size: 16))
                                                .foregroundColor(m.isCurrent ? moonColor : .white.opacity(0.4))
                                        }
                                        .overlay(
                                            Circle()
                                                .stroke(m.isCurrent ? moonColor.opacity(0.6) : Color.clear, lineWidth: 1.5)
                                        )
                                        Text(m.name == "First Quarter" ? "1st Quarter"
                                           : m.name == "Last Quarter"  ? "Last Quarter"
                                           : m.name)
                                            .font(.system(size: 8, weight: m.isCurrent ? .heavy : .medium, design: .rounded))
                                            .foregroundColor(m.isCurrent ? moonColor : .white.opacity(0.4))
                                            .multilineTextAlignment(.center)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Text(dateLabel(m.date, daysAway: m.daysAway))
                                            .font(.system(size: 9, weight: .bold, design: .rounded))
                                            .foregroundColor(m.isCurrent ? .white.opacity(0.9) : .white.opacity(0.35))
                                    }
                                    .frame(maxWidth: .infinity)

                                    if i < milestones.count - 1 {
                                        Rectangle()
                                            .fill(Color.white.opacity(0.08))
                                            .frame(height: 1)
                                            .padding(.bottom, 38)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, 12)
                    .transition(.opacity)
                }
            }

            // Lunar cycle progress bar
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Lunar cycle")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.61))
                    Spacer()
                    Text("Day \(Int((myPhase * 29.53).rounded())) of 29")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(moonColor.opacity(0.7))
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.07))
                        Capsule()
                            .fill(LinearGradient(
                                colors: [moonColor.opacity(0.5), moonColor],
                                startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * CGFloat(myPhase < 0.03 ? 0.0 : myPhase > 0.96 ? 1.0 : myPhase))
                        Circle()
                            .fill(Color(red:1,green:0.95,blue:0.6))
                            .frame(width: 7, height: 7)
                            .offset(x: geo.size.width * 0.5 - 3.5)
                    }
                }
                .frame(height: 6)
            }

            // Romantic copy
            Text(romanticCopy)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.79))
                .lineSpacing(3)
                .multilineTextAlignment(.leading)
        }
        .padding(20)
        .background(SkyGlass())
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(moonColor.opacity(isFullMoon ? 0.4 : 0.15), lineWidth: 1))
        .shadow(color: isFullMoon ? moonColor.opacity(0.2) : .clear, radius: 16)
    }
}


// MARK: - COZY INDEX CARD
// Free function — used by VibeCheckView
func computeCozyScore(_ weather: OneCallResponse) -> Int {
    let temp     = weather.current.temp
    let humidity = Double(weather.daily.first?.humidity ?? 50)
    let wind     = weather.current.wind_speed
    let icon     = weather.current.weather.first?.icon ?? "01d"
    let tempScore: Double = {
        if temp < -10 { return 0 }
        if temp < 0   { return 10 + (temp + 10) * 2 }
        if temp < 10  { return 30 + temp * 3 }
        if temp < 18  { return 60 + (temp - 10) * 3.75 }
        if temp <= 22 { return 90 + (temp - 18) * 2.5 }
        if temp < 30  { return 100 - (temp - 22) * 4 }
        return max(0, 68 - (temp - 30) * 5)
    }()
    let humScore: Double = {
        if humidity < 20 { return 50 }
        if humidity < 40 { return 50 + (humidity - 20) * 2.5 }
        if humidity <= 60 { return 100 }
        if humidity < 80 { return 100 - (humidity - 60) * 2.5 }
        return max(0, 50 - (humidity - 80) * 2.5)
    }()
    let windScore: Double = {
        if wind < 10  { return 100 }
        if wind < 20  { return 100 - (wind - 10) * 3 }
        if wind < 40  { return 70 - (wind - 20) * 2 }
        return max(0, 30 - (wind - 40))
    }()
    let condScore: Double = {
        if icon.contains("01") { return 100 }
        if icon.contains("02") { return 90 }
        if icon.contains("03") || icon.contains("04") { return 75 }
        if icon.contains("13") { return 65 }
        if icon.contains("09") || icon.contains("10") { return 40 }
        if icon.contains("11") { return 20 }
        if icon.contains("50") { return 55 }
        return 70
    }()
    let raw = tempScore * 0.35 + humScore * 0.20 + windScore * 0.20 + condScore * 0.25
    return min(100, max(0, Int(raw.rounded())))
}
func cozyScoreEmoji(_ score: Int) -> String {
    switch score {
    case 85...100: return "✨"
    case 70..<85:  return "🌤"
    case 55..<70:  return "🧣"
    case 40..<55:  return "☕️"
    case 20..<40:  return "🌧"
    default:       return "🥶"
    }
}
func cozyScoreLabel(_ score: Int) -> String {
    switch score {
    case 85...100: return "Perfect out"
    case 70..<85:  return "Really nice"
    case 55..<70:  return "Decent"
    case 40..<55:  return "Stay inside"
    case 20..<40:  return "Pretty rough"
    default:       return "Extreme"
    }
}


// MARK: - MOON ILLUSTRATION
// Draws the actual illuminated/shadow shape for any phase 0..1
struct MoonIllustration: View {
    let phase: Double  // 0=new, 0.25=first quarter, 0.5=full, 0.75=last quarter
    let size:  CGFloat
    let color: Color
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1/30, paused: scenePhase != .active)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let glow = 0.12 + 0.08 * sin(t * 1.2)
            ZStack {
                // Ambient glow
                Circle()
                    .fill(color.opacity(glow))
                    .frame(width: size * 1.3, height: size * 1.3)
                // Dark sphere base
                Circle()
                    .fill(Color(red:0.12, green:0.13, blue:0.22))
                    .frame(width: size, height: size)
                // Illuminated portion — correct lune using two ZStack circles
                // The lune shape is: lit semicircle + terminator ellipse
                // terminator x-radius = r * |cos(phase * 2π)|
                // This perfectly matches the illumination % at every phase
                ZStack {
                    let p       = phase
                    let isWaxing = p < 0.5
                    // cos goes +1→0→-1→0→+1 mapping phase 0→0.25→0.5→0.75→1
                    // scaleX = |cos|: 1 at new/full, 0 at quarters
                    let cosVal  = abs(cos(p * 2 * .pi))
                    let moonLit = Color(red: 0.94, green: 0.94, blue: 0.82)
                    let dark    = Color(red: 0.12, green: 0.13, blue: 0.22)

                    if p > 0.02 && p < 0.98 {
                        // Step 1: filled lit semicircle (right for waxing, left for waning)
                        GeometryReader { g in
                            let w = g.size.width
                            let h = g.size.height
                            moonLit
                                .clipShape(
                                    SemicircleShape(leftSide: !isWaxing)
                                )
                                .frame(width: w, height: h)

                            // Step 2: terminator — dark ellipse scaled in X, overlaid
                            // For crescent (|cos|>0, inside-half): dark ellipse covers the inner half
                            // For gibbous (|cos|>0, outside-half): lit ellipse extends the outer half
                            // Crescent = terminator subtracts from semicircle (dark ellipse on lit side)
                            // Gibbous  = terminator adds to semicircle (lit ellipse on dark side)
                            let isGibbous = p > 0.25 && p < 0.75
                            if isGibbous {
                                // Add lit ellipse on the dark-side half
                                moonLit
                                    .clipShape(Ellipse())
                                    .frame(width: w * cosVal, height: h)
                                    .frame(width: w, height: h,
                                           alignment: isWaxing ? .leading : .trailing)
                            } else {
                                // Subtract: dark ellipse on lit-side half
                                dark
                                    .clipShape(Ellipse())
                                    .frame(width: w * cosVal, height: h)
                                    .frame(width: w, height: h,
                                           alignment: isWaxing ? .trailing : .leading)
                            }
                        }
                    }
                }
                .frame(width: size, height: size)
                .clipShape(Circle())

                // Surface — maria, craters, and rim shading, clipped to the disc
                ZStack {
                    // Maria (the dark "seas")
                    Ellipse()
                        .fill(Color.black.opacity(0.11))
                        .frame(width: size * 0.36, height: size * 0.26)
                        .rotationEffect(.degrees(-18))
                        .offset(x: size * 0.10, y: -(size * 0.14))
                    Ellipse()
                        .fill(Color.black.opacity(0.09))
                        .frame(width: size * 0.28, height: size * 0.20)
                        .rotationEffect(.degrees(14))
                        .offset(x: -(size * 0.13), y: size * 0.05)
                    // Craters
                    Circle()
                        .fill(Color.black.opacity(0.10))
                        .frame(width: size * 0.11, height: size * 0.11)
                        .offset(x: size * 0.20, y: size * 0.19)
                    Circle()
                        .fill(Color.black.opacity(0.07))
                        .frame(width: size * 0.075, height: size * 0.075)
                        .offset(x: -(size * 0.06), y: -(size * 0.25))
                    Circle()
                        .fill(Color.black.opacity(0.06))
                        .frame(width: size * 0.055, height: size * 0.055)
                        .offset(x: -(size * 0.24), y: -(size * 0.06))
                    // Rim shading — gives the disc spherical depth
                    Circle()
                        .fill(RadialGradient(
                            colors: [.clear, .clear, Color.black.opacity(0.30)],
                            center: UnitPoint(x: 0.40, y: 0.40),
                            startRadius: 0, endRadius: size * 0.66))
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            }
        }
        .frame(width: size, height: size)
    }
}


// Half-circle clip shape used by MoonIllustration
private struct SemicircleShape: Shape {
    let leftSide: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY),
                 radius: rect.width * 0.5,
                 startAngle: .degrees(leftSide ? 90 : -90),
                 endAngle:   .degrees(leftSide ? -90 : 90),
                 clockwise: false)
        p.closeSubpath()
        return p
    }
}
