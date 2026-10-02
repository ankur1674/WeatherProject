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

// MARK: - ROUTER
struct ContentView: View {
    @StateObject private var weatherService = WeatherService()
    @StateObject private var aiService = AIService.shared
    @State private var mySearchQuery  = UserDefaults.standard.string(forKey: "lastMyCity")  ?? ""
    @State private var herSearchQuery = UserDefaults.standard.string(forKey: "lastHerCity") ?? ""
    @State private var selectedTab    = 0
    @AppStorage("onboardingDone")      private var onboardingDone = false
    @AppStorage("interactionGuideSeen") private var interactionGuideSeen = false
    @AppStorage("myAccentColorHex")    private var myAccentHex   = "7CB98A"

    init() {
        // Stock bar is fully hidden — replaced by the custom FloatingTabBar overlay.
        UITabBar.appearance().isHidden = true
    }

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                DashboardView(weatherService: weatherService,
                              mySearchQuery: $mySearchQuery,
                              herSearchQuery: $herSearchQuery)
                    .tabItem { Label("OurSky", systemImage: "cloud.sun.fill") }.tag(0)
                SearchView(weatherService: weatherService,
                           mySearchQuery: $mySearchQuery,
                           herSearchQuery: $herSearchQuery,
                           selectedTab: $selectedTab)
                    .tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(1)
                SettingsView(weatherService: weatherService)
                    .tabItem { Label("Settings", systemImage: "gearshape.fill") }.tag(2)
            }
            .tint(Color(hex: myAccentHex))
            .preferredColorScheme(.dark)
            .overlay(alignment: .bottom) {
                if onboardingDone {
                    FloatingTabBar(selection: $selectedTab, accent: Color(hex: myAccentHex))
                        .padding(.bottom, 6)
                        .ignoresSafeArea(.keyboard, edges: .bottom)
                }
            }

            if !onboardingDone {
                OnboardingView(weatherService: weatherService,
                               mySearchQuery: $mySearchQuery,
                               herSearchQuery: $herSearchQuery,
                               onDone: { onboardingDone = true })
                    .transition(.opacity)
                    .zIndex(10)
            }

            // First-launch interaction guide — surfaces the tap/swap/hold gestures
            // that reveal detail pages. Shown once the app is ready (post-onboarding).
            if onboardingDone && !interactionGuideSeen {
                WelcomeGuideView(accent: Color(hex: myAccentHex)) {
                    withAnimation(.easeInOut(duration: 0.35)) { interactionGuideSeen = true }
                }
                .transition(.opacity)
                .zIndex(20)
            }
        }
    }
}


// MARK: - DASHBOARD
struct DashboardView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery:  String
    @Binding var herSearchQuery: String

    @AppStorage("useFahrenheit")      private var useImperial       = false
    @AppStorage("myName")             private var myName            = "Me"
    @AppStorage("partnerName")        private var partnerName       = "Them"
    @AppStorage("weatherSource")      private var weatherSourceRaw  = WeatherSource.openMeteo.rawValue
    @AppStorage("myAccentColorHex")   private var myAccentHex       = "7CB98A"
    @AppStorage("partnerAccentHex")   private var partnerAccentHex  = "FF99BF"

    // Cached — recomputed only when hex strings change, not on every render
    @State private var myAccent:      Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")
    @StateObject private var aiService = AIService.shared

    @State private var showAQIDetails  = false
    @State private var showRainDetails = false
    @State private var showWindDetails = false
    @State private var rainStartWithHer = false
    @State private var windStartWithHer = false
    @State private var showAlerts      = false
    @State private var planeRotation: Double = 0
    @State private var showMyVibe      = false
    @State private var showHerVibe     = false
    @State private var showFeelsLike   = false
    @State private var activeMetric: ComparisonMetric = .temp
    @State private var shareImage: IdentifiableImage? = nil
    @State private var showLocationDenied = false
    @State private var gpsSuccess = false
    @State private var appeared = false
    @Namespace private var animation
    @StateObject private var premium       = PremiumManager.shared
    @StateObject private var cardLayout    = CardLayoutManager.shared
    @State private var showPaywall         = false
    @State private var showCardCustomizer  = false
    @State private var showSkyDetail       = false
    @State private var skyDetailIsMe       = true
    @State private var scrollOffset: CGFloat = 0   // drives Living Sky parallax
    @State private var showVisitEditor     = false
    @AppStorage(Visit.dayKey)       private var visitDay       = ""
    @AppStorage(Visit.toPartnerKey) private var visitToPartner = true

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    headerSection
                    // Connection badge
                    if let badge = connectionBadge {
                        ConnectionBadgeView(badge: badge)
                    }
                    alertsSection
                    if weatherService.myCity.isEmpty {
                        LocatingCard()
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    } else if weatherService.myWeather == nil && weatherService.fetchError != nil {
                        ErrorRetryCard(
                            error: weatherService.fetchError ?? "Couldn\'t load weather",
                            isRetrying: weatherService.isFetching,
                            onRetry: { Task { await weatherService.fetchAllData() } }
                        )
                        .transition(.opacity)
                    } else if weatherService.myWeather == nil {
                        SkeletonHeroCard()
                            .transition(.opacity)
                    } else if weatherService.herCity.isEmpty {
                        NoPartnerCityCard()
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    } else if weatherService.locationState == .proximity {
                        reunionHeroCard
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    } else if weatherService.locationState == .transit {
                        transitHeroCard
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    } else {
                        unifiedHeroCard
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    }
                    // Next hour rain banner — minute-precise on WeatherKit, hourly fallback otherwise
                    NextHourBanner(
                        myMinutes:   weatherService.myMinuteForecast,
                        herMinutes:  weatherService.herMinuteForecast,
                        myHourly:    weatherService.myWeather?.hourly  ?? [],
                        herHourly:   weatherService.herWeather?.hourly ?? [],
                        myCity:      mySearchQuery,
                        herCity:     herSearchQuery,
                        partnerName: partnerName
                    )
                    visitSection
                    ForEach(cardLayout.cards) { card in
                        if card.isVisible {
                            cardSection(for: card.id)
                        }
                    }

                }
                .padding(16)
                .padding(.bottom, 130)
                .background(GeometryReader { g in
                    Color.clear.preference(key: SkyScrollKey.self,
                                           value: g.frame(in: .named("skyScroll")).minY)
                })
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: weatherService.myWeather != nil)
                .onLongPressGesture(minimumDuration: 0.6) {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    showCardCustomizer = true
                }
            }
            .coordinateSpace(name: "skyScroll")
            .onPreferenceChange(SkyScrollKey.self) { scrollOffset = $0 }
            .refreshable {
                await weatherService.fetchAllData()
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                if let myW = weatherService.myWeather, let herW = weatherService.herWeather {
                    aiService.fetchVibesIfNeeded(
                        myCity:      weatherService.myCity,
                        herCity:     weatherService.herCity,
                        myName:      myName,
                        herName:     partnerName,
                        myTemp:      Int(myW.current.temp),
                        herTemp:     Int(herW.current.temp),
                        myDesc:      myW.current.weather.first?.description ?? "",
                        herDesc:     herW.current.weather.first?.description ?? "",
                        myHumidity:  myW.current.humidity ?? myW.daily.first?.humidity ?? 0,
                        herHumidity: herW.current.humidity ?? herW.daily.first?.humidity ?? 0,
                        myWind:      Int(myW.current.wind_speed),
                        herWind:     Int(herW.current.wind_speed),
                        isImperial:  useImperial,
                        forceRefresh: true
                    )
                }
            }
            .navigationBarHidden(true)
            .background(
                // Single source of truth for the animated sky. LivingSkyView already
                // renders sun/moon/stars/clouds/rain/snow/fog/lightning per side, so the
                // legacy SpriteKit WeatherSceneView layer is intentionally gone — stacking
                // both drew duplicate (3+) suns once the celestial bodies were repositioned.
                backgroundLayer
                    .ignoresSafeArea()
            )

            // Floating share button
            if weatherService.myWeather != nil {
                Button(action: {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    generateShareCard()
                }) {
                    ZStack {
                        Circle()
                            .fill(.ultraThinMaterial)
                            .frame(width: 52, height: 52)
                            .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
                .padding(.trailing, 20)
                .padding(.bottom, 92)
            }
            } // ZStack
            .sheet(isPresented: $showAQIDetails) {
                AQIDetailSheet(myCity: mySearchQuery, herCity: herSearchQuery,
                               myAQIForecast: weatherService.myAQIForecast,
                               herAQIForecast: weatherService.herAQIForecast,
                               myOffset: weatherService.myWeather?.timezone_offset ?? 0,
                               herOffset: weatherService.herWeather?.timezone_offset ?? 0)
                    .presentationDetents([.fraction(0.75)])
            }
            .sheet(isPresented: $showRainDetails) {
                RainDetailSheet(myCity: mySearchQuery, herCity: herSearchQuery,
                                myForecast: weatherService.myWeather?.hourly ?? [],
                                herForecast: weatherService.herWeather?.hourly ?? [],
                                myOffset: weatherService.myWeather?.timezone_offset ?? 0,
                                herOffset: weatherService.herWeather?.timezone_offset ?? 0,
                                startWithHer: rainStartWithHer)
                    .presentationDetents([.fraction(0.6)])
            }
            .sheet(isPresented: $showWindDetails) {
                WindDetailSheet(myCity: mySearchQuery, herCity: herSearchQuery,
                                myForecast: weatherService.myWeather?.hourly ?? [],
                                herForecast: weatherService.herWeather?.hourly ?? [],
                                myOffset: weatherService.myWeather?.timezone_offset ?? 0,
                                herOffset: weatherService.herWeather?.timezone_offset ?? 0,
                                startWithHer: windStartWithHer)
                    .presentationDetents([.fraction(0.6)])
            }
        }
        .task {
            await weatherService.fetchAllData()
            guard let myW = weatherService.myWeather,
                  let herW = weatherService.herWeather else { return }
            aiService.fetchVibesIfNeeded(
                myCity:      weatherService.myCity,
                herCity:     weatherService.herCity,
                myName:      myName,
                herName:     partnerName,
                myTemp:      Int(myW.current.temp),
                herTemp:     Int(herW.current.temp),
                myDesc:      myW.current.weather.first?.description ?? "",
                herDesc:     herW.current.weather.first?.description ?? "",
                myHumidity:  myW.current.humidity ?? myW.daily.first?.humidity ?? 0,
                herHumidity: herW.current.humidity ?? herW.daily.first?.humidity ?? 0,
                myWind:      Int(myW.current.wind_speed),
                herWind:     Int(herW.current.wind_speed),
                isImperial:  useImperial
            )
        }
        .onAppear {
            myAccent      = Color(hex: myAccentHex)
            partnerAccent = Color(hex: partnerAccentHex)
        }
        .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
        .onReceive(weatherService.$myCity) { city in
            if !city.isEmpty { mySearchQuery = city }
        }
        .onReceive(weatherService.$herCity) { city in
            if !city.isEmpty { herSearchQuery = city }
        }
        .onReceive(weatherService.$locationDenied) { denied in
            if denied { showLocationDenied = true }
        }
        .alert("Location Access Needed", isPresented: $showLocationDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("OurSky needs your location to show your local weather. Please enable it in Settings.")
        }
        .sheet(item: $shareImage) { img in
            ShareSheet(image: img, title: "OurSky — \(mySearchQuery) & \(herSearchQuery)")
        }
        .sheet(isPresented: $showPaywall) { PaywallView() }
        .sheet(isPresented: $showCardCustomizer) { CardCustomizationView() }
        .sheet(isPresented: $showVisitEditor) {
            VisitEditorSheet(partnerName: partnerName == "Them" ? "them" : partnerName,
                             accent: partnerAccent) {
                weatherService.refreshNotifications()
            }
        }
        .sheet(isPresented: $showSkyDetail) {
            let daily  = skyDetailIsMe ? weatherService.myWeather?.daily  ?? [] : weatherService.herWeather?.daily  ?? []
            let tzOff  = skyDetailIsMe ? weatherService.myWeather?.timezone_offset ?? 0 : weatherService.herWeather?.timezone_offset ?? 0
            let name   = skyDetailIsMe ? myName : partnerName
            let accent = skyDetailIsMe ? myAccent : partnerAccent
            let city   = skyDetailIsMe ? mySearchQuery : herSearchQuery
            SkyDetailSheet(daily: daily, timezoneOffset: tzOff, personName: name, cityName: city, accentColor: accent)
        }
        .sheet(item: Binding<SourcePickerItem?>(
            get: {
                guard let p = weatherService.pendingSourcePicker else { return nil }
                return SourcePickerItem(isMe: p.isMe, cityName: p.cityName, lat: p.lat, lon: p.lon)
            },
            set: { if $0 == nil { weatherService.pendingSourcePicker = nil } }
        )) { item in
            SourcePickerSheet(
                item: item,
                myAccent: myAccent,
                partnerAccent: partnerAccent,
                myName: myName,
                partnerName: partnerName,
                onPick: { source in
                    // Dismiss immediately by clearing pendingSourcePicker,
                    // then confirm + fetch on next runloop tick
                    weatherService.pendingSourcePicker = nil
                    Task {
                        await weatherService.confirmSourceAndFetch(isMe: item.isMe, source: source)
                    }
                }
            )
            .presentationDetents([.height(400)])
            .presentationDragIndicator(.hidden)
        }
    }

    // MARK: Share Card Generation
    @MainActor
    func generateShareCard() {
        guard let myW = weatherService.myWeather,
              let herW = weatherService.herWeather else { return }

        let card = ShareCardView(
            myWeather:   myW,
            herWeather:  herW,
            myName:      myName,
            partnerName: partnerName,
            myCity:      mySearchQuery,
            herCity:     herSearchQuery,
            useImperial: useImperial
        )

        let cardSize = CGSize(width: 390, height: 680)
        let host = UIHostingController(rootView: card)
        host.view.frame = CGRect(x: -1000, y: -1000, width: cardSize.width, height: cardSize.height)
        host.view.backgroundColor = .clear
        // Strip all safe-area insets so status bar / home indicator don't push content
        host.view.insetsLayoutMarginsFromSafeArea = false
        if #available(iOS 16.0, *) { host.safeAreaRegions = [] }

        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first?.windows.first else { return }

        window.addSubview(host.view)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()

        // Use alpha-enabled format so rounded-corner clipping shows as transparent
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 3   // @3x for crisp output on ProMotion screens
        let renderer = UIGraphicsImageRenderer(size: cardSize, format: format)
        let img = renderer.image { _ in
            host.view.drawHierarchy(
                in: CGRect(origin: .zero, size: cardSize),
                afterScreenUpdates: true
            )
        }
        host.view.removeFromSuperview()
        self.shareImage = IdentifiableImage(image: img)
    }

    // MARK: Dynamic card dispatch
    @ViewBuilder
    private func cardSection(for id: String) -> some View {
        switch id {
        case "sun_arcs":  sunArcsSection
        case "data_grid": dataGridSection
        case "radar":     stormRadarSection
        case "hourly":    hourlySection
        case "five_day":  fiveDayComparisonSection
        case "moon":      moonPhaseSection
        case "same_sky":  sameSkySection
        default:          EmptyView()
        }
    }

    // MARK: Background — Living Sky (animated), falls back to the same gradient
    var backgroundLayer: some View {
        let myCur  = weatherService.myWeather?.current
        let herCur = weatherService.herWeather?.current
        let myIcon  = myCur?.weather.first?.icon  ?? "01d"
        let herIcon = herCur?.weather.first?.icon ?? "01d"
        let now = Date().timeIntervalSince1970
        let mySun  = SkySun(sunrise: myCur?.sunrise  ?? 0, sunset: myCur?.sunset  ?? 0, now: now)
        let herSun = SkySun(sunrise: herCur?.sunrise ?? 0, sunset: herCur?.sunset ?? 0, now: now)
        // Normalised temperature gap: 12°C (≈22°F) or more reads as fully "far apart"
        let spread: Double = {
            guard let a = myCur?.temp, let b = herCur?.temp else { return 0 }
            return min(1, abs(a - b) / (useImperial ? 22 : 12))
        }()
        return LivingSkyView(topIcon: myIcon, botIcon: herIcon,
                             topWind: myCur?.wind_speed ?? 0, botWind: herCur?.wind_speed ?? 0,
                             topSun: mySun, botSun: herSun,
                             topMoonPhase: weatherService.myWeather?.daily.first?.moon_phase  ?? 0.25,
                             botMoonPhase: weatherService.herWeather?.daily.first?.moon_phase ?? 0.25,
                             tempSpread: spread, scrollOffset: scrollOffset)
    }

    // MARK: Header
    var headerSection: some View {
        HStack(spacing: 6) {
            Text("OurSky")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .fixedSize()
            Spacer(minLength: 4)
            // GPS button
            Button(action: {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                weatherService.requestLocationPermission()
            }) {
                ZStack {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .black))
                        .foregroundColor(.green)
                        .opacity(gpsSuccess ? 1 : 0)
                        .scaleEffect(gpsSuccess ? 1 : 0.3)
                    Image(systemName: weatherService.isLocating ? "circle.dotted" : "location.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(myAccent)
                        .opacity(gpsSuccess ? 0 : 1)
                        .rotationEffect(.degrees(weatherService.isLocating ? 360 : 0))
                        .animation(weatherService.isLocating ? .linear(duration: 1).repeatForever(autoreverses: false) : .default, value: weatherService.isLocating)
                }
                .frame(width: 30, height: 30)
                .background(.ultraThinMaterial)
                .clipShape(Circle())
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: gpsSuccess)
            }
            .onReceive(weatherService.$lastGPSUpdate) { date in
                guard date != .distantPast else { return }
                gpsSuccess = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    withAnimation { gpsSuccess = false }
                }
            }
            // Feels / Actual toggle pill
            Button(action: {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showFeelsLike.toggle()
            }) {
                HStack(spacing: 4) {
                    Image(systemName: showFeelsLike ? "hand.raised.fill" : "thermometer.medium")
                        .font(.system(size: 11))
                    Text(showFeelsLike ? "Feels" : "Actual")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(.ultraThinMaterial)
                .foregroundColor(showFeelsLike ? .sunGold : .white)
                .clipShape(Capsule())
            }
            // °C | °F pill
            Button(action: {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.easeInOut(duration: 0.2)) { useImperial.toggle() }
            }) {
                HStack(spacing: 4) {
                    Text("°C").foregroundColor(useImperial ? .white.opacity(0.3) : .white)
                    Text("|").foregroundColor(.white.opacity(0.15))
                    Text("°F").foregroundColor(useImperial ? .white : .white.opacity(0.3))
                }
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .padding(.horizontal, 8).padding(.vertical, 7)
                .background(.ultraThinMaterial).clipShape(Capsule())
            }
        }.padding(.top, 10)
    }

    // MARK: Alerts
    @ViewBuilder var alertsSection: some View {
        let myAlerts  = weatherService.myWeather?.alerts  ?? []
        let herAlerts = weatherService.herWeather?.alerts ?? []
        let allAlerts: [(alert: AlertWeather, city: String, accentColor: Color, isMine: Bool)] =
            myAlerts.map  { ($0, weatherService.myCity,  myAccent,      true)  } +
            herAlerts.map { ($0, weatherService.herCity, partnerAccent, false) }

        if !allAlerts.isEmpty {
            VStack(spacing: 6) {
                // Collapsed pill — always visible when alerts exist
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        showAlerts.toggle()
                    }
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.yellow)
                        Text("\(allAlerts.count) weather alert\(allAlerts.count > 1 ? "s" : "")")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.85))
                        Spacer()
                        Image(systemName: showAlerts ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.4))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color.yellow.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.yellow.opacity(0.25), lineWidth: 1))
                }
                .buttonStyle(PlainButtonStyle())

                // Expanded alert banners
                if showAlerts {
                    VStack(spacing: 8) {
                        ForEach(allAlerts, id: \.alert.id) { item in
                            WeatherAlertBanner(
                                alert: item.alert,
                                cityName: item.city,
                                accentColor: item.accentColor,
                                timezoneOffset: item.isMine
                                    ? (weatherService.myWeather?.timezone_offset ?? 0)
                                    : (weatherService.herWeather?.timezone_offset ?? 0)
                            )
                        }
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    // MARK: Hero Card
        var unifiedHeroCard: some View {
            VStack(spacing: 0) {
                HeroLocationRow(isMe: true,  query: mySearchQuery,
                                weather: weatherService.myWeather,
                                showVibe: $showMyVibe,
                                myName: myName, partnerName: partnerName,
                                useImperial: useImperial, showFeelsLike: showFeelsLike,
                                myAccent: myAccent, partnerAccent: partnerAccent,
                                aiService: aiService)

                // Distance divider — the meeting-line thread where the two skies join
                HStack(spacing: 8) {
                    MeetingThread()
                    DistancePill(label: distanceLabel, onTap: {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.easeInOut(duration: 0.4)) { planeRotation += 360 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            // 1. Swap the cities
                            let tmpCity = mySearchQuery; mySearchQuery = herSearchQuery; herSearchQuery = tmpCity
                            
                            // 2. Swap the names so they follow the cities!
                            let tmpName = myName; myName = partnerName; partnerName = tmpName
                            
                            // 3. Swap the backend data
                            weatherService.swapLocations()
                        }
                    })
                    MeetingThread()
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
                .rotation3DEffect(.degrees(planeRotation), axis: (x: 0, y: 1, z: 0))

                HeroLocationRow(isMe: false, query: herSearchQuery,
                                weather: weatherService.herWeather,
                                showVibe: $showHerVibe,
                                myName: myName, partnerName: partnerName,
                                useImperial: useImperial, showFeelsLike: showFeelsLike,
                                myAccent: myAccent, partnerAccent: partnerAccent,
                                aiService: aiService)

                // Source label — shows per-person sources if they differ
                let sourceName = sourceLabel(weatherService.myWeatherSource, lat: weatherService.myWeather?.lat ?? 0, lon: weatherService.myWeather?.lon ?? 0) ==
                                 sourceLabel(weatherService.herWeatherSource, lat: weatherService.herWeather?.lat ?? 0, lon: weatherService.herWeather?.lon ?? 0)
                    ? sourceLabel(weatherService.myWeatherSource, lat: weatherService.myWeather?.lat ?? 0, lon: weatherService.myWeather?.lon ?? 0)
                    : "\(sourceLabel(weatherService.myWeatherSource, lat: weatherService.myWeather?.lat ?? 0, lon: weatherService.myWeather?.lon ?? 0)) · \(sourceLabel(weatherService.herWeatherSource, lat: weatherService.herWeather?.lat ?? 0, lon: weatherService.herWeather?.lon ?? 0))"
                HStack(spacing: 4) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 9))
                    Text(sourceName)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                }
                .foregroundColor(.white.opacity(0.25))
                .padding(.bottom, 10)
            }
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [myAccent.opacity(0.6), .white.opacity(0.1), partnerAccent.opacity(0.6)],
                            startPoint: .top, endPoint: .bottom
                        ), lineWidth: 1.5
                    )
            )
            .shadow(color: myAccent.opacity(0.15), radius: 24, x: 0, y: -8)
            .shadow(color: partnerAccent.opacity(0.15), radius: 24, x: 0, y: 8)
        }

    // MARK: Reunion Card
    var reunionHeroCard: some View {
        VStack(spacing: 16) {
            Image(systemName: "heart.fill")
                .font(.system(size: 36))
                .foregroundColor(.roseLight)
                .padding(.top, 12)
            
            Text("Under the Same Sky")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
            
            Text("You're both in \(mySearchQuery) right now!")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
            
            if let weather = weatherService.myWeather {
                let temp = useImperial ? (weather.current.temp * 9/5 + 32) : weather.current.temp
                HStack(spacing: 12) {
                    Image(systemName: getWeatherIcon(for: weather.current.weather.first?.icon ?? "01d"))
                        .font(.system(size: 28))
                        .symbolRenderingMode(.multicolor)
                    Text("\(Int(temp))°")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(LinearGradient(colors: [myAccent.opacity(0.6), partnerAccent.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
        .shadow(color: .roseLight.opacity(0.2), radius: 24, x: 0, y: 8)
    }

    // MARK: Transit Card
    var transitHeroCard: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("CLOSING THE DISTANCE")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundColor(myAccent)
                    Text("\(weatherService.activeTransitDistanceKm) km remaining")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                Spacer()
                Image(systemName: "airplane.departure")
                    .font(.system(size: 26))
                    .foregroundColor(partnerAccent)
            }
            
            // Progress Bar
            GeometryReader { geo in
                let progress = CGFloat(max(0, 1.0 - (Double(weatherService.activeTransitDistanceKm) / 600.0)))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1)).frame(height: 6)
                    Capsule()
                        .fill(LinearGradient(colors: [myAccent, partnerAccent], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(12, geo.size.width * progress), height: 6)
                }
            }
            .frame(height: 6)
            
            HStack {
                Text(mySearchQuery).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.6))
                Spacer()
                Text(herSearchQuery).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.6))
            }
        }
        .padding(28)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(LinearGradient(colors: [myAccent.opacity(0.5), partnerAccent.opacity(0.5)], startPoint: .leading, endPoint: .trailing), lineWidth: 1.5))
        .shadow(color: partnerAccent.opacity(0.15), radius: 24, x: 0, y: 8)
    }

    // MARK: Care Prompt
    @ViewBuilder var carePromptSection: some View {
        if let note = loveNote {
            Button(action: { sendText(message: note.message) }) {
                HStack(spacing: 12) {
                    Image(systemName: note.icon).font(.system(size: 16, weight: .semibold))
                    Text(note.label).font(.system(size: 14, weight: .bold, design: .rounded))
                    Spacer()
                    Image(systemName: "paperplane.fill").font(.system(size: 13))
                }
                .foregroundColor(.white)
                .padding(16)
                .background(
                    LinearGradient(
                        colors: [partnerAccent.opacity(0.45), myAccent.opacity(0.35)],
                        startPoint: .leading, endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1))
            }
        }
    }

    // MARK: Sun Arcs
    var sunArcsSection: some View {
        let mySR  = weatherService.myWeather?.current.sunrise ?? 0
        let mySS  = weatherService.myWeather?.current.sunset  ?? 0
        let herSR = weatherService.herWeather?.current.sunrise ?? 0
        let herSS = weatherService.herWeather?.current.sunset  ?? 0
        let myTZ  = weatherService.myWeather?.timezone_offset ?? 0
        let herTZ = weatherService.herWeather?.timezone_offset ?? 0

        return VStack(spacing: 0) {
            // Existing arcs
            HStack(spacing: 0) {
                Button {
                    skyDetailIsMe = true
                    showSkyDetail = true
                } label: {
                    SunArcView(title: "\(myName.uppercased())'S SKY",
                               accentColor: myAccent,
                               sunrise: mySR, sunset: mySS,
                               timezoneOffset: myTZ,
                               moonrise:    weatherService.myWeather?.daily.first?.moonrise   ?? 0,
                               moonset:     weatherService.myWeather?.daily.first?.moonset    ?? 0,
                               moonPhase:   weatherService.myWeather?.daily.first?.moon_phase ?? 0,
                               nextSunrise: weatherService.myWeather?.daily.dropFirst().first?.sunrise ?? 0)
                }
                .buttonStyle(PressableCard())
                Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1).padding(.vertical, 12)
                Button {
                    skyDetailIsMe = false
                    showSkyDetail = true
                } label: {
                    SunArcView(title: "\(partnerName.uppercased())'S SKY",
                               accentColor: partnerAccent,
                               sunrise: herSR, sunset: herSS,
                               timezoneOffset: herTZ,
                               moonrise:    weatherService.herWeather?.daily.first?.moonrise   ?? 0,
                               moonset:     weatherService.herWeather?.daily.first?.moonset    ?? 0,
                               moonPhase:   weatherService.herWeather?.daily.first?.moon_phase ?? 0,
                               nextSunrise: weatherService.herWeather?.daily.dropFirst().first?.sunrise ?? 0)
                }
                .buttonStyle(PressableCard())
            }
            .padding(.vertical, 16)

            // Sync timeline bar — only when at least one person has daylight
            let now = Date().timeIntervalSince1970
            let myInDay  = now >= mySR && now < mySS
            let herInDay = now >= herSR && now < herSS
            if mySR > 0 && herSR > 0 && (myInDay || herInDay) {
                SunriseSyncBar(
                    mySunrise: mySR, mySunset: mySS,
                    herSunrise: herSR, herSunset: herSS,
                    myOffset: myTZ, herOffset: herTZ,
                    myName: myName, partnerName: partnerName,
                    myAccent: myAccent, partnerAccent: partnerAccent
                )
            }
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    // MARK: Data Grid
    var dataGridSection: some View {
        let myPop   = weatherService.myWeather?.hourly.first?.pop  ?? 0
        let herPop  = weatherService.herWeather?.hourly.first?.pop ?? 0
        let myWind  = weatherService.myWeather?.current.wind_speed  ?? 0
        let herWind = weatherService.herWeather?.current.wind_speed ?? 0
        let myGust  = weatherService.myWeather?.daily.first?.wind_gust_max
        let herGust = weatherService.herWeather?.daily.first?.wind_gust_max
        let myDew   = weatherService.myWeather?.hourly.first?.dew_point
        let herDew  = weatherService.herWeather?.hourly.first?.dew_point
        let myPressure  = weatherService.myWeather?.current.pressure
        let herPressure = weatherService.herWeather?.current.pressure
        let myVis   = weatherService.myWeather?.current.visibility
        let herVis  = weatherService.herWeather?.current.visibility
        let myUV    = weatherService.myWeather?.current.uvi
        let herUV   = weatherService.herWeather?.current.uvi

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                Button(action: { rainStartWithHer = herPop > myPop; showRainDetails.toggle() }) {
                    GlassSquareView(
                        icon: "drop.fill", title: "RAIN",
                        myValue:  "\(Int(myPop * 100))%",
                        herValue: "\(Int(herPop * 100))%",
                        myCity:   mySearchQuery,
                        herCity:  herSearchQuery,
                        myAccentColor: myAccent,
                        herAccentColor: partnerAccent,
                        myDetail:    rainBarData,
                        herDetail:   herRainBarData,
                        showHerFirst: herPop > myPop
                    )
                }.buttonStyle(PlainButtonStyle())
                Button(action: { windStartWithHer = herWind > myWind; showWindDetails.toggle() }) {
                    GlassSquareView(
                        icon: "wind", title: "WIND",
                        myValue:  formatWind(myWind),
                        herValue: formatWind(herWind),
                        myCity:   mySearchQuery,
                        herCity:  herSearchQuery,
                        myAccentColor:  myAccent,
                        herAccentColor: partnerAccent,
                        myDetail:    windBarData,
                        herDetail:   herWindBarData,
                        mySubValue:  myGust.map  { "↑ \(formatWind($0)) gusts" } ?? "",
                        herSubValue: herGust.map { "↑ \(formatWind($0)) gusts" } ?? "",
                        showHerFirst: herWind > myWind
                    )
                }.buttonStyle(PlainButtonStyle())
                Button(action: { showAQIDetails.toggle() }) {
                    AQISquareView(
                        myAQI: weatherService.myAQIForecast.first?.main.aqi ?? 1,
                        herAQI: weatherService.herAQIForecast.first?.main.aqi ?? 1,
                        myCity: mySearchQuery,
                        herCity: herSearchQuery,
                        myAccent: myAccent,
                        herAccent: partnerAccent
                    )
                }.buttonStyle(PressableCard())
                if myUV != nil || herUV != nil {
                    UVSquareView(
                        myUV:    myUV,
                        herUV:   herUV,
                        myPeak:  weatherService.myWeather?.daily.first?.uvi,
                        herPeak: weatherService.herWeather?.daily.first?.uvi,
                        myCity:  mySearchQuery,
                        herCity: herSearchQuery,
                        myAccent:  myAccent,
                        herAccent: partnerAccent
                    )
                }
                if myDew != nil || herDew != nil {
                    DewSquareView(
                        myDew:   myDew,
                        herDew:  herDew,
                        myCity:  mySearchQuery,
                        herCity: herSearchQuery,
                        myAccent:  myAccent,
                        herAccent: partnerAccent,
                        useImperial: useImperial
                    )
                }
                if myVis != nil || herVis != nil {
                    GlassSquareView(
                        icon: "eye.fill", title: "VISIBILITY",
                        myValue:  myVis.map  { formatVisibility($0, imperial: useImperial) } ?? "—",
                        herValue: herVis.map { formatVisibility($0, imperial: useImperial) } ?? "—",
                        myCity:   mySearchQuery,
                        herCity:  herSearchQuery,
                        myAccentColor:  myAccent,
                        herAccentColor: partnerAccent,
                        myDetail:  visBarData(weatherService.myWeather, imperial: useImperial),
                        herDetail: visBarData(weatherService.herWeather, imperial: useImperial),
                        showHerFirst: (herVis ?? 0) < (myVis ?? 0)
                    )
                }
                if myPressure != nil || herPressure != nil {
                    PressureSquareView(
                        myPressure:  myPressure,
                        herPressure: herPressure,
                        myCity:  mySearchQuery,
                        herCity: herSearchQuery,
                        myAccent:  myAccent,
                        herAccent: partnerAccent,
                        useImperial: useImperial
                    )
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.horizontal, -16)
    }

    private func formatVisibility(_ meters: Double, imperial: Bool) -> String {
        if imperial {
            let miles = meters / 1609.34
            return miles >= 10 ? "\(Int(miles.rounded()))mi" : String(format: "%.1fmi", miles)
        } else {
            let km = meters / 1000
            return km >= 10 ? "\(Int(km.rounded()))km" : String(format: "%.1fkm", km)
        }
    }

    private func visBarData(_ weather: OneCallResponse?, imperial: Bool) -> [(value: Double, label: String)] {
        guard let w = weather else { return [] }
        let tz = w.timezone_offset
        return Array(w.hourly.prefix(6)).compactMap { h -> (Double, String)? in
            guard let vis = h.visibility else { return nil }
            let km = vis / 1000
            return (min(km, 20), formatHour(unix: h.dt, tz: tz))
        }
    }

    private var rainBarData: [(value: Double, label: String)] {
        let tz    = weatherService.myWeather?.timezone_offset ?? 0
        let hours = weatherService.myWeather?.hourly ?? []
        return Array(hours.prefix(6)).map { h in
            ((h.pop ?? 0) * 100, formatHour(unix: h.dt, tz: tz))
        }
    }
    private var herRainBarData: [(value: Double, label: String)] {
        let tz    = weatherService.herWeather?.timezone_offset ?? 0
        let hours = weatherService.herWeather?.hourly ?? []
        return Array(hours.prefix(6)).map { h in
            ((h.pop ?? 0) * 100, formatHour(unix: h.dt, tz: tz))
        }
    }
    private var windBarData: [(value: Double, label: String)] {
        let tz    = weatherService.myWeather?.timezone_offset ?? 0
        let hours = weatherService.myWeather?.hourly ?? []
        return Array(hours.prefix(6)).map { h in
            (h.wind_speed, formatHour(unix: h.dt, tz: tz))
        }
    }
    private var herWindBarData: [(value: Double, label: String)] {
        let tz    = weatherService.herWeather?.timezone_offset ?? 0
        let hours = weatherService.herWeather?.hourly ?? []
        return Array(hours.prefix(6)).map { h in
            (h.wind_speed, formatHour(unix: h.dt, tz: tz))
        }
    }
    private func formatHour(unix: TimeInterval, tz: Int) -> String {
        Fmt.hourLabel(unix: unix, tz: tz)
    }

    // MARK: Storm Radar
    @ViewBuilder var stormRadarSection: some View {
        let myHourly  = weatherService.myWeather?.hourly  ?? []
        let herHourly = weatherService.herWeather?.hourly ?? []
        let myIcon    = weatherService.myWeather?.current.weather.first?.icon  ?? "01d"
        let herIcon   = weatherService.herWeather?.current.weather.first?.icon ?? "01d"
        let myMaxPop  = myHourly.prefix(12).compactMap { $0.pop }.max() ?? 0
        let herMaxPop = herHourly.prefix(12).compactMap { $0.pop }.max() ?? 0
        let isStormy  = { (icon: String) in icon.contains("11") || icon.contains("09") || icon.contains("10") }
        let showRadar = myMaxPop > 0.30 || herMaxPop > 0.30 || isStormy(myIcon) || isStormy(herIcon)
        if showRadar {
            if premium.isPremium {
                StormRadarCard(
                    myHourly:  Array(myHourly.prefix(12)),
                    herHourly: Array(herHourly.prefix(12)),
                    myIcon:    myIcon,
                    herIcon:   herIcon,
                    myCity:    mySearchQuery,
                    herCity:   herSearchQuery,
                    myAccent:  myAccent,
                    herAccent: partnerAccent,
                    myLat:     weatherService.myWeather?.lat  ?? 0,
                    myLon:     weatherService.myWeather?.lon  ?? 0,
                    herLat:    weatherService.herWeather?.lat ?? 0,
                    herLon:    weatherService.herWeather?.lon ?? 0
                )
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                LockedFeatureCard(
                    icon: "cloud.bolt.rain.fill",
                    title: "Storm Radar",
                    subtitle: "See live radar when storms are near",
                    accent: myAccent,
                    onUpgrade: { showPaywall = true }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
            }
        }
    }

    // MARK: Hourly
    var hourlySection: some View {
        HourlySectionView(
            myName: myName, myCity: mySearchQuery,
            partnerName: partnerName, herCity: herSearchQuery,
            myHourly: weatherService.myWeather?.hourly ?? [],
            herHourly: weatherService.herWeather?.hourly ?? [],
            myOffset: weatherService.myWeather?.timezone_offset ?? 0,
            herOffset: weatherService.herWeather?.timezone_offset ?? 0,
            showFeelsLike: showFeelsLike, useImperial: useImperial,
            myAccent: myAccent, partnerAccent: partnerAccent
        )
    }

    // MARK: 5-Day
    @ViewBuilder var fiveDayComparisonSection: some View {
        let myDaily  = Array((weatherService.myWeather?.daily  ?? []).prefix(5))
        let herDaily = Array((weatherService.herWeather?.daily ?? []).prefix(5))
        if min(myDaily.count, herDaily.count) > 0 {
            FiveDaySectionView(
                myDaily: myDaily, herDaily: herDaily,
                myName: myName, partnerName: partnerName,
                myCity: mySearchQuery, herCity: herSearchQuery,
                myHourly: weatherService.myWeather?.hourly ?? [],
                herHourly: weatherService.herWeather?.hourly ?? [],
                myOffset: weatherService.myWeather?.timezone_offset ?? 0,
                herOffset: weatherService.herWeather?.timezone_offset ?? 0,
                activeMetric: $activeMetric, useImperial: useImperial,
                sharedWeatherMatch: sharedWeatherMatch,
                animation: animation,
                myAccent: myAccent, partnerAccent: partnerAccent
            )
        }
    }

    // MARK: Moon Phase
    @ViewBuilder var moonPhaseSection: some View {
        let myPhase  = weatherService.myWeather?.daily.first?.moon_phase  ?? 0
        let herPhase = weatherService.herWeather?.daily.first?.moon_phase ?? 0
        if weatherService.myWeather != nil {
            MoonPhaseCard(myPhase: myPhase, herPhase: herPhase,
                          myName: myName, partnerName: partnerName,
                          myCity: mySearchQuery, herCity: herSearchQuery,
                          myAccent: myAccent, partnerAccent: partnerAccent,
                          myDailyPhases: (weatherService.myWeather?.daily ?? []).map { ($0.dt, $0.moon_phase ?? 0) },
                          myWeatherIcon: weatherService.myWeather?.current.weather.first?.icon ?? "01d",
                          herWeatherIcon: weatherService.herWeather?.current.weather.first?.icon ?? "01d")
        }
    }

    @ViewBuilder var sameSkySection: some View {
        if weatherService.myWeather != nil, weatherService.herWeather != nil, !weatherService.herCity.isEmpty,
           weatherService.locationState != .proximity {
            SameSkyCard(moments: weatherService.skyMoments,
                        partnerName: partnerName,
                        herCity: herSearchQuery,
                        herTimeZone: weatherService.herWeather.flatMap { TimeZone(identifier: $0.timezone) } ?? .current,
                        myAccent: myAccent, partnerAccent: partnerAccent)
        }
    }

    @ViewBuilder var visitSection: some View {
        if let days = Visit.daysUntil(visitDay), days >= 0, !weatherService.herCity.isEmpty {
            VisitCountdownCard(day: visitDay, toPartner: visitToPartner,
                               partnerName: partnerName == "Them" ? "them" : partnerName,
                               myCity: mySearchQuery, herCity: herSearchQuery,
                               myWeather: weatherService.myWeather, herWeather: weatherService.herWeather,
                               useImperial: useImperial, myAccent: myAccent, partnerAccent: partnerAccent,
                               onEdit: { showVisitEditor = true })
        }
    }

    // MARK: Helpers
    var connectionBadge: (text: String, icon: String, color: Color)? {
        guard let mine = weatherService.myWeather, let hers = weatherService.herWeather else { return nil }
        let diff      = abs(mine.current.temp - hers.current.temp)
        let myIcon    = getWeatherIcon(for: mine.current.weather.first?.icon ?? "")
        let herIcon   = getWeatherIcon(for: hers.current.weather.first?.icon ?? "")
        let same      = myIcon == herIcon
        if same && diff <= 1  { return ("Perfect Match", "sparkles", .roseLight) }
        if diff <= 2           { return ("Thermal Twins", "thermometer.sun.fill", .sunGold) }
        let stormy = { (i: String) in i.contains("rain") || i.contains("snow") || i.contains("bolt") }
        if stormy(myIcon) && stormy(herIcon) { return ("Same Storm", "cloud.bolt.rain.fill", .skyBlue) }
        if same                { return ("Sharing the Sky", "heart.fill", .roseLight) }
        return nil
    }

    var loveNote: (message: String, label: String, icon: String)? {
        guard let hers = weatherService.herWeather else { return nil }
        let temp = hers.current.temp; let desc = hers.current.weather.first?.description.lowercased() ?? ""
        let city = herSearchQuery; let name = partnerName
        if desc.contains("bolt") || desc.contains("thunder") { return ("Stay safe in the storm in \(city)! ⚡️❤️", "Send \(name) a storm note", "cloud.bolt.fill") }
        if desc.contains("snow") { return ("It's snowing in \(city)! Stay warm. ❄️☕️", "Send \(name) a cozy note", "snowflake") }
        if desc.contains("rain") { return ("Raining in \(city). Thinking of you. ☔️💕", "Send \(name) a rainy note", "cloud.rain.fill") }
        if temp > 32 { return ("So hot in \(city)! 🍦 Sending cool vibes.", "Send \(name) a 'stay cool' note", "sun.max.fill") }
        if temp < 0  { return ("Freezing in \(city)! Sending a warm hug. 🧣", "Send \(name) a warm hug", "thermometer.snowflake") }
        if desc.contains("clear") && temp > 18 && temp < 26 { return ("Perfect day in \(city)! 🌸✨", "Send \(name) a 'perfect day' note", "sun.max.fill") }
        return nil
    }

    var sharedWeatherMatch: String? {
        let md = Array((weatherService.myWeather?.daily  ?? []).prefix(5))
        let hd = Array((weatherService.herWeather?.daily ?? []).prefix(5))
        for i in 0..<min(md.count, hd.count) {
            let mi = getWeatherIcon(for: md[i].weather.first?.icon ?? "")
            let hi = getWeatherIcon(for: hd[i].weather.first?.icon ?? "")
            if mi == hi {
                let day = getShortDay(from: md[i].dt, offset: weatherService.myWeather?.timezone_offset ?? 0)
                if mi.contains("rain")  { return "Both in the rain on \(day) 🌧️" }
                if mi.contains("sun")   { return "Sunny together on \(day) ☀️" }
                if mi.contains("snow")  { return "Snow day on \(day) ❄️" }
                return "Matching skies on \(day)"
            }
        }
        return nil
    }

    var distanceLabel: String {
        guard let a = weatherService.myWeather, let b = weatherService.herWeather else { return "··· km" }
        let km = haversineKm(lat1: a.lat, lon1: a.lon, lat2: b.lat, lon2: b.lon)
        return useImperial ? "\(Int(Double(km) * 0.621371)) mi\napart" : "\(Int(km)) km\napart"
    }

    func formatWind(_ s: Double) -> String { useImperial ? "\(Int(s * 0.621371)) mph" : "\(Int(s)) km/h" }
    func formatTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }
    func sourceLabel(_ source: String, lat: Double, lon: Double) -> String {
        switch source {
        case "weather_kit": return "WeatherKit"
        case "open_meteo":  return WeatherService.isOutsideHRRR(lat: lat, lon: lon) ? "GFS" : "HRRR+GFS"
        default:            return "OWM"
        }
    }
}

// MARK: - CONNECTION BADGE
struct ConnectionBadgeView: View {
    let badge: (text: String, icon: String, color: Color)
    private var isPerfectMatch: Bool { badge.text == "Perfect Match" }
    @State private var shimmer: CGFloat = -1
    @State private var pulse = false

    var body: some View {
        ZStack {
            // Pulse rings — only on Perfect Match
            if isPerfectMatch {
                ForEach(0..<2, id: \.self) { i in
                    Capsule()
                        .stroke(badge.color.opacity(pulse ? 0 : 0.5), lineWidth: 1)
                        .scaleEffect(pulse ? 1.5 + CGFloat(i) * 0.2 : 1)
                        .opacity(pulse ? 0 : 1)
                        .animation(
                            .easeOut(duration: 1.8)
                            .repeatForever(autoreverses: false)
                            .delay(Double(i) * 0.6),
                            value: pulse
                        )
                }
            }

            // Badge pill
            HStack(spacing: 7) {
                Image(systemName: badge.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(badge.color)
                Text(badge.text)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.9))
            }
            .padding(.horizontal, 18).padding(.vertical, 9)
            .background(
                ZStack {
                    Capsule().fill(badge.color.opacity(0.15))
                    // Shimmer sweep — only on Perfect Match
                    if isPerfectMatch {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, .white.opacity(0.25), .clear],
                                    startPoint: .init(x: shimmer, y: 0.5),
                                    endPoint:   .init(x: shimmer + 0.4, y: 0.5)
                                )
                            )
                    }
                }
            )
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(
                        isPerfectMatch
                            ? LinearGradient(colors: [badge.color.opacity(0.7), badge.color.opacity(0.3), badge.color.opacity(0.7)],
                                             startPoint: .leading, endPoint: .trailing)
                            : LinearGradient(colors: [badge.color.opacity(0.3), badge.color.opacity(0.3)],
                                             startPoint: .leading, endPoint: .trailing),
                        lineWidth: 1
                    )
            )
        }
        .frame(maxWidth: .infinity)
        .transition(.scale.combined(with: .opacity))
        .onAppear {
            guard isPerfectMatch else { return }
            pulse = true
            withAnimation(.linear(duration: 2.2).repeatForever(autoreverses: false).delay(0.5)) {
                shimmer = 1.4
            }
        }
    }
}

// MARK: - HOURLY SECTION
struct HourlySectionView: View {
    let myName: String; let myCity: String
    let partnerName: String; let herCity: String
    let myHourly: [HourlyWeather]; let herHourly: [HourlyWeather]
    let myOffset: Int; let herOffset: Int
    let showFeelsLike: Bool; let useImperial: Bool
    let myAccent: Color; let partnerAccent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: "clock.fill").foregroundColor(.white.opacity(0.5)).font(.system(size: 11))
                Text("HOURLY FORECAST")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                    .tracking(1.5)
            }
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 14)

            VStack(spacing: 14) {
                personHourlyRow(name: myName, city: myCity, color: myAccent,
                                forecast: myHourly, tz: myOffset)
                Divider().background(Color.white.opacity(0.1)).padding(.horizontal, 20)
                personHourlyRow(name: partnerName, city: herCity, color: partnerAccent,
                                forecast: herHourly, tz: herOffset)
            }
            .padding(.bottom, 20)
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    @ViewBuilder
    private func personHourlyRow(name: String, city: String, color: Color,
                                  forecast: [HourlyWeather], tz: Int) -> some View {
        HStack(spacing: 5) {
            Text(name.uppercased()).font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundColor(color)
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            Text("·").foregroundColor(.white.opacity(0.25))
            Text(city.uppercased()).font(.system(size: 9, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.55))
                .lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 0)
        }.padding(.horizontal, 20)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 18) {
                ForEach(Array(forecast.prefix(24))) { item in
                    HourlyCell(item: item, tz: tz, showFeelsLike: showFeelsLike, useImperial: useImperial)
                }
            }.padding(.horizontal, 20)
        }
    }
}

private struct SelectedDayIndex: Identifiable { let index: Int; var id: Int { index } }

// MARK: - FIVE DAY SECTION
struct FiveDaySectionView: View {
    let myDaily: [DailyWeather]; let herDaily: [DailyWeather]
    let myName: String; let partnerName: String
    let myCity: String; let herCity: String
    let myHourly: [HourlyWeather]; let herHourly: [HourlyWeather]
    let myOffset: Int; let herOffset: Int
    @Binding var activeMetric: ComparisonMetric
    let useImperial: Bool
    let sharedWeatherMatch: String?
    var animation: Namespace.ID
    let myAccent: Color; let partnerAccent: Color

    @State private var selectedDayIndex: Int? = nil

    private var count: Int { min(myDaily.count, herDaily.count) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
                .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 12)
            HStack { Spacer(); metricToggleBar; Spacer() }
                .padding(.horizontal, 20).padding(.bottom, 10)
            nameRow
                .padding(.horizontal, 20).padding(.bottom, 10)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(0..<count, id: \.self) { i in
                        DayCardView(
                            myDaily: myDaily[i], herDaily: herDaily[i],
                            myHourly: myHourly, herHourly: herHourly,
                            myOffset: myOffset, herOffset: herOffset,
                            myName: myName, partnerName: partnerName,
                            myCity: myCity, herCity: herCity,
                            isToday: i == 0,
                            activeMetric: activeMetric, useImperial: useImperial,
                            myAccent: myAccent, partnerAccent: partnerAccent,
                            onTap: { selectedDayIndex = i }
                        )
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.1), lineWidth: 1))
        .sheet(item: Binding(
            get: { selectedDayIndex.map { SelectedDayIndex(index: $0) } },
            set: { if $0 == nil { selectedDayIndex = nil } }
        )) { selected in
            DayDetailPageView(
                allMyDaily: myDaily, allHerDaily: herDaily,
                myHourly: myHourly, herHourly: herHourly,
                myOffset: myOffset, herOffset: herOffset,
                myName: myName, partnerName: partnerName,
                myCity: myCity, herCity: herCity,
                useImperial: useImperial,
                myAccent: myAccent, partnerAccent: partnerAccent,
                startIndex: selected.index
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var headerRow: some View {
        HStack {
            Image(systemName: "calendar").foregroundColor(.white.opacity(0.5)).font(.system(size: 11))
            Text("5-DAY FORECAST")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.6))
                .tracking(1.5)
            Spacer()
            if let match = sharedWeatherMatch {
                HStack(spacing: 4) {
                    Image(systemName: "heart.fill").foregroundColor(.roseLight).font(.system(size: 9))
                    Text(match).font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundColor(.white)
                }
            }
        }
    }

    private var nameRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(myName.uppercased()).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundColor(myAccent)
                    .lineLimit(1).truncationMode(.tail)
                Text(myCity.uppercased()).font(.system(size: 8, weight: .semibold)).foregroundColor(.white.opacity(0.5))
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 1) {
                Text(partnerName.uppercased()).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundColor(partnerAccent)
                    .lineLimit(1).truncationMode(.tail)
                Text(herCity.uppercased()).font(.system(size: 8, weight: .semibold)).foregroundColor(.white.opacity(0.5))
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var metricToggleBar: some View {
        HStack(spacing: 4) {
            ForEach(ComparisonMetric.allCases, id: \.self) { metric in
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { activeMetric = metric }
                }) {
                    let isActive = activeMetric == metric
                    HStack(spacing: 5) {
                        Image(systemName: metric.icon).font(.system(size: 11, weight: .bold))
                        if isActive {
                            Text(metric.title).font(.system(size: 10, weight: .bold, design: .rounded))
                                .fixedSize().transition(.opacity.combined(with: .move(edge: .trailing)))
                        }
                    }
                    .foregroundColor(isActive ? .black : .white.opacity(0.55))
                    .padding(.horizontal, 10).frame(height: 30)
                    .background(Group {
                        if isActive {
                            Capsule().fill(Color.white).matchedGeometryEffect(id: "tab", in: animation)
                        } else {
                            Capsule().fill(Color.clear)
                        }
                    })
                }.buttonStyle(PlainButtonStyle())
            }
        }
        .padding(3).background(Color.white.opacity(0.08)).clipShape(Capsule())
    }
    }

// MARK: - HOURLY CELL (separate struct = no re-render on parent state change)
struct HourlyCell: View {
    let item: HourlyWeather
    let tz: Int
    let showFeelsLike: Bool
    let useImperial: Bool

    private var pop: Double { item.pop ?? 0 }

    var body: some View {
        VStack(spacing: 5) {
            Text(timeStr)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.85))
            Image(systemName: getWeatherIcon(for: item.weather.first?.icon ?? "01d"))
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 22))
                .frame(width: 32, height: 32)
            Text(tempStr)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundColor(showFeelsLike ? .sunGold : .white)
            if pop > 0.05 {
                HStack(spacing: 2) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 7))
                        .foregroundColor(.skyBlue.opacity(0.8))
                    Text("\(Int(pop * 100))%")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(.skyBlue.opacity(0.8))
                }
            } else {
                Text(windStr)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.55))
            }
        }
    }

    private var timeStr: String { Fmt.haLabel(unix: item.dt, tz: tz) }
    private var tempStr: String {
        let t = showFeelsLike ? item.feels_like : item.temp
        return useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°"
    }
    private var windStr: String {
        useImperial ? "\(Int(item.wind_speed * 0.621371))mph" : "\(Int(item.wind_speed))km/h"
    }
}

// MARK: - HERO LOCATION ROW
struct HeroLocationRow: View {
    let isMe:        Bool
    let query:       String
    let weather:     OneCallResponse?
    @Binding var showVibe: Bool
    let myName:      String
    let partnerName: String
    let useImperial: Bool
    let showFeelsLike: Bool
    let myAccent:      Color
    let partnerAccent: Color
    @ObservedObject var aiService:     AIService

    @State private var vibeVisible      = false
    @StateObject private var premium    = PremiumManager.shared
    @State private var showPaywall      = false

    private var temp:      Double  { weather?.current.temp ?? 0 }
    private var feelsLike: Double  { weather?.current.feels_like ?? temp }
    private var wind:      Double  { weather?.current.wind_speed ?? 0 }
    private var iconCode:  String  { weather?.current.weather.first?.icon ?? "01d" }
    private var desc:      String  { weather?.current.weather.first?.description ?? "" }
    private var high: Double { Array((weather?.hourly ?? []).prefix(24)).map(\.temp).max() ?? temp }
    private var low:  Double { Array((weather?.hourly ?? []).prefix(24)).map(\.temp).min() ?? temp }
    private var localTime: String  { Fmt.localTime(tz: weather?.timezone_offset ?? 0) }
    private var displayName: String { isMe ? myName : partnerName }
    private var nameColor: Color    { isMe ? myAccent : partnerAccent }
    private var hAlign: HorizontalAlignment { isMe ? .leading : .trailing }
    private var textAlign: TextAlignment    { isMe ? .leading : .trailing }

    var body: some View {
        HStack(spacing: 0) {
            if !isMe { iconButton; Spacer(minLength: 12) }

            ZStack(alignment: isMe ? .leading : .trailing) {
                // Weather info — always in layout to hold the space
                weatherInfo
                    .opacity(vibeVisible ? 0 : 1)
                    .blur(radius: vibeVisible ? 6 : 0)
                    .scaleEffect(vibeVisible ? 0.95 : 1, anchor: isMe ? .leading : .trailing)

                // Vibe — same frame as weatherInfo so it fills the column correctly
                if vibeVisible {
                    VibeCheckView(isMe: isMe, temp: temp, desc: desc,
                                  city: query.uppercased(), weather: weather,
                                  myName: myName, partnerName: partnerName,
                                  nameColor: nameColor,
                                  aiService: aiService)
                        .frame(maxWidth: .infinity, alignment: isMe ? .leading : .trailing)
                        .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: isMe ? .leading : .trailing)))
                }
            }
            .frame(maxWidth: .infinity)

            if isMe { Spacer(minLength: 12); iconButton }
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .onChange(of: showVibe) { newVal in
            withAnimation(.easeOut(duration: 0.18)) { vibeVisible = newVal }
        }
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }

    private var iconButton: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            if premium.isPremium {
                showVibe.toggle()
            } else {
                showPaywall = true
            }
        }) {
            AnimatedWeatherIcon(code: iconCode, size: 72)
                .shadow(color: nameColor.opacity(0.25), radius: 8, x: 0, y: 2)
        }.buttonStyle(PlainButtonStyle())
    }

    /// Name · city · local time as a single Text run so it can wrap mid-line.
    private var headerLine: Text {
        let sep = Text(" · ").foregroundColor(.white.opacity(0.2))
        var line = Text(displayName.uppercased())
            .font(.system(size: 9, weight: .heavy, design: .rounded))
            .foregroundColor(nameColor)
            + sep
        if isMe {
            line = line + Text(Image(systemName: "location.fill"))
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(nameColor.opacity(0.7))
                + Text(" ")
        }
        line = line
            + Text(query.uppercased())
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.5))
                .tracking(0.5)
            + sep
            + Text(localTime)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.5))
                .tracking(0.5)
        return line
    }

    private var weatherInfo: some View {
        VStack(alignment: hAlign, spacing: 5) {
            // Name + city + time — one concatenated Text so a long city name wraps
            // onto a second line instead of being truncated. Separate Text views in
            // an HStack can't wrap as a unit, which is what cut off "Kolymvari
            // Municipality" before.
            headerLine
                .lineLimit(2)
                .multilineTextAlignment(textAlign)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: isMe ? .leading : .trailing)

            // Temp + detail row — mirrored per side
            // My card (icon right): [temp] [detail]
            // Partner card (icon left): [detail] [temp]
            HStack(alignment: .center, spacing: 12) {
                if !isMe {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(desc.capitalized)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                        Text("Feels \(fmtTemp(feelsLike))")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                        Text("H:\(fmtTemp(high))  L:\(fmtTemp(low))")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
                Text(fmtTemp(showFeelsLike ? feelsLike : temp))
                    .font(.system(size: 52, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                    .contentTransition(.numericText())
                if isMe {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(desc.capitalized)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                        Text("Feels \(fmtTemp(feelsLike))")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                        Text("H:\(fmtTemp(high))  L:\(fmtTemp(low))")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }
            }

            // Wind + direction arrow + UV pill
            HStack(spacing: 6) {
                // Wind with direction arrow
                HStack(spacing: 3) {
                    Image(systemName: "wind").font(.system(size: 9))
                    Text(fmtWind(wind)).font(.system(size: 10, weight: .medium, design: .rounded))
                    if let deg = windDeg {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 9, weight: .bold))
                            .rotationEffect(.degrees(deg))
                            .animation(.easeInOut(duration: 0.4), value: deg)
                    }
                }
                .foregroundColor(.white.opacity(0.45))

                // UV pill
                if uvi > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text("UV \(uviLabel)")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                    }
                    .foregroundColor(uviColor)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(uviColor.opacity(0.12))
                    .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity, alignment: isMe ? .leading : .trailing)
        }
    }

    private var windDeg:  Double? { weather?.current.weather.first != nil ? weather?.hourly.first?.wind_deg : nil }
    private var uvi:      Double  { weather?.daily.first?.uvi ?? 0 }
    private var uviColor: Color {
        if uvi < 3 { return .auroMint }
        if uvi < 6 { return .sunGold }
        if uvi < 8 { return .orange }
        return .red
    }
    private var uviLabel: String {
        if uvi < 3 { return "Low" }
        if uvi < 6 { return "Mod" }
        if uvi < 8 { return "High" }
        return "V.High"
    }
    private func fmtTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }
    private func fmtWind(_ s: Double) -> String { useImperial ? "\(Int(s * 0.621371)) mph" : "\(Int(s)) km/h" }
}

// MARK: - VIBE CHECK
struct VibeCheckView: View {
    let isMe:        Bool
    let temp:        Double
    let desc:        String
    let city:        String
    let weather:     OneCallResponse?
    let myName:      String
    let partnerName: String
    let nameColor:   Color
    @ObservedObject var aiService:   AIService

    private var humidity:   Int    { weather?.daily.first?.humidity ?? 0 }
    private var uvi:        Double { weather?.daily.first?.uvi ?? 0 }
    private var rainChance: Int    { Int((weather?.hourly.first?.pop ?? 0) * 100) }
    private var wind:       Double { weather?.current.wind_speed ?? 0 }
    private var uviColor: Color {
        if uvi < 3 { return .auroMint }
        if uvi < 6 { return .sunGold }
        if uvi < 8 { return .orange }
        return .red
    }
    private var uviLabel: String {
        if uvi < 3 { return "Low" }
        if uvi < 6 { return "Mod" }
        if uvi < 8 { return "High" }
        return "V.High"
    }
    private var outfit: String {
        let d = desc.lowercased(); let rainy = d.contains("rain") || rainChance > 50; let windy = wind > 20
        if temp < 5  && rainy { return "Heavy coat + waterproof boots 🥾" }
        if temp < 5           { return "Puffer coat & warm layers 🧣" }
        if temp < 15 && rainy { return "Jacket + umbrella ☂️" }
        if temp < 15 && windy { return "Windbreaker 🌬" }
        if temp < 15          { return "Light jacket 🧥" }
        if temp < 25 && rainy { return "Raincoat ☔️" }
        if temp < 25          { return "T-shirt weather ✌️" }
        return "Light & breezy + sunscreen 🧴"
    }

    @State private var showContactPicker = false

    var body: some View {
        let vibe   = advice
        let hAlign = isMe ? HorizontalAlignment.leading : HorizontalAlignment.trailing
        let tAlign = isMe ? TextAlignment.leading       : TextAlignment.trailing

        VStack(alignment: hAlign, spacing: 8) {
            HStack(spacing: 6) {
                Text("VIBE CHECK")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundColor(nameColor).tracking(1)
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    aiService.refreshVibes()
                }) {
                    Image(systemName: aiService.isLoading ? "circle" : "arrow.clockwise")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(nameColor.opacity(0.5))
                }
                .buttonStyle(.plain)
                .disabled(aiService.isLoading)
            }
            Text(vibe.text)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(.white).lineSpacing(2)
                .multilineTextAlignment(tAlign).fixedSize(horizontal: false, vertical: true)
            // Cozy score pill
            if let w = weather {
                let score = computeCozyScore(w)
                HStack(spacing: 5) {
                    pill(icon: "humidity",    val: "\(humidity)%",   color: .auroMint)
                    pill(icon: "drop.fill",   val: "\(rainChance)%", color: nameColor)
                    HStack(spacing: 3) {
                        Text(cozyScoreEmoji(score))
                            .font(.system(size: 8))
                        Text("\(score) · \(cozyScoreLabel(score))")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(nameColor.opacity(0.15))
                    .clipShape(Capsule())
                }
            } else {
                HStack(spacing: 5) {
                    pill(icon: "humidity",    val: "\(humidity)%",   color: .auroMint)
                    pill(icon: "drop.fill",   val: "\(rainChance)%", color: nameColor)
                }
            }
            HStack(spacing: 4) {
                Image(systemName: "tshirt.fill").font(.system(size: 9))
                Text(outfit).font(.system(size: 10, weight: .semibold, design: .rounded))
            }
            .foregroundColor(.white.opacity(0.8))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Color.white.opacity(0.1)).clipShape(Capsule())

            if let action = vibe.action {
                Button(action: {
                    if vibe.isFaceTime {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        showContactPicker = true
                    } else {
                        sendText(message: loveNoteText)
                    }
                }) {
                    HStack(spacing: 5) {
                        Text(action)
                        Image(systemName: vibe.isFaceTime ? "video.fill" : "paperplane.fill")
                    }
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.roseLight.opacity(0.25)).foregroundColor(.white).clipShape(Capsule())
                }
            }
        }
        .sheet(isPresented: $showContactPicker) {
            FaceTimeContactPicker()
                .ignoresSafeArea()
        }
    }

// MARK: - Update inside VibeCheckView in ContentView.swift
private var advice: (text: String, action: String?, isFaceTime: Bool) {
    let d    = desc.lowercased()
    let name = partnerName

    // Pull down the active live generated message from our service
    let aiText = isMe ? aiService.myVibeMessage : aiService.herVibeMessage
    
    // Evaluate atmospheric mood conditions dynamically to choose action type
    let isCozyOrGloomy = d.contains("rain") || d.contains("drizzle") || d.contains("snow") || 
                         d.contains("cloud") || d.contains("overcast") || d.contains("fog") || 
                         d.contains("mist") || temp < 10

    if isMe {
        if d.contains("rain") || d.contains("drizzle") {
            return (aiText ?? "Lo-fi & hot tea weather. ☕️ Stay cozy.", "Tell \(name) it's raining", false)
        }
        if d.contains("snow") {
            return (aiText ?? "Winter wonderland! ❄️ Warmest knits time.", "Share the snow with \(name)", false)
        }
        if d.contains("cloud") || d.contains("overcast") {
            return (aiText ?? "Moody skies over here. ☁️ Thinking of you.", "Message \(name)", false)
        }
        if temp < 0 {
            return (aiText ?? "Frosty out there! 🧣 Layer up.", "Tell \(name) it's freezing", false)
        }
        if temp > 30 {
            return (aiText ?? "Scorching! 🥵 Stay hydrated.", "Tell \(name) it's hot", false)
        }
        
        // If it's gloomy or cold, default to a message action, otherwise default to FaceTime call
        if isCozyOrGloomy {
            return (aiText ?? "Cozying up inside. ✨ Wish you were here.", "Message \(name)", false)
        } else {
            return (aiText ?? "Nice day here ✨ Wish \(name) was here.", "FaceTime \(name)", true)
        }
    } else {
        if d.contains("rain") || d.contains("drizzle") {
            return (aiText ?? "Raining for \(name). ☔️ A text would brighten their day.", "Send \(name) a rainy note", false)
        }
        if d.contains("snow") {
            return (aiText ?? "Snow day for \(name)! ❄️ Check if they're warm.", "Check in on \(name)", false)
        }
        if d.contains("cloud") || d.contains("overcast") {
            return (aiText ?? "Cloudy skies for \(name) today. 🌫️ Send a warm note.", "Message \(name)", false)
        }
        if temp < 0 {
            return (aiText ?? "Freezing for \(name)! 🧤 Send some warmth.", "Send \(name) a warm hug", false)
        }
        if temp > 25 {
            return (aiText ?? "Hot day for \(name)! 🍦 Suggest an iced coffee.", "Suggest a cold drink", false)
        }
        
        // Match partner catch-all moods cleanly
        if isCozyOrGloomy {
            return (aiText ?? "Lovely weather for \(name). ✨ Perfect time to say hi.", "Message \(name)", false)
        } else {
            return (aiText ?? "Lovely weather for \(name). ✨ A good time to connect.", "FaceTime \(name)", true)
        }
    }
}

    private var loveNoteText: String {
        let d = desc.lowercased()
        let name = partnerName
        if isMe {
            if d.contains("rain") { return "Hey! It's raining here in \(city) ☔️ Thinking of you 💕" }
            if d.contains("snow") { return "It's snowing here in \(city)! ❄️ Wish you could see it 🤍" }
            if temp < 0           { return "Freezing here in \(city) 🥶 Wish I had a hug from you 🧣❤️" }
            if temp > 30          { return "So hot in \(city)! 🥵 Sending you cool vibes 🍦" }
            return "Beautiful day in \(city) ✨ Missing you, \(name) 💕"
        } else {
            if d.contains("bolt") { return "Stay safe in the storm, \(name)! ⚡️❤️" }
            if d.contains("rain") { return "Thinking of you in the rain, \(name). ☔️💕" }
            if d.contains("snow") { return "Stay warm out there, \(name)! ❄️☕️" }
            if temp < 0           { return "It's freezing where you are! Sending a big hug, \(name) 🧣❤️" }
            if temp > 25          { return "Stay cool out there, \(name)! 🍦☀️" }
            return "Thinking of you, \(name) ❤️"
        }
    }

    @ViewBuilder
    private func pill(icon: String, val: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 8, weight: .bold)).foregroundColor(color)
            Text(val).font(.system(size: 9, weight: .bold, design: .rounded)).foregroundColor(.white)
        }
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(color.opacity(0.15)).clipShape(Capsule())
    }
}

// MARK: - GLASS SQUARE (unified Rain + Wind card)
struct GlassSquareView: View {
    let icon:         String
    let title:        String
    let myValue:      String
    let herValue:     String
    let myCity:       String
    let herCity:      String
    let myAccentColor:  Color
    let herAccentColor: Color
    let myDetail:     [(value: Double, label: String)]
    let herDetail:    [(value: Double, label: String)]
    var unit:         String = ""
    var mySubValue:   String = ""
    var herSubValue:  String = ""
    let showHerFirst: Bool

    @State private var showingHer: Bool = false

    private var activeValue:    String  { showingHer ? herValue    : myValue    }
    private var activeSubValue: String  { showingHer ? herSubValue : mySubValue }
    private var activeCity:     String  { showingHer ? herCity     : myCity     }
    private var activeDetail: [(value: Double, label: String)] { showingHer ? herDetail : myDetail }
    private var accentColor:  Color   { showingHer ? herAccentColor : myAccentColor }
    private var maxVal: Double { max(activeDetail.map(\.value).max() ?? 1, 1) }
    private var absMax: Double {
        let m = activeDetail.map(\.value).max() ?? 0
        return m <= 100 ? 100 : maxVal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11, weight: .bold))
                Text(title).font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(0.5)
                Spacer()
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(accentColor.opacity(0.5))
            }.foregroundColor(accentColor)

            Text(activeCity.isEmpty ? "—" : activeCity)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.45))
                .lineLimit(1)
                .padding(.top, 1)

            Text(activeValue)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .padding(.top, 2)
                .contentTransition(.numericText())

            if !activeSubValue.isEmpty {
                Text(activeSubValue)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(accentColor.opacity(0.75))
                    .lineLimit(1)
                    .padding(.top, 1)
            }

            Spacer(minLength: 4)

            HStack(alignment: .bottom, spacing: 5) {
                ForEach(Array(activeDetail.enumerated()), id: \.offset) { idx, item in
                    let frac  = CGFloat(item.value / absMax)
                    let barH  = CGFloat(max(2, frac * 44))
                    let isNow = idx == 0
                    let barCol: Color = isNow ? accentColor : accentColor.opacity(0.5)
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(LinearGradient(colors: [barCol, barCol.opacity(0.25)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(height: barH)
                            .overlay(RoundedRectangle(cornerRadius: 3)
                                .stroke(accentColor, lineWidth: isNow ? 1 : 0))
                        Text(isNow ? "Now" : item.label)
                            .font(.system(size: 7, weight: isNow ? .heavy : .regular, design: .rounded))
                            .foregroundColor(isNow ? .white : .white.opacity(0.4))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 54)
            .animation(.easeInOut(duration: 0.3), value: showingHer)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 160, height: 165)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    accentColor.opacity(0.15),
                    accentColor.opacity(0.05)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(
                LinearGradient(
                    gradient: Gradient(colors: [
                        accentColor.opacity(0.5),
                        accentColor.opacity(0.2)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.5
            ))
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: showingHer)
        .onTapGesture {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                showingHer.toggle()
            }
        }
        .onAppear { showingHer = showHerFirst }
    }
}

struct MiniSparkline: View {
    let data: [(value: Double, label: String)]
    let accentColor: Color
    var unit: String = ""

    private var values: [Double] { data.map(\.value) }
    private var maxVal: Double   { max(values.max() ?? 1, 1) }
    private var minVal: Double   { min(values.min() ?? 0, 0) }
    private var range:  Double   { max(maxVal - minVal, 1) }
    private func norm(_ v: Double) -> Double { 1 - (v - minVal) / range }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let count = values.count
                let step  = count > 1 ? w / CGFloat(count - 1) : w
                let pts: [CGPoint] = values.enumerated().map { i, v in
                    CGPoint(x: CGFloat(i) * step, y: CGFloat(norm(v)) * h)
                }
                ZStack {
                    // Filled area
                    Path { p in
                        guard pts.count > 1 else { return }
                        p.move(to: CGPoint(x: pts[0].x, y: h))
                        p.addLine(to: pts[0])
                        for i in 1..<pts.count {
                            let prev = pts[i-1]; let curr = pts[i]
                            p.addCurve(to: curr,
                                       control1: CGPoint(x: prev.x + step*0.4, y: prev.y),
                                       control2: CGPoint(x: curr.x - step*0.4, y: curr.y))
                        }
                        p.addLine(to: CGPoint(x: pts.last!.x, y: h))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(
                        colors: [accentColor.opacity(0.40), accentColor.opacity(0.0)],
                        startPoint: .top, endPoint: .bottom))

                    // Line
                    Path { p in
                        guard pts.count > 1 else { return }
                        p.move(to: pts[0])
                        for i in 1..<pts.count {
                            let prev = pts[i-1]; let curr = pts[i]
                            p.addCurve(to: curr,
                                       control1: CGPoint(x: prev.x + step*0.4, y: prev.y),
                                       control2: CGPoint(x: curr.x - step*0.4, y: curr.y))
                        }
                    }
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                    // Dots on every point
                    ForEach(Array(pts.enumerated()), id: \.offset) { idx, pt in
                        let isNow = idx == 0
                        Circle()
                            .fill(accentColor)
                            .frame(width: isNow ? 8 : 5, height: isNow ? 8 : 5)
                            .position(pt)
                        Circle()
                            .fill(Color.white)
                            .frame(width: isNow ? 3.5 : 2, height: isNow ? 3.5 : 2)
                            .position(pt)
                    }
                }
            }

            // Time + value labels
            HStack(spacing: 0) {
                ForEach(Array(data.enumerated()), id: \.offset) { idx, item in
                    let isNow = idx == 0
                    let valStr = item.value < 0.5 ? "—" : "\(Int(item.value))\(unit)"
                    VStack(spacing: 1) {
                        Text(valStr)
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundColor(isNow ? accentColor : accentColor.opacity(0.55))
                        Text(isNow ? "Now" : item.label)
                            .font(.system(size: 8, weight: isNow ? .heavy : .regular, design: .rounded))
                            .foregroundColor(isNow ? .white : .white.opacity(0.4))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: - AQI SQUARE
struct AQISquareView: View {
    let myAQI: Int
    let herAQI: Int
    let myCity: String
    let herCity: String
    let myAccent: Color
    let herAccent: Color

    private func aqiLabel(_ v: Int) -> String { getAQIShort(v) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "aqi.low").font(.system(size: 11, weight: .bold))
                Text("AIR").font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(0.5)
                Spacer()
                Text("US AQI").font(.system(size: 7, weight: .heavy, design: .rounded))
                    .foregroundColor(.white.opacity(0.3)).tracking(0.5)
            }.foregroundColor(getAQIColor(myAQI))
            .padding(.bottom, 10)

            // My AQI row
            aqiRow(value: myAQI, city: myCity, accent: myAccent)
            
            MeetingThread(amplitude: 1.6).padding(.vertical, 3)

            // Partner AQI row
            aqiRow(value: herAQI, city: herCity, accent: herAccent)

            Spacer(minLength: 4)

            // Gradient quality bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(colors: aqiColors,
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: 5)
                    // My marker
                    Circle().fill(myAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * CGFloat(aqiFrac(myAQI)))
                    // Partner marker
                    Circle().fill(herAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * CGFloat(aqiFrac(herAQI)))
                }
            }.frame(height: 10)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 160, height: 165)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    getAQIColor(max(myAQI, herAQI)).opacity(0.15),
                    getAQIColor(max(myAQI, herAQI)).opacity(0.05)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(
                LinearGradient(
                    gradient: Gradient(colors: [
                        getAQIColor(max(myAQI, herAQI)).opacity(0.5),
                        getAQIColor(max(myAQI, herAQI)).opacity(0.2)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.5
            ))
    }

    @ViewBuilder
    private func aqiRow(value: Int, city: String, accent: Color) -> some View {
        HStack(spacing: 8) {
            Text("\(value)")
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundColor(.white)
            VStack(alignment: .leading, spacing: 1) {
                Text(city)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundColor(accent)
                    .lineLimit(1)
                Text(aqiLabel(value))
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(getAQIColor(value))
            }
            Spacer()
        }
    }
}

// MARK: - DEW POINT SQUARE
struct DewSquareView: View {
    let myDew:    Double?
    let herDew:   Double?
    let myCity:   String
    let herCity:  String
    let myAccent:  Color
    let herAccent: Color
    let useImperial: Bool

    private func fmt(_ c: Double?) -> String {
        guard let c else { return "—" }
        return useImperial ? "\(Int(c * 9/5 + 32))°" : "\(Int(c.rounded()))°"
    }

    private func comfort(_ c: Double?) -> String {
        guard let c else { return "—" }
        if c < 5  { return "Very Dry" }
        if c < 12 { return "Dry" }
        if c < 16 { return "Comfortable" }
        if c < 19 { return "Sticky" }
        if c < 22 { return "Muggy" }
        return "Oppressive"
    }

    private func comfortColor(_ c: Double?) -> Color {
        guard let c else { return .white.opacity(0.4) }
        if c < 12 { return Color(red: 0.45, green: 0.78, blue: 1.0) }
        if c < 16 { return Color(red: 0.35, green: 0.85, blue: 0.6) }
        if c < 19 { return Color(red: 1.0, green: 0.85, blue: 0.35) }
        if c < 22 { return Color(red: 1.0, green: 0.55, blue: 0.2) }
        return Color(red: 1.0, green: 0.3, blue: 0.3)
    }

    private func scaleFraction(_ c: Double?) -> CGFloat {
        guard let c else { return 0 }
        return CGFloat(max(0, min(1, (c + 5) / 35.0)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "humidity.fill").font(.system(size: 11, weight: .bold))
                Text("DEW PT").font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(0.5)
                Spacer()
            }
            .foregroundColor(comfortColor(myDew))
            .padding(.bottom, 10)

            dewRow(dew: myDew, city: myCity, accent: myAccent)
            MeetingThread(amplitude: 1.6).padding(.vertical, 3)
            dewRow(dew: herDew, city: herCity, accent: herAccent)

            Spacer(minLength: 4)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.45, green: 0.78, blue: 1.0),
                                     Color(red: 0.35, green: 0.85, blue: 0.6),
                                     .yellow, .orange,
                                     Color(red: 1.0, green: 0.3, blue: 0.3)],
                            startPoint: .leading, endPoint: .trailing))
                        .frame(height: 5)
                    Circle().fill(myAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * scaleFraction(myDew))
                    Circle().fill(herAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * scaleFraction(herDew))
                }
            }.frame(height: 10)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 160, height: 165)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    comfortColor(myDew).opacity(0.15),
                    comfortColor(myDew).opacity(0.05)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(
                LinearGradient(
                    gradient: Gradient(colors: [
                        comfortColor(myDew).opacity(0.5),
                        comfortColor(myDew).opacity(0.2)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.5
            ))
    }

    @ViewBuilder
    private func dewRow(dew: Double?, city: String, accent: Color) -> some View {
        HStack(spacing: 8) {
            Text(fmt(dew))
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundColor(.white)
            VStack(alignment: .leading, spacing: 1) {
                Text(city)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundColor(accent)
                    .lineLimit(1)
                Text(comfort(dew))
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(comfortColor(dew))
            }
            Spacer()
        }
    }
}

// MARK: - UV SQUARE
struct UVSquareView: View {
    let myUV:     Double?
    let herUV:    Double?
    let myPeak:   Double?
    let herPeak:  Double?
    let myCity:   String
    let herCity:  String
    let myAccent:  Color
    let herAccent: Color

    // WHO UV index bands
    static func band(_ uv: Double) -> (label: String, color: Color) {
        switch uv {
        case ..<3:  return ("Low",       Color(red: 0.35, green: 0.85, blue: 0.6))
        case ..<6:  return ("Moderate",  Color(red: 1.0, green: 0.85, blue: 0.35))
        case ..<8:  return ("High",      Color(red: 1.0, green: 0.6, blue: 0.2))
        case ..<11: return ("Very High", Color(red: 1.0, green: 0.3, blue: 0.3))
        default:    return ("Extreme",   Color(red: 0.75, green: 0.4, blue: 1.0))
        }
    }

    private var headerColor: Color { Self.band(max(myUV ?? 0, herUV ?? 0)).color }

    private func scaleFraction(_ uv: Double?) -> CGFloat {
        CGFloat(max(0, min(1, (uv ?? 0) / 11)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "sun.max.fill").font(.system(size: 11, weight: .bold))
                Text("UV INDEX").font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(0.5)
                Spacer()
            }
            .foregroundColor(headerColor)
            .padding(.bottom, 10)

            uvRow(uv: myUV, peak: myPeak, city: myCity, accent: myAccent)
            MeetingThread(amplitude: 1.6).padding(.vertical, 3)
            uvRow(uv: herUV, peak: herPeak, city: herCity, accent: herAccent)

            Spacer(minLength: 4)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(
                            colors: [Self.band(0).color, Self.band(4).color, Self.band(7).color,
                                     Self.band(9).color, Self.band(11).color],
                            startPoint: .leading, endPoint: .trailing))
                        .frame(height: 5)
                    Circle().fill(myAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * scaleFraction(myUV))
                    Circle().fill(herAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * scaleFraction(herUV))
                }
            }.frame(height: 10)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 160, height: 165)
        .background(
            LinearGradient(colors: [headerColor.opacity(0.15), headerColor.opacity(0.05)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(LinearGradient(colors: [headerColor.opacity(0.5), headerColor.opacity(0.2)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1.5))
    }

    @ViewBuilder
    private func uvRow(uv: Double?, peak: Double?, city: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(city.uppercased())
                .font(.system(size: 8, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.35))
                .lineLimit(1)
            if let uv {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(Int(uv.rounded()))")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(accent)
                    Text(Self.band(uv).label)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.5))
                        .lineLimit(1)
                }
                if let peak, peak > uv + 0.5 {
                    Text("Peak \(Int(peak.rounded())) today")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.35))
                }
            } else {
                Text("—")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.3))
            }
        }
    }
}

// MARK: - PRESSURE SQUARE
struct PressureSquareView: View {
    let myPressure:  Double?
    let herPressure: Double?
    let myCity:      String
    let herCity:     String
    let myAccent:    Color
    let herAccent:   Color
    var useImperial: Bool = false

    private func label(_ hpa: Double) -> String {
        switch hpa {
        case ..<1000:  return "Very Low"
        case ..<1009:  return "Low"
        case ..<1020:  return "Normal"
        case ..<1030:  return "High"
        default:       return "Very High"
        }
    }

    private func fmt(_ hpa: Double) -> String {
        useImperial ? String(format: "%.2f inHg", hpa * 0.0295300) : "\(Int(hpa.rounded())) hPa"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "gauge.with.dots.needle.33percent")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.5))
                Text("PRESSURE")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
                    .tracking(0.5)
            }

            VStack(alignment: .leading, spacing: 8) {
                pressureRow(city: myCity, hpa: myPressure, accent: myAccent)
                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5)
                pressureRow(city: herCity, hpa: herPressure, accent: herAccent)
            }

            Spacer()
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 160, height: 165)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    myAccent.opacity(0.15),
                    herAccent.opacity(0.1)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(
                LinearGradient(
                    gradient: Gradient(colors: [
                        myAccent.opacity(0.5),
                        herAccent.opacity(0.3)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.5
            ))
    }

    @ViewBuilder
    private func pressureRow(city: String, hpa: Double?, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(city.uppercased())
                .font(.system(size: 8, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.35))
                .lineLimit(1)
            if let p = hpa {
                Text(fmt(p))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(accent)
                Text(label(p))
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
            } else {
                Text("—")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.3))
            }
        }
    }
}

// MARK: - DAY CARD
struct DayCardView: View {
    let myDaily:       DailyWeather
    let herDaily:      DailyWeather
    let myHourly:      [HourlyWeather]
    let herHourly:     [HourlyWeather]
    let myOffset:      Int
    let herOffset:     Int
    let myName:        String
    let partnerName:   String
    let myCity:        String
    let herCity:       String
    let isToday:       Bool
    let activeMetric:  ComparisonMetric
    let useImperial:   Bool
    let myAccent:      Color
    let partnerAccent: Color
    let onTap: () -> Void

    private var match: Bool {
        getWeatherIcon(for: myDaily.weather.first?.icon ?? "") ==
        getWeatherIcon(for: herDaily.weather.first?.icon ?? "")
    }

    private func val(_ d: DailyWeather) -> String {
        switch activeMetric {
        case .temp:     return useImperial ? "\((Int(d.temp.day)*9/5)+32)°" : "\(Int(d.temp.day))°"
        case .rain:     return "\(Int((d.pop ?? 0)*100))%"
        case .wind:     return useImperial ? "\(Int(d.wind_speed*0.621371))mph" : "\(Int(d.wind_speed))km/h"
        case .uvi:      return String(format: "%.1f", d.uvi)
        case .humidity: return "\(d.humidity)%"
        }
    }

    // Shows an emoji when both cities share a meaningful condition — empty when they differ
    private var sharedMomentEmoji: String {
        switch activeMetric {
        case .temp:
            let my  = Int(myDaily.temp.day)
            let her = Int(herDaily.temp.day)
            let avg = (my + her) / 2
            guard abs(my - her) <= 3 else { return "" }
            if avg >= 32  { return "🥵" }
            if avg >= 22  { return "✌️" }
            if avg >= 10  { return "🧥" }
            if avg >= 0   { return "🧣" }
            return "🥶"
        case .rain:
            let my  = Int((myDaily.pop  ?? 0) * 100)
            let her = Int((herDaily.pop ?? 0) * 100)
            guard abs(my - her) <= 15 else { return "" }
            if my >= 80 { return "☔️" }
            if my >= 50 { return "💧" }
            if my >= 20 { return "🌂" }
            return "✨"
        case .wind:
            let my  = Int(myDaily.wind_speed)
            let her = Int(herDaily.wind_speed)
            guard abs(my - her) <= 5 else { return "" }
            if my >= 40 { return "🌪️" }
            if my >= 20 { return "💨" }
            return "🍃"
        case .uvi:
            let my  = myDaily.uvi
            let her = herDaily.uvi
            guard abs(my - her) <= 1 else { return "" }
            if my >= 8  { return "🕶️" }
            if my >= 5  { return "😎" }
            return "🌞"
        case .humidity:
            let my  = myDaily.humidity
            let her = herDaily.humidity
            guard abs(my - her) <= 10 else { return "" }
            if my >= 80 { return "💧" }
            if my >= 60 { return "🌫" }
            return "✨"
        }
    }

    var body: some View {
        VStack(spacing: 0) {

            // Day label
            Text(isToday ? "Today" : Fmt.shortDayWithDate(unix: myDaily.dt, tz: myOffset))
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundColor(isToday ? .roseLight : .white.opacity(0.45))
                .frame(height: 18)
                .padding(.top, 10)

            // Match heart — fixed height slot so layout never shifts
            Group {
                if match {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 7))
                        .foregroundColor(.roseLight)
                } else {
                    Color.clear
                }
            }
            .frame(height: 10)
            .padding(.top, 3)

            if let phase = myDaily.moon_phase {
                Image(systemName: moonPhaseIconName(phase))
                    .font(.system(size: 8))
                    .foregroundColor(.white.opacity(0.25))
                    .frame(height: 10)
            } else {
                Color.clear.frame(height: 10)
            }

            // My side
            sideBlock(daily: myDaily, isMe: true)
                .padding(.top, 8)

            // Divider + shared moment emoji
            ZStack {
                Divider().background(Color.white.opacity(0.08)).padding(.horizontal, 8)
                if !sharedMomentEmoji.isEmpty {
                    Text(sharedMomentEmoji)
                        .font(.system(size: 11))
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Capsule())
                }
            }
            .frame(height: 16)
            .padding(.vertical, 5)

            // Partner side
            sideBlock(daily: herDaily, isMe: false)
                .padding(.bottom, 10)
        }
        .frame(width: isToday ? 90 : 76)
        .background(match ? Color.roseLight.opacity(0.08) : (isToday ? Color.white.opacity(0.07) : Color.clear))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    match ? Color.roseLight.opacity(0.35) :
                    isToday ? Color.white.opacity(0.25) : Color.white.opacity(0.07),
                    lineWidth: isToday ? 1.5 : 1
                )
        )
        .onTapGesture {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onTap()
        }
    }

    @ViewBuilder
    private func sideBlock(daily: DailyWeather, isMe: Bool) -> some View {
        let personAccent = isMe ? myAccent : partnerAccent
        VStack(spacing: 3) {
            // Icon tinted by person accent
            Group {
                switch activeMetric {
                case .temp, .rain:
                    Image(systemName: getWeatherIcon(for: daily.weather.first?.icon ?? "01d"))
                        .foregroundColor(personAccent)
                case .wind:
                    Image(systemName: "wind").foregroundColor(personAccent)
                case .uvi:
                    Image(systemName: "sun.max.fill").foregroundColor(personAccent)
                case .humidity:
                    Image(systemName: "humidity.fill").foregroundColor(personAccent)
                }
            }
            .font(.system(size: 16))
            .frame(width: 22, height: 22)

            // Value tinted by person accent
            Text(val(daily))
                .font(.system(size: isToday ? 15 : 13, weight: .heavy, design: .rounded))
                .foregroundColor(personAccent)
                .contentTransition(.numericText())
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: activeMetric)
                .frame(height: 18)

            // Precipitation total — rain metric only, when available
            if activeMetric == .rain, let mm = daily.precip_mm, mm > 0 {
                Text(mm < 1 ? "<1mm" : "\(Int(mm.rounded()))mm")
                    .font(.system(size: 8, weight: .semibold, design: .rounded))
                    .foregroundColor(personAccent.opacity(0.6))
                    .frame(height: 10)
            } else if activeMetric == .rain {
                Color.clear.frame(height: 10)
            }
            // Wind gusts — wind metric only, when available
            if activeMetric == .wind, let g = daily.wind_gust_max {
                let gStr = useImperial ? "↑\(Int(g * 0.621371))mph" : "↑\(Int(g))km/h"
                Text(gStr)
                    .font(.system(size: 8, weight: .semibold, design: .rounded))
                    .foregroundColor(personAccent.opacity(0.6))
                    .frame(height: 10)
            } else if activeMetric == .wind {
                Color.clear.frame(height: 10)
            }
            if activeMetric == .temp {
                let desc = shortDesc(daily.weather.first?.icon ?? "")
                if !desc.isEmpty {
                    Text(desc)
                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                        .foregroundColor(personAccent.opacity(0.6))
                        .frame(height: 10)
                }
            }
        }
    }

    private func shortDesc(_ icon: String) -> String {
        switch String(icon.prefix(2)) {
        case "01": return "Clear"
        case "02": return "Partly"
        case "03": return "Cloudy"
        case "04": return "Overcast"
        case "09": return "Drizzle"
        case "10": return "Rainy"
        case "11": return "Stormy"
        case "13": return "Snowy"
        case "50": return "Foggy"
        default:   return ""
        }
    }

}




private struct DayDetailPageView: View {
    let allMyDaily:    [DailyWeather]
    let allHerDaily:   [DailyWeather]
    let myHourly:      [HourlyWeather]
    let herHourly:     [HourlyWeather]
    let myOffset:      Int
    let herOffset:     Int
    let myName:        String
    let partnerName:   String
    let myCity:        String
    let herCity:       String
    let useImperial:   Bool
    let myAccent:      Color
    let partnerAccent: Color
    let startIndex:    Int

    @State private var currentIndex: Int

    init(allMyDaily: [DailyWeather], allHerDaily: [DailyWeather],
         myHourly: [HourlyWeather], herHourly: [HourlyWeather],
         myOffset: Int, herOffset: Int,
         myName: String, partnerName: String,
         myCity: String, herCity: String,
         useImperial: Bool, myAccent: Color, partnerAccent: Color,
         startIndex: Int) {
        self.allMyDaily = allMyDaily; self.allHerDaily = allHerDaily
        self.myHourly = myHourly; self.herHourly = herHourly
        self.myOffset = myOffset; self.herOffset = herOffset
        self.myName = myName; self.partnerName = partnerName
        self.myCity = myCity; self.herCity = herCity
        self.useImperial = useImperial
        self.myAccent = myAccent; self.partnerAccent = partnerAccent
        self.startIndex = startIndex
        _currentIndex = State(initialValue: startIndex)
    }

    private var count: Int { min(allMyDaily.count, allHerDaily.count) }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $currentIndex) {
                ForEach(0..<count, id: \.self) { i in
                    DayDetailSheet(
                        myDaily: allMyDaily[i], herDaily: allHerDaily[i],
                        myHourly: myHourly, herHourly: herHourly,
                        myOffset: myOffset, herOffset: herOffset,
                        myName: myName, partnerName: partnerName,
                        myCity: myCity, herCity: herCity,
                        isToday: i == 0,
                        useImperial: useImperial,
                        myAccent: myAccent, partnerAccent: partnerAccent
                    )
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { i in
                    Circle()
                        .fill(i == currentIndex ? Color.white.opacity(0.8) : Color.white.opacity(0.2))
                        .frame(width: i == currentIndex ? 6 : 4, height: i == currentIndex ? 6 : 4)
                        .animation(.spring(response: 0.3), value: currentIndex)
                }
            }
            .padding(.bottom, 12)
        }
    }
}

// MARK: - DAY DETAIL SHEET
struct DayDetailSheet: View {
    let myDaily:      DailyWeather
    let herDaily:     DailyWeather
    let myHourly:     [HourlyWeather]
    let herHourly:    [HourlyWeather]
    let myOffset:     Int
    let herOffset:    Int
    let myName:       String
    let partnerName:  String
    let myCity:       String
    let herCity:      String
    let isToday:      Bool
    let useImperial:  Bool
    let myAccent:     Color
    let partnerAccent: Color

    @Environment(\.dismiss) private var dismiss
    @State private var drillMetric: DrillMetric? = nil

    enum DrillMetric: Identifiable {
        case rain, wind, humidity, uv, temp
        var id: String { switch self {
            case .rain: return "rain"
            case .wind: return "wind"
            case .humidity: return "humidity"
            case .uv: return "uv"
            case .temp: return "temp"
        }}
    }

    // Filter hourly to correct calendar day per person
    private func hoursForDay(_ hourly: [HourlyWeather], dailyDt: TimeInterval, offset: Int) -> [HourlyWeather] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: offset) ?? .current
        let dayDate = Date(timeIntervalSince1970: dailyDt)
        guard let dayStart = cal.dateInterval(of: .day, for: dayDate)?.start,
              let dayEnd   = cal.dateInterval(of: .day, for: dayDate)?.end else { return [] }
        return hourly.filter {
            let d = Date(timeIntervalSince1970: $0.dt)
            return d >= dayStart && d < dayEnd
        }
    }

    private var myHours:  [HourlyWeather] { hoursForDay(myHourly,  dailyDt: myDaily.dt,  offset: myOffset) }
    private var herHours: [HourlyWeather] { hoursForDay(herHourly, dailyDt: herDaily.dt, offset: herOffset) }

    private func fmtTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }
    private func fmtWind(_ s: Double) -> String { useImperial ? "\(Int(s * 0.621371))mph" : "\(Int(s))km/h" }
    private func fmtWindGust(_ d: DailyWeather) -> String {
        guard let g = d.wind_gust_max else { return fmtWind(d.wind_speed) }
        return "\(fmtWind(d.wind_speed)) ↑\(fmtWind(g))"
    }
    private func shortDesc(_ icon: String) -> String {
        switch String(icon.prefix(2)) {
        case "01": return "Clear"
        case "02": return "Partly"
        case "03": return "Cloudy"
        case "04": return "Overcast"
        case "09": return "Drizzle"
        case "10": return "Rainy"
        case "11": return "Stormy"
        case "13": return "Snowy"
        case "50": return "Foggy"
        default:   return ""
        }
    }
    private func moonPhaseName(_ phase: Double) -> String {
        switch phase {
        case 0..<0.03, 0.97...: return "New Moon"
        case 0.03..<0.22:        return "Waxing Crescent"
        case 0.22..<0.28:        return "First Quarter"
        case 0.28..<0.47:        return "Waxing Gibbous"
        case 0.47..<0.53:        return "Full Moon"
        case 0.53..<0.72:        return "Waning Gibbous"
        case 0.72..<0.78:        return "Last Quarter"
        default:                 return "Waning Crescent"
        }
    }

    private var dayTitle: String {
        if isToday { return "Today" }
        let f = DateFormatter()
        f.dateFormat = "EEEE, MMM d"
        f.timeZone = TimeZone(secondsFromGMT: myOffset)
        return f.string(from: Date(timeIntervalSince1970: myDaily.dt))
    }

    private var storyLine: String {
        let myPop  = Int((myDaily.pop  ?? 0) * 100)
        let herPop = Int((herDaily.pop ?? 0) * 100)
        let myHi   = Int(myDaily.temp.max)
        let herHi  = Int(herDaily.temp.max)
        let diff   = abs(myHi - herHi)
        let myDesc  = myDaily.weather.first?.description.lowercased()  ?? ""
        let herDesc = herDaily.weather.first?.description.lowercased() ?? ""
        if myPop > 50 && herPop > 50  { return "You\'re both getting rained on today. Perfect excuse for a long call. ☔️" }
        if myPop > 50 && herPop < 20  { return "\(myName) has rain while \(partnerName) gets the sunshine. Send them a photo. ☀️" }
        if herPop > 50 && myPop < 20  { return "\(partnerName) is stuck in the rain while \(myName) enjoys clear skies. Check in. 🌧" }
        if diff >= 10 {
            let warmer = myHi > herHi ? myName : partnerName
            return "\(warmer) has it \(diff)° warmer today. Hard to imagine the same weather. 🌡"
        }
        if myDesc.contains("clear") && herDesc.contains("clear") { return "Clear skies for both of you. Wish you could share it. ✨" }
        if diff <= 3 { return "Almost the same weather today — you\'re closer than you think. 💕" }
        return "Different skies, same thought. 💭"
    }

    // Sky gradient colors from actual weather icons
    private var myTopColor:    Color { getSkyColor(for: myDaily.weather.first?.icon  ?? "01d", isTop: true) }
    private var herTopColor:   Color { getSkyColor(for: herDaily.weather.first?.icon ?? "01d", isTop: true) }

    var body: some View {
        ZStack {
            // ── Main day detail ────────────────────────────────────────────
            ZStack {
            Color.appBG.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {

                    // ── HERO: real sky gradient + glowing temps ───────────
                    ZStack(alignment: .top) {
                        // Left bleed — my weather sky color
                        LinearGradient(
                            colors: [myTopColor, myTopColor.opacity(0)],
                            startPoint: .leading,
                            endPoint: .init(x: 0.55, y: 0)
                        )
                        // Right bleed — partner weather sky color
                        LinearGradient(
                            colors: [herTopColor.opacity(0), herTopColor],
                            startPoint: .init(x: 0.45, y: 0),
                            endPoint: .trailing
                        )
                        // Fade to dark at bottom
                        LinearGradient(
                            colors: [Color.clear, Color.appBG],
                            startPoint: .init(x: 0.5, y: 0.4), endPoint: .bottom
                        )
                        VStack(spacing: 0) {
                            // Top bar
                            HStack {
                                Text(isToday ? "TODAY" : dayTitle.uppercased())
                                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                                    .foregroundColor(.white.opacity(0.45))
                                    .tracking(1.5)
                                Spacer()
                                Button(action: { dismiss() }) {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(.white.opacity(0.4))
                                        .padding(9)
                                        .background(Color.white.opacity(0.08))
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 24)
                            .padding(.top, 36)

                            // Two-city comparison
                            HStack(alignment: .center, spacing: 0) {
                                // My side
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(myName.uppercased())
                                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                                        .foregroundColor(myAccent)
                                    Image(systemName: getWeatherIcon(for: myDaily.weather.first?.icon ?? "01d"))
                                        .font(.system(size: 42, weight: .thin))
                                        .foregroundColor(myAccent)
                                        .symbolRenderingMode(.hierarchical)
                                        .frame(height: 52)
                                    Text(fmtTemp(myDaily.temp.max))
                                        .font(.system(size: 40, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                        .shadow(color: myAccent.opacity(0.6), radius: 20, x: 0, y: 0)
                                    Text("Low \(fmtTemp(myDaily.temp.min))")
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.35))
                                    Text(myDaily.weather.first?.description.capitalized ?? "")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundColor(myAccent)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                // Heart divider
                                VStack(spacing: 5) {
                                    Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1, height: 28)
                                    Image(systemName: "heart.fill")
                                        .font(.system(size: 8))
                                        .foregroundColor(.white.opacity(0.12))
                                    Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1, height: 28)
                                }
                                .frame(width: 24)

                                // Her side
                                VStack(alignment: .trailing, spacing: 5) {
                                    Text(partnerName.uppercased())
                                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                                        .foregroundColor(partnerAccent)
                                    Image(systemName: getWeatherIcon(for: herDaily.weather.first?.icon ?? "01d"))
                                        .font(.system(size: 42, weight: .thin))
                                        .foregroundColor(partnerAccent)
                                        .symbolRenderingMode(.hierarchical)
                                        .frame(height: 52)
                                    Text(fmtTemp(herDaily.temp.max))
                                        .font(.system(size: 40, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                        .shadow(color: partnerAccent.opacity(0.6), radius: 20, x: 0, y: 0)
                                    Text("Low \(fmtTemp(herDaily.temp.min))")
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.35))
                                    Text(herDaily.weather.first?.description.capitalized ?? "")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundColor(partnerAccent)
                                }
                                .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 16)
                            .padding(.bottom, 24)
                        }
                    }

                    // ── STORY LINE ────────────────────────────────────────
                    Text(storyLine)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(4)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                        .background(Color.white.opacity(0.02))
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .top)
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .bottom)

                    // ── METRIC ROWS ───────────────────────────────────────
                    VStack(spacing: 0) {
                        comparisonRow(icon: "thermometer.medium", label: "HIGH",
                            myStr: fmtTemp(myDaily.temp.max), herStr: fmtTemp(herDaily.temp.max), drill: .temp)
                        metricDivider
                        comparisonRow(icon: "drop.fill", label: "RAIN",
                            myStr: "\(Int((myDaily.pop ?? 0) * 100))%", herStr: "\(Int((herDaily.pop ?? 0) * 100))%", drill: .rain)
                        metricDivider
                        comparisonRow(icon: "humidity.fill", label: "HUMIDITY",
                            myStr: "\(myDaily.humidity)%", herStr: "\(herDaily.humidity)%", drill: .humidity)
                        metricDivider
                        comparisonRow(icon: "wind", label: "WIND",
                            myStr: fmtWindGust(myDaily), herStr: fmtWindGust(herDaily), drill: .wind)
                        metricDivider
                        comparisonRow(icon: "sun.max.fill", label: "UV INDEX",
                            myStr: String(format: "%.0f", myDaily.uvi), herStr: String(format: "%.0f", herDaily.uvi), drill: .uv)
                    }
                    .background(Color.white.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.07), lineWidth: 1))
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    .padding(.bottom, 14)

                    // ── SUN & MOON ──────────────────────────────────────────────
                    VStack(spacing: 0) {
                        HStack {
                            Image(systemName: "sun.horizon.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.sunGold.opacity(0.6))
                            Text("SUN & MOON")
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundColor(.white.opacity(0.25))
                                .tracking(1.5)
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 14)
                        .padding(.bottom, 8)

                        HStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(myName.uppercased())
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .foregroundColor(myAccent)
                                if let sr = myDaily.sunrise {
                                    HStack(spacing: 5) {
                                        Image(systemName: "sunrise.fill").foregroundColor(.sunGold).font(.system(size: 12))
                                        Text(Fmt.get(format: "h:mm a", tz: myOffset).string(from: Date(timeIntervalSince1970: sr)))
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white.opacity(0.75))
                                    }
                                }
                                if let ss = myDaily.sunset {
                                    HStack(spacing: 5) {
                                        Image(systemName: "sunset.fill").foregroundColor(.roseLight).font(.system(size: 12))
                                        Text(Fmt.get(format: "h:mm a", tz: myOffset).string(from: Date(timeIntervalSince1970: ss)))
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white.opacity(0.75))
                                    }
                                }
                                if let phase = myDaily.moon_phase {
                                    HStack(spacing: 5) {
                                        Image(systemName: moonPhaseIconName(phase)).foregroundColor(.white.opacity(0.55)).font(.system(size: 12))
                                        Text(moonPhaseName(phase))
                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                            .foregroundColor(.white.opacity(0.45))
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1, height: 60)

                            VStack(alignment: .trailing, spacing: 6) {
                                Text(partnerName.uppercased())
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .foregroundColor(partnerAccent)
                                if let sr = herDaily.sunrise {
                                    HStack(spacing: 5) {
                                        Text(Fmt.get(format: "h:mm a", tz: herOffset).string(from: Date(timeIntervalSince1970: sr)))
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white.opacity(0.75))
                                        Image(systemName: "sunrise.fill").foregroundColor(.sunGold).font(.system(size: 12))
                                    }
                                }
                                if let ss = herDaily.sunset {
                                    HStack(spacing: 5) {
                                        Text(Fmt.get(format: "h:mm a", tz: herOffset).string(from: Date(timeIntervalSince1970: ss)))
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white.opacity(0.75))
                                        Image(systemName: "sunset.fill").foregroundColor(.roseLight).font(.system(size: 12))
                                    }
                                }
                                if let phase = herDaily.moon_phase {
                                    HStack(spacing: 5) {
                                        Text(moonPhaseName(phase))
                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                            .foregroundColor(.white.opacity(0.45))
                                        Image(systemName: moonPhaseIconName(phase)).foregroundColor(.white.opacity(0.55)).font(.system(size: 12))
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 14)
                    }
                    .background(Color.white.opacity(0.02))
                    .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .top)
                    .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .bottom)

                    // ── HOURLY ────────────────────────────────────────────
                    if !myHours.isEmpty || !herHours.isEmpty {
                        VStack(spacing: 14) {
                            hourlyStrip(name: myName, accent: myAccent,
                                        hours: myHours, tz: myOffset)
                            if !herHours.isEmpty {
                                Divider().background(Color.white.opacity(0.06))
                                    .padding(.horizontal, 16)
                                hourlyStrip(name: partnerName, accent: partnerAccent,
                                            hours: herHours, tz: herOffset)
                            }
                        }
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    }

                    Spacer().frame(height: 40)
                }
            }
            } // inner ZStack (main content)

            // ── Metric drill overlay — slides in over the main content ─────
            if let metric = drillMetric {
                MetricDrillSheet(
                    metric: metric,
                    myHours: myHourly, herHours: herHourly,
                    myDaily: myDaily, herDaily: herDaily,
                    myOffset: myOffset, herOffset: herOffset,
                    myName: myName, partnerName: partnerName,
                    myAccent: myAccent, partnerAccent: partnerAccent,
                    useImperial: useImperial,
                    onDismiss: { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { drillMetric = nil } }
                )
                .transition(.move(edge: .trailing))
                .zIndex(1)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: drillMetric != nil)
    }

    private func hourlyStrip(name: String, accent: Color,
                              hours: [HourlyWeather], tz: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name.uppercased())
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundColor(accent)
                .tracking(1)
                .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(hours) { hour in
                        HourlyCell(item: hour, tz: tz,
                                   showFeelsLike: false,
                                   useImperial: useImperial)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var metricDivider: some View {
        Divider()
            .background(Color.white.opacity(0.06))
            .padding(.horizontal, 18)
    }

    @ViewBuilder
    private func comparisonRow(icon: String, label: String,
                                myStr: String, herStr: String,
                                myVal: Double = 0, herVal: Double = 0,
                                drill: DrillMetric? = nil) -> some View {
        Button(action: {
            guard let d = drill else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { drillMetric = d }
        }) {
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    // My value
                    Text(myStr)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(myAccent)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    // Center label
                    VStack(spacing: 3) {
                        Image(systemName: icon)
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.25))
                        Text(label)
                            .font(.system(size: 8, weight: .heavy, design: .rounded))
                            .foregroundColor(.white.opacity(0.22))
                            .tracking(0.8)
                        if drill != nil {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 7, weight: .semibold))
                                .foregroundColor(.white.opacity(0.12))
                        }
                    }
                    .frame(width: 64)

                    // Her value
                    Text(herStr)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(partnerAccent)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
        .disabled(drill == nil)
    }
}


// MARK: - METRIC DRILL SHEET
struct MetricDrillSheet: View {
    let metric:       DayDetailSheet.DrillMetric
    let myHours:      [HourlyWeather]
    let herHours:     [HourlyWeather]
    let myDaily:      DailyWeather
    let herDaily:     DailyWeather
    let myOffset:     Int
    let herOffset:    Int
    let myName:       String
    let partnerName:  String
    let myAccent:     Color
    let partnerAccent: Color
    let useImperial:  Bool
    var onDismiss: (() -> Void)? = nil

    @State private var selectedHour: Int? = nil

    private func fmtTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }
    private func fmtWind(_ s: Double) -> String { useImperial ? "\(Int(s * 0.621371))mph" : "\(Int(s))km/h" }

    // Filter full hourly array to this calendar day and pair by local hour
    private func hoursForDay(_ hourly: [HourlyWeather], dailyDt: TimeInterval, offset: Int) -> [HourlyWeather] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: offset) ?? .current
        let dayDate = Date(timeIntervalSince1970: dailyDt)
        guard let start = cal.dateInterval(of: .day, for: dayDate)?.start,
              let end   = cal.dateInterval(of: .day, for: dayDate)?.end else { return [] }
        return hourly.filter { h in
            let d = Date(timeIntervalSince1970: h.dt)
            return d >= start && d < end
        }
    }

    private var slots: [(my: HourlyWeather?, her: HourlyWeather?, hour: Int, label: String)] {
        let myDay  = hoursForDay(myHours,  dailyDt: myDaily.dt,  offset: myOffset)
        let herDay = hoursForDay(herHours, dailyDt: herDaily.dt, offset: herOffset)

        var herCal = Calendar(identifier: .gregorian)
        herCal.timeZone = TimeZone(secondsFromGMT: herOffset) ?? .current
        var herByH: [Int: HourlyWeather] = [:]
        for h in herDay {
            herByH[herCal.component(.hour, from: Date(timeIntervalSince1970: h.dt))] = h
        }
        var myCal = Calendar(identifier: .gregorian)
        myCal.timeZone = TimeZone(secondsFromGMT: myOffset) ?? .current
        var seen = Set<Int>()
        var result: [(my: HourlyWeather?, her: HourlyWeather?, hour: Int, label: String)] = []
        for myH in myDay {
            let h = myCal.component(.hour, from: Date(timeIntervalSince1970: myH.dt))
            guard !seen.contains(h) else { continue }
            seen.insert(h)
            result.append((my: myH, her: herByH[h], hour: h, label: Fmt.haLabel(unix: myH.dt, tz: myOffset)))
        }
        return result
    }

    // ── Metric config ────────────────────────────────────────────────────────
    private var title: String {
        switch metric {
        case .rain:     return "Rain"
        case .wind:     return "Wind"
        case .humidity: return "Humidity"
        case .uv:       return "UV Index"
        case .temp:     return "Temperature"
        }
    }
    private var icon: String {
        switch metric {
        case .rain:     return "drop.fill"
        case .wind:     return "wind"
        case .humidity: return "humidity.fill"
        case .uv:       return "sun.max.fill"
        case .temp:     return "thermometer.medium"
        }
    }

    private func myValue(_ h: HourlyWeather) -> Double {
        switch metric {
        case .rain:     return (h.pop ?? 0) * 100
        case .wind:     return useImperial ? h.wind_speed * 0.621371 : h.wind_speed
        case .temp:     return useImperial ? h.temp * 9/5 + 32 : h.temp
        case .humidity, .uv: return 0  // no hourly data; these metrics use daily-only views
        }
    }

    private func fmtVal(_ v: Double) -> String {
        switch metric {
        case .rain:     return "\(Int(v))%"
        case .wind:     return useImperial ? "\(Int(v))mph" : "\(Int(v))km/h"
        case .humidity: return "\(Int(v))%"
        case .uv:       return String(format: "%.0f", v)
        case .temp:     return "\(Int(v))°"
        }
    }

    // ── Insight text ──────────────────────────────────────────────────────────
    private var insight: String {
        switch metric {
        case .rain:
            let myPop  = Int((myDaily.pop  ?? 0) * 100)
            let herPop = Int((herDaily.pop ?? 0) * 100)
            if myPop > 70 && herPop < 20  { return "\(myName) is in for a wet day. \(partnerName) stays dry. ☔️" }
            if herPop > 70 && myPop < 20  { return "\(partnerName) is in for a wet day. \(myName) stays dry. ☔️" }
            if myPop > 50 && herPop > 50  { return "Both of you are dealing with rain today. A good day to stay in and call. 🌧" }
            if myPop < 20 && herPop < 20  { return "Dry skies for both today. Get outside. ✨" }
            return "Mixed rain chances — \(myName) at \(myPop)%, \(partnerName) at \(herPop)%."
        case .wind:
            let myMax = myHours.map { $0.wind_speed }.max() ?? 0
            let herMax = herHours.map { $0.wind_speed }.max() ?? 0
            let myLabel = myMax < 20 ? "calm" : myMax < 40 ? "breezy" : "windy"
            let herLabel = herMax < 20 ? "calm" : herMax < 40 ? "breezy" : "windy"
            if myLabel == herLabel { return "Both cities are \(myLabel) today." }
            return "\(myName) has \(myLabel) conditions. \(partnerName) has \(herLabel) conditions."
        case .humidity:
            let myH = myDaily.humidity
            let herH = herDaily.humidity
            let myFeel = myH > 70 ? "muggy" : myH < 30 ? "dry" : "comfortable"
            let herFeel = herH > 70 ? "muggy" : herH < 30 ? "dry" : "comfortable"
            return "\(myName) — \(myFeel) at \(myH)%. \(partnerName) — \(herFeel) at \(herH)%."
        case .uv:
            let myUV = myDaily.uvi
            let herUV = herDaily.uvi
            func uvLabel(_ v: Double) -> String {
                if v < 3 { return "Low" }; if v < 6 { return "Moderate" }
                if v < 8 { return "High" }; return "Very High"
            }
            return "UV \(uvLabel(myUV)) for \(myName), \(uvLabel(herUV)) for \(partnerName). Peak around solar noon."
        case .temp:
            let myHi = fmtTemp(myDaily.temp.max); let myLo = fmtTemp(myDaily.temp.min)
            let herHi = fmtTemp(herDaily.temp.max); let herLo = fmtTemp(herDaily.temp.min)
            let diff = abs(myDaily.temp.max - herDaily.temp.max)
            if diff < 3 { return "Almost identical highs today — you\'re living in the same temperature. 💕" }
            let warmer = myDaily.temp.max > herDaily.temp.max ? myName : partnerName
            return "\(warmer) has the warmer day today — \(Int(diff.rounded()))° difference at peak."
        }
    }

    // ── Daily summary values ──────────────────────────────────────────────────
    private func fmtWindGust(_ d: DailyWeather) -> String {
        guard let g = d.wind_gust_max else { return fmtWind(d.wind_speed) }
        return "\(fmtWind(d.wind_speed)) ↑\(fmtWind(g))"
    }

    private var mySummary: String {
        switch metric {
        case .rain:     return "\(Int((myDaily.pop ?? 0) * 100))%"
        case .wind:     return fmtWindGust(myDaily)
        case .humidity: return "\(myDaily.humidity)%"
        case .uv:       return String(format: "%.0f", myDaily.uvi)
        case .temp:     return "\(fmtTemp(myDaily.temp.max)) / \(fmtTemp(myDaily.temp.min))"
        }
    }
    private var herSummary: String {
        switch metric {
        case .rain:     return "\(Int((herDaily.pop ?? 0) * 100))%"
        case .wind:     return fmtWindGust(herDaily)
        case .humidity: return "\(herDaily.humidity)%"
        case .uv:       return String(format: "%.0f", herDaily.uvi)
        case .temp:     return "\(fmtTemp(herDaily.temp.max)) / \(fmtTemp(herDaily.temp.min))"
        }
    }

    // UV color
    private func uvColor(_ v: Double) -> Color {
        if v < 3 { return .auroMint }
        if v < 6 { return .sunGold }
        if v < 8 { return .orange }
        return .red
    }

    var body: some View {
        ZStack {
            // Dark base
            Color.appBG.ignoresSafeArea()
            // Left accent bleed
            LinearGradient(colors: [myAccent.opacity(0.12), .clear],
                           startPoint: .topLeading, endPoint: .init(x: 0.6, y: 0.4))
                .ignoresSafeArea()
            // Right accent bleed
            LinearGradient(colors: [partnerAccent.opacity(0.12), .clear],
                           startPoint: .topTrailing, endPoint: .init(x: 0.4, y: 0.4))
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {

                    // ── Header ────────────────────────────────────────────
                    VStack(spacing: 16) {
                        HStack {
                            Button(action: { onDismiss?() }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("Back")
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                }
                                .foregroundColor(.white.opacity(0.65))
                            }
                            Spacer()
                            HStack(spacing: 8) {
                                Image(systemName: icon)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(myAccent.opacity(0.8))
                                Text(title.uppercased())
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .foregroundColor(.white.opacity(0.6))
                                    .tracking(1.5)
                            }
                            Spacer()
                        }

                        // Big vs comparison
                        HStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(myName.uppercased())
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .foregroundColor(myAccent)
                                Text(mySummary)
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .shadow(color: myAccent.opacity(0.4), radius: 12)
                                    .minimumScaleFactor(0.6)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            VStack(spacing: 4) {
                                Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1, height: 20)
                                Text("vs").font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundColor(.white.opacity(0.15))
                                Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1, height: 20)
                            }
                            .frame(width: 32)

                            VStack(alignment: .trailing, spacing: 4) {
                                Text(partnerName.uppercased())
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .foregroundColor(partnerAccent)
                                Text(herSummary)
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .shadow(color: partnerAccent.opacity(0.4), radius: 12)
                                    .minimumScaleFactor(0.6)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 24)
                    .padding(.bottom, 20)

                    // ── Chart ─────────────────────────────────────────────
                    if metric != .humidity && metric != .uv {
                        DrillChart(
                            slots: slots,
                            metric: metric,
                            myAccent: myAccent,
                            partnerAccent: partnerAccent,
                            useImperial: useImperial,
                            myName: myName,
                            partnerName: partnerName,
                            selectedHour: selectedHour
                        )
                        .frame(height: 180)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                        .background(Color.white.opacity(0.03))
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .top)
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .bottom)
                        .padding(.bottom, 4)
                    } else if metric == .uv {
                        UVScaleView(myUV: myDaily.uvi, herUV: herDaily.uvi,
                                    myAccent: myAccent, partnerAccent: partnerAccent,
                                    myName: myName, partnerName: partnerName)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 4)
                        Text("Daily value · no hourly breakdown available")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.35))
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 8)
                    } else {
                        HumidityBars(myH: myDaily.humidity, herH: herDaily.humidity,
                                     myAccent: myAccent, partnerAccent: partnerAccent,
                                     myName: myName, partnerName: partnerName)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 4)
                        Text("Daily value · no hourly breakdown available")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.35))
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 8)
                    }

                    // ── Insight ────────────────────────────────────────────
                    Text(insight)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(4)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                        .background(Color.white.opacity(0.02))
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .top)
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .bottom)

                    // ── Hourly breakdown table ─────────────────────────────
                    if metric == .temp || metric == .rain || metric == .wind {
                        DrillHourScroll(
                            slots: slots,
                            metric: metric,
                            myName: myName,
                            partnerName: partnerName,
                            myAccent: myAccent,
                            partnerAccent: partnerAccent,
                            useImperial: useImperial,
                            fmtVal: fmtVal,
                            myValue: myValue,
                            selectedHour: $selectedHour
                        )
                        .padding(.top, 12)
                        .onAppear {
                            if selectedHour == nil {
                                selectedHour = slots.first?.hour
                            }
                        }
                    }

                    Spacer().frame(height: 40)
                }
            }
        }
    }
}

// ── Chart for temp/rain/wind — Canvas-based to avoid Swift Charts series issues
private struct DrillChart: View {
    let slots:         [(my: HourlyWeather?, her: HourlyWeather?, hour: Int, label: String)]
    let metric:        DayDetailSheet.DrillMetric
    let myAccent:      Color
    let partnerAccent: Color
    let useImperial:   Bool
    let myName:        String
    let partnerName:   String
    let selectedHour:  Int?

    private func val(_ h: HourlyWeather) -> Double {
        switch metric {
        case .temp:  return useImperial ? h.temp * 9/5 + 32 : h.temp
        case .rain:  return (h.pop ?? 0) * 100
        case .wind:  return useImperial ? h.wind_speed * 0.621371 : h.wind_speed
        default:     return 0
        }
    }

    private var myPts:  [(Int, Double)] { slots.compactMap { s in s.my.map  { (s.hour, val($0)) } } }
    private var herPts: [(Int, Double)] { slots.compactMap { s in s.her.map { (s.hour, val($0)) } } }

    private var allVals: [Double] { myPts.map(\.1) + herPts.map(\.1) }
    private var minV: Double { (allVals.min() ?? 0) - (metric == .temp ? 1 : 0) }
    private var maxV: Double { max((allVals.max() ?? 10) + (metric == .temp ? 1 : 5), 1) }
    private var minH: Int { (myPts.map(\.0) + herPts.map(\.0)).min() ?? 0 }
    private var maxH: Int { (myPts.map(\.0) + herPts.map(\.0)).max() ?? 23 }

    private func pt(_ hour: Int, _ v: Double, size: CGSize) -> CGPoint {
        let hRange = Double(max(maxH - minH, 1))
        let vRange = maxV - minV
        let x = size.width  * CGFloat((Double(hour) - Double(minH)) / hRange)
        let y = size.height * CGFloat(1 - (v - minV) / vRange)
        return CGPoint(x: x, y: y)
    }

    private func smooth(_ points: [(Int, Double)], size: CGSize) -> Path {
        guard points.count > 1 else { return Path() }
        var path = Path()
        let cgPts = points.map { pt($0.0, $0.1, size: size) }
        path.move(to: cgPts[0])
        for i in 1..<cgPts.count {
            let prev = cgPts[i-1], curr = cgPts[i]
            let cp1 = CGPoint(x: prev.x + (curr.x - prev.x) * 0.5, y: prev.y)
            let cp2 = CGPoint(x: curr.x - (curr.x - prev.x) * 0.5, y: curr.y)
            path.addCurve(to: curr, control1: cp1, control2: cp2)
        }
        return path
    }

    private func hourLabel(_ h: Int) -> String {
        h == 0 ? "12AM" : h < 12 ? "\(h)AM" : h == 12 ? "12PM" : "\(h-12)PM"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // ── Canvas chart ───────────────────────────────────────────────
            GeometryReader { geo in
                let size = geo.size
                ZStack(alignment: .bottomLeading) {
                    // Grid lines
                    Canvas { ctx, cSize in
                        let steps = 4
                        for i in 0...steps {
                            let y = cSize.height * CGFloat(i) / CGFloat(steps)
                            var grid = Path()
                            grid.move(to: CGPoint(x: 0, y: y))
                            grid.addLine(to: CGPoint(x: cSize.width, y: y))
                            ctx.stroke(grid, with: .color(.white.opacity(0.06)),
                                       lineWidth: 0.5)
                        }
                    }

                    if metric == .rain {
                        // Bar chart for rain
                        Canvas { ctx, cSize in
                            let barW = max(4, cSize.width / CGFloat(max(slots.count * 2, 1)) - 2)
                            for (hour, v) in myPts {
                                let p   = pt(hour, 0, size: cSize)
                                let top = pt(hour, v, size: cSize)
                                let h   = p.y - top.y
                                let x   = top.x - barW - 1
                                var bar = Path()
                                bar.addRoundedRect(in: CGRect(x: x, y: top.y, width: barW, height: max(h, 1)),
                                                   cornerSize: CGSize(width: 2, height: 2))
                                ctx.fill(bar, with: .color(myAccent.opacity(0.75)))
                            }
                            for (hour, v) in herPts {
                                let p   = pt(hour, 0, size: cSize)
                                let top = pt(hour, v, size: cSize)
                                let h   = p.y - top.y
                                let x   = top.x + 1
                                var bar = Path()
                                bar.addRoundedRect(in: CGRect(x: x, y: top.y, width: barW, height: max(h, 1)),
                                                   cornerSize: CGSize(width: 2, height: 2))
                                ctx.fill(bar, with: .color(partnerAccent.opacity(0.75)))
                            }
                        }
                    } else {
                        // Line chart for temp/wind
                        Canvas { ctx, cSize in
                            // Selected hour vertical rule
                            if let selH = selectedHour {
                                let x = pt(selH, minV, size: cSize).x
                                var rule = Path()
                                rule.move(to: CGPoint(x: x, y: 0))
                                rule.addLine(to: CGPoint(x: x, y: cSize.height))
                                ctx.stroke(rule, with: .color(.white.opacity(0.2)),
                                           style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            }
                            // Her line (dashed, drawn first so mine is on top)
                            if herPts.count > 1 {
                                let herPath = smooth(herPts, size: cSize)
                                ctx.stroke(herPath,
                                           with: .color(partnerAccent.opacity(0.85)),
                                           style: StrokeStyle(lineWidth: 2, lineCap: .round,
                                                              lineJoin: .round, dash: [5, 3]))
                                // Dots
                                for (h, v) in herPts {
                                    let p = pt(h, v, size: cSize)
                                    var dot = Path()
                                    dot.addEllipse(in: CGRect(x: p.x-3, y: p.y-3, width: 6, height: 6))
                                    ctx.fill(dot, with: .color(partnerAccent.opacity(0.9)))
                                }
                            }
                            // My line (solid, on top)
                            if myPts.count > 1 {
                                let myPath = smooth(myPts, size: cSize)
                                ctx.stroke(myPath,
                                           with: .color(myAccent.opacity(1)),
                                           style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                                // Dots
                                for (h, v) in myPts {
                                    let p = pt(h, v, size: cSize)
                                    var dot = Path()
                                    dot.addEllipse(in: CGRect(x: p.x-3.5, y: p.y-3.5, width: 7, height: 7))
                                    ctx.fill(dot, with: .color(myAccent.opacity(1)))
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: 160)

            // ── X-axis labels ──────────────────────────────────────────────
            let allHours = (myPts.map(\.0) + herPts.map(\.0)).sorted().uniqued()
            let step = max(1, allHours.count / 4)
            HStack(spacing: 0) {
                ForEach(Array(allHours.enumerated()), id: \.offset) { i, h in
                    if i % step == 0 || i == allHours.count - 1 {
                        Text(hourLabel(h))
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.3))
                            .frame(maxWidth: .infinity)
                    } else {
                        Spacer().frame(maxWidth: .infinity)
                    }
                }
            }

            // ── Legend ──────────────────────────────────────────────────────
            HStack(spacing: 16) {
                HStack(spacing: 5) {
                    Capsule().fill(myAccent).frame(width: 14, height: 2.5)
                    Text(myName).font(.system(size: 10, design: .rounded)).foregroundColor(.white.opacity(0.5))
                }
                HStack(spacing: 5) {
                    // Dashed line indicator for partner
                    HStack(spacing: 2) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(partnerAccent.opacity(0.85)).frame(width: 4, height: 2)
                        }
                    }
                    Text(partnerName).font(.system(size: 10, design: .rounded)).foregroundColor(.white.opacity(0.5))
                }
            }
        }
    }
}

// Helper — deduplicate sorted array
private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

// ── UV scale bar ──────────────────────────────────────────────────────────────
private struct UVScaleView: View {
    let myUV: Double; let herUV: Double
    let myAccent: Color; let partnerAccent: Color
    let myName: String; let partnerName: String

    private let uvLabels = ["Low", "Low", "Low", "Mod", "Mod", "Mod", "High", "High", "V.High", "V.High", "Extreme"]
    private func uvColor(_ v: Double) -> Color {
        if v < 3 { return .auroMint }
        if v < 6 { return .sunGold }
        if v < 8 { return .orange }
        return .red
    }

    var body: some View {
        VStack(spacing: 16) {
            // Scale bar 0-10
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    LinearGradient(colors: [.auroMint, .sunGold, .orange, .red],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(height: 8)
                        .clipShape(Capsule())
                        .opacity(0.4)

                    // My marker
                    let myX = geo.size.width * CGFloat(min(myUV, 10)) / 10
                    VStack(spacing: 2) {
                        Text(myName)
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundColor(myAccent)
                        Image(systemName: "triangle.fill")
                            .font(.system(size: 7))
                            .foregroundColor(myAccent)
                            .rotationEffect(.degrees(180))
                    }
                    .position(x: myX, y: -10)

                    // Her marker
                    let herX = geo.size.width * CGFloat(min(herUV, 10)) / 10
                    VStack(spacing: 2) {
                        Text(partnerName)
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundColor(partnerAccent)
                        Image(systemName: "triangle.fill")
                            .font(.system(size: 7))
                            .foregroundColor(partnerAccent)
                            .rotationEffect(.degrees(180))
                    }
                    .position(x: herX, y: -10)
                }
            }
            .frame(height: 40)

            // Labels
            HStack {
                Text("0 Low").font(.system(size: 9, design: .rounded)).foregroundColor(.white.opacity(0.3))
                Spacer()
                Text("6 High").font(.system(size: 9, design: .rounded)).foregroundColor(.white.opacity(0.3))
                Spacer()
                Text("10+ Extreme").font(.system(size: 9, design: .rounded)).foregroundColor(.white.opacity(0.3))
            }
        }
        .padding(.vertical, 20)
    }
}

// ── Humidity bars ─────────────────────────────────────────────────────────────
private struct HumidityBars: View {
    let myH: Int; let herH: Int
    let myAccent: Color; let partnerAccent: Color
    let myName: String; let partnerName: String

    var body: some View {
        VStack(spacing: 16) {
            humidBar(name: myName, value: myH, accent: myAccent)
            humidBar(name: partnerName, value: herH, accent: partnerAccent)
        }
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func humidBar(name: String, value: Int, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name.uppercased())
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundColor(accent)
                Spacer()
                Text("\(value)%")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.06)).frame(height: 8)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(accent.opacity(0.7))
                        .frame(width: geo.size.width * CGFloat(value) / 100, height: 8)
                        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: value)
                }
            }
            .frame(height: 8)
            Text(value > 70 ? "Feels muggy" : value < 30 ? "Very dry air" : "Comfortable")
                .font(.system(size: 9, design: .rounded))
                .foregroundColor(.white.opacity(0.3))
        }
    }
}


// MARK: - DRILL HOUR SCROLL
// Horizontal scrollable hour cards — tap to see comparison detail
private struct DrillHourScroll: View {
    let slots:        [(my: HourlyWeather?, her: HourlyWeather?, hour: Int, label: String)]
    let metric:       DayDetailSheet.DrillMetric
    let myName:       String
    let partnerName:  String
    let myAccent:     Color
    let partnerAccent: Color
    let useImperial:  Bool
    let fmtVal:       (Double) -> String
    let myValue:      (HourlyWeather) -> Double
    @Binding var selectedHour: Int?

    @State private var selectedIndex: Int = 0

    // Min/max across all slots for relative bar sizing
    private var allVals: [Double] {
        slots.flatMap { s -> [Double] in
            var v: [Double] = []
            if let my = s.my   { v.append(myValue(my)) }
            if let her = s.her { v.append(myValue(her)) }
            return v
        }
    }
    private var maxVal: Double { allVals.max() ?? 1 }
    private var minVal: Double { allVals.min() ?? 0 }

    private func barHeight(_ val: Double, maxH: CGFloat) -> CGFloat {
        let range = maxVal - minVal
        guard range > 0 else { return maxH * 0.5 }
        return maxH * CGFloat((val - minVal) / range) * 0.85 + maxH * 0.1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {

            // ── Horizontal card strip ──────────────────────────────────────
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(slots.enumerated()), id: \.offset) { i, slot in
                        let isSelected = i == selectedIndex
                        let myVal  = slot.my.map  { myValue($0) }
                        let herVal = slot.her.map { myValue($0) }

                        Button(action: {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                selectedIndex = i
                                selectedHour = slot.hour
                            }
                        }) {
                            VStack(spacing: 6) {
                                // Hour label
                                Text(slot.label)
                                    .font(.system(size: 10, weight: isSelected ? .bold : .medium, design: .rounded))
                                    .foregroundColor(isSelected ? .white : .white.opacity(0.3))
                                    .monospacedDigit()

                                // Mini bar chart — two bars side by side
                                GeometryReader { geo in
                                    let h = geo.size.height
                                    HStack(alignment: .bottom, spacing: 2) {
                                        // My bar
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(myVal != nil ? myAccent.opacity(isSelected ? 0.9 : 0.4) : Color.white.opacity(0.08))
                                            .frame(width: 10, height: myVal.map { barHeight($0, maxH: h) } ?? h * 0.15)

                                        // Her bar
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(herVal != nil ? partnerAccent.opacity(isSelected ? 0.9 : 0.4) : Color.white.opacity(0.08))
                                            .frame(width: 10, height: herVal.map { barHeight($0, maxH: h) } ?? h * 0.15)
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                                }
                                .frame(height: 36)

                                // Diff indicator
                                if let mv = myVal, let hv = herVal {
                                    let diff = Int((mv - hv).rounded())
                                    if diff != 0 {
                                        Text(diff > 0 ? "+\(diff)" : "\(diff)")
                                            .font(.system(size: 8, weight: .bold, design: .rounded))
                                            .foregroundColor(diff > 0 ? myAccent.opacity(0.7) : partnerAccent.opacity(0.7))
                                    } else {
                                        Text("=")
                                            .font(.system(size: 8, weight: .bold, design: .rounded))
                                            .foregroundColor(.white.opacity(0.2))
                                    }
                                } else {
                                    Text("").font(.system(size: 8))
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? Color.white.opacity(0.08) : Color.white.opacity(0.03))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(isSelected ? Color.white.opacity(0.2) : Color.clear, lineWidth: 1)
                                    )
                            )
                            .frame(width: 52)
                        }
                        .buttonStyle(.plain)
                        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isSelected)
                    }
                }
                .padding(.horizontal, 20)
            }

            // ── Selected hour detail ───────────────────────────────────────
            if selectedIndex < slots.count {
                let slot = slots[selectedIndex]
                HStack(spacing: 0) {
                    // My side
                    VStack(alignment: .leading, spacing: 4) {
                        Text(myName.uppercased())
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(myAccent)
                        if let my = slot.my {
                            Text(fmtVal(myValue(my)))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .shadow(color: myAccent.opacity(0.4), radius: 10)
                        } else {
                            Text("No data")
                                .font(.system(size: 14, design: .rounded))
                                .foregroundColor(.white.opacity(0.2))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Center: hour + comparison
                    VStack(spacing: 4) {
                        Text(slot.label)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.5))
                        if let mv = slot.my.map({ myValue($0) }),
                           let hv = slot.her.map({ myValue($0) }) {
                            let diff = mv - hv
                            let absDiff = abs(diff)
                            if absDiff < 1 {
                                Text("Same")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.3))
                            } else {
                                let leader = diff > 0 ? myName : partnerName
                                Text("\(leader) +\(Int(absDiff.rounded()))")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundColor(diff > 0 ? myAccent : partnerAccent)
                            }
                        }
                    }
                    .frame(width: 80)

                    // Her side
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(partnerName.uppercased())
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(partnerAccent)
                        if let her = slot.her {
                            Text(fmtVal(myValue(her)))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .shadow(color: partnerAccent.opacity(0.4), radius: 10)
                        } else {
                            Text("No data")
                                .font(.system(size: 14, design: .rounded))
                                .foregroundColor(.white.opacity(0.2))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .background(Color.white.opacity(0.03))
                .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .top)
                .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .bottom)
                .transition(.opacity)
            }

            // Legend
            HStack(spacing: 16) {
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2).fill(myAccent).frame(width: 10, height: 10)
                    Text(myName).font(.system(size: 10, design: .rounded)).foregroundColor(.white.opacity(0.4))
                }
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2).fill(partnerAccent).frame(width: 10, height: 10)
                    Text(partnerName).font(.system(size: 10, design: .rounded)).foregroundColor(.white.opacity(0.4))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }
}

// MARK: - DAY HOUR BANDS
fileprivate struct DayHourBands: View {
    let myHours:       [HourlyWeather]
    let herHours:      [HourlyWeather]
    let myOffset:      Int
    let herOffset:     Int
    let myAccent:      Color
    let partnerAccent: Color
    let useImperial:   Bool

    private let groups: [(name: String, range: ClosedRange<Int>)] = [
        ("LATE NIGHT", 0...5),
        ("MORNING",    6...11),
        ("AFTERNOON",  12...17),
        ("EVENING",    18...21),
        ("NIGHT",      22...23),
    ]

    private func fmtTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }
    private func fmtWind(_ s: Double) -> String { useImperial ? "\(Int(s * 0.621371))mph" : "\(Int(s))km/h" }
    private func popStr(_ p: Double?) -> String? {
        let v = Int((p ?? 0) * 100); return v >= 5 ? "\(v)%" : nil
    }

    // Build slots by iterating MY hours (anchored to my local time),
    // then finding the matching partner hour by local hour equivalence.
    // This correctly handles different UTC offsets between cities.
    private var slots: [(my: HourlyWeather?, her: HourlyWeather?, dt: TimeInterval)] {
        // Build her lookup: local hour (0-23 in HER timezone) → HourlyWeather
        var herCal = Calendar(identifier: .gregorian)
        herCal.timeZone = TimeZone(secondsFromGMT: herOffset) ?? .current
        var herByLocalHour: [Int: HourlyWeather] = [:]
        for h in herHours {
            let localH = herCal.component(.hour, from: Date(timeIntervalSince1970: h.dt))
            herByLocalHour[localH] = h
        }
        // Anchor on my hours — each row = one of my local hours
        var myCal = Calendar(identifier: .gregorian)
        myCal.timeZone = TimeZone(secondsFromGMT: myOffset) ?? .current
        var result: [(my: HourlyWeather?, her: HourlyWeather?, dt: TimeInterval)] = []
        var seenHours = Set<Int>()
        for myH in myHours {
            let myLocalH = myCal.component(.hour, from: Date(timeIntervalSince1970: myH.dt))
            guard !seenHours.contains(myLocalH) else { continue }
            seenHours.insert(myLocalH)
            let herH = herByLocalHour[myLocalH]
            result.append((my: myH, her: herH, dt: myH.dt))
        }
        return result
    }

    private func localHour(_ dt: TimeInterval) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: myOffset) ?? .current
        return cal.component(.hour, from: Date(timeIntervalSince1970: dt))
    }

    // Day temp range for relative feel bar
    private var tempRange: (min: Double, max: Double) {
        let all = (myHours + herHours).map { $0.temp }
        return (all.min() ?? 0, all.max() ?? 30)
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(groups, id: \.0) { group in
                let groupSlots = slots.filter { group.1.contains(localHour($0.dt)) }
                if !groupSlots.isEmpty {
                    // Group header — suppress for single-row groups
                    if groupSlots.count > 1 {
                        HStack(spacing: 8) {
                            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 0.5)
                            Text(group.0)
                                .font(.system(size: 8, weight: .heavy, design: .rounded))
                                .foregroundColor(.white.opacity(0.2))
                                .tracking(1)
                                .fixedSize()
                            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 0.5)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 4)
                    }

                    ForEach(Array(groupSlots.enumerated()), id: \.offset) { i, slot in
                        HourBandRow(
                            slot: slot,
                            myAccent: myAccent,
                            partnerAccent: partnerAccent,
                            myOffset: myOffset,
                            tempRange: tempRange,
                            fmtTemp: fmtTemp,
                            fmtWind: fmtWind,
                            popStr: popStr
                        )
                        if i < groupSlots.count - 1 {
                            Rectangle()
                                .fill(Color.white.opacity(0.04))
                                .frame(height: 0.5)
                                .padding(.leading, 52)
                                .padding(.trailing, 16)
                        }
                    }
                }
            }
            Spacer().frame(height: 20)
        }
    }
}

// Single row: time | [icon · temp · feel · wind/rain] | [wind/rain · feel · temp · icon]
fileprivate struct HourBandRow: View {
    let slot:          (my: HourlyWeather?, her: HourlyWeather?, dt: TimeInterval)
    let myAccent:      Color
    let partnerAccent: Color
    let myOffset:      Int
    let tempRange:     (min: Double, max: Double)
    let fmtTemp:       (Double) -> String
    let fmtWind:       (Double) -> String
    let popStr:        (Double?) -> String?

    private var timeLabel: String { Fmt.haLabel(unix: slot.dt, tz: myOffset) }

    // Width of temp-warmth bar (0–1)
    private func warmth(_ temp: Double) -> CGFloat {
        let range = tempRange.max - tempRange.min
        guard range > 0 else { return 0.5 }
        return CGFloat((temp - tempRange.min) / range)
    }

    var body: some View {
        HStack(spacing: 0) {
            // ── Time ──────────────────────────────────────────────────────
            Text(timeLabel)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.28))
                .monospacedDigit()
                .frame(width: 38, alignment: .leading)
                .padding(.leading, 16)

            // ── My band ───────────────────────────────────────────────────
            HStack(spacing: 0) {
                // Icon — fixed width outer edge
                Image(systemName: getWeatherIcon(for: slot.my?.weather.first?.icon ?? "01d"))
                    .font(.system(size: 14))
                    .foregroundColor(myAccent.opacity(0.85))
                    .frame(width: 22, alignment: .leading)

                // Temp — large, dominant
                Text(fmtTemp(slot.my?.temp ?? 0))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(slot.my != nil ? 0.95 : 0.2))
                    .frame(width: 38, alignment: .leading)

                Spacer(minLength: 0)

                // Feels like — only when meaningfully different from actual
                if let feels = slot.my?.feels_like, let temp = slot.my?.temp, abs(feels - temp) >= 2 {
                    Text("feels \(fmtTemp(feels))")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(myAccent.opacity(0.4))
                }

                Spacer(minLength: 4)

                // Wind + rain — inner edge
                VStack(alignment: .trailing, spacing: 1) {
                    Text(fmtWind(slot.my?.wind_speed ?? 0))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(myAccent.opacity(0.55))
                    if let pop = popStr(slot.my?.pop) {
                        Text(pop)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(.skyBlue.opacity(0.8))
                    }
                }
                .frame(minWidth: 36, alignment: .trailing)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(myAccent.opacity(0.07))
            // Only left border — thin bar, not a box
            .overlay(
                Rectangle().fill(myAccent.opacity(0.35)).frame(width: 1.5),
                alignment: .leading
            )

            // ── Hairline ──────────────────────────────────────────────────
            Rectangle()
                .fill(Color.appBG)
                .frame(width: 2)

            // ── Her band ──────────────────────────────────────────────────
            HStack(spacing: 0) {
                // Wind + rain — inner edge
                VStack(alignment: .leading, spacing: 1) {
                    Text(fmtWind(slot.her?.wind_speed ?? 0))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(partnerAccent.opacity(0.55))
                    if let pop = popStr(slot.her?.pop) {
                        Text(pop)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(.skyBlue.opacity(0.8))
                    }
                }
                .frame(minWidth: 36, alignment: .leading)

                Spacer(minLength: 4)

                // Feels like — only when meaningfully different
                if let feels = slot.her?.feels_like, let temp = slot.her?.temp, abs(feels - temp) >= 2 {
                    Text("feels \(fmtTemp(feels))")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(partnerAccent.opacity(0.4))
                }

                Spacer(minLength: 0)

                // Temp
                Text(fmtTemp(slot.her?.temp ?? 0))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(slot.her != nil ? 0.95 : 0.2))
                    .frame(width: 38, alignment: .trailing)

                // Icon — fixed width outer edge
                Image(systemName: getWeatherIcon(for: slot.her?.weather.first?.icon ?? "01d"))
                    .font(.system(size: 14))
                    .foregroundColor(partnerAccent.opacity(0.85))
                    .frame(width: 22, alignment: .trailing)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(partnerAccent.opacity(0.07))
            // Only right border
            .overlay(
                Rectangle().fill(partnerAccent.opacity(0.35)).frame(width: 1.5),
                alignment: .trailing
            )
            .padding(.trailing, 16)
        }
    }
}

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
                    .foregroundColor(.white.opacity(0.4))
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
                .foregroundColor(.white.opacity(0.4))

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
                        .foregroundColor(.white.opacity(0.5))
                    Spacer()
                    Text("\(illumination)% lit")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundColor(Color(red: 0.75, green: 0.88, blue: 1.00).opacity(0.85))
                    Spacer()
                    Text(sunriseCountdown)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.5))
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
                                .foregroundStyle(.white.opacity(0.3))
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
                                        .foregroundColor(.white.opacity(0.5))

                                    HStack(spacing: 12) {
                                        if let mr = d.moonrise, mr > 0 {
                                            Label(fmt(mr), systemImage: "moon.fill")
                                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                                .foregroundColor(Color(red: 0.68, green: 0.82, blue: 1.0).opacity(0.85))
                                        }
                                        if let ms = d.moonset, ms > 0 {
                                            Label(fmt(ms), systemImage: "moon")
                                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                                .foregroundColor(.white.opacity(0.4))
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
                .foregroundColor(.white.opacity(0.4))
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
                .foregroundColor(.white.opacity(0.4))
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
                .foregroundColor(.white.opacity(0.35))
            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.35))
                .tracking(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - WEATHER ALERT BANNER
struct WeatherAlertBanner: View {
    let alert: AlertWeather
    let cityName: String
    let accentColor: Color
    let timezoneOffset: Int

    @State private var expanded = false

    // Derive severity color from event keywords
    private var severityColor: Color {
        let e = alert.event.lowercased()
        if e.contains("tornado") || e.contains("hurricane") || e.contains("extreme") ||
           e.contains("emergency") || e.contains("warning") {
            return Color(red: 1.0, green: 0.3, blue: 0.3)   // red — severe
        } else if e.contains("watch") || e.contains("advisory") || e.contains("wind") ||
                  e.contains("thunder") || e.contains("storm") || e.contains("flood") {
            return Color(red: 1.0, green: 0.70, blue: 0.15) // amber — moderate
        } else {
            return Color(red: 1.0, green: 0.92, blue: 0.35) // yellow — minor
        }
    }

    private var alertIcon: String {
        let e = alert.event.lowercased()
        if e.contains("tornado")                              { return "tornado" }
        if e.contains("hurricane") || e.contains("cyclone")  { return "hurricane" }
        if e.contains("flood")                                { return "drop.triangle.fill" }
        if e.contains("snow") || e.contains("blizzard") || e.contains("ice") { return "snowflake.circle.fill" }
        if e.contains("thunder") || e.contains("lightning")  { return "cloud.bolt.fill" }
        if e.contains("wind")                                 { return "wind" }
        if e.contains("fog")                                  { return "cloud.fog.fill" }
        if e.contains("heat")                                 { return "thermometer.sun.fill" }
        if e.contains("fire")                                 { return "flame.fill" }
        return "exclamationmark.triangle.fill"
    }

    private func fmtAlertTime(_ t: TimeInterval) -> String {
        Fmt.get(format: "MMM d, h:mm a", tz: timezoneOffset).string(from: Date(timeIntervalSince1970: t))
    }

    var body: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { expanded.toggle() }
        }) {
            VStack(alignment: .leading, spacing: 0) {
                // ── Collapsed row ──
                HStack(spacing: 10) {
                    // Severity stripe
                    RoundedRectangle(cornerRadius: 2)
                        .fill(severityColor)
                        .frame(width: 3)
                        .padding(.vertical, 2)

                    Image(systemName: alertIcon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(severityColor)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(alert.event.uppercased())
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(severityColor)
                        Text(cityName)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.55))
                    }

                    Spacer()

                    Text(fmtAlertTime(alert.end))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.45))
                        .multilineTextAlignment(.trailing)

                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.4))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                // ── Expanded detail ──
                if expanded {
                    VStack(alignment: .leading, spacing: 6) {
                        Divider().background(Color.white.opacity(0.1))
                            .padding(.horizontal, 14)

                        Text(alert.description)
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(.white.opacity(0.75))
                            .lineSpacing(3)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 6)

                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 10))
                            Text("\(fmtAlertTime(alert.start)) – \(fmtAlertTime(alert.end))")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                        }
                        .foregroundColor(.white.opacity(0.4))
                        .padding(.horizontal, 14)
                        .padding(.bottom, 12)

                        if !alert.sender_name.isEmpty {
                            Text("Source: \(alert.sender_name)")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundColor(.white.opacity(0.3))
                                .padding(.horizontal, 14)
                                .padding(.bottom, 10)
                        }
                    }
                    .transition(.opacity)
                }
            }
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(severityColor.opacity(0.08)))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(severityColor.opacity(0.35), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - DETAIL SHEETS
struct AQIDetailSheet: View {
    let myCity: String; let herCity: String
    let myAQIForecast: [AQIData]; let herAQIForecast: [AQIData]
    let myOffset: Int; let herOffset: Int
    @AppStorage("myName")           private var myName        = "Me"
    @AppStorage("partnerName")      private var partnerName   = "Them"
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var myAccent:      Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")

    private var dominantAQI: Int {
        max(myAQIForecast.first?.main.aqi ?? 1, herAQIForecast.first?.main.aqi ?? 1)
    }

    private var bgGradient: [Color] {
        let c = getAQIColor(dominantAQI)
        return [c.opacity(0.15), Color(red: 0.04, green: 0.05, blue: 0.12)]
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: bgGradient, startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            // Subtle radial glow at the top
            RadialGradient(
                colors: [getAQIColor(dominantAQI).opacity(0.12), .clear],
                center: .top, startRadius: 0, endRadius: 400
            ).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    // Header
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(getAQIColor(dominantAQI).opacity(0.15))
                                .frame(width: 40, height: 40)
                            Image(systemName: "aqi.low")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(getAQIColor(dominantAQI))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Air Quality")
                                .font(.system(size: 22, weight: .heavy, design: .rounded))
                                .foregroundColor(.white)
                            Text(getAQIText(dominantAQI).uppercased())
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(getAQIColor(dominantAQI))
                                .tracking(0.5)
                        }
                        Spacer()
                    }
                    .padding(.top, 8)

                    aqiBlock(name: myName, city: myCity, data: myAQIForecast, offset: myOffset, color: myAccent)
                    aqiBlock(name: partnerName, city: herCity, data: herAQIForecast, offset: herOffset, color: partnerAccent)
                }
                .padding(20)
                .padding(.bottom, 20)
            }
        }

        .onAppear {
            myAccent      = Color(hex: myAccentHex)
            partnerAccent = Color(hex: partnerAccentHex)
        }
        .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
    }

    func aqiBlock(name: String, city: String, data: [AQIData], offset: Int, color: Color) -> some View {
        let aqi = data.first?.main.aqi ?? 0
        let aqiColor = getAQIColor(aqi)
        let aqiText  = getAQIText(aqi)
        return VStack(alignment: .leading, spacing: 16) {

            // City header
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(name.uppercased())
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundColor(color)
                    .tracking(0.5)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                Text("·").foregroundColor(.white.opacity(0.3))
                Text(city.uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1).truncationMode(.tail)
            }

            // Main score row
            HStack(spacing: 20) {
                // Circular gauge
                ZStack {
                    Circle()
                        .trim(from: 0.0, to: 0.75)
                        .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(135))
                    Circle()
                        .trim(from: 0.0, to: aqiFrac(aqi) * 0.75)
                        .stroke(
                            AngularGradient(colors: [aqiColor.opacity(0.45), aqiColor], center: .center),
                            style: StrokeStyle(lineWidth: 8, lineCap: .round)
                        )
                        .rotationEffect(.degrees(135))
                        .shadow(color: aqiColor.opacity(0.5), radius: 6)
                        .animation(.easeOut(duration: 0.8), value: aqi)
                    VStack(spacing: -1) {
                        Text("\(aqi)")
                            .font(.system(size: 30, weight: .black, design: .rounded))
                            .foregroundColor(.white)
                            .contentTransition(.numericText())
                        Text("US AQI")
                            .font(.system(size: 8, weight: .heavy, design: .rounded))
                            .foregroundColor(.white.opacity(0.4))
                            .tracking(0.5)
                    }
                }
                .frame(width: 96, height: 96)

                VStack(alignment: .leading, spacing: 8) {
                    // Quality badge
                    Text(aqiText.uppercased())
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundColor(aqiColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(aqiColor.opacity(0.15))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(aqiColor.opacity(0.3), lineWidth: 1))

                    Text(aqiAdvice(aqi))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.5))
                        .lineSpacing(2)
                }
                Spacer()
            }

            // 5-segment quality bar
            AQIQualityBar(aqi: aqi)

            // Forecast chart
            AQIChart(data: Array(data.prefix(12)), offset: offset)

            // Pollutant grid
            if let c = data.first?.components {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    pollutantCard(name: "PM2.5", value: c["pm2_5"] ?? 0, color: aqiColor)
                    pollutantCard(name: "PM10",  value: c["pm10"]  ?? 0, color: aqiColor)
                    pollutantCard(name: "O₃",    value: c["o3"]    ?? 0, color: aqiColor)
                    pollutantCard(name: "NO₂",   value: c["no2"]   ?? 0, color: aqiColor)
                    pollutantCard(name: "SO₂",   value: c["so2"]   ?? 0, color: aqiColor)
                    pollutantCard(name: "CO",     value: c["co"]    ?? 0, color: aqiColor)
                }
            }
        }
        .padding(18)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(aqiColor.opacity(0.2), lineWidth: 1))
    }

    private func pollutantCard(name: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.5))
            Text(String(format: "%.1f", value))
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
            Text("μg/m³")
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(.white.opacity(0.3))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(color.opacity(0.1), lineWidth: 1))
    }

    private func aqiAdvice(_ aqi: Int) -> String {
        switch aqiCategory(aqi) {
        case 0: return "Air quality is great.\nEnjoy the outdoors."
        case 1: return "Acceptable air quality.\nUnusually sensitive people take care."
        case 2: return "Sensitive groups may feel effects.\nEase up on long outdoor exertion."
        case 3: return "Everyone may feel effects.\nLimit prolonged time outdoors."
        case 4: return "Health alert.\nAvoid outdoor exertion."
        default: return "Hazardous conditions.\nStay indoors if possible."
        }
    }

    func comp(n: String, v: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(n).font(.system(size: 8)).bold().foregroundColor(.white.opacity(0.4))
            Text(String(format: "%.1f", v)).font(.system(size: 12, weight: .bold)).foregroundColor(.white)
            Text("μg/m³").font(.system(size: 6)).foregroundColor(.white.opacity(0.3))
        }.padding(8).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.04)).cornerRadius(8)
    }
}

// MARK: - AQI GAUGE VIEW
struct AQIGaugeView: View {
    let aqi: Int
    @State private var progress: CGFloat = 0

    private var aqiColor: Color { getAQIColor(aqi) }
    private var sweep: CGFloat { CGFloat(aqiFrac(aqi)) }

    var body: some View {
        ZStack {
            // Track arc
            Circle()
                .trim(from: 0.15, to: 0.85)
                .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(90))
                .frame(width: 90, height: 90)

            // Coloured fill arc
            Circle()
                .trim(from: 0.15, to: 0.15 + (0.70 * progress))
                .stroke(
                    AngularGradient(
                        colors: [.green, .yellow, .orange, .red, .purple],
                        center: .center,
                        startAngle: .degrees(90 + 0.15 * 360),
                        endAngle:   .degrees(90 + 0.85 * 360)
                    ),
                    style: StrokeStyle(lineWidth: 9, lineCap: .round)
                )
                .rotationEffect(.degrees(90))
                .frame(width: 90, height: 90)

            // Tick marks for each level
            ForEach(1...5, id: \.self) { level in
                let angle = 0.15 + (0.70 * CGFloat(level) / 5.0)
                Circle()
                    .fill(Color.white.opacity(0.25))
                    .frame(width: 4, height: 4)
                    .offset(y: -38)
                    .rotationEffect(.degrees(angle * 360.0 + 90.0))
            }

            // Center label
            VStack(spacing: 0) {
                Image(systemName: aqiIcon(aqi))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(aqiColor)
                Text("AQI")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(.white.opacity(0.35))
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.0)) { progress = sweep }
        }
        .onChange(of: aqi) { _ in
            progress = 0
            withAnimation(.easeOut(duration: 1.0)) { progress = sweep }
        }
    }

    private func aqiIcon(_ aqi: Int) -> String {
        switch aqiCategory(aqi) {
        case 0: return "leaf.fill"
        case 1: return "aqi.low"
        case 2: return "aqi.medium"
        case 3: return "aqi.high"
        default: return "exclamationmark.triangle.fill"
        }
    }
}

// MARK: - AQI QUALITY BAR
struct AQIQualityBar: View {
    let aqi: Int
    private let levels = ["Good","Mod","USG","Unhlth","V.Unh","Haz"]

    var body: some View {
        let active = aqiCategory(aqi)
        VStack(spacing: 4) {
            HStack(spacing: 3) {
                ForEach(0..<6, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(i == active ? aqiColors[i] : aqiColors[i].opacity(0.18))
                        .frame(height: i == active ? 10 : 6)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(i == active ? aqiColors[i] : Color.clear, lineWidth: 1)
                        )
                        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: aqi)
                }
            }
            HStack(spacing: 0) {
                ForEach(0..<6, id: \.self) { i in
                    Text(levels[i])
                        .font(.system(size: 7, weight: i == active ? .heavy : .regular, design: .rounded))
                        .foregroundColor(i == active ? aqiColors[i] : .white.opacity(0.25))
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

struct AQIChart: View {
    let data: [AQIData]; let offset: Int
    var chartData: [AQIData] { Array(data.prefix(12)) }
    var xVals: [Date] { chartData.enumerated().compactMap { i, item in i % 3 == 0 ? shiftedDate(unix: item.dt, offset: offset) : nil } }

    // Chart tops out at 300 (Very Unhealthy); higher saturates so the line stays readable.
    private var chartMax: Double {
        min(300, max(100, (chartData.map { Double($0.main.aqi) }.max() ?? 100) * 1.15))
    }

    var body: some View {
        if chartData.isEmpty {
            Text("No forecast data").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.3))
                .frame(maxWidth: .infinity).frame(height: 100)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("12-HOUR FORECAST")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
                    .tracking(1)

                Chart(chartData, id: \.dt) { item in
                    let d = shiftedDate(unix: item.dt, offset: offset)
                    let a = min(300, item.main.aqi)
                    let c = getAQIColor(item.main.aqi)
                    AreaMark(x: .value("T", d), y: .value("AQI", Double(a)))
                        .foregroundStyle(LinearGradient(colors: [c.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("T", d), y: .value("AQI", Double(a)))
                        .foregroundStyle(c)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("T", d), y: .value("AQI", Double(a)))
                        .foregroundStyle(c)
                        .symbolSize(24)
                }
                .frame(height: 100)
                .chartYScale(domain: 0...chartMax)
                .chartPlotStyle { $0.background(Color.white.opacity(0.02)).cornerRadius(8) }
                .chartYAxis {
                    AxisMarks(values: [50, 100, 150, 200, 300]) { v in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3])).foregroundStyle(Color.white.opacity(0.06))
                        AxisValueLabel {
                            if let n = v.as(Int.self) {
                                Text("\(n)")
                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.35))
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: xVals) { v in
                        if let d = v.as(Date.self) {
                            AxisValueLabel(anchor: .top) {
                                Text(getChartTime(d))
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.45))
                                    .fixedSize()
                            }
                        }
                    }
                }
            }
        }
    }
}

struct RainDetailSheet: View {
    let myCity: String; let herCity: String
    let myForecast: [HourlyWeather]; let herForecast: [HourlyWeather]
    let myOffset: Int; let herOffset: Int
    let startWithHer: Bool
    @AppStorage("myName")           private var myName        = "Me"
    @AppStorage("partnerName")      private var partnerName   = "Them"
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var myAccent:      Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")

    var body: some View {
        ZStack {
            Color.appBG.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    HStack(spacing: 8) {
                        Image(systemName: "drop.fill")
                            .foregroundColor(myAccent)
                            .font(.system(size: 16, weight: .bold))
                        Text("Rain Forecast")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                        Spacer()
                    }
                    .padding(.top, 4)

                    if startWithHer {
                        RainDetailBlock(name: partnerName, city: herCity,
                                        forecast: herForecast, offset: herOffset, color: partnerAccent)
                        RainDetailBlock(name: myName, city: myCity,
                                        forecast: myForecast, offset: myOffset, color: myAccent)
                    } else {
                        RainDetailBlock(name: myName, city: myCity,
                                        forecast: myForecast, offset: myOffset, color: myAccent)
                        RainDetailBlock(name: partnerName, city: herCity,
                                        forecast: herForecast, offset: herOffset, color: partnerAccent)
                    }
                }
                .padding(24)
            }
        }
        .onAppear {
            myAccent      = Color(hex: myAccentHex)
            partnerAccent = Color(hex: partnerAccentHex)
        }
        .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
    }
}

struct RainDetailBlock: View {
    let name: String; let city: String
    let forecast: [HourlyWeather]; let offset: Int; let color: Color

    private var hours: [HourlyWeather] { Array(forecast.prefix(12)) }
    private var maxPop: Double { hours.compactMap { $0.pop }.max() ?? 0.01 }
    private var badge: String  { maxPop > 0.2 ? "Rain expected" : "Mostly clear" }
    private var badgeIcon: String { maxPop > 0.2 ? "drop.fill" : "sun.max.fill" }
    private var badgeColor: Color { maxPop > 0.2 ? color : .white.opacity(0.35) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(spacing: 6) {
                Text(name.uppercased())
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundColor(color)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                Text("·").foregroundColor(.white.opacity(0.3))
                Text(city)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1).truncationMode(.tail)
                    .layoutPriority(-1)
                Spacer(minLength: 6)
                HStack(spacing: 4) {
                    Image(systemName: badgeIcon).font(.system(size: 10))
                    Text(badge).font(.system(size: 11, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundColor(badgeColor)
                .fixedSize(horizontal: true, vertical: false)
            }

            // Raindrop gauge row — one filled drop per hour
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(hours.enumerated()), id: \.offset) { idx, item in
                        let pop    = item.pop ?? 0
                        let isNow  = idx == 0
                        let label  = isNow ? "Now" : Fmt.hourLabel(unix: item.dt, tz: offset)
                        RainDropCell(pop: pop, label: label, isNow: isNow, color: color)
                    }
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(color.opacity(0.15), lineWidth: 1))
    }
}

struct RainDropCell: View {
    let pop: Double      // 0…1
    let label: String
    let isNow: Bool
    let color: Color

    // Raindrop path — teardrop pointing down
    private func dropPath(in rect: CGRect) -> Path {
        var p = Path()
        let cx = rect.midX
        let top = rect.minY
        let bot = rect.maxY
        let w   = rect.width * 0.52
        // top pointed tip, round bottom
        p.move(to: CGPoint(x: cx, y: top))
        p.addCurve(to: CGPoint(x: cx + w, y: bot * 0.62),
                   control1: CGPoint(x: cx + w * 0.9, y: top + (bot - top) * 0.25),
                   control2: CGPoint(x: cx + w,        y: bot * 0.42))
        p.addArc(center: CGPoint(x: cx, y: bot * 0.62),
                 radius: w,
                 startAngle: .degrees(0),
                 endAngle:   .degrees(180),
                 clockwise:  false)
        p.addCurve(to: CGPoint(x: cx, y: top),
                   control1: CGPoint(x: cx - w,        y: bot * 0.42),
                   control2: CGPoint(x: cx - w * 0.9,  y: top + (bot - top) * 0.25))
        p.closeSubpath()
        return p
    }

    var body: some View {
        VStack(spacing: 6) {
            // Drop gauge: outline + filled portion from bottom
            ZStack {
                GeometryReader { geo in
                    let rect = CGRect(x: 0, y: 0, width: geo.size.width, height: geo.size.height)
                    let fillH = geo.size.height * CGFloat(pop)
                    let fillY = geo.size.height - fillH

                    // Outline shell
                    dropPath(in: rect)
                        .stroke(color.opacity(0.35), lineWidth: 1.5)

                    // Filled water level (clip to drop shape)
                    Rectangle()
                        .fill(LinearGradient(colors: [color, color.opacity(0.55)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(height: max(0, fillH))
                        .offset(y: fillY)
                        .clipShape(dropPath(in: rect).offsetBy(dx: 0, dy: 0) as Path)
                        // clip the fill rectangle to the drop shape
                        .mask(dropPath(in: rect))
                }
            }
            .frame(width: 30, height: 40)
            .opacity(pop < 0.02 ? 0.25 : 1)

            // Percentage
            Text(pop < 0.01 ? "—" : "\(Int(pop * 100))%")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(pop > 0.2 ? color : .white.opacity(0.35))

            // Time
            Text(label)
                .font(.system(size: 9, weight: isNow ? .heavy : .regular, design: .rounded))
                .foregroundColor(isNow ? .white : .white.opacity(0.45))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(isNow ? color.opacity(0.12) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct WindDetailSheet: View {
    let myCity: String; let herCity: String
    let myForecast: [HourlyWeather]; let herForecast: [HourlyWeather]
    let myOffset: Int; let herOffset: Int
    let startWithHer: Bool
    @AppStorage("myName")           private var myName        = "Me"
    @AppStorage("partnerName")      private var partnerName   = "Them"
    @AppStorage("useFahrenheit")    private var useImperial   = false
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var myAccent:      Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")

    var body: some View {
        ZStack {
            Color.appBG.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    HStack(spacing: 8) {
                        Image(systemName: "wind")
                            .foregroundColor(.sunGold)
                            .font(.system(size: 16, weight: .bold))
                        Text("Wind Forecast")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                        Spacer()
                        Text(useImperial ? "mph" : "km/h")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.35))
                    }
                    .padding(.top, 4)

                    if startWithHer {
                        WindDetailBlock(name: partnerName, city: herCity,
                                        forecast: herForecast, offset: herOffset,
                                        color: partnerAccent, useImperial: useImperial)
                        WindDetailBlock(name: myName, city: myCity,
                                        forecast: myForecast, offset: myOffset,
                                        color: myAccent, useImperial: useImperial)
                    } else {
                        WindDetailBlock(name: myName, city: myCity,
                                        forecast: myForecast, offset: myOffset,
                                        color: myAccent, useImperial: useImperial)
                        WindDetailBlock(name: partnerName, city: herCity,
                                        forecast: herForecast, offset: herOffset,
                                        color: partnerAccent, useImperial: useImperial)
                    }
                }
                .padding(24)
            }
        }
        .onAppear {
            myAccent      = Color(hex: myAccentHex)
            partnerAccent = Color(hex: partnerAccentHex)
        }
        .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
    }
}

struct WindDetailBlock: View {
    let name: String; let city: String
    let forecast: [HourlyWeather]; let offset: Int
    let color: Color; let useImperial: Bool

    private var hours: [HourlyWeather] { Array(forecast.prefix(12)) }
    private func speed(_ s: Double) -> Double { useImperial ? s * 0.621371 : s }
    private var maxSpeed: Double { max(hours.map { speed($0.wind_speed) }.max() ?? 1, 1) }
    private var peakText: String {
        guard let peak = hours.max(by: { $0.wind_speed < $1.wind_speed }) else { return "" }
        return "Peak \(Int(speed(peak.wind_speed))) \(useImperial ? "mph" : "km/h")"
    }
    private func windLabel(_ s: Double) -> String {
        let k = s * 3.6
        if k < 12  { return "Calm" }
        if k < 29  { return "Light" }
        if k < 50  { return "Moderate" }
        if k < 75  { return "Fresh" }
        return "Strong"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(spacing: 6) {
                Text(name.uppercased())
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundColor(color)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                Text("·").foregroundColor(.white.opacity(0.3))
                Text(city)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1).truncationMode(.tail)
                    .layoutPriority(-1)
                Spacer(minLength: 6)
                Text(peakText)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(color.opacity(0.8))
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }

            // Wind arc dial row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(hours.enumerated()), id: \.offset) { idx, item in
                        let w     = speed(item.wind_speed)
                        let isNow = idx == 0
                        let label = isNow ? "Now" : Fmt.hourLabel(unix: item.dt, tz: offset)
                        let unit  = useImperial ? "mph" : "km/h"
                        WindCompassCell(speedVal: Int(w), unit: unit,
                                        deg: item.wind_deg ?? 0,
                                        windLabel: windLabel(item.wind_speed),
                                        label: label, isNow: isNow, color: color)
                    }
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(color.opacity(0.15), lineWidth: 1))
    }
}

struct WindCompassCell: View {
    let speedVal: Int
    let unit: String
    let deg: Double
    let windLabel: String
    let label: String
    let isNow: Bool
    let color: Color

    private var cardinal: String {
        let dirs = ["N","NE","E","SE","S","SW","W","NW"]
        return dirs[Int((deg + 22.5) / 45) % 8]
    }

    // Arrow rotation: wind FROM deg means arrow points TO deg+180
    private var arrowRotation: Double { deg + 180.0 }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                // Background circle
                Circle()
                    .fill(isNow ? color.opacity(0.10) : Color.white.opacity(0.04))
                    .frame(width: 52, height: 52)
                Circle()
                    .stroke(isNow ? color.opacity(0.30) : Color.white.opacity(0.08), lineWidth: 1)
                    .frame(width: 52, height: 52)

                // Direction arrow using SF Symbol rotated
                Image(systemName: "arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(isNow ? color : .white.opacity(0.5))
                    .rotationEffect(.degrees(arrowRotation))

                // Speed overlay — bottom of circle
                Text("\(speedVal)")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundColor(isNow ? color : .white.opacity(0.6))
                    .offset(y: 16)
            }
            .frame(width: 52, height: 52)

            // Cardinal direction
            Text(cardinal)
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundColor(isNow ? color : .white.opacity(0.5))

            // Wind strength label
            Text(windLabel)
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.35))

            // Time label
            Text(label)
                .font(.system(size: 9, weight: isNow ? .heavy : .regular, design: .rounded))
                .foregroundColor(isNow ? .white : .white.opacity(0.4))
        }
        .padding(.horizontal, 5)
    }
}

// MARK: - SOURCE PICKER (shown when a non-HRRR city is selected with Open-Meteo)
struct SourcePickerItem: Identifiable {
    let id = UUID()
    let isMe: Bool
    let cityName: String
    let lat: Double
    let lon: Double
}

struct SourcePickerSheet: View {
    let item: SourcePickerItem
    let myAccent: Color
    let partnerAccent: Color
    let myName: String
    let partnerName: String
    let onPick: (String) -> Void

    private var accent: Color { item.isMe ? myAccent : partnerAccent }
    private var personName: String { item.isMe ? myName : partnerName }

    private let sources: [(id: String, name: String, icon: String, desc: String)] = [
        ("weather_kit",  "Apple WeatherKit",  "apple.logo",                       "Most accurate, native Apple data"),
        ("open_meteo",   "Open-Meteo (GFS)",  "antenna.radiowaves.left.and.right", "Free, global, updates every 6h"),
        ("open_weather", "OpenWeather",        "cloud.sun.fill",                   "Good global coverage"),
    ]

    var body: some View {
        ZStack {
            Color.appBG.ignoresSafeArea()

            VStack(spacing: 0) {
                // Handle
                Capsule()
                    .fill(Color.white.opacity(0.2))
                    .frame(width: 36, height: 4)
                    .padding(.top, 14)
                    .padding(.bottom, 20)

                // Header
                VStack(spacing: 6) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(accent)
                    Text("Choose a source for \(item.cityName)")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                    Text("HRRR radar isn't available here — \(personName) needs a different source.")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.45))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .padding(.bottom, 24)

                // Source cards
                VStack(spacing: 10) {
                    ForEach(sources, id: \.id) { source in
                        Button(action: { onPick(source.id) }) {
                            HStack(spacing: 16) {
                                ZStack {
                                    Circle()
                                        .fill(accent.opacity(0.15))
                                        .frame(width: 44, height: 44)
                                    Image(systemName: source.icon)
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundColor(accent)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(source.name)
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                        .foregroundColor(.white)
                                    Text(source.desc)
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.45))
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.white.opacity(0.25))
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(accent.opacity(0.2), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)

                Spacer()
            }
        }
    }
}

// MARK: - STORM RADAR CARD
// MARK: - RainViewer data model

private struct RVFrame: Identifiable {
    let id   = UUID()
    let time: TimeInterval
    let path: String

    var ageLabel: String {
        let mins = Int((Date().timeIntervalSince1970 - time) / 60)
        if mins <= 0  { return "Live" }
        if mins < 60  { return "\(mins)m ago" }
        return "\(mins / 60)h \(mins % 60)m ago"
    }
}

@MainActor
private class RainViewerService: ObservableObject {
    @Published var frames:    [RVFrame] = []
    @Published var isLoading: Bool      = true
    @Published var failed:    Bool      = false

    func fetch() async {
        guard let url = URL(string: "https://api.rainviewer.com/public/weather-maps.json") else { return }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { failed = true; isLoading = false; return }
        struct Root: Decodable {
            struct Radar: Decodable {
                struct Frame: Decodable { let time: TimeInterval; let path: String }
                let past: [Frame]; let nowcast: [Frame]
            }
            let radar: Radar
        }
        guard let root = try? JSONDecoder().decode(Root.self, from: data) else { failed = true; isLoading = false; return }
        frames = (root.radar.past + root.radar.nowcast).map { RVFrame(time: $0.time, path: $0.path) }
        isLoading = false
    }
}

// MARK: - City annotation

private final class CityAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let title:      String?
    let uiColor:    UIColor
    init(_ title: String, lat: Double, lon: Double, color: UIColor) {
        self.coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
        self.title = title; self.uiColor = color
    }
}

// MARK: - Radar map (UIViewRepresentable)

private struct RadarMapView: UIViewRepresentable {
    let myLat:  Double; let myLon:  Double
    let herLat: Double; let herLon: Double
    let myCity: String; let herCity: String
    let myColor: UIColor; let herColor: UIColor
    let tilePath: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.overrideUserInterfaceStyle = .dark
        map.isScrollEnabled  = false; map.isZoomEnabled   = false
        map.isRotateEnabled  = false; map.isPitchEnabled   = false
        map.showsCompass     = false; map.showsScale        = false
        map.showsUserLocation = false
        map.delegate = context.coordinator

        // Strip all POI clutter — show only land/water shapes
        if #available(iOS 16, *) {
            let cfg = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
            cfg.pointOfInterestFilter = .excludingAll
            cfg.showsTraffic = false
            map.preferredConfiguration = cfg
        } else {
            map.mapType = .mutedStandard
        }

        // Dark tint overlay — sits above tiles, below annotations
        let darkOverlay = UIView()
        darkOverlay.backgroundColor = UIColor(white: 0, alpha: 0.55)
        darkOverlay.isUserInteractionEnabled = false
        darkOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        map.addSubview(darkOverlay)

        let latMid  = (myLat + herLat) / 2
        let lonMid  = (myLon + herLon) / 2
        let latSpan = max(abs(myLat - herLat) * 2.2, 4.0)
        let lonSpan = max(abs(myLon - herLon) * 2.2, 4.0)
        map.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: latMid, longitude: lonMid),
            span:   MKCoordinateSpan(latitudeDelta: latSpan, longitudeDelta: lonSpan)
        ), animated: false)

        map.addAnnotations([
            CityAnnotation(myCity,  lat: myLat,  lon: myLon,  color: myColor),
            CityAnnotation(herCity, lat: herLat, lon: herLon, color: herColor),
        ])
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        map.overlays.filter { $0 is MKTileOverlay }.forEach { map.removeOverlay($0) }
        guard !tilePath.isEmpty else { return }
        let overlay = MKTileOverlay(
            urlTemplate: "https://tilecache.rainviewer.com\(tilePath)/256/{z}/{x}/{y}/6/1_1.png")
        overlay.canReplaceMapContent = false
        map.addOverlay(overlay, level: .aboveLabels)
    }

    class Coordinator: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let tile = overlay as? MKTileOverlay else { return MKOverlayRenderer(overlay: overlay) }
            let r = MKTileOverlayRenderer(tileOverlay: tile)
            r.alpha = 0.82
            return r
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let ann = annotation as? CityAnnotation else { return nil }
            let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
            view.canShowCallout = false

            let size: CGFloat = 12
            let dot = UIView(frame: CGRect(x: 0, y: 0, width: size, height: size))
            dot.backgroundColor     = ann.uiColor
            dot.layer.cornerRadius  = size / 2
            dot.layer.borderWidth   = 1.5
            dot.layer.borderColor   = UIColor.white.cgColor
            dot.layer.shadowColor   = ann.uiColor.cgColor
            dot.layer.shadowRadius  = 6
            dot.layer.shadowOpacity = 1.0
            dot.layer.shadowOffset  = .zero

            let label = UILabel()
            label.text      = String((ann.title ?? "").prefix(9)).uppercased()
            label.font      = UIFont.systemFont(ofSize: 7.5, weight: .heavy)
            label.textColor = UIColor.white.withAlphaComponent(0.9)
            label.sizeToFit()

            let pad: CGFloat = 4
            let bgW = label.frame.width + pad * 2
            let bgH = label.frame.height + pad
            let bg  = UIView(frame: CGRect(x: 0, y: 0, width: bgW, height: bgH))
            bg.backgroundColor    = UIColor(white: 0, alpha: 0.55)
            bg.layer.cornerRadius = bgH / 2
            label.center = CGPoint(x: bgW / 2, y: bgH / 2)
            bg.addSubview(label)
            bg.frame.origin = CGPoint(x: dot.frame.midX - bgW / 2, y: -(bgH + 4))

            let container = UIView()
            container.addSubview(bg)
            container.addSubview(dot)
            container.frame = CGRect(
                x: 0, y: 0,
                width: max(dot.frame.width, bgW),
                height: dot.frame.maxY + (bg.frame.height + 4)
            )
            dot.center.x = container.frame.width / 2
            bg.center.x  = container.frame.width / 2

            view.addSubview(container)
            view.frame = container.bounds
            view.centerOffset = CGPoint(x: 0, y: -dot.frame.midY)
            return view
        }
    }
}

// MARK: - Storm Radar Card

struct StormRadarCard: View {
    let myHourly:  [HourlyWeather]
    let herHourly: [HourlyWeather]
    let myIcon:    String
    let herIcon:   String
    let myCity:    String
    let herCity:   String
    let myAccent:  Color
    let herAccent: Color
    let myLat:     Double
    let myLon:     Double
    let herLat:    Double
    let herLon:    Double

    @StateObject private var radar     = RainViewerService()
    @State private var frameIndex      = 0
    @State private var isPlaying       = false
    @State private var animTimer: Timer? = nil

    private var currentFrame: RVFrame? { radar.frames.isEmpty ? nil : radar.frames[frameIndex] }

    private func startAnimation() {
        guard !radar.frames.isEmpty else { return }
        isPlaying = true
        animTimer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: true) { _ in
            frameIndex = (frameIndex + 1) % radar.frames.count
        }
    }

    private func stopAnimation() {
        animTimer?.invalidate(); animTimer = nil; isPlaying = false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            // ── Header ──────────────────────────────────────────────
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.green.opacity(0.9))
                    Text("LIVE RADAR")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundColor(.white.opacity(0.55))
                        .tracking(1.5)
                }
                Spacer()
                if !radar.isLoading, let frame = currentFrame {
                    HStack(spacing: 4) {
                        Circle().fill(.green).frame(width: 5, height: 5)
                            .opacity(isPlaying ? 1 : 0.5)
                        Text(frame.ageLabel)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.38))
                            .contentTransition(.numericText())
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 14)

            // ── Map (with dark vignette mask) ────────────────────────
            ZStack {
                if radar.isLoading {
                    ZStack {
                        Color.white.opacity(0.03)
                        VStack(spacing: 10) {
                            ProgressView().tint(.white.opacity(0.4))
                            Text("Fetching radar…")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.28))
                        }
                    }
                } else if radar.failed || radar.frames.isEmpty {
                    ZStack {
                        Color.white.opacity(0.03)
                        Text("Radar unavailable")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundColor(.white.opacity(0.28))
                    }
                } else {
                    RadarMapView(
                        myLat: myLat, myLon: myLon,
                        herLat: herLat, herLon: herLon,
                        myCity: myCity, herCity: herCity,
                        myColor:  UIColor(myAccent),
                        herColor: UIColor(herAccent),
                        tilePath: currentFrame?.path ?? ""
                    )
                    // Gradient mask: fades map into card at top & bottom
                    .mask(
                        VStack(spacing: 0) {
                            LinearGradient(colors: [.clear, .black],
                                           startPoint: .top, endPoint: .bottom)
                                .frame(height: 28)
                            Color.black
                            LinearGradient(colors: [.black, .clear],
                                           startPoint: .top, endPoint: .bottom)
                                .frame(height: 28)
                        }
                    )
                }
            }
            .frame(height: 190)

            // ── City legend overlaid at bottom of map ────────────────
            if !radar.isLoading && !radar.failed {
                HStack(spacing: 14) {
                    cityChip(name: myCity, color: myAccent)
                    cityChip(name: herCity, color: herAccent)
                    Spacer()
                    // Precipitation scale
                    HStack(spacing: 4) {
                        Text("Light")
                            .font(.system(size: 8, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.28))
                        LinearGradient(
                            colors: [Color(red: 0.15, green: 0.75, blue: 0.35),
                                     Color(red: 0.15, green: 0.45, blue: 1.0),
                                     Color(red: 1.0, green: 0.75, blue: 0.0),
                                     Color(red: 1.0, green: 0.18, blue: 0.0)],
                            startPoint: .leading, endPoint: .trailing)
                        .frame(width: 44, height: 3)
                        .clipShape(Capsule())
                        Text("Heavy")
                            .font(.system(size: 8, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.28))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }

            // ── Timeline ─────────────────────────────────────────────
            if !radar.isLoading && !radar.failed && !radar.frames.isEmpty {
                HStack(spacing: 8) {
                    // Play / pause
                    Button {
                        if isPlaying { stopAnimation() } else {
                            // jump to start then play
                            frameIndex = 0
                            startAnimation()
                        }
                    } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white.opacity(0.75))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.1)))
                            .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    // Frame pills — tappable
                    HStack(spacing: 3) {
                        ForEach(Array(radar.frames.enumerated()), id: \.offset) { i, _ in
                            let isCurrent = i == frameIndex
                            Capsule()
                                .fill(isCurrent ? Color.white : Color.white.opacity(0.18))
                                .frame(width: isCurrent ? 18 : 6, height: 4)
                                .animation(.spring(response: 0.28, dampingFraction: 0.8), value: frameIndex)
                                .onTapGesture { stopAnimation(); frameIndex = i }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    Text(currentFrame?.ageLabel ?? "")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.35))
                        .frame(width: 46, alignment: .trailing)
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 18)
            } else if radar.isLoading {
                Spacer().frame(height: 18)
            }
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.1), lineWidth: 1))
        .task { await radar.fetch() }
        .onDisappear { stopAnimation() }
    }

    @ViewBuilder
    private func cityChip(name: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
                .shadow(color: color.opacity(0.8), radius: 3)
            Text(name.prefix(10))
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.55))
                .lineLimit(1)
        }
    }
}

// MARK: - SETTINGS
enum WeatherSource: String, CaseIterable {
    case weatherKit   = "weather_kit"
    case openMeteo    = "open_meteo"

    var displayName: String {
        switch self {
        case .weatherKit:  return "WeatherKit"
        case .openMeteo:   return "Open-Meteo"
        }
    }
    var description: String {
        switch self {
        case .weatherKit:  return "Apple Weather — most accurate, native"
        case .openMeteo:   return "HRRR + GFS, free, no API key"
        }
    }
    var icon: String {
        switch self {
        case .weatherKit:  return "apple.logo"
        case .openMeteo:   return "antenna.radiowaves.left.and.right"
        }
    }
    var gradient: LinearGradient {
        switch self {
        case .weatherKit:  return LinearGradient(colors: [Color(red:0.4,green:0.7,blue:1.0), Color(red:0.2,green:0.5,blue:0.9)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .openMeteo:   return LinearGradient(colors: [Color(red:0.3,green:0.8,blue:0.6), Color(red:0.2,green:0.6,blue:0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct SettingsView: View {
    @ObservedObject var weatherService: WeatherService
    @AppStorage("useFahrenheit")         private var useImperial           = false
    @AppStorage("liveActivityEnabled")   private var isLiveActivityEnabled = true
    @AppStorage("myName")                private var storedMyName          = "Me"
    @AppStorage("partnerName")           private var storedPartnerName     = "Them"
    @AppStorage("weatherSource")         private var weatherSourceRaw      = WeatherSource.openMeteo.rawValue
    @AppStorage("myAccentColorHex")      private var myAccentHex           = "7CB98A"
    @AppStorage("partnerAccentHex")      private var partnerAccentHex      = "FF99BF"
    @AppStorage("use24HourClock")        private var use24HourClock        = false
    @AppStorage("hapticsEnabled")        private var hapticsEnabled        = true
    @AppStorage("animatedSky")           private var animatedSky           = true
    @AppStorage("seasonalIconEnabled")   private var seasonalIconEnabled   = true
    @AppStorage("refreshIntervalMinutes") private var refreshInterval      = 30

    @StateObject private var premium    = PremiumManager.shared
    @State private var myAccent:      Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")
    @State private var myDraft      = ""
    @State private var partnerDraft = ""
    @State private var showAdvanced = false
    @State private var showVisitEditor = false
    @AppStorage(Visit.dayKey)       private var visitDay       = ""
    @AppStorage(Visit.toPartnerKey) private var visitToPartner = true
    @State private var showManageSubscriptions = false
    @State private var showPrivacyPolicy = false
    @AppStorage("interactionGuideSeen") private var interactionGuideSeen = false

    private let swatches: [(label: String, hex: String)] = [
        ("Sage",   "7CB98A"),
        ("Moss",   "5E8C6A"),
        ("Gold",   "E9C46A"),
        ("Rose",   "FF99BF"),
        ("Terra",  "E07A5F"),
        ("Sky",    "73C7FF"),
    ]

    private let refreshOptions: [(label: String, minutes: Int)] = [
        ("15m", 15), ("30m", 30), ("1h", 60), ("2h", 120), ("Off", 0),
    ]

    private var selectedSource: WeatherSource {
        WeatherSource(rawValue: weatherSourceRaw) ?? .openMeteo
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {

                    // MARK: Partner pairing — hidden for now (kept in code)
                    if FeatureFlags.partnerLocationSharing {
                        PairCodeSection(myAccent: myAccent, partnerAccent: partnerAccent,
                                        onDisconnect: { weatherService.clearPartnerData() },
                                        onConnect:    { weatherService.clearPartnerData() })
                    }

                    // MARK: People + Colors
                    VStack(spacing: 12) {
                        settingsSectionLabel("PEOPLE", icon: "person.2.fill")
                            .padding(.horizontal, 4)

                        personCard(
                            draft: $myDraft,
                            accentHex: $myAccentHex,
                            label: "You",
                            placeholder: "Your name",
                            icon: "person.fill"
                        )

                        personCard(
                            draft: $partnerDraft,
                            accentHex: $partnerAccentHex,
                            label: "Partner",
                            placeholder: "Their name",
                            icon: "heart.fill"
                        )

                        nextVisitRow
                    }

                    // MARK: Display — units, clock format, haptics, live activity, refresh
                    VStack(spacing: 10) {
                        settingsSectionLabel("DISPLAY", icon: "slider.horizontal.3")
                            .padding(.horizontal, 4)

                        settingsToggleCard(
                            icon: "thermometer.medium",
                            iconColor: myAccent,
                            title: useImperial ? "Imperial" : "Metric",
                            subtitle: useImperial ? "°F, mph" : "°C, km/h",
                            isOn: $useImperial
                        )

                        settingsToggleCard(
                            icon: "clock",
                            iconColor: myAccent,
                            title: use24HourClock ? "24-Hour Clock" : "12-Hour Clock",
                            subtitle: use24HourClock ? "14:30, 23:00" : "2:30 PM, 11:00 PM",
                            isOn: $use24HourClock
                        )

                        settingsToggleCard(
                            icon: "iphone.radiowaves.left.and.right",
                            iconColor: myAccent,
                            title: "Haptics",
                            subtitle: hapticsEnabled ? "Touch feedback on" : "Touch feedback off",
                            isOn: $hapticsEnabled
                        )

                        settingsToggleCard(
                            icon: "sparkles",
                            iconColor: myAccent,
                            title: "Animated Sky",
                            subtitle: animatedSky ? "Live weather background" : "Static gradient background",
                            isOn: $animatedSky
                        )
                    }

                    // MARK: Advanced — collapsed by default to keep Settings calm
                    collapsibleSection("ADVANCED", icon: "gearshape.2.fill",
                                        isExpanded: $showAdvanced) {
                        settingsToggleCard(
                            icon: "leaf",
                            iconColor: myAccent,
                            title: "Seasonal Icon",
                            subtitle: seasonalIconEnabled ? "App icon changes with the season" : "Always use the default icon",
                            isOn: $seasonalIconEnabled
                        )
                        .onChange(of: seasonalIconEnabled) { enabled in
                            if enabled {
                                SeasonalIconManager.syncIfNeeded()
                            } else {
                                SeasonalIconManager.resetToDefault()
                            }
                        }

                        settingsToggleCard(
                            icon: "apps.iphone.badge.plus",
                            iconColor: myAccent,
                            title: "Live Activity",
                            subtitle: "Dynamic Island & Lock Screen",
                            isOn: $isLiveActivityEnabled
                        )
                        .onChange(of: isLiveActivityEnabled) { enabled in
                            if enabled { weatherService.updateLiveActivity() }
                            else { weatherService.endLiveActivity() }
                        }

                        // Refresh interval chips — inline, no separate section needed
                        VStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.white.opacity(0.4))
                                Text("Refresh interval")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.6))
                                Spacer()
                                Text(refreshOptions.first(where: { $0.minutes == refreshInterval })?.label ?? "")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundColor(myAccent)
                            }
                            HStack(spacing: 6) {
                                ForEach(refreshOptions, id: \.minutes) { option in
                                    let isSelected = option.minutes == refreshInterval
                                    Button(action: {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        refreshInterval = option.minutes
                                        weatherService.scheduleBackgroundRefresh()
                                    }) {
                                        Text(option.label)
                                            .font(.system(size: 13, weight: isSelected ? .bold : .medium, design: .rounded))
                                            .foregroundColor(isSelected ? .white : .white.opacity(0.45))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .fill(isSelected ? myAccent.opacity(0.25) : Color.white.opacity(0.05))
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                            .stroke(isSelected ? myAccent.opacity(0.5) : Color.white.opacity(0.07), lineWidth: 1)
                                                    )
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .animation(.spring(response: 0.25, dampingFraction: 0.8), value: isSelected)
                                }
                            }
                            Text("iOS may adjust background refresh based on usage patterns.")
                                .font(.system(size: 11, design: .rounded))
                                .foregroundColor(.white.opacity(0.22))
                        }
                        .padding(14)
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1))

                        // MARK: Weather Source
                        VStack(spacing: 10) {
                        settingsSectionLabel("WEATHER SOURCE", icon: "antenna.radiowaves.left.and.right")
                            .padding(.horizontal, 4)

                        VStack(spacing: 8) {
                            ForEach(WeatherSource.allCases, id: \.self) { source in
                                let isSelected = source == selectedSource
                                Button(action: {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    weatherSourceRaw = source.rawValue
                                    weatherService.myWeatherSource  = source.rawValue
                                    weatherService.herWeatherSource = source.rawValue
                                    UserDefaults.standard.set(source.rawValue, forKey: "myWeatherSource")
                                    UserDefaults.standard.set(source.rawValue, forKey: "herWeatherSource")
                                    Task { await weatherService.fetchAllData() }
                                }) {
                                    HStack(spacing: 16) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(isSelected
                                                    ? myAccent.opacity(0.2)
                                                    : Color.white.opacity(0.06))
                                                .frame(width: 44, height: 44)
                                            Image(systemName: source.icon)
                                                .font(.system(size: 18, weight: .medium))
                                                .foregroundColor(isSelected ? myAccent : .white.opacity(0.4))
                                        }
                                        .animation(.spring(response: 0.3), value: isSelected)

                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(source.displayName)
                                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                                .foregroundColor(isSelected ? .white : .white.opacity(0.65))
                                            Text(source.description)
                                                .font(.system(size: 12, weight: .regular, design: .rounded))
                                                .foregroundColor(.white.opacity(0.35))
                                        }
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 20))
                                                .foregroundColor(myAccent)
                                                .transition(.scale.combined(with: .opacity))
                                        }
                                    }
                                    .padding(14)
                                    .background(.ultraThinMaterial)
                                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .fill(isSelected ? myAccent.opacity(0.08) : Color.clear))
                                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .stroke(isSelected ? myAccent.opacity(0.4) : Color.white.opacity(0.12), lineWidth: 1))
                                    .shadow(color: isSelected ? myAccent.opacity(0.15) : .clear, radius: 12, y: 4)
                                }
                                .buttonStyle(PressableCard())
                                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: isSelected)
                            }
                        }

                        Text(selectedSource == .weatherKit
                            ? "Most accurate. Moon phase & AQI still use OpenWeather."
                            : selectedSource == .openMeteo
                            ? "Free, no API key. Moon phase & alerts still use OpenWeather."
                            : "All data from OpenWeather 3.0.")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.25))
                            .padding(.horizontal, 4)
                    }

                    // MARK: Cards
                    VStack(spacing: 10) {
                        settingsSectionLabel("CARDS", icon: "rectangle.3.group.fill")
                            .padding(.horizontal, 4)
                        NavigationLink(destination: CardCustomizationView()) {
                            HStack(spacing: 14) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(myAccent.opacity(0.14))
                                        .frame(width: 36, height: 36)
                                    Image(systemName: "rectangle.3.group.fill")
                                        .font(.system(size: 15))
                                        .foregroundColor(myAccent)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Customize Cards")
                                        .font(.system(size: 15, weight: .medium, design: .rounded))
                                        .foregroundColor(.white)
                                    Text("Show, hide, and reorder dashboard cards")
                                        .font(.system(size: 11, design: .rounded))
                                        .foregroundColor(.white.opacity(0.4))
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.2))
                            }
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .background(Color.white.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Color.white.opacity(0.08), lineWidth: 1))
                        }
                        .buttonStyle(PressableCard())
                    }
                    }

                    // MARK: Notifications
                    NotificationSettingsSection(weatherService: weatherService, myAccent: myAccent)

                    // MARK: Premium
                    if premium.isPremium {
                        VStack(spacing: 10) {
                            settingsSectionLabel("PREMIUM", icon: "sparkles")
                                .padding(.horizontal, 4)

                            VStack(spacing: 0) {
                                HStack(spacing: 16) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color(red: 0.65, green: 0.35, blue: 1.0).opacity(0.18))
                                            .frame(width: 44, height: 44)
                                        Image(systemName: "checkmark.seal.fill")
                                            .font(.system(size: 18))
                                            .foregroundStyle(LinearGradient(
                                                colors: [Color(red: 0.65, green: 0.35, blue: 1.0),
                                                         Color(red: 0.40, green: 0.65, blue: 1.0)],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("OurSky Premium")
                                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white)
                                        Text("Active subscription")
                                            .font(.system(size: 12, design: .rounded))
                                            .foregroundColor(Color(red: 0.65, green: 0.35, blue: 1.0).opacity(0.8))
                                    }
                                    Spacer()
                                }
                                .padding(14)

                                Divider().background(Color.white.opacity(0.07)).padding(.horizontal, 14)

                                // Opens Apple's native manage/cancel sheet in-app.
                                // (Apps can't cancel a subscription directly — only Apple can.)
                                Button(action: { showManageSubscriptions = true }) {
                                    appRow(icon: "creditcard.fill", iconColor: Color(red: 0.65, green: 0.35, blue: 1.0),
                                           title: "Manage or Cancel Subscription", chevron: true)
                                }
                                .buttonStyle(PressableCard())
                            }
                            .background(.ultraThinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(Color(red: 0.65, green: 0.35, blue: 1.0).opacity(0.25), lineWidth: 1))
                        }
                    }

                    // MARK: App — privacy policy, rate, version (replaces verbose Privacy + About)
                    VStack(spacing: 10) {
                        settingsSectionLabel("APP", icon: "info.circle")
                            .padding(.horizontal, 4)

                        VStack(spacing: 0) {
                            // Tips & gestures — re-shows the first-launch guide
                            Button(action: {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                interactionGuideSeen = false
                            }) {
                                appRow(icon: "hand.tap.fill", iconColor: myAccent,
                                       title: "Tips & Gestures", chevron: true)
                            }
                            .buttonStyle(PressableCard())

                            Divider().background(Color.white.opacity(0.07)).padding(.horizontal, 14)

                            // Privacy Policy — shown in-app, not opened in Safari
                            Button(action: {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                showPrivacyPolicy = true
                            }) {
                                appRow(icon: "lock.shield.fill", iconColor: myAccent,
                                       title: "Privacy Policy", chevron: true)
                            }
                            .buttonStyle(PressableCard())

                            Divider().background(Color.white.opacity(0.07)).padding(.horizontal, 14)

                            // Rate OurSky
                            Button(action: {
                                if let scene = UIApplication.shared.connectedScenes
                                    .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene {
                                    SKStoreReviewController.requestReview(in: scene)
                                }
                            }) {
                                appRow(icon: "star.fill", iconColor: Color(hex: "FFD966"),
                                       title: "Rate OurSky", chevron: false)
                            }
                            .buttonStyle(PressableCard())

                            Divider().background(Color.white.opacity(0.07)).padding(.horizontal, 14)

                            // Version
                            HStack(spacing: 16) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color.white.opacity(0.06))
                                        .frame(width: 44, height: 44)
                                    Image(systemName: "cloud.sun.fill")
                                        .font(.system(size: 18))
                                        .symbolRenderingMode(.multicolor)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("OurSky")
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                        .foregroundColor(.white)
                                    Text("Version 3.0 build 1")
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundColor(.white.opacity(0.35))
                                }
                                Spacer()
                                if selectedSource == .weatherKit {
                                    HStack(spacing: 4) {
                                        Image(systemName: "apple.logo").font(.system(size: 10))
                                        Text("Apple Weather").font(.system(size: 11, design: .rounded))
                                    }
                                    .foregroundColor(.white.opacity(0.3))
                                }
                            }
                            .padding(14)
                        }
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1))
                    }
                }
                .padding(16)
                .padding(.bottom, 110)
            }
            .navigationTitle("Settings")
            .background(
                LinearGradient(
                    colors: [Color.appBG, Color.appBGDeep],
                    startPoint: .top, endPoint: .bottom
                ).ignoresSafeArea()
            )
            .onAppear {
                myDraft       = storedMyName
                partnerDraft  = storedPartnerName
                myAccent      = Color(hex: myAccentHex)
                partnerAccent = Color(hex: partnerAccentHex)
            }
            .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
            .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
            .onDisappear { commit() }
            .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
            .sheet(isPresented: $showPrivacyPolicy) { PrivacyPolicyView() }
        }
    }

    /// Full-width person card with initials avatar + glow + swatches
    @ViewBuilder
    private func personCard(
        draft: Binding<String>,
        accentHex: Binding<String>,
        label: String,
        placeholder: String,
        icon: String
    ) -> some View {
        let accent = Color(hex: accentHex.wrappedValue)
        let initials = draft.wrappedValue.trimmingCharacters(in: .whitespaces)
            .components(separatedBy: " ")
            .compactMap { $0.first.map { String($0) } }
            .prefix(2)
            .joined()
            .uppercased()

        ZStack(alignment: .topTrailing) {
            // Glow background
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(accent.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(accent.opacity(0.25), lineWidth: 1)
                )
                .shadow(color: accent.opacity(0.20), radius: 16, x: 0, y: 4)

            // Radial glow blob
            Circle()
                .fill(
                    RadialGradient(
                        colors: [accent.opacity(0.22), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 80
                    )
                )
                .frame(width: 160, height: 160)
                .offset(x: -20, y: -30)
                .clipped()
                .allowsHitTesting(false)

            VStack(spacing: 16) {
                HStack(spacing: 16) {
                    // Large avatar with initials
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [accent, accent.opacity(0.6)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 58, height: 58)
                            .shadow(color: accent.opacity(0.5), radius: 10, x: 0, y: 4)
                        if initials.isEmpty {
                            Image(systemName: icon)
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundColor(.white)
                        } else {
                            Text(initials)
                                .font(.system(size: initials.count == 1 ? 24 : 18, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                        }
                    }
                    .animation(.spring(response: 0.3), value: accentHex.wrappedValue)
                    .animation(.spring(response: 0.3), value: draft.wrappedValue)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(label.uppercased())
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundColor(accent.opacity(0.8))
                            .tracking(1)
                        HStack(spacing: 8) {
                            TextField(placeholder, text: draft)
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.words)
                                .onSubmit { commit() }
                            Image(systemName: "pencil")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(accent.opacity(0.5))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(draft.wrappedValue.isEmpty ? Color.white.opacity(0.1) : accent.opacity(0.5), lineWidth: 1.5)
                        )
                        .animation(.easeInOut(duration: 0.2), value: draft.wrappedValue.isEmpty)
                    }
                }

                // Swatches row
                inlineSwatches(selectedHex: accentHex)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(18)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// Toggle row as a standalone card with icon badge
    @ViewBuilder
    private func settingsToggleCard(icon: String, iconColor: Color, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(iconColor)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(iconColor)
        }
        .padding(14)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    /// Glass card wrapper
    @ViewBuilder
    private func glassCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    /// Collapsible section — a tappable header that expands/collapses its content.
    /// Keeps rarely-used settings tucked away so the page feels calm.
    @ViewBuilder
    private func collapsibleSection<Content: View>(
        _ title: String, icon: String, isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 10) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    isExpanded.wrappedValue.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.4))
                    Text(title)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundColor(.white.opacity(0.4))
                        .tracking(1)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.35))
                        .rotationEffect(.degrees(isExpanded.wrappedValue ? 0 : -90))
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded.wrappedValue {
                content()
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var nextVisitRow: some View {
        let name = storedPartnerName == "Them" ? "them" : storedPartnerName
        let days = Visit.daysUntil(visitDay)
        let subtitle: String = {
            guard let days, days >= 0, let d = Visit.date(from: visitDay) else { return "Count down to seeing \(name)" }
            let when = d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
            let label = days == 0 ? "Today" : days == 1 ? "Tomorrow" : "In \(days) days"
            return "\(label) · \(when) · \(visitToPartner ? "you → \(name)" : "\(name) → you")"
        }()
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showVisitEditor = true
        } label: {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(partnerAccent.opacity(0.15))
                        .frame(width: 44, height: 44)
                    Image(systemName: "airplane")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(partnerAccent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Next Visit")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .foregroundColor(.white.opacity(0.4))
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.3))
            }
            .padding(14)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showVisitEditor) {
            VisitEditorSheet(partnerName: name, accent: partnerAccent) {
                weatherService.refreshNotifications()
            }
            .presentationDetents([.large])
        }
    }

    /// Section label inside a glass card
    private func settingsSectionLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(LinearGradient(
                    gradient: Gradient(colors: [
                        Color(red: 0.15, green: 0.55, blue: 0.95),
                        Color(red: 0.90, green: 0.45, blue: 0.75)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            Text(title)
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(LinearGradient(
                    gradient: Gradient(colors: [
                        Color(red: 0.15, green: 0.55, blue: 0.95),
                        Color(red: 0.90, green: 0.45, blue: 0.75)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .tracking(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 12)
    }

    /// Single app-info row (Privacy Policy, Rate, etc.)
    @ViewBuilder
    private func appRow(icon: String, iconColor: Color, title: String, chevron: Bool) -> some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(iconColor)
            }
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
            Spacer()
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.white.opacity(0.25))
            }
        }
        .padding(14)
    }

    /// Inline colored swatch row — shows actual colors, tap to select
    @ViewBuilder
    private func inlineSwatches(selectedHex: Binding<String>) -> some View {
        HStack(spacing: 10) {
            ForEach(swatches, id: \.hex) { swatch in
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                        selectedHex.wrappedValue = swatch.hex
                    }
                }) {
                    Circle()
                        .fill(Color(hex: swatch.hex))
                        .frame(width: 28, height: 28)
                        .overlay(
                            Circle()
                                .stroke(Color.white, lineWidth: selectedHex.wrappedValue.uppercased() == swatch.hex ? 2.5 : 0)
                                .padding(1)
                        )
                        .scaleEffect(selectedHex.wrappedValue.uppercased() == swatch.hex ? 1.15 : 1.0)
                        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: selectedHex.wrappedValue)
                }
                .buttonStyle(.plain)
            }

            ColorPicker("", selection: Binding(
                get: { Color(hex: selectedHex.wrappedValue) },
                set: { selectedHex.wrappedValue = $0.toHex() }
            ), supportsOpacity: false)
            .labelsHidden()
            .frame(width: 28, height: 28)
        }
    }

    private func commit() {
        let a = myDraft.trimmingCharacters(in: .whitespaces)
        let b = partnerDraft.trimmingCharacters(in: .whitespaces)
        if !a.isEmpty { storedMyName = a }
        if !b.isEmpty { storedPartnerName = b }
    }
}



// MARK: - NOTIFICATION SETTINGS SECTION
struct NotificationSettingsSection: View {
    @ObservedObject var weatherService: WeatherService
    let myAccent: Color
    @AppStorage("morningReportEnabled") private var morningReportEnabled = true
    @AppStorage("sameWeatherEnabled")   private var sameWeatherEnabled   = true
    @AppStorage("partnerSkyEnabled")    private var partnerSkyEnabled    = true
    @AppStorage("partnerAlertsEnabled") private var partnerAlertsEnabled = true
    @AppStorage("skyMomentsEnabled")    private var skyMomentsEnabled    = true
    @AppStorage("visitNotifEnabled")    private var visitNotifEnabled    = true
    @AppStorage("morningReportHour")    private var morningReportHour    = 8
    @State private var showTimePicker = false
    @State private var expanded = false

    private let hours = Array(4...11) // 4am to 11am

    var body: some View {
        VStack(spacing: 10) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { expanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.4))
                    Text("NOTIFICATIONS")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundColor(.white.opacity(0.4))
                        .tracking(1)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.35))
                        .rotationEffect(.degrees(expanded ? 0 : -90))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
            // Morning report toggle + time picker
            VStack(spacing: 0) {
                HStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(myAccent.opacity(0.15))
                            .frame(width: 44, height: 44)
                        Image(systemName: "sun.horizon.fill")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(myAccent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Morning Weather Report")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                        Text("Daily forecast for both cities")
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(.white.opacity(0.4))
                    }
                    Spacer()
                    Toggle("", isOn: $morningReportEnabled)
                        .labelsHidden()
                        .tint(myAccent)
                }
                .padding(14)
                .onChange(of: morningReportEnabled) { _ in
                    weatherService.refreshNotifications()
                }

                // Time picker — only shown when enabled
                if morningReportEnabled {
                    Divider()
                        .background(Color.white.opacity(0.08))
                        .padding(.horizontal, 14)

                    HStack(spacing: 16) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.clear)
                                .frame(width: 44, height: 44)
                            Image(systemName: "clock.fill")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white.opacity(0.3))
                        }
                        Text("Send at")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                        Spacer()
                        // Hour selector
                        Menu {
                            ForEach(hours, id: \.self) { h in
                                Button(action: {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    morningReportHour = h
                                    UserDefaults.standard.set(0, forKey: "notificationsLastScheduled")
                                    weatherService.refreshNotifications()
                                }) {
                                    let label = h < 12 ? "\(h):00 AM" : "12:00 PM"
                                    if h == morningReportHour {
                                        Label(label, systemImage: "checkmark")
                                    } else {
                                        Text(label)
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(morningReportHour < 12 ? "\(morningReportHour):00 AM" : "12:00 PM")
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundColor(myAccent)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 11))
                                    .foregroundColor(myAccent.opacity(0.6))
                            }
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(myAccent.opacity(0.12))
                            .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .transition(.opacity)
                }
            }
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1))
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: morningReportEnabled)

            notifToggle(icon: "heart.circle.fill", color: .roseLight,
                        title: "Same Weather", subtitle: "When rain, snow or clear skies hit both cities",
                        isOn: $sameWeatherEnabled)
            notifToggle(icon: "cloud.snow.fill", color: .skyBlue,
                        title: "Partner's Sky", subtitle: "When rain, snow or a storm starts where they are",
                        isOn: $partnerSkyEnabled)
            notifToggle(icon: "exclamationmark.triangle.fill", color: .yellow,
                        title: "Partner Weather Alerts", subtitle: "Official alerts in their city",
                        isOn: $partnerAlertsEnabled)
            notifToggle(icon: "moon.stars.fill", color: .sunGold,
                        title: "Same Sky Moments", subtitle: "Shared moonlight, sunsets and sunrises",
                        isOn: $skyMomentsEnabled)
            notifToggle(icon: "airplane", color: myAccent,
                        title: "Visit Countdown", subtitle: "First forecast look, the night before, the day of",
                        isOn: $visitNotifEnabled)

            Text("Partner's sky, same weather and sky moments stay quiet from 10 PM to 7 AM.")
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .foregroundColor(.white.opacity(0.3))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
            }
        }
    }

    private func notifToggle(icon: String, color: Color, title: String, subtitle: String,
                             isOn: Binding<Bool>) -> some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(color.opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(color)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(color)
                .onChange(of: isOn.wrappedValue) { _ in weatherService.refreshNotifications() }
        }
        .padding(14)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.12), lineWidth: 1))
    }
}

// MARK: - Partner Sync (CloudKit pair code)
struct PairCodeSection: View {
    @ObservedObject private var service = PartnerLocationService.shared
    let myAccent: Color
    let partnerAccent: Color
    var onDisconnect: () -> Void = {}
    var onConnect: () -> Void = {}

    @AppStorage("pauseLocationSharing") private var pauseSharing = false
    @StateObject private var premium   = PremiumManager.shared
    @State private var showPaywall     = false

    private var partnerLabel: String {
        if !service.partnerDisplayName.isEmpty { return service.partnerDisplayName }
        if !service.partnerCityName.isEmpty    { return service.partnerCityName }
        return "Partner"
    }
    @State private var enteredCode  = ""
    @State private var isConnecting = false
    @State private var showCopied   = false

    var body: some View {
        VStack(spacing: 10) {
            // Section header
            HStack(spacing: 6) {
                Image(systemName: "link")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.4))
                Text("PARTNER SYNC")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
                    .tracking(1)
                Spacer()
            }
            .padding(.horizontal, 4)

            VStack(spacing: 12) {
                // My shareable code
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(myAccent.opacity(0.12))
                            .frame(width: 44, height: 44)
                        Image(systemName: "person.fill")
                            .font(.system(size: 18))
                            .foregroundColor(myAccent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your Code")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundColor(.white.opacity(0.35))
                        Text(service.myCode)
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    // Copy button
                    Button {
                        UIPasteboard.general.string = service.myCode
                        showCopied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { showCopied = false }
                    } label: {
                        Text(showCopied ? "Copied!" : "Copy")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundColor(myAccent)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 8).fill(myAccent.opacity(0.12)))
                    }
                    // Share button
                    Button {
                        let text = "Sync with me on OurSky! Enter code: \(service.myCode)"
                        let av = UIActivityViewController(activityItems: [text], applicationActivities: nil)
                        UIApplication.shared.connectedScenes
                            .compactMap { $0 as? UIWindowScene }.first?
                            .windows.first?.rootViewController?.present(av, animated: true)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white.opacity(0.45))
                    }
                }

                Divider().background(Color.white.opacity(0.08))

                if service.isLinked {
                    // ── LINKED STATE ──────────────────────────────────────
                    VStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                                .font(.system(size: 14))
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Connected")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(.green)
                                Text("Synced with \(partnerLabel)")
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundColor(.white.opacity(0.4))
                            }
                            Spacer()
                            Button("Disconnect") {
                                Task {
                                    await service.disconnect()
                                    onDisconnect()
                                }
                            }
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundColor(.red.opacity(0.75))
                        }

                        // Partner last seen
                        if let seen = service.partnerLastSeen {
                            HStack(spacing: 5) {
                                Image(systemName: "location.fill")
                                    .font(.system(size: 9))
                                    .foregroundColor(partnerAccent.opacity(0.6))
                                Text(!service.partnerCityName.isEmpty
                                     ? "\(service.partnerCityName)  ·  \(seen.formatted(.relative(presentation: .named)))"
                                     : "Updated \(seen.formatted(.relative(presentation: .named)))")
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundColor(.white.opacity(0.3))
                                Spacer()
                            }
                        }

                        Divider().background(Color.white.opacity(0.08))

                        // Pause sharing toggle
                        HStack(spacing: 10) {
                            Image(systemName: pauseSharing ? "location.slash.fill" : "location.fill")
                                .font(.system(size: 13))
                                .foregroundColor(pauseSharing ? .white.opacity(0.35) : partnerAccent)
                                .frame(width: 20)
                            Text("Share my location")
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundColor(pauseSharing ? .white.opacity(0.4) : .white)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { !pauseSharing },
                                set: { pauseSharing = !$0 }
                            ))
                            .labelsHidden()
                            .tint(partnerAccent)
                            .scaleEffect(0.85)
                        }
                    }

                } else if service.isPendingLink {
                    // ── PENDING STATE — code entered, waiting for partner ──
                    VStack(spacing: 8) {
                        HStack(spacing: 8) {
                            ProgressView()
                                .tint(.orange)
                                .scaleEffect(0.8)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Waiting for partner...")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(.orange)
                                Text("They'll connect automatically when they open the app.")
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundColor(.white.opacity(0.35))
                            }
                            Spacer()
                            Button("Cancel") {
                                Task {
                                    await service.disconnect()
                                    onDisconnect()
                                }
                            }
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundColor(.red.opacity(0.6))
                        }
                        HStack(spacing: 5) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.25))
                            Text("Only one person needs to enter a code — your partner connects automatically once they open the app.")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundColor(.white.opacity(0.25))
                        }
                    }

                } else if premium.isPremium {
                    // ── ENTRY STATE ───────────────────────────────────────
                    VStack(spacing: 8) {
                        HStack(spacing: 10) {
                            TextField("Enter partner's code", text: $enteredCode)
                                .font(.system(size: 16, weight: .medium, design: .monospaced))
                                .foregroundColor(.white)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.characters)
                                .onChange(of: enteredCode) { enteredCode = String($0.uppercased().prefix(6)) }
                            Button {
                                guard !enteredCode.isEmpty else { return }
                                isConnecting = true
                                Task {
                                    await service.connect(code: enteredCode)
                                    onConnect()
                                    isConnecting = false
                                    enteredCode  = ""
                                }
                            } label: {
                                Group {
                                    if isConnecting {
                                        ProgressView().tint(myAccent)
                                    } else {
                                        Text("Connect")
                                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                                            .foregroundColor(myAccent)
                                    }
                                }
                                .frame(width: 72, height: 32)
                                .background(RoundedRectangle(cornerRadius: 8).fill(myAccent.opacity(0.12)))
                            }
                            .disabled(enteredCode.isEmpty || isConnecting)
                        }
                        HStack(spacing: 5) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.25))
                            Text("Share your 6-digit code above with your partner. Then enter theirs here — only one of you needs to do this.")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundColor(.white.opacity(0.25))
                        }
                    }
                } else {
                    // ── PREMIUM LOCK ──────────────────────────────────────
                    Button(action: { showPaywall = true }) {
                        HStack(spacing: 12) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 14))
                                .foregroundColor(Color(red: 0.65, green: 0.35, blue: 1.0))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Partner Sync requires Premium")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white)
                                Text("Tap to unlock real-time location sharing")
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundColor(.white.opacity(0.4))
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.25))
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        service.isLinked      ? Color.green.opacity(0.35)  :
                        service.isPendingLink ? Color.orange.opacity(0.35) :
                                                Color.white.opacity(0.12),
                        lineWidth: 1
                    )
            )
        }
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

// MARK: - SEARCH
struct SearchView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery:  String
    @Binding var herSearchQuery: String
    @Binding var selectedTab:    Int
    @StateObject private var completer  = LocationSearchCompleter()
    @State private var showSheet        = false
    @State private var pendingCity      = ""
    @State private var fullSearch       = ""
    @State private var pendingPlace:    PlaceResult? = nil
    @FocusState private var focused:    Bool
    @AppStorage("myName")              private var myName            = "Me"
    @AppStorage("partnerName")         private var partnerName       = "Them"
    @AppStorage("myAccentColorHex")    private var myAccentHex       = "7CB98A"
    @AppStorage("partnerAccentHex")    private var partnerAccentHex  = "FF99BF"
    @State private var myAccent: Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")

    var body: some View {
        VStack(spacing: 0) {
            // Title
            Text("Search Cities")
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 14)

            // Current locations summary
            if weatherService.myWeather != nil {
                HStack(spacing: 0) {
                    currentCityPill(
                        label: myName,
                        city: mySearchQuery,
                        temp: weatherService.myWeather?.current.temp,
                        icon: weatherService.myWeather?.current.weather.first?.icon,
                        accent: myAccent
                    )
                    Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1).padding(.vertical, 10)
                    currentCityPill(
                        label: partnerName,
                        city: herSearchQuery,
                        temp: weatherService.herWeather?.current.temp,
                        icon: weatherService.herWeather?.current.weather.first?.icon,
                        accent: partnerAccent
                    )
                }
                .fixedSize(horizontal: false, vertical: true)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(0.12), lineWidth: 1))
                .padding(.horizontal, 16).padding(.bottom, 14)
            }

            // Search bar
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.white.opacity(0.5))
                    .font(.system(size: 15))
                TextField("Search a city…", text: $completer.searchQuery)
                    .foregroundColor(.white)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .focused($focused)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.words)
                if !completer.searchQuery.isEmpty {
                    Button {
                        completer.searchQuery = ""
                        focused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.white.opacity(0.4))
                    }
                }
            }
            .padding(14)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1))
            .padding(.horizontal, 16).padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 0) {
                    if completer.searchQuery.isEmpty {
                        if !weatherService.favoriteLocations.isEmpty {
                            sectionHeader(icon: "star.fill", iconColor: .sunGold, title: "FAVORITES")
                            ForEach(weatherService.favoriteLocations, id: \.self) { city in
                                cityRow(city)
                            }
                        }
                        if !weatherService.recentSearches.isEmpty {
                            HStack {
                                sectionHeader(icon: "clock.arrow.circlepath", iconColor: .white.opacity(0.4), title: "RECENT")
                                Spacer()
                                Button("Clear") { weatherService.clearRecentSearches() }
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundColor(partnerAccent)
                            }
                            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8)
                            ForEach(weatherService.recentSearches, id: \.self) { city in
                                SwipeToDeleteRow(city: city, onTap: {
                                    pendingCity  = city.components(separatedBy: ",").first ?? city
                                    fullSearch   = city
                                    pendingPlace = nil
                                    showSheet    = true
                                }, onDelete: {
                                    withAnimation(.spring(response: 0.3)) {
                                        weatherService.removeRecentSearch(city)
                                    }
                                }, onFavorite: {
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    weatherService.toggleFavorite(city)
                                }, isFavorite: weatherService.favoriteLocations.contains(city))
                            }
                        }
                        // Empty state
                        if weatherService.favoriteLocations.isEmpty && weatherService.recentSearches.isEmpty {
                            VStack(spacing: 16) {
                                Image(systemName: "globe.americas")
                                    .font(.system(size: 44, weight: .thin))
                                    .foregroundColor(.white.opacity(0.15))
                                Text("Search for any city to see its weather\nor set it as your location.")
                                    .font(.system(size: 14, weight: .medium, design: .rounded))
                                    .foregroundColor(.white.opacity(0.3))
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 50)
                        }
                    } else {
                        ForEach(completer.completions) { r in
                            Button {
                                // Retrieve coords from Mapbox then open action sheet
                                Task {
                                    if let resolved = await completer.retrieve(r) {
                                        weatherService.addRecentSearch(resolved.fullName)
                                        pendingCity  = resolved.title
                                        fullSearch   = resolved.fullName
                                        pendingPlace = resolved
                                        showSheet    = true
                                    }
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "mappin.circle.fill")
                                        .font(.system(size: 16))
                                        .foregroundColor(myAccent.opacity(0.7))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(r.title)
                                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white)
                                        if !r.subtitle.isEmpty {
                                            Text(r.subtitle)
                                                .font(.system(size: 12))
                                                .foregroundColor(.white.opacity(0.45))
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.white.opacity(0.2))
                                }
                                .padding(.horizontal, 20).padding(.vertical, 12)
                            }
                            .buttonStyle(.plain)
                            if r.id != completer.completions.last?.id {
                                Divider().background(Color.white.opacity(0.06)).padding(.horizontal, 20)
                            }
                        }
                    }
                }
            }
        }
        .background(
            ZStack {
                LinearGradient(
                    colors: [
                        getSkyColor(for: weatherService.myWeather?.current.weather.first?.icon ?? "01d", isTop: true),
                        getSkyColor(for: weatherService.myWeather?.current.weather.first?.icon ?? "01d", isTop: false),
                        Color.appBG
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                if weatherService.myWeather?.current.weather.first?.icon.hasSuffix("n") == true {
                    StarfieldView()
                }
            }
            .ignoresSafeArea()
        )

        .onAppear {
            myAccent      = Color(hex: myAccentHex)
            partnerAccent = Color(hex: partnerAccentHex)
        }
        .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
        // Dismiss keyboard when tapping outside the search field
        .onTapGesture { focused = false }
        // Also dismiss when scrolling
        .scrollDismissesKeyboard(.immediately)
        .sheet(isPresented: $showSheet, onDismiss: {
            completer.searchQuery = ""
            pendingPlace = nil
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }) {
            CityActionSheet(city: pendingCity, full: fullSearch,
                            place: pendingPlace,
                            myQ: $mySearchQuery, herQ: $herSearchQuery,
                            tab: $selectedTab, shown: $showSheet,
                            service: weatherService) {
                // Now handled by onDismiss, but we keep this for the explicit success path
                completer.searchQuery = ""
                pendingPlace = nil
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
            .presentationDetents([.height(340)]).presentationDragIndicator(.hidden)
        }
    }

    /// Mini weather pill showing current city + temp
    @ViewBuilder
    private func currentCityPill(label: String, city: String, temp: Double?, icon: String?, accent: Color) -> some View {
        HStack(spacing: 10) {
            if let icon = icon {
                Image(systemName: getWeatherIcon(for: icon))
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 22))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(accent.opacity(0.8))
                    .tracking(0.5)
                Text(city.isEmpty ? "Not set" : city)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if let temp = temp {
                Text("\(Int(temp))°")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder func cityRow(_ city: String) -> some View {
        HStack {
            Button {
                pendingCity = city.components(separatedBy: ",").first ?? city
                fullSearch = city
                pendingPlace = nil   // recents use MKLocalSearch fallback
                showSheet = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: weatherService.favoriteLocations.contains(city) ? "mappin.circle.fill" : "mappin")
                        .font(.system(size: 14))
                        .foregroundColor(weatherService.favoriteLocations.contains(city) ? .sunGold : .white.opacity(0.4))
                    Text(city)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(2)
                }
            }
            Spacer()
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                weatherService.toggleFavorite(city)
            } label: {
                Image(systemName: weatherService.favoriteLocations.contains(city) ? "star.fill" : "star")
                    .foregroundColor(weatherService.favoriteLocations.contains(city) ? .sunGold : .white.opacity(0.3))
                    .font(.system(size: 14))
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.08), lineWidth: 0.5))
        .padding(.horizontal, 16).padding(.vertical, 2)
    }

    private func sectionHeader(icon: String, iconColor: Color, title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundColor(iconColor).font(.system(size: 10))
            Text(title).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.5))
        }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 8)
    }
}

// MARK: - CITY ACTION SHEET
struct CityActionSheet: View {
    let city: String; let full: String
    var place: PlaceResult? = nil
    @Binding var myQ:String; @Binding var herQ:String
    @Binding var tab:Int; @Binding var shown:Bool
    @ObservedObject var service:WeatherService
    let onSet:()->Void
    @AppStorage("myName")           private var myName           = "Me"
    @AppStorage("partnerName")      private var partnerName      = "Them"
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var myAccent: Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")

    var body: some View {
        let svc = service
        ZStack {
            // Base — mid-dark indigo so colours pop against it
            Color(red: 0.08, green: 0.08, blue: 0.18).ignoresSafeArea()

            // Aurora blobs — two large soft circles in accent colours
            Circle()
                .fill(myAccent.opacity(0.55))
                .frame(width: 320, height: 320)
                .blur(radius: 90)
                .offset(x: -80, y: -120)
                .ignoresSafeArea()

            Circle()
                .fill(partnerAccent.opacity(0.50))
                .frame(width: 280, height: 280)
                .blur(radius: 80)
                .offset(x: 100, y: 60)
                .ignoresSafeArea()

            // Frosted glass layer over the blobs
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // Handle
                Capsule()
                    .fill(Color.white.opacity(0.15))
                    .frame(width: 32, height: 4)
                    .padding(.top, 12)
                    .padding(.bottom, 28)

                // City name + subtitle
                VStack(spacing: 6) {
                    Text(city)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Text("Set as location for")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.35))
                }
                .padding(.bottom, 32)

                // Two assignment rows
                VStack(spacing: 10) {
                    assignRow(
                        name: myName,
                        subtitle: "Your location",
                        icon: "location.fill",
                        accent: myAccent
                    ) {
                        shown = false
                        let safePlace = place
                        let safeFull  = full
                        // Start fetch immediately so it doesn't race with any in-flight startup fetch
                        Task {
                            if let p = safePlace {
                                await service.updateCityDirect(cityName: p.title, lat: p.lat, lon: p.lon, isMe: true)
                            } else {
                                await service.updateCity(cityName: safeFull, isMe: true)
                            }
                        }
                        // Delay only the UI state changes to let the sheet dismiss animation finish
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            myQ = city; onSet(); tab = 0
                        }
                    }

                    assignRow(
                        name: partnerName,
                        subtitle: "Their location",
                        icon: "heart.fill",
                        accent: partnerAccent
                    ) {
                        shown = false
                        let safePlace = place
                        let safeFull  = full
                        Task {
                            if let p = safePlace {
                                await service.updateCityDirect(cityName: p.title, lat: p.lat, lon: p.lon, isMe: false)
                            } else {
                                await service.updateCity(cityName: safeFull, isMe: false)
                            }
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            herQ = city; onSet(); tab = 0
                        }
                    }
                }
                .padding(.horizontal, 20)

                // Favourite button — slim, below the rows
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    svc.toggleFavorite(full)
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: svc.favoriteLocations.contains(full) ? "star.fill" : "star")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(svc.favoriteLocations.contains(full) ? .sunGold : .white.opacity(0.35))
                        Text(svc.favoriteLocations.contains(full) ? "Saved to favourites" : "Save to favourites")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundColor(svc.favoriteLocations.contains(full) ? .sunGold : .white.opacity(0.35))
                    }
                    .padding(.vertical, 18)
                }
                .buttonStyle(.plain)

                Spacer()
            }
        }
        .onAppear {
            myAccent      = Color(hex: myAccentHex)
            partnerAccent = Color(hex: partnerAccentHex)
        }
        .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
    }

    @ViewBuilder
    private func assignRow(name: String, subtitle: String, icon: String, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            action()
        }) {
            HStack(spacing: 16) {
                // Icon badge
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.15))
                        .frame(width: 44, height: 44)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(accent)
                }

                // Labels
                VStack(alignment: .leading, spacing: 3) {
                    Text(name)
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .foregroundColor(.white.opacity(0.4))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(accent.opacity(0.5))
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [accent.opacity(0.4), accent.opacity(0.1)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ), lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - SWIPE TO DELETE ROW
struct SwipeToDeleteRow: View {
    let city:       String
    let onTap:      () -> Void
    let onDelete:   () -> Void
    let onFavorite: () -> Void
    let isFavorite: Bool

    @State private var offset: CGFloat = 0
    @GestureState private var dragOffset: CGFloat = 0

    private let deleteWidth: CGFloat = 72

    var body: some View {
        ZStack(alignment: .trailing) {
            // Delete button revealed underneath
            Button(action: {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(.spring(response: 0.3)) { offset = 0 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { onDelete() }
            }) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.red.opacity(0.85))
                    Image(systemName: "trash.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                }
                .frame(width: deleteWidth)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
            // Only visible when swiped
            .opacity(offset < -10 ? 1 : 0)

            // Row content
            HStack {
                Button(action: {
                    if offset != 0 {
                        withAnimation(.spring(response: 0.3)) { offset = 0 }
                    } else {
                        onTap()
                    }
                }) {
                    HStack(spacing: 10) {
                        Image(systemName: isFavorite ? "mappin.circle.fill" : "mappin")
                            .font(.system(size: 14))
                            .foregroundColor(isFavorite ? .sunGold : .white.opacity(0.4))
                        Text(city)
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundColor(.white)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                Spacer()
                Button(action: onFavorite) {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .foregroundColor(isFavorite ? .sunGold : .white.opacity(0.3))
                        .font(.system(size: 14))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 16).padding(.vertical, 2)
            .offset(x: offset + dragOffset)
            // simultaneousGesture lets the ScrollView still scroll vertically
            .simultaneousGesture(
                DragGesture(minimumDistance: 15, coordinateSpace: .local)
                    .updating($dragOffset) { value, state, _ in
                        // Only activate for clearly horizontal drags
                        let isHorizontal = abs(value.translation.width) > abs(value.translation.height) * 1.5
                        guard isHorizontal else { return }
                        let drag = value.translation.width + offset
                        state = min(0, max(-deleteWidth, drag)) - offset
                    }
                    .onEnded { value in
                        let isHorizontal = abs(value.translation.width) > abs(value.translation.height) * 1.5
                        guard isHorizontal else { return }
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            let projected = offset + value.translation.width
                            if projected < -deleteWidth / 2 {
                                offset = -deleteWidth
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } else {
                                offset = 0
                            }
                        }
                    }
            )
        }
        .clipped()
    }
}

// MARK: - LOCATION COMPLETER
// MARK: - PLACE RESULT
struct PlaceResult: Identifiable {
    let id:       String   // Mapbox suggestion_id — needed for /retrieve call
    let title:    String   // city name
    let subtitle: String   // "State, Country" or "Country"
    var lat:      Double   // 0 until retrieved
    var lon:      Double   // 0 until retrieved
    var fullName: String { subtitle.isEmpty ? title : "\(title), \(subtitle)" }
}

// MARK: - LOCATION SEARCH (Mapbox Search API)
class LocationSearchCompleter: ObservableObject {
    @Published var searchQuery = "" {
        didSet {
            debounceTimer?.invalidate()
            if searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                completions.removeAll()
                sessionToken = UUID().uuidString
                return
            }
            debounceTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
                guard let self else { return }
                Task { await self.suggest(self.searchQuery) }
            }
        }
    }
    @Published var completions: [PlaceResult] = []
    private var debounceTimer: Timer?
    private var currentTask: Task<Void, Never>?
    private var sessionToken = UUID().uuidString
    private let accessToken = "pk.eyJ1IjoiYW5rdXJkZXNoIiwiYSI6ImNtbmF0bnlpaDBpeTQzd3EybW16cTR5bmMifQ.jGi8GArVWjSgGfZZPP23zw"

    @MainActor
    private func suggest(_ query: String) async {
        currentTask?.cancel()
        currentTask = Task {
            guard !Task.isCancelled else { return }
            let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
            let urlStr = "https://api.mapbox.com/search/searchbox/v1/suggest"
                + "?q=\(encoded)"
                + "&types=city,place,region,neighborhood,address,street"
                + "&language=en"
                + "&limit=8"
                + "&session_token=\(self.sessionToken)"
                + "&access_token=\(self.accessToken)"
            guard let url = URL(string: urlStr) else { return }
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            do {
                guard !Task.isCancelled else { return }
                let (data, _) = try await URLSession.shared.data(for: request)
                guard !Task.isCancelled else { return }
                let response = try JSONDecoder().decode(MapboxSuggestResponse.self, from: data)
                let results: [PlaceResult] = response.suggestions.compactMap { s in
                    guard !s.name.isEmpty else { return nil }
                    let subtitle = s.place_formatted ?? s.full_address ?? ""
                    let cleanSub = subtitle.hasPrefix(s.name + ",")
                        ? String(subtitle.dropFirst(s.name.count + 2)).trimmingCharacters(in: .whitespaces)
                        : subtitle
                    return PlaceResult(id: s.mapbox_id, title: s.name,
                                       subtitle: cleanSub, lat: 0, lon: 0)
                }
                var seen = Set<String>()
                self.completions = results.filter { seen.insert("\($0.title)|\($0.subtitle)").inserted }
            } catch {}
        }
    }

    @MainActor
    func retrieve(_ result: PlaceResult) async -> PlaceResult? {
        let urlStr = "https://api.mapbox.com/search/searchbox/v1/retrieve/\(result.id)"
            + "?session_token=\(sessionToken)"
            + "&access_token=\(accessToken)"
        guard let url = URL(string: urlStr) else { return nil }
        do {
            var retrieveRequest = URLRequest(url: url)
            retrieveRequest.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, _) = try await URLSession.shared.data(for: retrieveRequest)
            let response  = try JSONDecoder().decode(MapboxRetrieveResponse.self, from: data)
            guard let feature = response.features.first,
                  feature.geometry.coordinates.count >= 2 else { return nil }
            sessionToken = UUID().uuidString
            return PlaceResult(id: result.id, title: result.title, subtitle: result.subtitle,
                               lat: feature.geometry.coordinates[1],
                               lon: feature.geometry.coordinates[0])
        } catch { return nil }
    }
}

private struct MapboxSuggestResponse: Decodable {
    let suggestions: [MapboxSuggestion]
}
private struct MapboxSuggestion: Decodable {
    let mapbox_id:       String
    let name:            String
    let place_formatted: String?
    let full_address:    String?
}
private struct MapboxRetrieveResponse: Decodable {
    let features: [MapboxFeature]
}
private struct MapboxFeature: Decodable {
    let geometry: MapboxGeometry
}
private struct MapboxGeometry: Decodable {
    let coordinates: [Double]
}

// MARK: - WEATHER SCENE VIEW (SpriteKit bridge — replaces ParticleLayer)
struct WeatherSceneView: UIViewRepresentable {
    let myIcon:  String
    let herIcon: String

    private var dominantIcon: String {
        let priority = ["11","09","10","13","50","04","03","02","01"]
        for code in priority {
            if myIcon.contains(code) || herIcon.contains(code) {
                let isNight = myIcon.hasSuffix("n") && herIcon.hasSuffix("n")
                return code + (isNight ? "n" : "d")
            }
        }
        return myIcon
    }

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.backgroundColor          = .clear
        view.allowsTransparency       = true
        view.preferredFramesPerSecond = 30
        view.ignoresSiblingOrder      = true
        view.isUserInteractionEnabled = false
        let scene = WeatherScene(weatherType: dominantIcon)
        scene.size = UIScreen.main.bounds.size
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ view: SKView, context: Context) {
        guard let scene = view.scene as? WeatherScene else { return }
        let newCode = dominantIcon
        if scene.weatherType != newCode { scene.weatherType = newCode }
    }
}

struct StarfieldView: View {
    // Pre-generate fixed positions so they don't re-randomize on re-render
    private struct Star { let x,y,size,duration,delay,opacity: Double }
    private let stars: [Star] = (0..<25).map { _ in
        Star(x:.random(in:0...1), y:.random(in:0...1),
             size:.random(in:1...2.5), duration:.random(in:1.5...3),
             delay:.random(in:0...2), opacity:.random(in:0.3...1))
    }
    @State private var on = false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(stars.indices, id:\.self) { i in
                    let s = stars[i]
                    Circle().fill(Color.white).frame(width:s.size,height:s.size)
                        .position(x:geo.size.width*s.x, y:geo.size.height*s.y)
                        .opacity(on ? s.opacity : s.opacity*0.3)
                        .animation(.easeInOut(duration:s.duration).repeatForever(autoreverses:true).delay(s.delay), value:on)
                }
            }
        }.onAppear { on=true }
    }
}

struct SnowView: View {
    private struct Flake { let x,size,dur,delay: Double }
    private let flakes:[Flake] = (0..<18).map { _ in
        Flake(x:.random(in:0...1), size:.random(in:2...5),
              dur:.random(in:4...9), delay:.random(in:0...5))
    }
    @State private var fall=false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(flakes.indices, id:\.self) { i in
                    let f=flakes[i]
                    Circle().fill(Color.white.opacity(0.75)).frame(width:f.size,height:f.size)
                        .position(x:geo.size.width*f.x, y:fall ? geo.size.height+30 : -20)
                        .animation(.linear(duration:f.dur).repeatForever(autoreverses:false).delay(f.delay), value:fall)
                }
            }
        }.onAppear { fall=true }
    }
}

struct RainView: View {
    private struct Drop { let x,h,dur,delay: Double }
    private let drops:[Drop] = (0..<30).map { _ in
        Drop(x:.random(in:0...1), h:.random(in:15...35),
             dur:.random(in:0.5...1.1), delay:.random(in:0...1))
    }
    @State private var fall=false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(drops.indices, id:\.self) { i in
                    let d=drops[i]
                    Capsule().fill(Color.white.opacity(0.25)).frame(width:1.2,height:d.h)
                        .position(x:geo.size.width*d.x, y:fall ? geo.size.height+60 : -40)
                        .rotationEffect(.degrees(8))
                        .animation(.linear(duration:d.dur).repeatForever(autoreverses:false).delay(d.delay), value:fall)
                }
            }
        }.onAppear { fall=true }
    }
}

// MARK: - ONBOARDING
// MARK: - ONBOARDING
// MARK: - ONBOARDING  (7 steps)
struct OnboardingView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery:  String
    @Binding var herSearchQuery: String
    let onDone: () -> Void

    @AppStorage("myName")           private var myName           = "Me"
    @AppStorage("partnerName")      private var partnerName      = "Them"
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"

    @State private var step      = 0
    @State private var direction = 1

    // Onboarding step 4 is the pair-code screen; skip it while partner-location
    // sharing is hidden (the screen's code stays, it's just never navigated to).
    private var visibleSteps: [Int] {
        FeatureFlags.partnerLocationSharing ? [0, 1, 2, 3, 4, 5, 6] : [0, 1, 2, 3, 5, 6]
    }
    private func advance() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        var next = step + 1
        if next == 4 && !FeatureFlags.partnerLocationSharing { next = 5 }
        withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) { direction = 1; step = next }
    }
    private func back() {
        guard step > 0 else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        var prev = step - 1
        if prev == 4 && !FeatureFlags.partnerLocationSharing { prev = 3 }
        withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) { direction = -1; step = prev }
    }

    var body: some View {
        ZStack {
            OBBackground(step: step, myHex: myAccentHex, herHex: partnerAccentHex)

            ZStack {
                switch step {
                case 0:
                    OBWelcomeScreen(myHex: myAccentHex, herHex: partnerAccentHex, onNext: advance)
                        .obSlide(direction).id("s0")
                case 1:
                    OBFeatureCarousel(myHex: myAccentHex, herHex: partnerAccentHex, onBack: back, onNext: advance)
                        .obSlide(direction).id("s1")
                case 2:
                    OBYourStep(myAccentHex: $myAccentHex, partnerAccentHex: $partnerAccentHex,
                               weatherService: weatherService, searchQuery: $mySearchQuery,
                               onBack: back, onNext: { name in myName = name; advance() })
                        .obSlide(direction).id("s2")
                case 3:
                    OBTheirStep(myAccentHex: $myAccentHex, partnerAccentHex: $partnerAccentHex,
                                weatherService: weatherService, searchQuery: $herSearchQuery,
                                onBack: back, onNext: { name in partnerName = name; advance() })
                        .obSlide(direction).id("s3")
                case 4:
                    OBPairCodeStep(myHex: myAccentHex, herHex: partnerAccentHex, onBack: back, onNext: advance)
                        .obSlide(direction).id("s4")
                case 5:
                    OBPermissionsStep(myHex: myAccentHex, herHex: partnerAccentHex, onBack: back, onNext: advance)
                        .obSlide(direction).id("s5")
                default:
                    OBReadyScreen(myName: myName, partnerName: partnerName,
                                  myHex: myAccentHex, herHex: partnerAccentHex,
                                  onDone: { withAnimation(.easeOut(duration: 0.6)) { onDone() } })
                        .obSlide(direction).id("s6")
                }
            }

            // Progress capsules
            VStack {
                Spacer()
                HStack(spacing: 5) {
                    let activeIndex = visibleSteps.firstIndex(of: step) ?? 0
                    ForEach(visibleSteps.indices, id: \.self) { i in
                        Capsule()
                            .fill(i <= activeIndex ? Color.white : Color.white.opacity(0.18))
                            .frame(width: i == activeIndex ? 24 : 5, height: 5)
                            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: step)
                    }
                }
                .padding(.bottom, 50)
            }
        }
        .ignoresSafeArea(.keyboard)
        .preferredColorScheme(.dark)
    }
}

private extension View {
    func obSlide(_ dir: Int) -> some View {
        transition(.asymmetric(
            insertion: .move(edge: dir > 0 ? .trailing : .leading).combined(with: .opacity),
            removal:   .move(edge: dir > 0 ? .leading  : .trailing).combined(with: .opacity)
        ))
    }
}

// MARK: - ONBOARDING BACKGROUND
struct OBBackground: View {
    let step: Int
    let myHex: String
    let herHex: String
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            // Vibrant sky gradient instead of dark navy
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.15, green: 0.55, blue: 0.95),  // Bright sky blue
                    Color(red: 0.90, green: 0.45, blue: 0.75)   // Sunset pink
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ).ignoresSafeArea()

            TimelineView(.animation(minimumInterval: 1/30, paused: scenePhase != .active)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    guard scenePhase == .active else { return }
                    let x1 = size.width  * (0.25 + 0.10 * sin(t * 0.22))
                    let y1 = size.height * (0.20 + 0.08 * cos(t * 0.18))
                    ctx.fill(Path(ellipseIn: CGRect(x: x1-200, y: y1-160, width: 400, height: 320)),
                             with: .radialGradient(
                                Gradient(colors: [Color(hex: myHex).opacity(0.32), .clear]),
                                center: .init(x: x1, y: y1), startRadius: 0, endRadius: 220))
                    let x2 = size.width  * (0.72 + 0.08 * cos(t * 0.25))
                    let y2 = size.height * (0.68 + 0.07 * sin(t * 0.28))
                    ctx.fill(Path(ellipseIn: CGRect(x: x2-180, y: y2-180, width: 360, height: 360)),
                             with: .radialGradient(
                                Gradient(colors: [Color(hex: herHex).opacity(0.26), .clear]),
                                center: .init(x: x2, y: y2), startRadius: 0, endRadius: 210))
                    let x3 = size.width  * (0.50 + 0.05 * sin(t * 0.15 + 1))
                    let y3 = size.height * (0.45 + 0.04 * cos(t * 0.20 + 2))
                    ctx.fill(Path(ellipseIn: CGRect(x: x3-110, y: y3-110, width: 220, height: 220)),
                             with: .radialGradient(
                                Gradient(colors: [Color(hex: myHex).opacity(0.10), Color(hex: herHex).opacity(0.07), .clear]),
                                center: .init(x: x3, y: y3), startRadius: 0, endRadius: 130))
                }
            }
            .ignoresSafeArea()

            Canvas { ctx, size in
                let stars: [(CGFloat,CGFloat,CGFloat,Double)] = [
                    (0.07,0.05,1.3,0.8),(0.91,0.08,1.0,0.5),(0.19,0.17,1.6,0.9),
                    (0.74,0.13,1.2,0.6),(0.43,0.03,1.4,0.85),(0.62,0.21,0.9,0.4),
                    (0.87,0.34,1.1,0.7),(0.11,0.41,1.5,0.5),(0.54,0.07,1.7,0.95),
                    (0.33,0.27,1.0,0.6),(0.79,0.47,1.3,0.8),(0.04,0.57,1.2,0.4),
                    (0.93,0.61,0.9,0.7),(0.47,0.71,1.4,0.55),(0.23,0.81,1.1,0.9),
                    (0.69,0.77,1.6,0.65),(0.37,0.89,1.0,0.8),(0.84,0.87,1.3,0.45),
                    (0.15,0.93,0.8,0.6),(0.58,0.95,1.1,0.75),(0.28,0.52,0.9,0.5),
                ]
                for (fx,fy,r,op) in stars {
                    ctx.fill(Path(ellipseIn: CGRect(x:fx*size.width-r, y:fy*size.height-r, width:r*2, height:r*2)),
                             with: .color(.white.opacity(op)))
                }
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - STEP 0: WELCOME
struct OBWelcomeScreen: View {
    let myHex: String
    let herHex: String
    let onNext: () -> Void

    @State private var appeared  = false
    @State private var float     = false
    @State private var pulse1    = false
    @State private var pulse2    = false

    private var myColor:  Color { Color(hex: myHex) }
    private var herColor: Color { Color(hex: herHex) }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            // Globe illustration
            ZStack {
                Circle().stroke(Color.white.opacity(0.05), lineWidth: 1).frame(width: 230, height: 230)
                Circle().stroke(Color.white.opacity(0.03), lineWidth: 1).frame(width: 165, height: 165)
                ForEach([0.28, 0.52, 0.76], id: \.self) { f in
                    Ellipse().stroke(Color.white.opacity(0.04), lineWidth: 0.7)
                        .frame(width: 230, height: 230 * f)
                }
                ForEach([0, 55, 110], id: \.self) { deg in
                    Ellipse().stroke(Color.white.opacity(0.04), lineWidth: 0.7)
                        .frame(width: 46, height: 230).rotationEffect(.degrees(Double(deg)))
                }

                // Glowing arc
                GeometryReader { geo in
                    let c = CGPoint(x: geo.size.width/2, y: geo.size.height/2)
                    Path { p in
                        p.move(to: CGPoint(x: c.x - 58, y: c.y - 36))
                        p.addCurve(to: CGPoint(x: c.x + 54, y: c.y + 38),
                                   control1: CGPoint(x: c.x - 12, y: c.y - 72),
                                   control2: CGPoint(x: c.x + 12, y: c.y + 74))
                    }
                    .stroke(LinearGradient(colors: [myColor.opacity(0.8), herColor.opacity(0.8)],
                                           startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: 1.8, dash: [5, 3]))
                    .opacity(appeared ? 1 : 0)
                    .animation(.easeIn(duration: 1.2).delay(0.8), value: appeared)
                }

                // My dot
                ZStack {
                    Circle().fill(myColor.opacity(0.22)).frame(width: 36, height: 36)
                        .scaleEffect(pulse1 ? 1.8 : 1).opacity(pulse1 ? 0 : 0.6)
                    Circle().fill(myColor).frame(width: 13, height: 13)
                        .shadow(color: myColor.opacity(0.9), radius: 9)
                }
                .offset(x: -58, y: -36)

                // Partner dot
                ZStack {
                    Circle().fill(herColor.opacity(0.22)).frame(width: 36, height: 36)
                        .scaleEffect(pulse2 ? 1.8 : 1).opacity(pulse2 ? 0 : 0.6)
                    Circle().fill(herColor).frame(width: 13, height: 13)
                        .shadow(color: herColor.opacity(0.9), radius: 9)
                }
                .offset(x: 54, y: 38)

                // Floating weather icons
                Image(systemName: "cloud.sun.fill")
                    .font(.system(size: 30)).symbolRenderingMode(.multicolor)
                    .offset(x: 82, y: -72).offset(y: float ? -7 : 7)
                    .opacity(appeared ? 0.75 : 0)
                    .animation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true), value: float)
                    .animation(.easeIn(duration: 0.8).delay(1.0), value: appeared)

                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 24)).symbolRenderingMode(.multicolor)
                    .offset(x: -86, y: 70).offset(y: float ? 6 : -6)
                    .opacity(appeared ? 0.65 : 0)
                    .animation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true).delay(0.5), value: float)
                    .animation(.easeIn(duration: 0.8).delay(1.2), value: appeared)
            }
            .frame(width: 230, height: 230)
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared ? 1 : 0.80)
            .animation(.spring(response: 0.80, dampingFraction: 0.72).delay(0.1), value: appeared)

            Spacer().frame(height: 60)

            VStack(spacing: 18) {
                Text("OurSky")
                    .font(.system(size: 54, weight: .heavy, design: .rounded))
                    .foregroundStyle(LinearGradient(
                        colors: [.white, Color.white.opacity(0.80)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 22)
                    .animation(.spring(response: 0.65, dampingFraction: 0.78).delay(0.35), value: appeared)

                Text("Two cities.\nOne heart.\nOne sky.")
                    .font(.system(size: 20, weight: .light, design: .rounded))
                    .foregroundColor(.white.opacity(0.48))
                    .multilineTextAlignment(.center).lineSpacing(8)
                    .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 14)
                    .animation(.spring(response: 0.65, dampingFraction: 0.8).delay(0.52), value: appeared)
            }

            Spacer().frame(height: 76)

            Button(action: onNext) {
                HStack(spacing: 12) {
                    Text("Get Started")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white.opacity(0.95))
                .frame(maxWidth: .infinity).frame(height: 58)
                .background(
                    LinearGradient(colors: [myColor.opacity(0.85), herColor.opacity(0.75)],
                                   startPoint: .leading, endPoint: .trailing)
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: myColor.opacity(0.45), radius: 26, y: 8)
            }
            .padding(.horizontal, 32)
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 24)
            .animation(.spring(response: 0.65, dampingFraction: 0.8).delay(0.70), value: appeared)

            Spacer()
        }
        .onAppear {
            appeared = true; float = true
            withAnimation(.easeOut(duration: 1.5).repeatForever(autoreverses: false).delay(1.0)) { pulse1 = true }
            withAnimation(.easeOut(duration: 1.5).repeatForever(autoreverses: false).delay(1.7)) { pulse2 = true }
        }
    }
}

// MARK: - STEP 1: FEATURE CAROUSEL
struct OBFeatureData {
    let icon: String
    let bg: [Color]
    let title: String
    let subtitle: String
}

struct OBFeatureCarousel: View {
    let myHex: String
    let herHex: String
    let onBack: () -> Void
    let onNext: () -> Void

    @State private var page     = 0
    @State private var appeared = false

    private var myColor: Color { Color(hex: myHex) }
    private var herColor: Color { Color(hex: herHex) }

    private var features: [OBFeatureData] {[
        .init(icon: "cloud.sun.fill",
              bg: [myColor.opacity(0.35), herColor.opacity(0.25)],
              title: "Both skies, one screen",
              subtitle: "Real-time weather side-by-side so you always know what each other is feeling."),
        .init(icon: "moon.stars.fill",
              bg: [Color(hex: "C9A0FF").opacity(0.35), Color(hex: "FFD966").opacity(0.25)],
              title: "Moon phases & AI vibes",
              subtitle: "Lunar cycles synced across cities, plus AI-written weather messages that capture the mood."),
        .init(icon: "airplane",
              bg: [myColor.opacity(0.3), herColor.opacity(0.3)],
              title: "Transit when it matters",
              subtitle: "A live progress bar appears when one of you is traveling to the other."),
    ]}

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white.opacity(0.45))
                        .padding(10)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                Spacer()
            }
            .padding(.top, 20).padding(.horizontal, 24)

            Spacer().frame(height: 24)

            VStack(spacing: 6) {
                Text("What's inside")
                    .font(.system(size: 30, weight: .bold, design: .rounded)).foregroundColor(.white)
                Text("Three things you'll love.")
                    .font(.system(size: 15, weight: .light, design: .rounded)).foregroundColor(.white.opacity(0.4))
            }
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 10)
            .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.1), value: appeared)
            .padding(.horizontal, 28)

            Spacer().frame(height: 28)

            TabView(selection: $page) {
                ForEach(Array(features.enumerated()), id: \.offset) { i, f in
                    OBFeatureCard(data: f).padding(.horizontal, 24).tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 310)
            .opacity(appeared ? 1 : 0)
            .animation(.easeIn(duration: 0.4).delay(0.2), value: appeared)

            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(i == page ? myColor : Color.white.opacity(0.2))
                        .frame(width: 7, height: 7)
                        .animation(.spring(response: 0.35), value: page)
                }
            }
            .padding(.top, 18)

            Spacer()

            Button(action: onNext) {
                HStack(spacing: 10) {
                    Text(page == 2 ? "Let's set up" : "Next")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white.opacity(0.95))
                .frame(maxWidth: .infinity).frame(height: 58)
                .background(LinearGradient(colors: [myColor, herColor], startPoint: .leading, endPoint: .trailing))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: myColor.opacity(0.38), radius: 22, y: 7)
            }
            .padding(.horizontal, 28).padding(.bottom, 100)
            .opacity(appeared ? 1 : 0).animation(.easeIn(duration: 0.4).delay(0.35), value: appeared)
        }
        .onAppear { appeared = true }
    }
}

struct OBFeatureCard: View {
    let data: OBFeatureData
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 26) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [data.bg[0], data.bg[1], .clear],
                                         center: .center, startRadius: 0, endRadius: 72))
                    .frame(width: 144, height: 144)
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 96, height: 96)
                    .overlay(Circle().stroke(data.bg[0].opacity(0.5), lineWidth: 1.5))
                Image(systemName: data.icon)
                    .font(.system(size: 44)).symbolRenderingMode(.multicolor)
                    .scaleEffect(appeared ? 1 : 0.65)
                    .animation(.spring(response: 0.5, dampingFraction: 0.68).delay(0.1), value: appeared)
            }
            .frame(height: 144)

            VStack(spacing: 10) {
                Text(data.title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.white).multilineTextAlignment(.center)
                Text(data.subtitle)
                    .font(.system(size: 14, weight: .light, design: .rounded))
                    .foregroundColor(.white.opacity(0.45)).multilineTextAlignment(.center)
                    .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(28).frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(Color.white.opacity(0.09), lineWidth: 1))
        .shadow(color: .black.opacity(0.28), radius: 24, y: 10)
        .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 18)
        .animation(.spring(response: 0.58, dampingFraction: 0.78), value: appeared)
        .onAppear { appeared = true }.onDisappear { appeared = false }
    }
}

// MARK: - STEP 2 & 3: PROFILE STEPS
struct OBYourStep: View {
    @Binding var myAccentHex: String
    @Binding var partnerAccentHex: String
    @ObservedObject var weatherService: WeatherService
    @Binding var searchQuery: String
    let onBack: () -> Void
    let onNext: (String) -> Void
    var body: some View {
        OBInfoStep(isMe: true, myAccentHex: $myAccentHex, partnerAccentHex: $partnerAccentHex,
                   weatherService: weatherService, searchQuery: $searchQuery, onBack: onBack, onNext: onNext)
    }
}

struct OBTheirStep: View {
    @Binding var myAccentHex: String
    @Binding var partnerAccentHex: String
    @ObservedObject var weatherService: WeatherService
    @Binding var searchQuery: String
    let onBack: () -> Void
    let onNext: (String) -> Void
    var body: some View {
        OBInfoStep(isMe: false, myAccentHex: $myAccentHex, partnerAccentHex: $partnerAccentHex,
                   weatherService: weatherService, searchQuery: $searchQuery, onBack: onBack, onNext: onNext)
    }
}

struct OBInfoStep: View {
    let isMe: Bool
    @Binding var myAccentHex: String
    @Binding var partnerAccentHex: String
    @ObservedObject var weatherService: WeatherService
    @Binding var searchQuery: String
    let onBack: () -> Void
    let onNext: (String) -> Void

    @State private var nameDraft        = ""
    @State private var cityDraft        = ""
    @State private var selectedFullCity = ""
    @State private var selectedPlace:   PlaceResult? = nil
    @State private var isLoading        = false
    @State private var appeared         = false
    @State private var avatarBreath     = false
    @State private var validationHint   = ""

    private var accentHex: String { isMe ? myAccentHex : partnerAccentHex }
    private var accent:    Color  { Color(hex: accentHex) }
    private let swatches = [
        ("7CB98A","Sage"),("5E8C6A","Moss"),("E9C46A","Gold"),
        ("FF99BF","Rose"),("E07A5F","Terra"),("73C7FF","Sky"),
    ]
    private var initials: String {
        nameDraft.trimmingCharacters(in: .whitespaces)
            .components(separatedBy: " ").compactMap { $0.first.map(String.init) }
            .prefix(2).joined().uppercased()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                // Nav
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white.opacity(0.45))
                            .padding(10)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    Spacer()
                }
                .padding(.top, 20).padding(.horizontal, 24)

                Spacer().frame(height: 32)

                // Avatar
                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [accent.opacity(avatarBreath ? 0.42 : 0.24), .clear],
                            center: .center, startRadius: 0, endRadius: 80))
                        .frame(width: 160, height: 160)
                        .animation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true), value: avatarBreath)
                    Circle()
                        .stroke(LinearGradient(
                            colors: [accent.opacity(0.65), accent.opacity(0.10)],
                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
                        .frame(width: 100, height: 100)
                    Circle()
                        .fill(LinearGradient(colors: [accent, accent.opacity(0.55)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 88, height: 88)
                        .shadow(color: accent.opacity(0.55), radius: 20, y: 7)
                    if initials.isEmpty {
                        Image(systemName: isMe ? "person.fill" : "heart.fill")
                            .font(.system(size: 30, weight: .semibold)).foregroundColor(.white)
                    } else {
                        Text(initials)
                            .font(.system(size: initials.count > 1 ? 28 : 36, weight: .black, design: .rounded))
                            .foregroundColor(.white)
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: initials)
                .opacity(appeared ? 1 : 0).scaleEffect(appeared ? 1 : 0.72)
                .animation(.spring(response: 0.62, dampingFraction: 0.72).delay(0.1), value: appeared)

                Spacer().frame(height: 20)

                VStack(spacing: 6) {
                    Text(isMe ? "Your side of the sky" : "Their side of the sky")
                        .font(.system(size: 28, weight: .bold, design: .rounded)).foregroundColor(.white)
                    Text(isMe ? "Tell us who you are and where you live."
                              : "Add your person — name, city, and colour.")
                        .font(.system(size: 14, weight: .light, design: .rounded))
                        .foregroundColor(.white.opacity(0.4)).multilineTextAlignment(.center)
                }
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 10)
                .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.2), value: appeared)
                .padding(.horizontal, 28)

                Spacer().frame(height: 30)

                VStack(spacing: 14) {
                    // Name field
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().fill(accent.opacity(0.15)).frame(width: 38, height: 38)
                            Image(systemName: isMe ? "person" : "heart")
                                .font(.system(size: 16, weight: .medium)).foregroundColor(accent)
                        }
                        TextField(isMe ? "Your first name" : "Their first name", text: $nameDraft)
                            .font(.system(size: 17, weight: .medium, design: .rounded)).foregroundColor(.white)
                            .autocorrectionDisabled().textInputAutocapitalization(.words)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 15)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(nameDraft.isEmpty ? Color.white.opacity(0.08) : accent.opacity(0.6), lineWidth: 1.5))
                    .animation(.easeInOut(duration: 0.22), value: nameDraft.isEmpty)

                    OnboardingCitySearch(accent: accent,
                                         placeholder: isMe ? "Search your city…" : "Search their city…",
                                         cityDraft: $cityDraft,
                                         selectedFullCity: $selectedFullCity, selectedPlace: $selectedPlace)

                    // Color picker card
                    VStack(spacing: 12) {
                        HStack {
                            Text("COLOUR")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundColor(.white.opacity(0.28)).tracking(1.5)
                            Spacer()
                        }
                        HStack(spacing: 14) {
                            ForEach(swatches, id: \.0) { hex, _ in
                                Button(action: {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
                                        if isMe { myAccentHex = hex } else { partnerAccentHex = hex }
                                    }
                                }) {
                                    ZStack {
                                        Circle().fill(Color(hex: hex)).frame(width: 36, height: 36)
                                            .shadow(color: Color(hex: hex).opacity(accentHex.uppercased() == hex ? 0.7 : 0), radius: 12)
                                        if accentHex.uppercased() == hex {
                                            Circle().stroke(Color.white, lineWidth: 2.5).frame(width: 36, height: 36)
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 11, weight: .heavy)).foregroundColor(.white)
                                        }
                                    }
                                    .scaleEffect(accentHex.uppercased() == hex ? 1.2 : 1.0)
                                    .animation(.spring(response: 0.28, dampingFraction: 0.65), value: accentHex)
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                            ColorPicker("", selection: Binding(
                                get: { Color(hex: accentHex) },
                                set: { c in if isMe { myAccentHex = c.toHex() } else { partnerAccentHex = c.toHex() } }
                            ), supportsOpacity: false).labelsHidden().frame(width: 36, height: 36)
                        }
                    }
                    .padding(18).background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.07), lineWidth: 1))

                    Spacer().frame(height: 6)

                    // Continue
                    Button(action: {
                        let trimmedName = nameDraft.trimmingCharacters(in: .whitespaces)
                        if trimmedName.isEmpty {
                            UINotificationFeedbackGenerator().notificationOccurred(.error)
                            withAnimation { validationHint = isMe ? "Add your first name to continue."
                                                                  : "Add their first name to continue." }
                            return
                        }
                        if cityDraft.isEmpty {
                            UINotificationFeedbackGenerator().notificationOccurred(.error)
                            withAnimation { validationHint = "Pick a city from the suggestions list." }
                            return
                        }
                        withAnimation { validationHint = "" }
                        isLoading = true
                        let name = nameDraft.trimmingCharacters(in: .whitespaces)
                        let full = selectedFullCity.isEmpty ? cityDraft : selectedFullCity
                        searchQuery = cityDraft
                        Task {
                            if let p = selectedPlace {
                                await weatherService.updateCityDirect(cityName: p.title, lat: p.lat, lon: p.lon,
                                                                       isMe: isMe, suppressPicker: true)
                            } else {
                                await weatherService.updateCity(cityName: full, isMe: isMe, suppressPicker: true)
                            }
                            await MainActor.run { isLoading = false; onNext(name) }
                        }
                    }) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(LinearGradient(colors: [accent, accent.opacity(0.72)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                                .shadow(color: accent.opacity(0.48), radius: 20, y: 7)
                            if isLoading { ProgressView().tint(.white) }
                            else {
                                HStack(spacing: 10) {
                                    Text(isMe ? "Continue" : "Almost there")
                                        .font(.system(size: 17, weight: .bold, design: .rounded))
                                    Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                                }
                                .foregroundColor(.white.opacity(0.95))
                            }
                        }
                        .frame(maxWidth: .infinity).frame(height: 58)
                    }
                    .disabled(isLoading)

                    if !validationHint.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 12))
                            Text(validationHint)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                        }
                        .foregroundColor(Color(hex: "FF8066"))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.horizontal, 28)
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 22)
                .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.3), value: appeared)

                Spacer().frame(height: 110)
            }
        }
        .onAppear { appeared = true; avatarBreath = true }
        .scrollDismissesKeyboard(.immediately)
    }
}

// MARK: - STEP 4: PAIR CODE
struct OBPairCodeStep: View {
    let myHex: String
    let herHex: String
    let onBack: () -> Void
    let onNext: () -> Void

    @ObservedObject private var pls = PartnerLocationService.shared
    @StateObject private var premium  = PremiumManager.shared
    @State private var enteredCode    = ""
    @State private var isConnecting   = false
    @State private var showCopied     = false
    @State private var appeared       = false
    @State private var showPaywall    = false

    private var myColor: Color { Color(hex: myHex) }
    private var herColor: Color { Color(hex: herHex) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white.opacity(0.45))
                            .padding(10).background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    Spacer()
                    if pls.isLinked {
                        Label("Linked", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(.green).padding(.trailing, 24)
                    }
                }
                .padding(.top, 20).padding(.horizontal, 24)

                Spacer().frame(height: 30)

                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [myColor.opacity(0.38), .clear],
                                             center: .center, startRadius: 0, endRadius: 60))
                        .frame(width: 120, height: 120)
                    Circle().fill(.ultraThinMaterial).frame(width: 82, height: 82)
                        .overlay(Circle().stroke(
                            LinearGradient(colors: [myColor.opacity(0.6), herColor.opacity(0.3)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
                    Image(systemName: pls.isLinked ? "link.circle.fill" : "link")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(LinearGradient(colors: [myColor, herColor],
                                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                }
                .opacity(appeared ? 1 : 0).scaleEffect(appeared ? 1 : 0.72)
                .animation(.spring(response: 0.62, dampingFraction: 0.72).delay(0.1), value: appeared)
                .animation(.spring(response: 0.35), value: pls.isLinked)

                Spacer().frame(height: 18)

                VStack(spacing: 6) {
                    Text("Connect with\nyour partner")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.white).multilineTextAlignment(.center)
                    Text("Share your code so your locations sync in real time.")
                        .font(.system(size: 14, weight: .light, design: .rounded))
                        .foregroundColor(.white.opacity(0.4)).multilineTextAlignment(.center)
                }
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 10)
                .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.2), value: appeared)
                .padding(.horizontal, 28)

                Spacer().frame(height: 26)

                VStack(spacing: 14) {
                    // Code display card
                    VStack(spacing: 16) {
                        Text("YOUR CODE")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundColor(myColor.opacity(0.7)).tracking(2.5)

                        Text(pls.myCode)
                            .font(.system(size: 44, weight: .heavy, design: .monospaced))
                            .foregroundStyle(LinearGradient(colors: [.white, myColor.opacity(0.85)],
                                                            startPoint: .topLeading, endPoint: .bottomTrailing))
                            .shadow(color: myColor.opacity(0.5), radius: 14).tracking(8)

                        HStack(spacing: 12) {
                            Button(action: {
                                UIPasteboard.general.string = pls.myCode
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                showCopied = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { showCopied = false }
                            }) {
                                Label(showCopied ? "Copied!" : "Copy",
                                      systemImage: showCopied ? "checkmark" : "doc.on.doc")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(myColor)
                                    .padding(.horizontal, 16).padding(.vertical, 9)
                                    .background(myColor.opacity(0.12))
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(myColor.opacity(0.3), lineWidth: 1))
                            }
                            .buttonStyle(.plain)

                            Button(action: {
                                let av = UIActivityViewController(
                                    activityItems: ["Join me on OurSky! Code: \(pls.myCode)"],
                                    applicationActivities: nil)
                                UIApplication.shared.connectedScenes
                                    .compactMap { $0 as? UIWindowScene }.first?
                                    .windows.first?.rootViewController?.present(av, animated: true)
                            }) {
                                Label("Share", systemImage: "square.and.arrow.up")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.65))
                                    .padding(.horizontal, 16).padding(.vertical, 9)
                                    .background(Color.white.opacity(0.08))
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity).padding(24)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(LinearGradient(
                            colors: [myColor.opacity(0.55), herColor.opacity(0.2)],
                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
                    .shadow(color: myColor.opacity(0.22), radius: 22, y: 8)

                    HStack(spacing: 10) {
                        Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
                        Text("Have their code?")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.28)).fixedSize()
                        Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
                    }

                    HStack(spacing: 12) {
                        TextField("Enter their code", text: $enteredCode)
                            .font(.system(size: 18, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white).autocorrectionDisabled()
                            .textInputAutocapitalization(.characters)
                            .onChange(of: enteredCode) { enteredCode = String($0.uppercased().prefix(6)) }
                            .padding(.horizontal, 18).padding(.vertical, 15)
                            .background(.ultraThinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(enteredCode.isEmpty ? Color.white.opacity(0.07) : myColor.opacity(0.55), lineWidth: 1.5))
                            .animation(.easeInOut(duration: 0.2), value: enteredCode.isEmpty)

                        Button(action: {
                            guard !enteredCode.isEmpty else { return }
                            if premium.isPremium {
                                isConnecting = true
                                Task {
                                    await pls.connect(code: enteredCode)
                                    await MainActor.run { isConnecting = false; enteredCode = "" }
                                }
                            } else {
                                showPaywall = true
                            }
                        }) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(enteredCode.isEmpty
                                          ? AnyShapeStyle(Color.white.opacity(0.05))
                                          : AnyShapeStyle(LinearGradient(colors: [myColor, herColor],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing)))
                                if isConnecting { ProgressView().tint(.white) }
                                else {
                                    Text("Link")
                                        .font(.system(size: 15, weight: .bold, design: .rounded))
                                        .foregroundColor(enteredCode.isEmpty ? .white.opacity(0.22) : .white)
                                }
                            }
                            .frame(width: 72, height: 52)
                            .shadow(color: enteredCode.isEmpty ? .clear : myColor.opacity(0.4), radius: 12, y: 4)
                        }
                        .disabled(enteredCode.isEmpty || isConnecting)
                        .animation(.easeInOut(duration: 0.2), value: enteredCode.isEmpty)
                    }
                }
                .padding(.horizontal, 28)
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 22)
                .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.3), value: appeared)

                Spacer().frame(height: 16)

                Text("You can connect later in Settings → Partner Sync.")
                    .font(.system(size: 12, design: .rounded)).foregroundColor(.white.opacity(0.22))
                    .multilineTextAlignment(.center).padding(.horizontal, 28)
                    .opacity(appeared ? 1 : 0)
                    .animation(.easeIn(duration: 0.4).delay(0.45), value: appeared)

                Spacer().frame(height: 20)

                Button(action: onNext) {
                    HStack(spacing: 10) {
                        Text(pls.isLinked ? "Linked — Continue" : "Continue")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                        Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                    }
                    .foregroundColor(pls.isLinked ? .black : .white.opacity(0.8))
                    .frame(maxWidth: .infinity).frame(height: 58)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(pls.isLinked
                                  ? LinearGradient(colors: [myColor, Color(hex: "66F2CC")],
                                                   startPoint: .leading, endPoint: .trailing)
                                  : LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.07)],
                                                   startPoint: .leading, endPoint: .trailing))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(pls.isLinked ? 0 : 0.11), lineWidth: 1))
                    .shadow(color: pls.isLinked ? myColor.opacity(0.45) : .clear, radius: 20, y: 6)
                }
                .animation(.spring(response: 0.38), value: pls.isLinked)
                .padding(.horizontal, 28)
                .opacity(appeared ? 1 : 0).animation(.easeIn(duration: 0.4).delay(0.5), value: appeared)

                Spacer().frame(height: 100)
            }
        }
        .onAppear { appeared = true }
        .scrollDismissesKeyboard(.immediately)
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

// MARK: - STEP 5: PERMISSIONS
struct OBPermissionsStep: View {
    let myHex: String
    let herHex: String
    let onBack: () -> Void
    let onNext: () -> Void

    @State private var appeared        = false
    @State private var locGranted      = false
    @State private var locChecked      = false
    @State private var notifGranted    = false
    @State private var notifChecked    = false
    // Must be persistent — a throwaway CLLocationManager() is deallocated before the dialog fires
    @State private var locationManager = CLLocationManager()

    private var myColor:  Color { Color(hex: myHex) }
    private var herColor: Color { Color(hex: herHex) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white.opacity(0.45))
                        .padding(10).background(Circle().fill(Color.white.opacity(0.08)))
                }
                Spacer()
            }
            .padding(.top, 20).padding(.horizontal, 24)

            Spacer().frame(height: 30)

            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [myColor.opacity(0.35), .clear],
                                         center: .center, startRadius: 0, endRadius: 60))
                    .frame(width: 120, height: 120)
                Circle().fill(.ultraThinMaterial).frame(width: 82, height: 82)
                    .overlay(Circle().stroke(
                        LinearGradient(colors: [myColor.opacity(0.5), herColor.opacity(0.3)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(LinearGradient(colors: [myColor, herColor],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .opacity(appeared ? 1 : 0).scaleEffect(appeared ? 1 : 0.72)
            .animation(.spring(response: 0.62, dampingFraction: 0.72).delay(0.1), value: appeared)

            Spacer().frame(height: 18)

            VStack(spacing: 6) {
                Text("A couple of\npermissions")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.white).multilineTextAlignment(.center)
                Text("OurSky keeps your data private and on-device.")
                    .font(.system(size: 14, weight: .light, design: .rounded))
                    .foregroundColor(.white.opacity(0.4)).multilineTextAlignment(.center)
            }
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 10)
            .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.2), value: appeared)
            .padding(.horizontal, 28)

            Spacer().frame(height: 28)

            VStack(spacing: 12) {
                obPermCard(icon: "location.fill", color: myColor,
                           title: "Location",
                           subtitle: "Shows your local weather automatically. Stays on device.",
                           granted: locGranted, checked: locChecked) {
                    locationManager.requestWhenInUseAuthorization()
                    Task {
                        // Poll until status leaves .notDetermined (user responded to dialog), max ~10s
                        for _ in 0..<20 {
                            try? await Task.sleep(nanoseconds: 500_000_000)
                            let s = locationManager.authorizationStatus
                            guard s == .notDetermined else {
                                await MainActor.run {
                                    locGranted = s == .authorizedWhenInUse || s == .authorizedAlways
                                    locChecked = true
                                }
                                return
                            }
                        }
                        await MainActor.run { locChecked = true }
                    }
                }
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 14)
                .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.3), value: appeared)

                obPermCard(icon: "bell.fill", color: herColor,
                           title: "Notifications",
                           subtitle: "Morning forecast and alerts when you share the same sky.",
                           granted: notifGranted, checked: notifChecked) {
                    Task {
                        let ok = try? await UNUserNotificationCenter.current()
                            .requestAuthorization(options: [.alert, .sound, .badge])
                        await MainActor.run {
                            notifGranted = ok ?? false
                            notifChecked = true
                        }
                    }
                }
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 20)
                .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.4), value: appeared)
            }
            .padding(.horizontal, 28)

            Spacer()

            Button(action: onNext) {
                HStack(spacing: 10) {
                    Text("Continue")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white.opacity(0.85))
                .frame(maxWidth: .infinity).frame(height: 58)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.11), lineWidth: 1))
            }
            .padding(.horizontal, 28).padding(.bottom, 100)
            .opacity(appeared ? 1 : 0).animation(.easeIn(duration: 0.4).delay(0.5), value: appeared)
        }
        .onAppear {
            appeared = true
            let s = locationManager.authorizationStatus
            locGranted = s == .authorizedWhenInUse || s == .authorizedAlways
            locChecked = s != .notDetermined
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                DispatchQueue.main.async {
                    notifGranted = settings.authorizationStatus == .authorized
                    notifChecked = settings.authorizationStatus != .notDetermined
                }
            }
        }
    }

    @ViewBuilder
    private func obPermCard(icon: String, color: Color, title: String, subtitle: String,
                            granted: Bool, checked: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(granted ? color.opacity(0.18) : Color.white.opacity(0.07))
                    .frame(width: 52, height: 52)
                Image(systemName: granted ? "checkmark" : icon)
                    .font(.system(size: granted ? 18 : 20, weight: granted ? .bold : .medium))
                    .foregroundColor(granted ? color : (checked ? .white.opacity(0.3) : color))
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: granted)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 12, weight: .light, design: .rounded))
                    .foregroundColor(.white.opacity(0.4)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if granted {
                Text("Granted")
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundColor(color)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(color.opacity(0.12)).clipShape(Capsule())
            } else if !checked {
                Button(action: action) {
                    Text("Allow")
                        .font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(.black)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(color).clipShape(Capsule())
                        .shadow(color: color.opacity(0.45), radius: 10, y: 3)
                }
                .buttonStyle(.plain)
            } else {
                Text("Skipped")
                    .font(.system(size: 12, design: .rounded)).foregroundColor(.white.opacity(0.22))
            }
        }
        .padding(18).background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(granted ? color.opacity(0.4) : Color.white.opacity(0.07), lineWidth: 1))
        .animation(.spring(response: 0.35), value: granted)
    }
}

// MARK: - STEP 6: READY
struct OBReadyScreen: View {
    let myName:      String
    let partnerName: String
    let myHex:       String
    let herHex:      String
    let onDone:      () -> Void

    @State private var appeared  = false
    @State private var cardFloat = false
    @State private var heartbeat = false

    private var myColor:  Color { Color(hex: myHex) }
    private var herColor: Color { Color(hex: herHex) }

    private func initials(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces)
            .components(separatedBy: " ").compactMap { $0.first.map(String.init) }
            .prefix(2).joined().uppercased()
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            // Mini dual-card preview
            ZStack {
                // Glow bloom
                Ellipse()
                    .fill(RadialGradient(
                        colors: [myColor.opacity(0.28), herColor.opacity(0.18), .clear],
                        center: .center, startRadius: 0, endRadius: 150))
                    .frame(width: 340, height: 200).blur(radius: 22)
                    .offset(y: cardFloat ? -10 : 5)

                HStack(spacing: 0) {
                    // My side
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(LinearGradient(colors: [myColor, myColor.opacity(0.55)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 28, height: 28)
                                Text(initials(myName).isEmpty ? "?" : initials(myName))
                                    .font(.system(size: initials(myName).count > 1 ? 10 : 12,
                                                  weight: .black, design: .rounded)).foregroundColor(.white)
                            }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(myName.uppercased())
                                    .font(.system(size: 8, weight: .heavy, design: .rounded))
                                    .foregroundColor(myColor).tracking(0.5)
                                Text("NOW").font(.system(size: 7, design: .rounded)).foregroundColor(.white.opacity(0.35))
                            }
                        }
                        Image(systemName: "sun.max.fill").font(.system(size: 36)).symbolRenderingMode(.multicolor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("24°").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundColor(.white)
                            Text("Sunny").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.5))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)

                    VStack(spacing: 4) {
                        Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1, height: 36)
                        Image(systemName: "airplane").font(.system(size: 11)).foregroundColor(.white.opacity(0.28))
                        Text("8,432 km").font(.system(size: 8, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.22))
                        Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1, height: 36)
                    }

                    // Partner side
                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(spacing: 8) {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(partnerName.uppercased())
                                    .font(.system(size: 8, weight: .heavy, design: .rounded))
                                    .foregroundColor(herColor).tracking(0.5)
                                Text("NOW").font(.system(size: 7, design: .rounded)).foregroundColor(.white.opacity(0.35))
                            }
                            ZStack {
                                Circle()
                                    .fill(LinearGradient(colors: [herColor, herColor.opacity(0.55)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 28, height: 28)
                                Text(initials(partnerName).isEmpty ? "?" : initials(partnerName))
                                    .font(.system(size: initials(partnerName).count > 1 ? 10 : 12,
                                                  weight: .black, design: .rounded)).foregroundColor(.white)
                            }
                        }
                        Image(systemName: "cloud.rain.fill").font(.system(size: 36)).symbolRenderingMode(.multicolor)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("17°").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundColor(.white)
                            Text("Rainy").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.5))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(16)
                }
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(LinearGradient(
                            colors: [myColor.opacity(0.35), Color.white.opacity(0.07), herColor.opacity(0.35)],
                            startPoint: .leading, endPoint: .trailing), lineWidth: 1.5))
                .shadow(color: .black.opacity(0.45), radius: 36, y: 14)
                .offset(y: cardFloat ? -7 : 5)
                .animation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true), value: cardFloat)
            }
            .padding(.horizontal, 22)
            .opacity(appeared ? 1 : 0).scaleEffect(appeared ? 1 : 0.86)
            .animation(.spring(response: 0.72, dampingFraction: 0.75).delay(0.1), value: appeared)

            Spacer().frame(height: 48)

            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Text(myName)
                        .font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundColor(myColor)
                    Image(systemName: "heart.fill").font(.system(size: 18))
                        .foregroundColor(.white.opacity(0.8))
                        .scaleEffect(heartbeat ? 1.22 : 1.0)
                        .animation(.easeInOut(duration: 0.72).repeatForever(autoreverses: true), value: heartbeat)
                    Text(partnerName)
                        .font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundColor(herColor)
                }
                Text("You're sharing the sky.")
                    .font(.system(size: 17, weight: .light, design: .rounded)).foregroundColor(.white.opacity(0.42))
            }
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 14)
            .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.35), value: appeared)

            Spacer().frame(height: 56)

            Button(action: onDone) {
                HStack(spacing: 12) {
                    Text("Open OurSky")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Image(systemName: "cloud.sun.fill").font(.system(size: 16)).symbolRenderingMode(.multicolor)
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity).frame(height: 58)
                .background(LinearGradient(colors: [myColor, herColor], startPoint: .leading, endPoint: .trailing))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: myColor.opacity(0.5), radius: 26, y: 9)
            }
            .padding(.horizontal, 32)
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 22)
            .animation(.spring(response: 0.62, dampingFraction: 0.8).delay(0.52), value: appeared)

            Spacer()
        }
        .onAppear { appeared = true; cardFloat = true; heartbeat = true }
    }
}

// MARK: - ONBOARDING CITY SEARCH (isolated to prevent parent re-render freeze)
struct OnboardingCitySearch: View {
    let accent: Color
    var placeholder: String = "Search your city…"
    @Binding var cityDraft: String
    @Binding var selectedFullCity: String
    @Binding var selectedPlace: PlaceResult?
    @StateObject private var completer = LocationSearchCompleter()
    @State private var isConfirmed = false

    private var fieldEmpty: Bool { completer.searchQuery.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            // Search field — styled to match the name field exactly
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill((isConfirmed ? Color.green : accent).opacity(0.15))
                        .frame(width: 38, height: 38)
                    Image(systemName: isConfirmed ? "checkmark" : "mappin")
                        .font(.system(size: 16, weight: isConfirmed ? .bold : .medium))
                        .foregroundColor(isConfirmed ? .green : accent)
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isConfirmed)

                TextField(placeholder, text: $completer.searchQuery)
                    .foregroundColor(.white)
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.words)
                    .onChange(of: completer.searchQuery) { _ in
                        if !isConfirmed {
                            cityDraft = ""
                            selectedFullCity = ""
                            selectedPlace = nil
                        }
                    }
                if !fieldEmpty {
                    Button {
                        completer.searchQuery = ""
                        completer.completions = []
                        cityDraft = ""
                        selectedFullCity = ""
                        selectedPlace = nil
                        isConfirmed = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17))
                            .foregroundColor(.white.opacity(0.4))
                    }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 15)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isConfirmed ? Color.green.opacity(0.6)
                                    : (fieldEmpty ? Color.white.opacity(0.08) : accent.opacity(0.6)),
                        lineWidth: 1.5))
            .animation(.easeInOut(duration: 0.22), value: fieldEmpty)

            // Dropdown
            if !completer.completions.isEmpty && !isConfirmed {
                VStack(spacing: 0) {
                    ForEach(completer.completions.prefix(4)) { result in
                        Button(action: {
                            // Retrieve exact coords from Mapbox then confirm
                            Task {
                                if let resolved = await completer.retrieve(result) {
                                    await MainActor.run {
                                        cityDraft        = resolved.title
                                        selectedFullCity = resolved.fullName
                                        selectedPlace    = resolved
                                        isConfirmed      = true
                                        completer.searchQuery = resolved.title
                                        completer.completions = []
                                    }
                                }
                            }
                        }) {
                            HStack(spacing: 10) {
                                Image(systemName: "mappin.circle.fill")
                                    .foregroundColor(accent.opacity(0.7))
                                    .font(.system(size: 14))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(result.title)
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .foregroundColor(.white)
                                    if !result.subtitle.isEmpty {
                                        Text(result.subtitle)
                                            .font(.system(size: 11))
                                            .foregroundColor(.white.opacity(0.45))
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        if result.id != completer.completions.prefix(4).last?.id {
                            Divider().background(Color.white.opacity(0.08)).padding(.horizontal, 16)
                        }
                    }
                }
                .background(Color(red: 0.1, green: 0.11, blue: 0.2))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(accent.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
                .padding(.top, 8)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: completer.completions.count)
        .animation(.easeInOut(duration: 0.2), value: isConfirmed)
        .onAppear { completer.searchQuery = ""; isConfirmed = false; selectedPlace = nil }
    }
}

// MARK: - MOON PHASE CARD
struct MoonPhaseCard: View {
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
                    .foregroundColor(.white.opacity(0.75))
            }
            Spacer()
            Text(city)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.3))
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
        return "\(myName) sees a \(phaseName(myPhase).lowercased()) while \(partnerName) has a \(phaseName(herPhase).lowercased()). Different skies, same love."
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
                        .foregroundColor(.white.opacity(0.5))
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
                        .foregroundColor(.white.opacity(0.35))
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
                        Image(systemName: "heart.fill")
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
                        .foregroundColor(.white.opacity(0.35))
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
                                .foregroundColor(.white.opacity(0.8))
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
                                .foregroundColor(.white.opacity(0.8))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)

                        // Chevron
                        Image(systemName: showDetails ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(.white.opacity(0.3))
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
                                .foregroundColor(.white.opacity(0.3))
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
                        .foregroundColor(.white.opacity(0.35))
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
                .foregroundColor(.white.opacity(0.65))
                .lineSpacing(3)
                .multilineTextAlignment(.leading)
        }
        .padding(20)
        .background(.ultraThinMaterial)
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


// MARK: - FACETIME CONTACT PICKER
// Presents the system CNContactPickerViewController — nothing is stored.
// The user picks a contact, we extract a FaceTime-compatible identifier
// (phone or email), open facetime:<identifier>, and dismiss immediately.
// No contact data ever touches UserDefaults, logs, or any server.
struct FaceTimeContactPicker: UIViewControllerRepresentable {

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        // Only show contacts that have a phone number or email — FaceTime requires one
        picker.predicateForEnablingContact = NSPredicate(
            format: "phoneNumbers.@count > 0 OR emailAddresses.@count > 0"
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: CNContactPickerViewController, context: Context) {}

    class Coordinator: NSObject, CNContactPickerDelegate {
        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {}

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            // Prefer phone number for FaceTime video; fall back to email
            let identifier: String? = {
                if let phone = contact.phoneNumbers.first?.value.stringValue {
                    // Strip non-numeric except leading + so facetime: scheme works
                    let digits = phone.components(separatedBy: CharacterSet.decimalDigits.union(CharacterSet(charactersIn: "+")).inverted).joined()
                    return digits.isEmpty ? nil : digits
                }
                if let email = contact.emailAddresses.first?.value as String? {
                    return email
                }
                return nil
            }()

            guard let id = identifier,
                  let url = URL(string: "facetime:\(id)") else { return }

            // Open FaceTime video call — no data retained after this point
            DispatchQueue.main.async {
                UIApplication.shared.open(url)
            }
        }
    }
}

// MARK: - SHARE SHEET
// Custom activity item source — prevents iOS from adding white border/preview chrome
class ShareImageSource: NSObject, UIActivityItemSource {
    let image: UIImage
    let title: String

    init(image: UIImage, title: String) {
        self.image = image
        self.title = title
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        return image
    }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                 itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        return image
    }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                 subjectForActivityType activityType: UIActivity.ActivityType?) -> String {
        return title
    }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        metadata.iconProvider = NSItemProvider(object: image)
        metadata.imageProvider = NSItemProvider(object: image)
        return metadata
    }
}

struct IdentifiableImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct ShareSheet: UIViewControllerRepresentable {
    let image: IdentifiableImage
    let title: String

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let source = ShareImageSource(image: image.image, title: title)
        let vc = UIActivityViewController(activityItems: [source], applicationActivities: nil)
        vc.excludedActivityTypes = [.assignToContact, .addToReadingList]
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - SHARE CARD VIEW
struct ShareCardView: View {
    let myWeather:   OneCallResponse
    let herWeather:  OneCallResponse
    let myName:      String
    let partnerName: String
    let myCity:      String
    let herCity:     String
    let useImperial: Bool

    private func fmtTemp(_ t: Double) -> String {
        useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t.rounded()))°"
    }
    private func fmtFeels(_ t: Double) -> String {
        useImperial ? "Feels \(Int(t * 9/5 + 32))°" : "Feels \(Int(t.rounded()))°"
    }
    private func fmtWind(_ s: Double) -> String {
        useImperial ? "\(Int(s * 0.621371)) mph" : "\(Int(s)) km/h"
    }

    private var myIcon:    String { myWeather.current.weather.first?.icon  ?? "01d" }
    private var herIcon:   String { herWeather.current.weather.first?.icon ?? "01d" }

    private var isNight:   Bool { myIcon.hasSuffix("n") }
    private var isRain:    Bool { myIcon.contains("10") || myIcon.contains("09") }
    private var isThunder: Bool { myIcon.contains("11") }
    private var isSnow:    Bool { myIcon.contains("13") }
    private var isFog:     Bool { myIcon.contains("50") }
    private var isCloudy:  Bool { myIcon.contains("02") || myIcon.contains("03") || myIcon.contains("04") }
    private var isClear:   Bool { myIcon.contains("01") }

    private var bgGradient: [Color] {
        if isThunder { return [Color(red:0.03,green:0.02,blue:0.15), Color(red:0.07,green:0.04,blue:0.22), Color(red:0.04,green:0.02,blue:0.18)] }
        if isNight   { return [Color(red:0.02,green:0.02,blue:0.14), Color(red:0.04,green:0.04,blue:0.20), Color(red:0.03,green:0.03,blue:0.18)] }
        if isSnow    { return [Color(red:0.12,green:0.16,blue:0.34), Color(red:0.20,green:0.28,blue:0.50), Color(red:0.14,green:0.20,blue:0.40)] }
        if isRain    { return [Color(red:0.04,green:0.07,blue:0.20), Color(red:0.07,green:0.12,blue:0.30), Color(red:0.10,green:0.16,blue:0.36)] }
        if isFog     { return [Color(red:0.10,green:0.12,blue:0.24), Color(red:0.16,green:0.18,blue:0.32), Color(red:0.12,green:0.14,blue:0.26)] }
        if isCloudy  { return [Color(red:0.07,green:0.11,blue:0.26), Color(red:0.12,green:0.18,blue:0.38), Color(red:0.09,green:0.14,blue:0.30)] }
        return [Color(red:0.04,green:0.12,blue:0.42), Color(red:0.07,green:0.20,blue:0.56), Color(red:0.05,green:0.15,blue:0.48)]
    }

    private var romanticLine: String {
        let diff = abs(myWeather.current.temp - herWeather.current.temp)
        if myIcon.prefix(3) == herIcon.prefix(3) && diff < 2 { return "Same sky, different cities" }
        if isThunder               { return "Even storms can't reach you" }
        if isSnow                  { return "Snow can't freeze what we have" }
        if isRain                  { return "Every raindrop, thinking of you" }
        if isClear && herIcon.contains("01") { return "Clear skies and clearer hearts" }
        if isNight                 { return "Sharing the same stars tonight" }
        if diff < 4                { return "Almost the same weather today" }
        if myWeather.current.temp > herWeather.current.temp { return "\(myName) sends warmth your way" }
        return "\(partnerName) is the warmer one today"
    }

    var body: some View {
        ZStack {
            // ── BACKGROUND GRADIENT ────────────────────────────────────
            LinearGradient(colors: bgGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            // ── WEATHER CONDITION LAYER ────────────────────────────────
            weatherLayer

            // ── AMBIENT GLOWS ──────────────────────────────────────────
            Circle()
                .fill(Color(red:0.20,green:0.45,blue:1.0).opacity(0.22))
                .frame(width: 360, height: 360).blur(radius: 100)
                .offset(x: -140, y: -200)
            Circle()
                .fill(Color(red:1.0,green:0.30,blue:0.60).opacity(0.18))
                .frame(width: 320, height: 320).blur(radius: 90)
                .offset(x: 150, y: 240)

            // ── GRAIN TEXTURE ──────────────────────────────────────────
            LinearGradient(
                colors: [Color.white.opacity(0.05), .clear, Color.white.opacity(0.02), .clear],
                startPoint: .topLeading, endPoint: .bottomTrailing)

            // ── CONTENT ────────────────────────────────────────────────
            VStack(spacing: 0) {

                // HEADER
                HStack(alignment: .center) {
                    OurSkyWatermark()
                    Spacer()
                    Text(Date(), format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.28))
                }
                .padding(.horizontal, 26)
                .padding(.top, 34)
                .padding(.bottom, 8)

                Spacer(minLength: 0)

                // SIDE-BY-SIDE CITIES
                HStack(alignment: .center, spacing: 0) {

                    // MY CITY
                    cityColumn(
                        name:    myName,
                        city:    myCity.isEmpty ? "My City" : myCity,
                        weather: myWeather,
                        icon:    myIcon,
                        accent:  Color(red: 0.55, green: 0.82, blue: 1.00),
                        leading: true
                    )

                    // CENTRE DIVIDER + HEART
                    VStack(spacing: 10) {
                        Rectangle()
                            .fill(LinearGradient(
                                colors: [.clear, Color.white.opacity(0.15), .clear],
                                startPoint: .top, endPoint: .bottom))
                            .frame(width: 0.5, height: 110)
                        Image(systemName: "heart.fill")
                            .font(.system(size: 13))
                            .foregroundColor(Color(red: 1.0, green: 0.55, blue: 0.75))
                            .shadow(color: Color(red: 1.0, green: 0.55, blue: 0.75).opacity(0.5), radius: 6)
                        Rectangle()
                            .fill(LinearGradient(
                                colors: [.clear, Color.white.opacity(0.15), .clear],
                                startPoint: .top, endPoint: .bottom))
                            .frame(width: 0.5, height: 110)
                    }
                    .frame(width: 34)

                    // HER CITY
                    cityColumn(
                        name:    partnerName,
                        city:    herCity.isEmpty ? "Their City" : herCity,
                        weather: herWeather,
                        icon:    herIcon,
                        accent:  Color(red: 1.00, green: 0.65, blue: 0.80),
                        leading: false
                    )
                }
                .padding(.horizontal, 22)

                Spacer(minLength: 0)

                // STATS STRIP
                HStack(spacing: 0) {
                    statPair(icon: "drop.fill",
                             myVal: "\(Int((myWeather.hourly.first?.pop ?? 0) * 100))%",
                             herVal: "\(Int((herWeather.hourly.first?.pop ?? 0) * 100))%",
                             label: "RAIN",
                             color: Color(red: 0.45, green: 0.78, blue: 1.0))
                    statDivider
                    statPair(icon: "wind",
                             myVal: fmtWind(myWeather.current.wind_speed),
                             herVal: fmtWind(herWeather.current.wind_speed),
                             label: "WIND",
                             color: Color(red: 1.0, green: 0.85, blue: 0.40))
                    statDivider
                    statPair(icon: "humidity.fill",
                             myVal: "\(myWeather.daily.first?.humidity ?? 0)%",
                             herVal: "\(herWeather.daily.first?.humidity ?? 0)%",
                             label: "HUMID",
                             color: Color(red: 0.55, green: 0.90, blue: 0.75))
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 14)
                .background(Color.white.opacity(0.04))
                .overlay(Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 0.5), alignment: .top)

                // FOOTER
                VStack(spacing: 8) {
                    Rectangle()
                        .fill(LinearGradient(
                            colors: [.clear, Color.white.opacity(0.12), .clear],
                            startPoint: .leading, endPoint: .trailing))
                        .frame(height: 0.5)
                        .padding(.horizontal, 16)
                    Text(romanticLine)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .italic()
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 14)
                .padding(.bottom, 28)
                .padding(.horizontal, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 390, height: 680)
        .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
    }

    // MARK: City column
    @ViewBuilder
    private func cityColumn(name: String, city: String, weather: OneCallResponse,
                             icon: String, accent: Color, leading: Bool) -> some View {
        VStack(alignment: leading ? .leading : .trailing, spacing: 5) {
            Text(city.uppercased())
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundColor(accent.opacity(0.85))
                .tracking(2.5)
                .lineLimit(1)
            Text(name)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.40))

            HStack(alignment: .top, spacing: 4) {
                if !leading {
                    Image(systemName: getWeatherIcon(for: icon))
                        .font(.system(size: 18))
                        .symbolRenderingMode(.multicolor)
                        .shadow(color: .white.opacity(0.25), radius: 4)
                        .padding(.top, 14)
                }
                Text(fmtTemp(weather.current.temp))
                    .font(.system(size: 68, weight: .thin, design: .rounded))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.30), radius: 8, y: 4)
                if leading {
                    Image(systemName: getWeatherIcon(for: icon))
                        .font(.system(size: 18))
                        .symbolRenderingMode(.multicolor)
                        .shadow(color: .white.opacity(0.25), radius: 4)
                        .padding(.top, 14)
                }
            }
            .padding(.vertical, -10)

            Text(weather.current.weather.first?.description.capitalized ?? "")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.65))
            Text(fmtFeels(weather.current.feels_like))
                .font(.system(size: 10, weight: .regular, design: .rounded))
                .foregroundColor(.white.opacity(0.32))
        }
        .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
    }

    // MARK: Stat pair
    @ViewBuilder
    private func statPair(icon: String, myVal: String, herVal: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 7, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.22))
                .tracking(0.8)
            HStack(spacing: 5) {
                Text(myVal)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 0.55, green: 0.82, blue: 1.0))
                Text("·")
                    .font(.system(size: 8))
                    .foregroundColor(.white.opacity(0.15))
                Text(herVal)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 1.0, green: 0.65, blue: 0.80))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(width: 0.5, height: 36)
    }

    // MARK: Weather Layer
    @ViewBuilder
    private var weatherLayer: some View {
        if isClear   { clearLayer   }
        if isThunder { thunderLayer }
        if isRain    { rainLayer    }
        if isSnow    { snowLayer    }
        if isNight   { nightLayer   }
        if isFog     { fogLayer     }
        if isCloudy  { cloudyLayer  }
    }

    // Clear — warm sun + fanned crepuscular rays
    private var clearLayer: some View {
        ZStack {
            Circle()
                .fill(Color(red:1.0,green:0.90,blue:0.45).opacity(0.28))
                .frame(width: 320, height: 320).blur(radius: 75)
                .offset(x: 50, y: -280)
            Circle()
                .fill(Color(red:1.0,green:0.95,blue:0.60).opacity(0.40))
                .frame(width: 110, height: 110).blur(radius: 25)
                .offset(x: 50, y: -280)
            ForEach(0..<18, id: \.self) { i in
                Rectangle()
                    .fill(LinearGradient(
                        colors: [Color(red:1.0,green:0.92,blue:0.5).opacity(0.12), .clear],
                        startPoint: .top, endPoint: .bottom))
                    .frame(width: 55, height: 560)
                    .rotationEffect(.degrees(Double(i) * 20.0))
                    .blur(radius: 2)
                    .offset(x: 50, y: -80)
            }
            LinearGradient(
                colors: [.clear, Color(red:1.0,green:0.85,blue:0.35).opacity(0.06)],
                startPoint: .top, endPoint: .bottom)
        }
    }

    // Thunder — dramatic forked lightning + electric glow
    private var thunderLayer: some View {
        ZStack {
            // Storm cloud mass
            Ellipse()
                .fill(Color(red:0.20,green:0.10,blue:0.40).opacity(0.55))
                .frame(width: 500, height: 200).blur(radius: 45)
                .offset(y: -330)
            // Main bolt — solid bright
            ShareLightningBolt()
                .fill(Color.white.opacity(0.90))
                .frame(width: 48, height: 290)
                .offset(x: 25, y: -140)
            // Bolt glow — wide soft
            ShareLightningBolt()
                .fill(Color(red:0.70,green:0.78,blue:1.0).opacity(0.35))
                .frame(width: 48, height: 290)
                .blur(radius: 22)
                .offset(x: 25, y: -140)
            // Bolt glow — tight yellow
            ShareLightningBolt()
                .fill(Color(red:1.0,green:0.95,blue:0.5).opacity(0.20))
                .frame(width: 48, height: 290)
                .blur(radius: 8)
                .offset(x: 25, y: -140)
            // Electric ambient
            Circle()
                .fill(Color(red:0.55,green:0.65,blue:1.0).opacity(0.20))
                .frame(width: 280, height: 280).blur(radius: 90)
                .offset(x: 30, y: -120)
            // Small fork branches
            ForEach(0..<4, id: \.self) { i in
                let ox = CGFloat([-18, 12, -8, 22][i])
                let oy = CGFloat([350, 380, 400, 360][i])
                Path { p in
                    p.move(to: CGPoint(x: 205 + ox, y: oy))
                    p.addLine(to: CGPoint(x: 195 + ox + CGFloat(i % 2 == 0 ? -20 : 20), y: oy + 60))
                }
                .stroke(Color.white.opacity(0.25), lineWidth: 1.0)
                .blur(radius: 1.5)
            }
        }
    }

    // Rain — dense angled streaks + cloud top + ripples
    private var rainLayer: some View {
        ZStack {
            Ellipse()
                .fill(Color(red:0.18,green:0.22,blue:0.48).opacity(0.55))
                .frame(width: 500, height: 180).blur(radius: 35)
                .offset(y: -330)
            ForEach(0..<48, id: \.self) { i in
                let x   = CGFloat((i * 17 + 5) % 440) - 20
                let y   = CGFloat((i * 29 + 10) % 700)
                let len = CGFloat(18 + (i % 6) * 9)
                let op  = 0.14 + Double(i % 5) * 0.07
                Capsule()
                    .fill(Color(red:0.65,green:0.82,blue:1.0).opacity(op))
                    .frame(width: 1.5, height: len)
                    .rotationEffect(.degrees(14))
                    .position(x: x, y: y)
            }
            // Puddle ripples near bottom
            ForEach(0..<5, id: \.self) { i in
                Ellipse()
                    .stroke(Color(red:0.55,green:0.78,blue:1.0).opacity(0.12 - Double(i) * 0.015), lineWidth: 1)
                    .frame(width: CGFloat(16 + i * 20), height: CGFloat(5 + i * 4))
                    .offset(x: CGFloat([-70, 30, -20, 90, -40][i]), y: 295)
                    .blur(radius: 0.5)
            }
        }
    }

    // Snow — varied flakes + soft ground glow
    private var snowLayer: some View {
        ZStack {
            LinearGradient(
                colors: [Color.white.opacity(0.09), .clear],
                startPoint: .top, endPoint: .init(x: 0.5, y: 0.4))
            ForEach(0..<55, id: \.self) { i in
                let x  = CGFloat((i * 13 + 7) % 400)
                let y  = CGFloat((i * 27 + 11) % 700)
                let sz = CGFloat([3.0,4.5,3.5,5.5,3.0,6.0,4.0,2.5][i % 8])
                let op = Double([0.40,0.60,0.50,0.70,0.45,0.55,0.65,0.35][i % 8])
                Circle()
                    .fill(Color.white.opacity(op))
                    .frame(width: sz, height: sz)
                    .position(x: x, y: y)
                    .blur(radius: sz * 0.12)
            }
            LinearGradient(
                colors: [.clear, Color.white.opacity(0.10)],
                startPoint: .init(x: 0.5, y: 0.7), endPoint: .bottom)
        }
    }

    // Night — crescent moon + stars + moonbeam
    private var nightLayer: some View {
        ZStack {
            // Wide moon halo
            Circle()
                .fill(Color(red:0.92,green:0.92,blue:0.76).opacity(0.18))
                .frame(width: 300, height: 300).blur(radius: 65)
                .offset(x: 110, y: -240)
            // Tight moon glow
            Circle()
                .fill(Color(red:0.95,green:0.95,blue:0.82).opacity(0.28))
                .frame(width: 90, height: 90).blur(radius: 20)
                .offset(x: 110, y: -240)
            // Crescent (two offset circles)
            ZStack {
                Circle()
                    .fill(Color(red:0.95,green:0.95,blue:0.84).opacity(0.60))
                    .frame(width: 58, height: 58)
                Circle()
                    .fill(Color(red:0.03,green:0.03,blue:0.17))
                    .frame(width: 50, height: 50)
                    .offset(x: 12, y: -5)
            }
            .offset(x: 110, y: -240)
            // Moonbeam shaft
            Rectangle()
                .fill(LinearGradient(
                    colors: [Color(red:0.9,green:0.9,blue:0.75).opacity(0.07), .clear],
                    startPoint: .top, endPoint: .bottom))
                .frame(width: 90, height: 560).blur(radius: 28)
                .offset(x: 110, y: 0)
            // Stars (varied brightness + size)
            ForEach(0..<38, id: \.self) { i in
                let px = CGFloat((i * 83 + 19) % 380)
                let py = CGFloat((i * 47 + 11) % 520)
                let sz = CGFloat([1.5,2.0,2.5,1.2,2.0,1.0,2.8][i % 7])
                let op = Double([0.5,0.75,0.9,0.45,0.80,0.55,0.65][i % 7])
                Circle()
                    .fill(Color.white.opacity(op))
                    .frame(width: sz, height: sz)
                    .position(x: px, y: py)
            }
        }
    }

    // Fog — dense horizontal bands
    private var fogLayer: some View {
        ZStack {
            ForEach(0..<9, id: \.self) { i in
                Capsule()
                    .fill(Color.white.opacity(0.06 + Double(i % 3) * 0.03))
                    .frame(width: 620, height: CGFloat(24 + i * 5))
                    .blur(radius: 14 + Double(i) * 2)
                    .offset(y: CGFloat(-300 + i * 82))
            }
            Rectangle().fill(Color.white.opacity(0.03)).blur(radius: 20)
        }
    }

    // Cloudy — layered billowing clouds
    private var cloudyLayer: some View {
        ZStack {
            Ellipse()
                .fill(Color.white.opacity(0.13))
                .frame(width: 380, height: 170).blur(radius: 40)
                .offset(x: -15, y: -270)
            Ellipse()
                .fill(Color.white.opacity(0.10))
                .frame(width: 300, height: 130).blur(radius: 32)
                .offset(x: 90, y: -195)
            Ellipse()
                .fill(Color.white.opacity(0.08))
                .frame(width: 340, height: 140).blur(radius: 35)
                .offset(x: -30, y: -110)
            Ellipse()
                .fill(Color.white.opacity(0.07))
                .frame(width: 420, height: 150).blur(radius: 42)
                .offset(y: 120)
        }
    }
}

// MARK: - OURSKY WATERMARK
struct OurSkyWatermark: View {
    var body: some View {
        HStack(spacing: 8) {
            // Two overlapping rings — symbolises two people, two cities
            ZStack {
                Circle()
                    .fill(Color(red: 0.55, green: 0.82, blue: 1.0).opacity(0.75))
                    .frame(width: 13, height: 13)
                    .offset(x: -4.5)
                Circle()
                    .stroke(Color(red: 0.55, green: 0.82, blue: 1.0).opacity(0.40), lineWidth: 1)
                    .frame(width: 13, height: 13)
                    .offset(x: -4.5)
                Circle()
                    .fill(Color(red: 1.0, green: 0.65, blue: 0.80).opacity(0.75))
                    .frame(width: 13, height: 13)
                    .offset(x: 4.5)
                Circle()
                    .stroke(Color(red: 1.0, green: 0.65, blue: 0.80).opacity(0.40), lineWidth: 1)
                    .frame(width: 13, height: 13)
                    .offset(x: 4.5)
            }
            .frame(width: 22, height: 13)
            Text("OurSky")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.48))
                .tracking(0.4)
        }
    }
}

// MARK: - LIGHTNING BOLT SHAPE (for share card)
struct ShareLightningBolt: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to:    CGPoint(x: w * 0.68, y: 0))
        p.addLine(to: CGPoint(x: w * 0.22, y: h * 0.46))
        p.addLine(to: CGPoint(x: w * 0.55, y: h * 0.46))
        p.addLine(to: CGPoint(x: w * 0.12, y: h))
        p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.54))
        p.addLine(to: CGPoint(x: w * 0.35, y: h * 0.54))
        p.closeSubpath()
        return p
    }
}

// MARK: - NEXT HOUR RAIN BANNER
struct NextHourBanner: View {
    let myMinutes:    [MinuteWeather]?
    let herMinutes:   [MinuteWeather]?
    let myHourly:     [HourlyWeather]
    let herHourly:    [HourlyWeather]
    let myCity:       String
    let herCity:      String
    let partnerName:  String
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var myAccent: Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")

    // Analyse a minute array → smart message
    // Returns nil if nothing notable in the next hour
    private func analyse(_ minutes: [MinuteWeather]?, city: String, isPartner: Bool) -> (message: String, icon: String, urgent: Bool)? {
        guard let mins = minutes, !mins.isEmpty else { return nil }

        let now = Date()
        let future = mins.filter { $0.date >= now }
        guard !future.isEmpty else { return nil }

        let chanceThreshold = 0.30  // 30% chance = worth mentioning

        func isWet(_ m: MinuteWeather) -> Bool {
            m.precipitationChance >= chanceThreshold
        }

        let isRainingNow = isWet(future.first!)

        if isRainingNow {
            // Find when it stops
            if let stopIdx = future.firstIndex(where: { !isWet($0) }) {
                let minsUntilStop = Calendar.current.dateComponents([.minute], from: now, to: future[stopIdx].date).minute ?? 0
                if minsUntilStop > 0 {
                    return ("Rain stopping in \(minsUntilStop) min in \(city)", "cloud.drizzle.fill", false)
                }
            }
            return ("It's raining now in \(city)", "cloud.rain.fill", false)
        } else {
            // Find when it starts
            if let startIdx = future.firstIndex(where: { isWet($0) }) {
                let minsUntilStart = Calendar.current.dateComponents([.minute], from: now, to: future[startIdx].date).minute ?? 0
                if minsUntilStart <= 60 && minsUntilStart > 0 {
                    let urgency = minsUntilStart <= 10
                    if isPartner {
                        return ("Rain in \(minsUntilStart) min in \(city) — heads up for \(partnerName)!", "cloud.rain.fill", urgency)
                    } else {
                        return ("Rain starting in \(minsUntilStart) min where you are", "cloud.rain.fill", urgency)
                    }
                }
            }
        }
        return nil
    }

    // Analyse hourly data — rain coming in next 3 hours
    private func analyseHourly(_ hourly: [HourlyWeather], city: String, isPartner: Bool) -> (message: String, icon: String, urgent: Bool)? {
        let now = Date().timeIntervalSince1970
        let next3hrs = hourly.filter { $0.dt >= now && $0.dt <= now + 10800 }
        guard !next3hrs.isEmpty else { return nil }

        guard let rainyHour = next3hrs.first(where: { ($0.pop ?? 0) >= 0.50 }) else { return nil }

        let minsAway  = Int((rainyHour.dt - now) / 60)
        let hoursAway = minsAway / 60
        let minsRem   = minsAway % 60
        let timeLabel: String
        if hoursAway >= 1 && minsRem > 0 {
            timeLabel = "~\(hoursAway)h \(minsRem)m"
        } else if hoursAway >= 1 {
            timeLabel = "~\(hoursAway)h"
        } else {
            timeLabel = "\(minsAway) min"
        }

        // Sum precip across the first rainy block (up to 3h) for an amount estimate
        let rainyHours = next3hrs.filter { ($0.pop ?? 0) >= 0.50 }
        let totalMm = rainyHours.compactMap { $0.precip_mm }.reduce(0, +)
        let amountSuffix = totalMm >= 0.5 ? " (~\(String(format: "%.1g", totalMm))mm)" : ""

        let urgent = minsAway <= 15
        if isPartner {
            return ("Rain in \(timeLabel) in \(city)\(amountSuffix) — heads up for \(partnerName)!", "cloud.rain.fill", urgent)
        } else {
            return ("Rain in \(timeLabel) where you are\(amountSuffix)", "cloud.rain.fill", urgent)
        }
    }

    var body: some View {
        // Minute forecast — precise next 60 mins
        let myMinInfo  = analyse(myMinutes,  city: myCity,  isPartner: false)
        let herMinInfo = analyse(herMinutes, city: herCity, isPartner: true)
        // Hourly fallback — next 3 hours if minute says clear
        let myHrInfo  = myMinInfo  == nil ? analyseHourly(myHourly,  city: myCity,  isPartner: false) : nil
        let herHrInfo = herMinInfo == nil ? analyseHourly(herHourly, city: herCity, isPartner: true)  : nil

        let myInfo  = myMinInfo  ?? myHrInfo
        let herInfo = herMinInfo ?? herHrInfo

        VStack(spacing: 8) {
            if let info = herInfo {
                rainRow(message: info.message, icon: info.icon, urgent: info.urgent, accent: partnerAccent)
            }
            if let info = myInfo {
                rainRow(message: info.message, icon: info.icon, urgent: info.urgent, accent: myAccent)
            }
        }
        .frame(height: (myInfo == nil && herInfo == nil) ? 0 : nil)
        .clipped()
    }

    @ViewBuilder
    private func rainRow(message: String, icon: String, urgent: Bool, accent: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(accent)
                .frame(width: 24)
            Text(message)
                .font(.system(size: 13, weight: urgent ? .bold : .medium, design: .rounded))
                .foregroundColor(.white.opacity(urgent ? 1.0 : 0.85))
                .lineLimit(2)
            Spacer()
            if urgent {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(accent.opacity(0.8))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(accent.opacity(urgent ? 0.18 : 0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(accent.opacity(urgent ? 0.5 : 0.25), lineWidth: 1)
                )
        )
    }
}

// MARK: - DISTANCE PILL
struct DistancePill: View {
    let label: String
    let onTap: () -> Void
    @State private var pulse = false
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    private var heartColor: Color {
        Color(hex: partnerAccentHex)
    }

    var body: some View {
        HStack(spacing: 8) {
            // Pulsing heartbeat dot
            ZStack {
                Circle()
                    .fill(heartColor.opacity(0.35))
                    .frame(width: 16, height: 16)
                    .scaleEffect(pulse ? 1.8 : 1)
                    .opacity(pulse ? 0 : 0.5)
                Circle()
                    .fill(LinearGradient(
                        gradient: Gradient(colors: [heartColor, Color(hex: myAccentHex)]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 8, height: 8)
            }
            .onAppear {
                withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) {
                    pulse = true
                }
            }

            Text(label)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .fixedSize()

            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white.opacity(0.75))
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(hex: myAccentHex).opacity(0.2),
                    Color(hex: partnerAccentHex).opacity(0.2)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(
            Capsule()
                .stroke(
                    LinearGradient(
                        gradient: Gradient(colors: [
                            Color(hex: myAccentHex).opacity(0.6),
                            Color(hex: partnerAccentHex).opacity(0.6)
                        ]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.5
                )
        )
        .clipShape(Capsule())
        .onTapGesture { onTap() }
    }
}

// MARK: - SKELETON LOADING
struct LocatingCard: View {
    @State private var pulse = false
    @AppStorage("myAccentColorHex") private var myAccentHex = "7CB98A"
    @State private var myAccent: Color = Color(hex: "7CB98A")
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "location.fill")
                .font(.system(size: 36, weight: .thin))
                .foregroundColor(myAccent.opacity(pulse ? 1.0 : 0.4))
                .animation(.easeInOut(duration: 1.0).repeatForever(), value: pulse)
                .onAppear { pulse = true }
            VStack(spacing: 6) {
                Text("Finding your location…")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("Please allow location access when prompted.")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.45))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            // CLLocationButton — guaranteed to show system prompt on tap
            LocationPermissionButton()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(myAccent.opacity(0.15), lineWidth: 1))
        .onAppear { myAccent = Color(hex: myAccentHex) }
        .onChange(of: myAccentHex) { myAccent = Color(hex: $0) }
    }
}

import CoreLocationUI
struct LocationPermissionButton: UIViewRepresentable {
    func makeUIView(context: Context) -> CLLocationButton {
        let button = CLLocationButton()
        button.label = .currentLocation
        button.icon = .arrowFilled
        button.cornerRadius = 12
        button.fontSize = 16
        button.addTarget(context.coordinator, action: #selector(Coordinator.tapped), for: .touchUpInside)
        return button
    }
    func updateUIView(_ uiView: CLLocationButton, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }
    class Coordinator: NSObject {
        @objc func tapped() {
            // CLLocationButton automatically requests permission when tapped
            // No additional code needed — iOS shows the prompt automatically
        }
    }
}

struct NoPartnerCityCard: View {
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var partnerAccent: Color = Color(hex: "FF99BF")
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "location.magnifyingglass")
                .font(.system(size: 36, weight: .thin))
                .foregroundColor(partnerAccent.opacity(0.7))
            VStack(spacing: 6) {
                Text("Where's your person?")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("Search for their city to see their weather alongside yours.")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.45))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(partnerAccent.opacity(0.15), lineWidth: 1))
        .onAppear { partnerAccent = Color(hex: partnerAccentHex) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
    }
}


// MARK: - ERROR RETRY CARD
struct ErrorRetryCard: View {
    let error:     String
    let isRetrying: Bool
    let onRetry:   () -> Void

    private let icons: [String: String] = [
        "No internet":    "wifi.slash",
        "timed out":      "clock.badge.xmark",
        "API key":        "key.slash",
        "not found":      "location.slash",
        "Too many":       "exclamationmark.arrow.circlepath",
    ]

    private var sfIcon: String {
        for (k, v) in icons { if error.lowercased().contains(k.lowercased()) { return v } }
        return "cloud.slash.fill"
    }

    var body: some View {
        VStack(spacing: 20) {
            // Icon
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 64, height: 64)
                Image(systemName: sfIcon)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
            }

            VStack(spacing: 6) {
                Text("Couldn\'t load weather")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.85))
                Text(error)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
                    .multilineTextAlignment(.center)
            }

            // Retry button
            Button(action: {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onRetry()
            }) {
                HStack(spacing: 8) {
                    if isRetrying {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.white)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .bold))
                    }
                    Text(isRetrying ? "Retrying…" : "Try Again")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(isRetrying ? 0.08 : 0.14))
                        .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
                )
            }
            .buttonStyle(.plain)
            .disabled(isRetrying)
            .animation(.easeInOut(duration: 0.2), value: isRetrying)
        }
        .padding(.vertical, 36)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
}

struct SkeletonHeroCard: View {
    @State private var shimmer = false

    var body: some View {
        VStack(spacing: 0) {
            skeletonRow()
            Divider().background(Color.white.opacity(0.06))
            skeletonRow()
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(Color.white.opacity(0.08), lineWidth: 1))
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                shimmer = true
            }
        }
    }

    @ViewBuilder func skeletonRow() -> some View {
        HStack(spacing: 16) {
            // Icon placeholder
            Circle()
                .fill(Color.white.opacity(shimmer ? 0.12 : 0.05))
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white.opacity(shimmer ? 0.12 : 0.05))
                    .frame(width: 90, height: 9)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white.opacity(shimmer ? 0.09 : 0.04))
                    .frame(width: 60, height: 9)
            }
            Spacer()
            // Temp placeholder
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(shimmer ? 0.15 : 0.06))
                .frame(width: 70, height: 50)
        }
        .padding(.horizontal, 20).padding(.vertical, 18)
    }
}

// MARK: - UTILS
// haversineKm(lat1:lon1:lat2:lon2:) -> Int  is defined in WeatherService.swift
// MARK: - ANIMATED WEATHER ICONS
struct AnimatedWeatherIcon: View {
    let code: String
    let size: CGFloat
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1/30, paused: scenePhase != .active)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            canvas(t: t)
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private func canvas(t: Double) -> some View {
        switch code {
        case "01d": SunCanvas(t: t, size: size)
        case "01n": MoonCanvas(t: t, size: size)
        case "02d": PartlyCloudyDayCanvas(t: t, size: size)
        case "02n": PartlyCloudyNightCanvas(t: t, size: size)
        case "03d","03n","04d","04n": CloudCanvas(t: t, size: size)
        case "09d","09n": RainCanvas(t: t, size: size, light: true)
        case "10d": RainCanvas(t: t, size: size, light: false)
        case "10n": RainCanvas(t: t, size: size, light: false)
        case "11d","11n": ThunderCanvas(t: t, size: size)
        case "13d","13n": SnowCanvas(t: t, size: size)
        case "50d","50n": FogCanvas(t: t, size: size)
        default: SunCanvas(t: t, size: size)
        }
    }
}

// ── SUN ──────────────────────────────────────────────────────────────────────
struct SunCanvas: View {
    let t: Double; let size: CGFloat
    var body: some View {
        let rot = t * 30  // degrees per second
        let glow = 0.15 + 0.10 * sin(t * 1.5)
        ZStack {
            Circle()
                .fill(Color(red:1,green:0.88,blue:0.3).opacity(glow * 2))
                .frame(width: size * 0.85, height: size * 0.85)
            ForEach(0..<8, id:\.self) { i in
                Capsule()
                    .fill(Color(red:1,green:0.88,blue:0.3))
                    .frame(width: size * 0.07, height: size * 0.20)
                    .offset(y: -(size * 0.38))
                    .rotationEffect(.degrees(Double(i) * 45 + rot))
                    .opacity(0.7 + 0.3 * sin(t * 1.5 + Double(i) * 0.4))
            }
            Circle()
                .fill(Color(red:1,green:0.92,blue:0.4))
                .frame(width: size * 0.45, height: size * 0.45)
        }
    }
}

// ── MOON ─────────────────────────────────────────────────────────────────────
struct MoonCanvas: View {
    let t: Double; let size: CGFloat
    private let starPos: [(CGFloat,CGFloat,Double)] = [(0.78,0.15,0.0),(0.85,0.45,0.7),(0.65,0.08,1.3)]
    var body: some View {
        let floatY = sin(t * 0.8) * size * 0.03
        ZStack {
            ForEach(starPos.indices, id:\.self) { i in
                let s = starPos[i]
                let opacity = 0.4 + 0.6 * abs(sin(t * 0.9 + s.2))
                Circle()
                    .fill(Color.white.opacity(opacity))
                    .frame(width: size * 0.07, height: size * 0.07)
                    .position(x: size * s.0, y: size * s.1)
            }
            ZStack {
                Circle()
                    .fill(Color(red:0.96,green:0.96,blue:0.78))
                    .frame(width: size * 0.54, height: size * 0.54)
                Circle()
                    .fill(Color(red:0.07,green:0.09,blue:0.20))
                    .frame(width: size * 0.42, height: size * 0.42)
                    .offset(x: size * 0.12, y: -(size * 0.08))
            }
            .offset(y: floatY)
        }
    }
}

// ── PARTLY CLOUDY DAY ────────────────────────────────────────────────────────
struct PartlyCloudyDayCanvas: View {
    let t: Double; let size: CGFloat
    var body: some View {
        let rot = t * 25
        let drift = sin(t * 0.6) * size * 0.025
        ZStack {
            ZStack {
                ForEach(0..<6, id:\.self) { i in
                    Capsule()
                        .fill(Color(red:1,green:0.88,blue:0.3))
                        .frame(width: size * 0.055, height: size * 0.16)
                        .offset(y: -(size * 0.29))
                        .rotationEffect(.degrees(Double(i) * 60 + rot))
                }
                Circle()
                    .fill(Color(red:1,green:0.92,blue:0.4))
                    .frame(width: size * 0.32, height: size * 0.32)
            }
            .offset(x: size * 0.22, y: -(size * 0.18))
            Group {
                CloudDrawing(size: size * 0.80)
                    .foregroundColor(Color.white.opacity(0.93))
            }
            .offset(x: drift, y: size * 0.10)
        }
    }
}

// ── PARTLY CLOUDY NIGHT ──────────────────────────────────────────────────────
struct PartlyCloudyNightCanvas: View {
    let t: Double; let size: CGFloat
    var body: some View {
        let drift = sin(t * 0.6) * size * 0.025
        ZStack {
            // Moon crescent — clipped so shadow stays inside disc
            ZStack {
                Circle()
                    .fill(Color(red:0.92,green:0.92,blue:0.75))
                    .frame(width: size * 0.38, height: size * 0.38)
                // Shadow circle clipped to moon bounds
                Circle()
                    .fill(Color(red:0.13,green:0.15,blue:0.28))
                    .frame(width: size * 0.30, height: size * 0.30)
                    .offset(x: size * 0.10, y: -(size * 0.07))
            }
            .compositingGroup()
            .offset(x: size * 0.24, y: -(size * 0.20))
            Group {
                CloudDrawing(size: size * 0.80)
                    .foregroundColor(Color(red:0.72,green:0.75,blue:0.90).opacity(0.92))
            }
            .offset(x: drift, y: size * 0.10)
        }
    }
}

// ── CLOUD ─────────────────────────────────────────────────────────────────────
struct CloudCanvas: View {
    let t: Double; let size: CGFloat
    var body: some View {
        let drift = sin(t * 0.5) * size * 0.03
        ZStack {
            Group {
                CloudDrawing(size: size * 0.68)
                    .foregroundColor(Color(red:0.62,green:0.65,blue:0.78).opacity(0.7))
            }
            .offset(x: size * 0.10, y: -(size * 0.06))
            Group {
                CloudDrawing(size: size * 0.82)
                    .foregroundColor(Color(red:0.80,green:0.83,blue:0.93))
            }
            .offset(x: drift, y: size * 0.06)
        }
    }
}

// ── RAIN ──────────────────────────────────────────────────────────────────────
struct RainCanvas: View {
    let t: Double; let size: CGFloat; let light: Bool
    private let dropX: [CGFloat] = [0.25, 0.42, 0.58, 0.74]
    private let delays: [Double] = [0.0, 0.22, 0.11, 0.33]
    var body: some View {
        let cloudColor = light
            ? Color(red:0.68,green:0.72,blue:0.88)
            : Color(red:0.48,green:0.52,blue:0.72)
        ZStack {
            Group {
                CloudDrawing(size: size * 0.78)
                    .foregroundColor(cloudColor)
            }
            .offset(y: -(size * 0.08))
            ForEach(0..<(light ? 3 : 4), id:\.self) { i in
                let phase = fmod(t * 1.4 + delays[i], 1.0)
                let yPos  = size * (0.52 + phase * 0.46)
                let opacity = phase < 0.85 ? 1.0 : (1.0 - phase) / 0.15
                Capsule()
                    .fill(Color(red:0.45,green:0.68,blue:1.0).opacity(opacity))
                    .frame(width: size * 0.05, height: size * 0.17)
                    .position(x: size * dropX[i], y: yPos)
            }
        }
    }
}

// ── THUNDER ───────────────────────────────────────────────────────────────────
struct ThunderCanvas: View {
    let t: Double; let size: CGFloat
    private let dropX: [CGFloat] = [0.28, 0.72]
    private let delays: [Double] = [0.0, 0.18]
    var body: some View {
        let flash = 0.45 + 0.55 * abs(sin(t * 1.8))
        ZStack {
            Group {
                CloudDrawing(size: size * 0.78)
                    .foregroundColor(Color(red:0.28,green:0.30,blue:0.46))
            }
            .offset(y: -(size * 0.08))
            // Lightning bolt
            Path { p in
                let cx = size * 0.50; let ty = size * 0.46
                p.move(to:    CGPoint(x: cx + size*0.05, y: ty))
                p.addLine(to: CGPoint(x: cx - size*0.07, y: ty + size*0.19))
                p.addLine(to: CGPoint(x: cx + size*0.02, y: ty + size*0.19))
                p.addLine(to: CGPoint(x: cx - size*0.09, y: ty + size*0.38))
                p.addLine(to: CGPoint(x: cx + size*0.11, y: ty + size*0.15))
                p.addLine(to: CGPoint(x: cx + size*0.02, y: ty + size*0.15))
                p.closeSubpath()
            }
            .fill(Color(red:1,green:0.95,blue:0.2).opacity(flash))
            ForEach(0..<2, id:\.self) { i in
                let phase   = fmod(t * 1.2 + delays[i], 1.0)
                let yPos    = size * (0.52 + phase * 0.44)
                let opacity = phase < 0.82 ? 0.85 : (1.0 - phase) / 0.18
                Capsule()
                    .fill(Color(red:0.5,green:0.70,blue:1.0).opacity(opacity))
                    .frame(width: size * 0.05, height: size * 0.16)
                    .position(x: size * dropX[i], y: yPos)
            }
        }
    }
}

// ── SNOW ──────────────────────────────────────────────────────────────────────
struct SnowCanvas: View {
    let t: Double; let size: CGFloat
    private let flakeX: [CGFloat] = [0.25, 0.45, 0.65, 0.80]
    private let delays: [Double]  = [0.0, 0.28, 0.55, 0.13]
    var body: some View {
        ZStack {
            Group {
                CloudDrawing(size: size * 0.78)
                    .foregroundColor(Color(red:0.75,green:0.79,blue:0.95))
            }
            .offset(y: -(size * 0.08))
            ForEach(0..<4, id:\.self) { i in
                let phase   = fmod(t * 0.75 + delays[i], 1.0)
                let yPos    = size * (0.50 + phase * 0.44)
                let xWobble = sin(t * 1.1 + delays[i] * 6) * size * 0.03
                let opacity = phase < 0.82 ? 1.0 : (1.0 - phase) / 0.18
                ZStack {
                    Circle().fill(Color.white.opacity(0.9))
                        .frame(width: size * 0.045, height: size * 0.045)
                    ForEach(0..<6, id:\.self) { j in
                        Circle().fill(Color.white.opacity(0.7))
                            .frame(width: size * 0.028, height: size * 0.028)
                            .offset(x: cos(Double(j) * .pi / 3) * size * 0.055,
                                    y: sin(Double(j) * .pi / 3) * size * 0.055)
                    }
                }
                .position(x: size * flakeX[i] + xWobble, y: yPos)
                .opacity(opacity)
            }
        }
    }
}

// ── FOG ───────────────────────────────────────────────────────────────────────
struct FogCanvas: View {
    let t: Double; let size: CGFloat
    // Three haze lines drifting slowly left/right
    private let lineY:   [CGFloat] = [0.55, 0.68, 0.80]
    private let phases:  [Double]  = [0.0, 0.9, 1.7]
    private let widths:  [CGFloat] = [0.70, 0.55, 0.65]
    var body: some View {
        let fog = Color(red: 0.78, green: 0.82, blue: 0.95)
        ZStack {
            // Cloud base
            CloudDrawing(size: size * 0.72)
                .fill(fog.opacity(0.55))
                .frame(width: size * 0.72, height: size * 0.72 * 0.54)
                .position(x: size * 0.50, y: size * 0.36)
            // Drifting fog lines below cloud
            ForEach(0..<3, id: \.self) { i in
                let drift = sin(t * 0.55 + phases[i]) * size * 0.07
                let w     = size * (widths[i] + 0.08 * sin(t * 0.4 + phases[i]))
                Capsule()
                    .fill(fog.opacity(0.65))
                    .frame(width: w, height: size * 0.075)
                    .position(x: size * 0.50 + drift, y: size * lineY[i])
            }
        }
    }
}

// ── SHARED CLOUD SHAPE ────────────────────────────────────────────────────────
struct CloudDrawing: Shape {
    let size: CGFloat
    func path(in rect: CGRect) -> Path {
        let w = size, h = size * 0.54
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 0, y: h*0.38, width: w, height: h*0.62),
                         cornerSize: CGSize(width: h*0.31, height: h*0.31))
        p.addEllipse(in: CGRect(x: w*0.06, y: h*0.08, width: h*0.54, height: h*0.54))
        p.addEllipse(in: CGRect(x: w*0.26, y: 0,      width: h*0.66, height: h*0.66))
        p.addEllipse(in: CGRect(x: w*0.52, y: h*0.14, width: h*0.48, height: h*0.48))
        return p
    }
}

// MARK: - US AQI (0–500) — same scale IQAir / AirNow use
let aqiColors: [Color] = [
    Color(red: 0.30, green: 0.78, blue: 0.47),  // Good
    Color(red: 0.98, green: 0.80, blue: 0.25),  // Moderate
    Color(red: 1.00, green: 0.60, blue: 0.20),  // Unhealthy for Sensitive Groups
    Color(red: 0.95, green: 0.30, blue: 0.28),  // Unhealthy
    Color(red: 0.65, green: 0.35, blue: 0.85),  // Very Unhealthy
    Color(red: 0.65, green: 0.15, blue: 0.25),  // Hazardous
]
func aqiCategory(_ v: Int) -> Int {
    switch v { case ..<51: return 0; case ..<101: return 1; case ..<151: return 2
    case ..<201: return 3; case ..<301: return 4; default: return 5 }
}
func getAQIColor(_ v: Int) -> Color { aqiColors[aqiCategory(v)] }
func getAQIText(_ v: Int) -> String {
    ["Good","Moderate","Unhealthy for Sensitive Groups","Unhealthy","Very Unhealthy","Hazardous"][aqiCategory(v)]
}
func getAQIShort(_ v: Int) -> String {
    ["Good","Moderate","USG","Unhealthy","V.Unhealthy","Hazard"][aqiCategory(v)]
}
// Gauge fill fraction — 300 is the top of the "meaningful" range; hazardous saturates.
func aqiFrac(_ v: Int) -> Double { min(1.0, max(0.0, Double(v) / 300.0)) }
func getShortDay(from unix:TimeInterval,offset:Int)->String { Fmt.shortDay(unix: unix, tz: offset) }
func moonPhaseIconName(_ phase: Double) -> String {
    switch phase {
    case 0..<0.03, 0.97...: return "moonphase.new.moon"
    case 0.03..<0.22:        return "moonphase.waxing.crescent"
    case 0.22..<0.28:        return "moonphase.first.quarter"
    case 0.28..<0.47:        return "moonphase.waxing.gibbous"
    case 0.47..<0.53:        return "moonphase.full.moon"
    case 0.53..<0.72:        return "moonphase.waning.gibbous"
    case 0.72..<0.78:        return "moonphase.last.quarter"
    default:                 return "moonphase.waning.crescent"
    }
}
// Reports the scroll container's top edge so the Living Sky can parallax on scroll.
struct SkyScrollKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
func sendText(message:String) { if let url=URL(string:"sms:&body=\(message.addingPercentEncoding(withAllowedCharacters:.urlQueryAllowed) ?? "")") { UIApplication.shared.open(url) } }
func shiftedDate(unix:TimeInterval,offset:Int)->Date { Date(timeIntervalSince1970:unix+Double(offset)-Double(TimeZone.current.secondsFromGMT())) }
func getChartTime(_ d:Date)->String { Fmt.chartTime(d) }
func getSkyColor(for icon:String,isTop:Bool)->Color {
    let n=icon.hasSuffix("n")

    // ── NIGHT: deep navy / indigo ──────────────────────────────────────────────
    if n {
        if icon.contains("01") { return isTop ? Color(red:0.04,green:0.06,blue:0.18) : Color(red:0.08,green:0.10,blue:0.26) }
        if icon.contains("02") { return isTop ? Color(red:0.07,green:0.08,blue:0.20) : Color(red:0.10,green:0.12,blue:0.28) }
        if icon.contains("13") { return isTop ? Color(red:0.12,green:0.14,blue:0.26) : Color(red:0.18,green:0.20,blue:0.35) }
        return isTop ? Color(red:0.05,green:0.06,blue:0.16) : Color(red:0.08,green:0.09,blue:0.20)
    }

    // ── DAY: rich, sky-accurate colours ───────────────────────────────────────
    // 01d — clear sky: vivid cerulean → warm azure
    if icon.contains("01") {
        return isTop ? Color(red:0.20,green:0.62,blue:0.95) : Color(red:0.55,green:0.82,blue:1.00)
    }
    // 02d — few clouds: bright sky blue with soft depth
    if icon.contains("02") {
        return isTop ? Color(red:0.28,green:0.58,blue:0.88) : Color(red:0.60,green:0.80,blue:0.98)
    }
    // 03d/04d — scattered/broken clouds: cool steel blue
    if icon.contains("03")||icon.contains("04") {
        return isTop ? Color(red:0.38,green:0.50,blue:0.68) : Color(red:0.60,green:0.70,blue:0.84)
    }
    // 09d/10d — rain: deep moody slate-blue
    if icon.contains("09")||icon.contains("10") {
        return isTop ? Color(red:0.22,green:0.30,blue:0.48) : Color(red:0.38,green:0.46,blue:0.62)
    }
    // 11d — thunderstorm: dark dramatic purple-grey
    if icon.contains("11") {
        return isTop ? Color(red:0.18,green:0.18,blue:0.32) : Color(red:0.32,green:0.28,blue:0.48)
    }
    // 13d — snow: pale icy lavender-white
    if icon.contains("13") {
        return isTop ? Color(red:0.68,green:0.80,blue:0.96) : Color(red:0.84,green:0.90,blue:1.00)
    }
    // 50d — mist/fog: moody blue-grey (more visible against dark bg)
    if icon.contains("50") {
        return isTop ? Color(red:0.42,green:0.52,blue:0.68) : Color(red:0.58,green:0.68,blue:0.80)
    }
    // fallback
    return isTop ? Color(red:0.28,green:0.52,blue:0.80) : Color(red:0.52,green:0.72,blue:0.94)
}
struct Line: Shape {
    func path(in rect:CGRect)->Path { var p=Path();p.move(to:.init(x:0,y:rect.midY));p.addLine(to:.init(x:rect.width,y:rect.midY));return p }
}
