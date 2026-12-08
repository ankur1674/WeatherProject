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

// MARK: - BRAND TYPE
// The OurSky name is set in Cinzel SemiBold (SIL OFL), in capitals with wide
// letter spacing. The font is bundled in Fonts/ and listed under UIAppFonts in
// Info.plist; SwiftUI falls back to the system font if it is ever missing.
// Everything else stays SF Pro Rounded.
extension Font {
    static func brandName(_ size: CGFloat) -> Font {
        .custom("Cinzel-SemiBold", fixedSize: size)
    }
}

extension Text {
    /// "OURSKY" in the brand face, tracked to 16% of the size.
    func brandStyle(_ size: CGFloat) -> Text {
        self.font(.brandName(size)).tracking(size * 0.16)
    }
}

// MARK: - CACHED FORMATTERS
// DateFormatter is extremely expensive to create — never instantiate inline
enum Fmt {
    private static var cache: [String: DateFormatter] = [:]

    static func get(format: String, tz: Int = 0) -> DateFormatter {
        let key = "\(format)_\(tz)"
        if let f = cache[key] { return f }
        let f = DateFormatter()
        f.timeZone = TimeZone(secondsFromGMT: tz)
        f.dateFormat = format
        cache[key] = f
        return f
    }

    private static var use24h: Bool { UserDefaults.standard.bool(forKey: "use24HourClock") }

    static func hourLabel(unix: TimeInterval, tz: Int) -> String {
        if use24h {
            return get(format: "HH", tz: tz).string(from: Date(timeIntervalSince1970: unix))
        }
        let key = "h_ampm_\(tz)"
        let f: DateFormatter
        if let cached = cache[key] {
            f = cached
        } else {
            f = DateFormatter()
            f.timeZone = TimeZone(secondsFromGMT: tz)
            f.dateFormat = "h"
            f.amSymbol = "am"; f.pmSymbol = "pm"
            cache[key] = f
        }
        let h = f.string(from: Date(timeIntervalSince1970: unix))
        let apKey = "a_\(tz)"
        let apf: DateFormatter
        if let cached = cache[apKey] {
            apf = cached
        } else {
            apf = DateFormatter()
            apf.timeZone = TimeZone(secondsFromGMT: tz)
            apf.dateFormat = "a"
            apf.amSymbol = "am"; apf.pmSymbol = "pm"
            cache[apKey] = apf
        }
        return h + apf.string(from: Date(timeIntervalSince1970: unix)).lowercased()
    }
    static func haLabel(unix: TimeInterval, tz: Int) -> String {
        use24h
            ? get(format: "HH", tz: tz).string(from: Date(timeIntervalSince1970: unix))
            : get(format: "ha", tz: tz).string(from: Date(timeIntervalSince1970: unix))
    }
    static func localTime(tz: Int) -> String {
        use24h
            ? get(format: "HH:mm", tz: tz).string(from: Date())
            : get(format: "h:mm a", tz: tz).string(from: Date())
    }
    static func shortDay(unix: TimeInterval, tz: Int) -> String {
        get(format: "EEE", tz: tz).string(from: Date(timeIntervalSince1970: unix))
    }
    static func shortDayWithDate(unix: TimeInterval, tz: Int) -> String {
        get(format: "EEE d", tz: tz).string(from: Date(timeIntervalSince1970: unix))
    }
    static func chartTime(_ d: Date) -> String {
        get(format: "ha").string(from: d).lowercased()
    }
}

// MARK: - DESIGN TOKENS
// Single source of truth for the Aurora / Frosted Glass palette
extension Color {
    // Sky accent — your side (default)
    static let skyBlue   = Color(red: 0.45, green: 0.78, blue: 1.00)
    // Rose accent — partner side (default)
    static let roseLight = Color(red: 1.00, green: 0.60, blue: 0.75)
    // Warm gold — UV / sunshine
    static let sunGold   = Color(red: 1.00, green: 0.85, blue: 0.40)
    // Mint — humidity
    static let auroMint  = Color(red: 0.40, green: 0.95, blue: 0.80)

    // MARK: App chrome (earthy) — deep green-charcoal surfaces, unified app-wide
    static let appBG     = Color(red: 0.055, green: 0.075, blue: 0.060)
    static let appBGDeep = Color(red: 0.030, green: 0.045, blue: 0.035)
    // Default "you" accent — sage/moss (replaces the old sky-blue default)
    static let sageDefault = "7CB98A"

    // MARK: Hex support for accent color persistence
    init(hex: String) {
        var h = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let val = UInt64(h, radix: 16) else {
            self = .white; return
        }
        self.init(
            red:   Double((val >> 16) & 0xFF) / 255,
            green: Double((val >>  8) & 0xFF) / 255,
            blue:  Double( val        & 0xFF) / 255
        )
    }

    func toHex() -> String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X",
                      Int(r * 255), Int(g * 255), Int(b * 255))
    }
}

// MARK: - SKY GLASS
/// The deep (zenith) colour of each live sky, published by the dashboard and
/// Settings so cards can take on the weather behind them.
struct SkyTint {
    var top: Color
    var bottom: Color
}

private struct SkyTintKey: EnvironmentKey {
    static let defaultValue: SkyTint? = nil
}

extension EnvironmentValues {
    var skyTint: SkyTint? {
        get { self[SkyTintKey.self] }
        set { self[SkyTintKey.self] = newValue }
    }
}

/// Card background used instead of raw `.ultraThinMaterial`. Frosted blur
/// saturated with the sky's deep zenith colour — a rich azure on a sunny day,
/// near-black at night — so cards stay vivid and white text keeps its contrast
/// on a bright sky without greying the app out. A faint top sheen makes them
/// read as lit glass. Without a tint in the environment it's frost + sheen.
struct SkyGlass: View {
    @Environment(\.skyTint) private var tint

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            if let tint {
                LinearGradient(colors: [tint.top.opacity(0.45), tint.bottom.opacity(0.45)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            LinearGradient(colors: [.white.opacity(0.08), .white.opacity(0.0)],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

// MARK: - SHARED CARD LANGUAGE
// One press behaviour for every tappable card: a soft spring press-down.
struct PressableCard: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// The app's signature motif — the soft golden thread where two skies meet
/// (same idea as the Living Sky meeting line). Used as the divider between
/// "your" half and "their" half inside two-person cards. Static Canvas: zero cost.
struct MeetingThread: View {
    var color: Color = Color(red: 1.0, green: 0.86, blue: 0.55)
    var amplitude: CGFloat = 2.2

    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            let midY = size.height / 2
            var x: CGFloat = 0
            while x <= size.width {
                let y = midY + sin(x / max(1, size.width) * .pi * 3) * amplitude
                if x == 0 { path.move(to: CGPoint(x: 0, y: y)) }
                else      { path.addLine(to: CGPoint(x: x, y: y)) }
                x += 4
            }
            let fade = Gradient(stops: [
                .init(color: color.opacity(0),    location: 0),
                .init(color: color.opacity(0.20), location: 0.5),
                .init(color: color.opacity(0),    location: 1)])
            // Soft glow pass, then the crisp thread
            ctx.stroke(path, with: .linearGradient(fade, startPoint: .zero,
                                                   endPoint: CGPoint(x: size.width, y: 0)),
                       style: StrokeStyle(lineWidth: 5, lineCap: .round))
            let crisp = Gradient(stops: [
                .init(color: color.opacity(0),    location: 0),
                .init(color: color.opacity(0.65), location: 0.5),
                .init(color: color.opacity(0),    location: 1)])
            ctx.stroke(path, with: .linearGradient(crisp, startPoint: .zero,
                                                   endPoint: CGPoint(x: size.width, y: 0)),
                       style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        }
        .frame(height: 9)
        .allowsHitTesting(false)
    }
}

// MARK: - FLOATING TAB BAR
// Custom glass capsule bar replacing the stock UITabBar.
struct FloatingTabBar: View {
    @Binding var selection: Int
    let accent: Color
    @Namespace private var pillNS

    private let items: [(icon: String, label: String)] = [
        ("cloud.sun.fill", "OurSky"),
        ("magnifyingglass", "Search"),
        ("gearshape.fill", "Settings"),
    ]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items.indices, id: \.self) { i in
                let sel = selection == i
                Button {
                    guard selection != i else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { selection = i }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: items[i].icon)
                            .font(.system(size: 16, weight: .semibold))
                        if sel {
                            Text(items[i].label)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .fixedSize()
                        }
                    }
                    .foregroundColor(sel ? .white : .white.opacity(0.45))
                    .padding(.horizontal, sel ? 18 : 14)
                    .padding(.vertical, 11)
                    .background {
                        if sel {
                            Capsule()
                                .fill(accent.opacity(0.30))
                                .overlay(Capsule().stroke(accent.opacity(0.5), lineWidth: 1))
                                .matchedGeometryEffect(id: "pill", in: pillNS)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.15, green: 0.55, blue: 0.95).opacity(0.85),
                    Color(red: 0.90, green: 0.45, blue: 0.75).opacity(0.85)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.20), lineWidth: 1.5))
        .shadow(color: Color(red: 0.15, green: 0.55, blue: 0.95).opacity(0.35), radius: 18, y: 8)
    }
}

// MARK: - FEATURE FLAGS
// Toggles for features hidden from the UI but kept in code, to re-enable later.
enum FeatureFlags {
    /// Live partner-location sharing (pair code + CloudKit auto-location). When false,
    /// the pairing UI is hidden from Settings and skipped in onboarding; all the
    /// backend/service code stays intact. Flip to true to bring it back.
    static let partnerLocationSharing = false
}

// MARK: - GLOBAL ENUMS
enum ComparisonMetric: String, CaseIterable {
    case temp, rain, wind, uvi, humidity
    var icon: String {
        switch self { case .temp: return "thermometer.medium"; case .rain: return "drop.fill"
        case .wind: return "wind"; case .uvi: return "sun.max.fill"; case .humidity: return "humidity" }
    }
    var title: String {
        switch self { case .temp: return "Temp"; case .rain: return "Rain"
        case .wind: return "Wind"; case .uvi: return "UV"; case .humidity: return "Humidity" }
    }
    var gradient: LinearGradient {
        switch self {
        case .temp:
            return LinearGradient(colors: [Color(red:1,green:0.6,blue:0.3), Color(red:1,green:0.85,blue:0.4)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .rain:
            return LinearGradient(colors: [Color(red:0.3,green:0.6,blue:1.0), Color(red:0.45,green:0.78,blue:1.0)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .wind:
            return LinearGradient(colors: [Color(red:1,green:0.75,blue:0.2), Color(red:1,green:0.95,blue:0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .uvi:
            return LinearGradient(colors: [Color(red:0.7,green:0.3,blue:1.0), Color(red:1,green:0.4,blue:0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .humidity:
            return LinearGradient(colors: [Color(red:0.2,green:0.85,blue:0.65), Color(red:0.4,green:0.95,blue:0.8)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
    var glowColor: Color {
        switch self {
        case .temp:     return Color(red:1,green:0.7,blue:0.3)
        case .rain:     return Color(red:0.4,green:0.7,blue:1.0)
        case .wind:     return Color(red:1,green:0.85,blue:0.3)
        case .uvi:      return Color(red:0.8,green:0.3,blue:1.0)
        case .humidity: return Color(red:0.3,green:0.9,blue:0.7)
        }
    }
}
