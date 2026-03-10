import SwiftUI
import SpriteKit
import MapKit
import Combine
import ActivityKit
import Charts
import UIKit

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

    static func hourLabel(unix: TimeInterval, tz: Int) -> String {
        // Use a dedicated non-cached formatter for am/pm symbols to avoid cache mutation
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
        // Get am/pm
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
        get(format: "ha", tz: tz).string(from: Date(timeIntervalSince1970: unix))
    }
    static func localTime(tz: Int) -> String {
        get(format: "h:mm a", tz: tz).string(from: Date())
    }
    static func shortDay(unix: TimeInterval, tz: Int) -> String {
        get(format: "EEE", tz: tz).string(from: Date(timeIntervalSince1970: unix))
    }
    static func chartTime(_ d: Date) -> String {
        get(format: "ha").string(from: d).lowercased()
    }
}

// MARK: - DESIGN TOKENS
// Single source of truth for the Aurora / Frosted Glass palette
extension Color {
    // Sky accent — your side
    static let skyBlue   = Color(red: 0.45, green: 0.78, blue: 1.00)
    // Rose accent — partner side
    static let roseLight = Color(red: 1.00, green: 0.60, blue: 0.75)
    // Warm gold — UV / sunshine
    static let sunGold   = Color(red: 1.00, green: 0.85, blue: 0.40)
    // Mint — humidity
    static let auroMint  = Color(red: 0.40, green: 0.95, blue: 0.80)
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
}

// MARK: - ROUTER
struct ContentView: View {
    @StateObject private var weatherService = WeatherService()
    @State private var mySearchQuery  = UserDefaults.standard.string(forKey: "lastMyCity")  ?? "Mississauga"
    @State private var herSearchQuery = UserDefaults.standard.string(forKey: "lastHerCity") ?? "Chicago"
    @State private var selectedTab    = 0
    @AppStorage("onboardingDone") private var onboardingDone = false

    init() {
        let a = UITabBarAppearance()
        a.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        UITabBar.appearance().standardAppearance   = a
        UITabBar.appearance().scrollEdgeAppearance = a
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
            .tint(.white)
            .preferredColorScheme(.dark)

            if !onboardingDone {
                OnboardingView(weatherService: weatherService,
                               mySearchQuery: $mySearchQuery,
                               herSearchQuery: $herSearchQuery,
                               onDone: { onboardingDone = true })
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
    }
}

// MARK: - DASHBOARD
struct DashboardView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery:  String
    @Binding var herSearchQuery: String

    @AppStorage("useFahrenheit") private var useImperial = false
    @AppStorage("myName")        private var myName      = "Me"
    @AppStorage("partnerName")   private var partnerName = "Them"

    @State private var showAQIDetails  = false
    @State private var showRainDetails = false
    @State private var showWindDetails = false
    @State private var planeRotation: Double = 0
    @State private var showMyVibe      = false
    @State private var showHerVibe     = false
    @State private var showFeelsLike   = false
    @State private var activeMetric: ComparisonMetric = .temp
    @Namespace private var animation

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    headerSection
                    alertsSection
                    if weatherService.myWeather == nil {
                        SkeletonHeroCard()
                    } else {
                        unifiedHeroCard
                    }
                    sunArcsSection
                    dataGridSection
                    hourlySection
                    fiveDayComparisonSection
                    moonPhaseSection
                }
                .padding(16)
                .padding(.bottom, 32)
            } // ScrollView
            .refreshable { await weatherService.fetchAllData() }
            .background(
                ZStack {
                    backgroundLayer
                    WeatherSceneView(
                        myIcon:  weatherService.myWeather?.current.weather.first?.icon  ?? "01d",
                        herIcon: weatherService.herWeather?.current.weather.first?.icon ?? "01d"
                    )
                    .allowsHitTesting(false)
                }
                .ignoresSafeArea()
            )
            .navigationBarHidden(true)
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
                                herOffset: weatherService.herWeather?.timezone_offset ?? 0)
                    .presentationDetents([.fraction(0.6)])
            }
            .sheet(isPresented: $showWindDetails) {
                WindDetailSheet(myCity: mySearchQuery, herCity: herSearchQuery,
                                myForecast: weatherService.myWeather?.hourly ?? [],
                                herForecast: weatherService.herWeather?.hourly ?? [],
                                myOffset: weatherService.myWeather?.timezone_offset ?? 0,
                                herOffset: weatherService.herWeather?.timezone_offset ?? 0)
                    .presentationDetents([.fraction(0.6)])
            }
        }
        .task { await weatherService.fetchAllData() }
    }

    // MARK: Background — pure gradient only, no particles here
    var backgroundLayer: some View {
        let myIcon  = weatherService.myWeather?.current.weather.first?.icon  ?? "01d"
        let herIcon = weatherService.herWeather?.current.weather.first?.icon ?? "01d"
        let top     = getSkyColor(for: myIcon,  isTop: true)
        let topMid  = getSkyColor(for: myIcon,  isTop: false)
        let botMid  = getSkyColor(for: herIcon, isTop: true)
        let bottom  = getSkyColor(for: herIcon, isTop: false)
        return LinearGradient(
            stops: [
                .init(color: top,    location: 0.00),
                .init(color: topMid, location: 0.35),
                .init(color: botMid, location: 0.65),
                .init(color: bottom, location: 1.00),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    // MARK: Header
    var headerSection: some View {
        HStack(spacing: 8) {
            Text("OurSky")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
            Spacer()
            if let badge = connectionBadge {
                HStack(spacing: 5) {
                    Image(systemName: badge.icon).foregroundColor(badge.color).font(.system(size: 11))
                    Text(badge.text).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(.white)
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.ultraThinMaterial).clipShape(Capsule())
            }
            // Feels toggle
            Button(action: {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showFeelsLike.toggle()
            }) {
                HStack(spacing: 4) {
                    Image(systemName: showFeelsLike ? "wind" : "thermometer")
                    Text(showFeelsLike ? "Feels" : "Actual")
                }
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.ultraThinMaterial)
                .foregroundColor(showFeelsLike ? .sunGold : .white)
                .clipShape(Capsule())
            }
            // °C | °F pill
            Button(action: {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.easeInOut(duration: 0.2)) { useImperial.toggle() }
            }) {
                HStack(spacing: 5) {
                    Text("°C").foregroundColor(useImperial ? .white.opacity(0.3) : .white)
                    Text("|").foregroundColor(.white.opacity(0.15))
                    Text("°F").foregroundColor(useImperial ? .white : .white.opacity(0.3))
                }
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.ultraThinMaterial).clipShape(Capsule())
            }
        }.padding(.top, 10)
    }

    // MARK: Alerts
    @ViewBuilder var alertsSection: some View {
        let myAlerts  = weatherService.myWeather?.alerts  ?? []
        let herAlerts = weatherService.herWeather?.alerts ?? []
        let allAlerts: [(alert: AlertWeather, city: String, accentColor: Color)] =
            myAlerts.map  { ($0, weatherService.myCity,  .skyBlue)  } +
            herAlerts.map { ($0, weatherService.herCity, .roseLight) }

        if !allAlerts.isEmpty {
            VStack(spacing: 8) {
                ForEach(allAlerts, id: \.alert.id) { item in
                    WeatherAlertBanner(alert: item.alert, cityName: item.city, accentColor: item.accentColor,
                                       timezoneOffset: item.accentColor == .skyBlue
                                           ? (weatherService.myWeather?.timezone_offset ?? 0)
                                           : (weatherService.herWeather?.timezone_offset ?? 0))
                }
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: Hero Card
        var unifiedHeroCard: some View {
            VStack(spacing: 0) {
                HeroLocationRow(isMe: true,  query: mySearchQuery,
                                weather: weatherService.myWeather,
                                showVibe: $showMyVibe,
                                myName: myName, partnerName: partnerName,
                                useImperial: useImperial, showFeelsLike: showFeelsLike)

                // Distance divider
                HStack(spacing: 8) {
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                    DistancePill(label: distanceLabel, onTap: {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.easeInOut(duration: 0.4)) { planeRotation += 360 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            // 1. Swap the cities
                            let tmpCity = mySearchQuery; mySearchQuery = herSearchQuery; herSearchQuery = tmpCity
                            
                            // 2. NEW: Swap the names so they follow the cities!
                            let tmpName = myName; myName = partnerName; partnerName = tmpName
                            
                            // 3. Swap the backend data
                            weatherService.swapLocations()
                        }
                    })
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
                .rotation3DEffect(.degrees(planeRotation), axis: (x: 0, y: 1, z: 0))

                HeroLocationRow(isMe: false, query: herSearchQuery,
                                weather: weatherService.herWeather,
                                showVibe: $showHerVibe,
                                myName: myName, partnerName: partnerName,
                                useImperial: useImperial, showFeelsLike: showFeelsLike)
            }
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1))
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
                        colors: [Color.roseLight.opacity(0.45), Color.skyBlue.opacity(0.35)],
                        startPoint: .leading, endPoint: .trailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.15), lineWidth: 1))
            }
        }
    }

    // MARK: Sun Arcs
    var sunArcsSection: some View {
        HStack(spacing: 0) {
            SunArcView(title: "\(myName.uppercased())'S SKY",
                       accentColor: .skyBlue,
                       sunrise:  weatherService.myWeather?.current.sunrise ?? 0,
                       sunset:   weatherService.myWeather?.current.sunset  ?? 0,
                       timezoneOffset: weatherService.myWeather?.timezone_offset ?? 0,
                       moonrise:    weatherService.myWeather?.daily.first?.moonrise   ?? 0,
                       moonset:     weatherService.myWeather?.daily.first?.moonset    ?? 0,
                       moonPhase:   weatherService.myWeather?.daily.first?.moon_phase ?? 0,
                       nextSunrise: weatherService.myWeather?.daily.dropFirst().first?.sunrise ?? 0)
            Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1).padding(.vertical, 12)
            SunArcView(title: "\(partnerName.uppercased())'S SKY",
                       accentColor: .roseLight,
                       sunrise:  weatherService.herWeather?.current.sunrise ?? 0,
                       sunset:   weatherService.herWeather?.current.sunset  ?? 0,
                       timezoneOffset: weatherService.herWeather?.timezone_offset ?? 0,
                       moonrise:    weatherService.herWeather?.daily.first?.moonrise   ?? 0,
                       moonset:     weatherService.herWeather?.daily.first?.moonset    ?? 0,
                       moonPhase:   weatherService.herWeather?.daily.first?.moon_phase ?? 0,
                       nextSunrise: weatherService.herWeather?.daily.dropFirst().first?.sunrise ?? 0)
        }
        .padding(.vertical, 16)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    // MARK: Data Grid
    var dataGridSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                Button(action: { showRainDetails.toggle() }) {
                    GlassSquareView(
                        icon: "drop.fill", title: "RAIN",
                        value: "\(Int((weatherService.myWeather?.daily.first?.pop ?? 0) * 100))%",
                        accentColor: .skyBlue,
                        detail: rainBarData
                    )
                }.buttonStyle(PlainButtonStyle())
                Button(action: { showWindDetails.toggle() }) {
                    GlassSquareView(
                        icon: "wind", title: "WIND",
                        value: formatWind(weatherService.myWeather?.current.wind_speed ?? 0),
                        accentColor: .sunGold,
                        detail: windBarData
                    )
                }.buttonStyle(PlainButtonStyle())
                Button(action: { showAQIDetails.toggle() }) {
                    AQISquareView(aqiValue: weatherService.myAQIForecast.first?.main.aqi ?? 1)
                }.buttonStyle(PlainButtonStyle())
            }
            .padding(.horizontal, 16)
        }
        .padding(.horizontal, -16)
    }

    private var rainBarData: [(value: Double, label: String)] {
        let tz    = weatherService.myWeather?.timezone_offset ?? 0
        let hours = weatherService.myWeather?.hourly ?? []
        return Array(hours.prefix(5)).map { h in
            ((h.pop ?? 0) * 100, formatHour(unix: h.dt, tz: tz))
        }
    }
    private var windBarData: [(value: Double, label: String)] {
        let tz    = weatherService.myWeather?.timezone_offset ?? 0
        let hours = weatherService.myWeather?.hourly ?? []
        return Array(hours.prefix(5)).map { h in
            (h.wind_speed, formatHour(unix: h.dt, tz: tz))
        }
    }
    private func formatHour(unix: TimeInterval, tz: Int) -> String {
        Fmt.hourLabel(unix: unix, tz: tz)
    }

    // MARK: Hourly
    var hourlySection: some View {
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
                personRow(name: myName, city: mySearchQuery, color: .skyBlue,
                          forecast: weatherService.myWeather?.hourly ?? [],
                          tz: weatherService.myWeather?.timezone_offset ?? 0)
                Divider().background(Color.white.opacity(0.1)).padding(.horizontal, 20)
                personRow(name: partnerName, city: herSearchQuery, color: .roseLight,
                          forecast: weatherService.herWeather?.hourly ?? [],
                          tz: weatherService.herWeather?.timezone_offset ?? 0)
            }
            .padding(.bottom, 20)
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    @ViewBuilder
    func personRow(name: String, city: String, color: Color, forecast: [HourlyWeather], tz: Int) -> some View {
        HStack(spacing: 5) {
            Text(name.uppercased()).font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundColor(color)
            Text("·").foregroundColor(.white.opacity(0.25))
            Text(city.uppercased()).font(.system(size: 9, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.55))
            Spacer()
        }.padding(.horizontal, 20)
        hourlyScroll(forecast: forecast, tz: tz)
    }

    @ViewBuilder
    func hourlyScroll(forecast: [HourlyWeather], tz: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 18) {
                ForEach(Array(forecast.prefix(24))) { item in
                    HourlyCell(item: item, tz: tz,
                               showFeelsLike: showFeelsLike,
                               useImperial: useImperial)
                }
            }.padding(.horizontal, 20)
        }
    }

    func getCityTime(unix: TimeInterval, offset: Int) -> String {
        Fmt.haLabel(unix: unix, tz: offset)
    }

    // MARK: 5-Day
    @ViewBuilder var fiveDayComparisonSection: some View {
        let myDaily  = Array((weatherService.myWeather?.daily  ?? []).prefix(5))
        let herDaily = Array((weatherService.herWeather?.daily ?? []).prefix(5))
        let count    = min(myDaily.count, herDaily.count)
        if count > 0 {
            VStack(alignment: .leading, spacing: 0) {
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
                }.padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 12)

                HStack { Spacer(); metricToggleBar; Spacer() }.padding(.horizontal, 20).padding(.bottom, 10)

                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(myName.uppercased()).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundColor(.skyBlue)
                        Text(mySearchQuery.uppercased()).font(.system(size: 8, weight: .semibold)).foregroundColor(.white.opacity(0.5))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(partnerName.uppercased()).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundColor(.roseLight)
                        Text(herSearchQuery.uppercased()).font(.system(size: 8, weight: .semibold)).foregroundColor(.white.opacity(0.5))
                    }
                }.padding(.horizontal, 20).padding(.bottom, 10)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(0..<count, id: \.self) { i in
                            DayCardView(myDaily: myDaily[i], herDaily: herDaily[i],
                                        offset: weatherService.myWeather?.timezone_offset ?? 0,
                                        isToday: i == 0, activeMetric: activeMetric,
                                        useImperial: useImperial)
                        }
                    }
                    .padding(.horizontal, 20).padding(.bottom, 20)
                }
            }
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.1), lineWidth: 1))
        }
    }

    // MARK: Moon Phase
    @ViewBuilder var moonPhaseSection: some View {
        let myPhase  = weatherService.myWeather?.daily.first?.moon_phase  ?? 0
        let herPhase = weatherService.herWeather?.daily.first?.moon_phase ?? 0
        if weatherService.myWeather != nil {
            MoonPhaseCard(myPhase: myPhase, herPhase: herPhase,
                          myName: myName, partnerName: partnerName,
                          myCity: mySearchQuery, herCity: herSearchQuery)
        }
    }

    var metricToggleBar: some View {
        HStack(spacing: 4) {
            ForEach(ComparisonMetric.allCases, id: \.self) { metric in
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { activeMetric = metric }
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: metric.icon).font(.system(size: 11, weight: .bold))
                        if activeMetric == metric {
                            Text(metric.title).font(.system(size: 10, weight: .bold, design: .rounded))
                                .fixedSize().transition(.opacity.combined(with: .move(edge: .trailing)))
                        }
                    }
                    .foregroundColor(activeMetric == metric ? .black : .white.opacity(0.55))
                    .padding(.horizontal, 10).frame(height: 30)
                    .background(ZStack {
                        if activeMetric == metric {
                            Capsule().fill(Color.white).matchedGeometryEffect(id: "tab", in: animation)
                        }
                    })
                }.buttonStyle(PlainButtonStyle())
            }
        }
        .padding(3).background(Color.white.opacity(0.08)).clipShape(Capsule())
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
        return useImperial ? "\(Int(Double(km) * 0.621371)) mi apart" : "\(Int(km)) km apart"
    }

    func formatWind(_ s: Double) -> String { useImperial ? "\(Int(s * 0.621371)) mph" : "\(Int(s)) km/h" }
    func formatTemp(_ t: Double) -> String { useImperial ? "\((Int(t) * 9/5) + 32)°" : "\(Int(t))°" }
}

// MARK: - HOURLY CELL (separate struct = no re-render on parent state change)
struct HourlyCell: View {
    let item: HourlyWeather
    let tz: Int
    let showFeelsLike: Bool
    let useImperial: Bool

    var body: some View {
        VStack(spacing: 5) {
            Text(timeStr)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.85))
            Image(systemName: getWeatherIcon(for: item.weather.first?.icon ?? "01d"))
                .font(.system(size: 16)).symbolRenderingMode(.multicolor)
                .frame(width: 22, height: 20, alignment: .center)
            Text(tempStr)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundColor(showFeelsLike ? .sunGold : .white)
            Text(windStr)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.55))
        }
    }

    private var timeStr: String { Fmt.haLabel(unix: item.dt, tz: tz) }
    private var tempStr: String {
        let t = showFeelsLike ? item.feels_like : item.temp
        return useImperial ? "\((Int(t) * 9/5) + 32)°" : "\(Int(t))°"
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
    // Plain values — no @AppStorage in this view to avoid re-render during animation
    let myName:      String
    let partnerName: String
    let useImperial: Bool
    let showFeelsLike: Bool

    @State private var vibeVisible = false   // separate state to decouple from parent

    private var temp:      Double  { weather?.current.temp ?? 0 }
    private var feelsLike: Double  { weather?.current.feels_like ?? temp }
    private var wind:      Double  { weather?.current.wind_speed ?? 0 }
    private var iconCode:  String  { weather?.current.weather.first?.icon ?? "01d" }
    private var desc:      String  { weather?.current.weather.first?.description ?? "" }
    private var high: Double { Array((weather?.hourly ?? []).prefix(24)).map(\.temp).max() ?? temp }
    private var low:  Double { Array((weather?.hourly ?? []).prefix(24)).map(\.temp).min() ?? temp }
    private var localTime: String  { Fmt.localTime(tz: weather?.timezone_offset ?? 0) }
    private var displayName: String { isMe ? myName : partnerName }
    private var nameColor: Color    { isMe ? .skyBlue : .roseLight }
    private var hAlign: HorizontalAlignment { isMe ? .leading : .trailing }
    private var textAlign: TextAlignment    { isMe ? .leading : .trailing }

    var body: some View {
        HStack(spacing: 0) {
            if !isMe { iconButton; Spacer(minLength: 12) }

            ZStack(alignment: isMe ? .leading : .trailing) {
                weatherInfo
                    .opacity(vibeVisible ? 0 : 1)
                    .blur(radius: vibeVisible ? 6 : 0)
                    .scaleEffect(vibeVisible ? 0.95 : 1, anchor: isMe ? .leading : .trailing)

                if vibeVisible {
                    VibeCheckView(isMe: isMe, temp: temp, desc: desc,
                                  city: query.uppercased(), weather: weather,
                                  myName: myName, partnerName: partnerName)
                        .frame(maxWidth: 210, alignment: isMe ? .leading : .trailing)
                        .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: isMe ? .leading : .trailing)))
                }
            }

            if isMe { Spacer(minLength: 12); iconButton }
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .onChange(of: showVibe) { newVal in
            withAnimation(.easeOut(duration: 0.18)) { vibeVisible = newVal }
        }
    }

    private var iconButton: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            showVibe.toggle()
        }) {
            Image(systemName: getWeatherIcon(for: iconCode))
                .font(.system(size: 44))
                .symbolRenderingMode(.multicolor)
                .shadow(color: .black.opacity(0.15), radius: 4, x: 0, y: 2)
        }.buttonStyle(PlainButtonStyle())
    }

    private var weatherInfo: some View {
        VStack(alignment: hAlign, spacing: 5) {
            HStack(spacing: 4) {
                Text(displayName.uppercased())
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundColor(nameColor)
                Text("·").foregroundColor(.white.opacity(0.2))
                Text("\(query.uppercased()) · \(localTime)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.5)).tracking(0.5)
            }
            HStack(alignment: .center, spacing: 12) {
                if !isMe {
                    VStack(alignment: hAlign, spacing: 3) {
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
                if isMe {
                    VStack(alignment: hAlign, spacing: 3) {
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
            HStack(spacing: 3) {
                Image(systemName: "wind").font(.system(size: 9))
                Text(fmtWind(wind)).font(.system(size: 10, weight: .medium, design: .rounded))
            }.foregroundColor(.white.opacity(0.45))
        }
    }

    private func fmtTemp(_ t: Double) -> String { useImperial ? "\((Int(t) * 9/5) + 32)°" : "\(Int(t))°" }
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

    private var humidity:   Int    { weather?.daily.first?.humidity ?? 0 }
    private var uvi:        Double { weather?.daily.first?.uvi ?? 0 }
    private var rainChance: Int    { Int((weather?.daily.first?.pop ?? 0) * 100) }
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

    var body: some View {
        let vibe   = advice
        let hAlign = isMe ? HorizontalAlignment.leading : HorizontalAlignment.trailing
        let tAlign = isMe ? TextAlignment.leading       : TextAlignment.trailing

        VStack(alignment: hAlign, spacing: 8) {
            Text("VIBE CHECK")
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundColor(.roseLight).tracking(1)
            Text(vibe.text)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(.white).lineSpacing(2)
                .multilineTextAlignment(tAlign).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 5) {
                pill(icon: "humidity",     val: "\(humidity)%",    color: .auroMint)
                pill(icon: "sun.max.fill", val: "UV \(uviLabel)",  color: uviColor)
                pill(icon: "drop.fill",    val: "\(rainChance)%",  color: .skyBlue)
            }
            HStack(spacing: 4) {
                Image(systemName: "tshirt.fill").font(.system(size: 9))
                Text(outfit).font(.system(size: 10, weight: .semibold, design: .rounded))
            }
            .foregroundColor(.white.opacity(0.8))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Color.white.opacity(0.1)).clipShape(Capsule())

            if let action = vibe.action {
                Button(action: { sendText(message: loveNoteText) }) {
                    HStack(spacing: 5) { Text(action); Image(systemName: "paperplane.fill") }
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.roseLight.opacity(0.25)).foregroundColor(.white).clipShape(Capsule())
                }
            }
        }
    }

    private var advice: (text: String, action: String?) {
        let d    = desc.lowercased()
        let name = partnerName   // always refers to the person reading this card's partner
        // My card — about my own weather, action = tell partner about it
        if isMe {
            if d.contains("rain") { return ("Lo-fi & hot tea weather. ☕️ Stay cozy.", "Tell \(name) it's raining") }
            if d.contains("snow") { return ("Winter wonderland! ❄️ Warmest knits time.", "Share the snow with \(name)") }
            if temp < 0           { return ("Frosty out there! 🧣 Layer up.", "Tell \(name) it's freezing") }
            if temp > 30          { return ("Scorching! 🥵 Stay hydrated.", "Tell \(name) it's hot") }
            return ("Nice day here ✨ Wish \(name) was here.", "Share the vibe with \(name)") }
        // Partner's card — about partner's weather, action = check in on them
        else {
            if d.contains("rain") { return ("Raining for \(name). ☔️ A text would brighten their day.", "Send \(name) a rainy note") }
            if d.contains("snow") { return ("Snow day for \(name)! ❄️ Check if they're warm.", "Check in on \(name)") }
            if temp < 0           { return ("Freezing for \(name)! 🧤 Send some warmth.", "Send \(name) a warm hug") }
            if temp > 25          { return ("Hot day for \(name)! 🍦 Suggest an iced coffee.", "Suggest a cold drink") }
            return ("Lovely weather for \(name). ✨ Perfect time to FaceTime.", "FaceTime \(name)")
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
    let icon:        String
    let title:       String
    let value:       String
    let accentColor: Color
    let detail:      [(value: Double, label: String)]

    private var maxVal: Double { detail.map(\.value).max() ?? 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11, weight: .bold))
                Text(title).font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(0.5)
            }.foregroundColor(accentColor)

            Text(value)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundColor(.white)

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(detail.enumerated()), id: \.offset) { _, item in
                    let h = CGFloat(max(6, (item.value / max(maxVal, 1)) * 46))
                    VStack(spacing: 3) {
                        if item.value > 2 {
                            Text(shortVal(item.value))
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundColor(.white)
                                .lineLimit(1)
                        } else {
                            Spacer().frame(height: 12)
                        }
                        RoundedRectangle(cornerRadius: 4)
                            .fill(LinearGradient(colors: [accentColor, accentColor.opacity(0.35)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: 13, height: h)
                        Text(item.label)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.7))
                            .lineLimit(1).fixedSize()
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 14)
        .frame(width: 160, height: 160)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(accentColor.opacity(0.25), lineWidth: 1))
    }

    private func shortVal(_ v: Double) -> String {
        v >= 100 ? "\(Int(v))" : (v >= 10 ? "\(Int(v))" : String(format: "%.0f", v))
    }
}

// MARK: - AQI SQUARE
struct AQISquareView: View {
    let aqiValue: Int
    private var label: String {
        switch aqiValue { case 1: return "Good"; case 2: return "Fair"; case 3: return "Moderate";
        case 4: return "Poor"; case 5: return "Very Poor"; default: return "—" }
    }
    private var aqiColor: Color { getAQIColor(aqiValue) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "aqi.low").font(.system(size: 11, weight: .bold))
                Text("AIR QUALITY").font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(0.5)
            }.foregroundColor(aqiColor)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(aqiValue)/5")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text(label)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(aqiColor)
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(LinearGradient(colors: [.green, .yellow, .orange, .red, .purple],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(height: 5)
                        Circle().fill(Color.white)
                            .frame(width: 12, height: 12)
                            .shadow(color: .black.opacity(0.3), radius: 2)
                            .offset(x: (geo.size.width - 12) * CGFloat(max(0, aqiValue - 1)) / 4.0)
                    }
                }.frame(height: 12)
                HStack { Text("Low"); Spacer(); Text("High") }
                    .font(.system(size: 9, weight: .semibold)).foregroundColor(.white.opacity(0.5))
            }
        }
        .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 14)
        .frame(width: 160, height: 160)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(aqiColor.opacity(0.3), lineWidth: 1))
    }
}

// MARK: - DAY CARD
struct DayCardView: View {
    let myDaily:      DailyWeather
    let herDaily:     DailyWeather
    let offset:       Int
    let isToday:      Bool
    let activeMetric: ComparisonMetric
    let useImperial:  Bool   // passed in — no @AppStorage here

    private var match: Bool {
        getWeatherIcon(for: myDaily.weather.first?.icon ?? "") ==
        getWeatherIcon(for: herDaily.weather.first?.icon ?? "")
    }
    private func val(_ d: DailyWeather) -> String {
        switch activeMetric {
        case .temp:     return useImperial ? "\((Int(d.temp.day)*9/5)+32)°" : "\(Int(d.temp.day))°"
        case .rain:     return "\(Int((d.pop ?? 0)*100))%"
        case .wind:     return useImperial ? "\(Int(d.wind_speed*0.621371))mi" : "\(Int(d.wind_speed))km"
        case .uvi:      return String(format: "%.1f", d.uvi)
        case .humidity: return "\(d.humidity)%"
        }
    }
    private func hl(_ d: DailyWeather) -> String {
        let h = useImperial ? (Int(d.temp.max)*9/5)+32 : Int(d.temp.max)
        let l = useImperial ? (Int(d.temp.min)*9/5)+32 : Int(d.temp.min)
        return "H:\(h)° L:\(l)°"
    }
    private var accentColor: Color {
        switch activeMetric { case .temp: return .white; case .rain: return .skyBlue
        case .wind: return .sunGold; case .uvi: return .purple; case .humidity: return .auroMint }
    }
    private var diffStr: String {
        switch activeMetric {
        case .temp: let d = abs(Int(myDaily.temp.day) - Int(herDaily.temp.day)); return d > 0 ? "\(d)°" : ""
        case .rain: let d = abs(Int((myDaily.pop ?? 0)*100) - Int((herDaily.pop ?? 0)*100)); return d > 0 ? "\(d)%" : ""
        case .wind: let d = abs(Int(myDaily.wind_speed) - Int(herDaily.wind_speed)); return d > 0 ? "\(d)" : ""
        case .uvi:  let d = abs(myDaily.uvi - herDaily.uvi); return d > 0.1 ? String(format:"%.1f",d) : ""
        case .humidity: let d = abs(myDaily.humidity - herDaily.humidity); return d > 0 ? "\(d)%" : ""
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(isToday ? "Today" : getShortDay(from: myDaily.dt, offset: offset))
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundColor(isToday ? .roseLight : .white.opacity(0.45))
                .padding(.top, 12).padding(.bottom, 6)

            if match { Image(systemName: "heart.fill").font(.system(size: 7)).foregroundColor(.roseLight).padding(.bottom, 3) }
            else      { Spacer().frame(height: 10) }

            // Me
            side(icon: myDaily.weather.first?.icon ?? "01d", val: val(myDaily),
                 hl: activeMetric == .temp ? hl(myDaily) : nil)

            // Divider + diff
            ZStack {
                Divider().background(Color.white.opacity(0.08)).padding(.horizontal, 8)
                if !diffStr.isEmpty {
                    Text(diffStr).font(.system(size: 7, weight: .bold)).foregroundColor(accentColor.opacity(0.7))
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(Color.white.opacity(0.06)).clipShape(Capsule())
                }
            }.padding(.vertical, 6)

            // Partner
            side(icon: herDaily.weather.first?.icon ?? "01d", val: val(herDaily),
                 hl: activeMetric == .temp ? hl(herDaily) : nil)

            Spacer().frame(height: 12)
        }
        .frame(width: isToday ? 92 : 78)
        .background(match ? Color.roseLight.opacity(0.08) : (isToday ? Color.white.opacity(0.08) : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(match ? Color.roseLight.opacity(0.3) :
                    isToday ? Color.white.opacity(0.25) : Color.white.opacity(0.06),
                    lineWidth: isToday ? 1.5 : 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private func side(icon: String, val: String, hl: String?) -> some View {
        VStack(spacing: 3) {
            Image(systemName: getWeatherIcon(for: icon))
                .font(.system(size: 18)).symbolRenderingMode(.multicolor).frame(height: 22)
            Text(val)
                .font(.system(size: isToday ? 17 : 14, weight: .heavy, design: .rounded))
                .foregroundColor(accentColor)
            if let hl {
                Text(hl).font(.system(size: 8, weight: .semibold)).foregroundColor(.white.opacity(0.5))
            }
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

    // Moon progress 0–1 across the VISIBLE night window (sunset → nextSunrise).
    // Left edge of arc = sunset, right edge = nextSunrise, so the icon always
    // flows smoothly left → right as the night progresses — regardless of when
    // moonrise/moonset actually occur.
    private var moonProgress: Double {
        let nightStart = sunset
        let nightEnd   = nextSunrise > sunset ? nextSunrise : sunset + 43200
        let nightTotal = nightEnd - nightStart
        guard nightTotal > 0 else { return 0 }
        return max(0, min(1, (now - nightStart) / nightTotal))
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
        VStack(spacing: 8) {
            Text(title)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.4))

            // Arc
            GeometryReader { geo in
                ZStack {
                    // Sun arc — fades out at night
                    ArcShape(progress: sunProgress, accentColor: accentColor, bodyIcon: "sun.max.fill", bodyIconColor: .yellow)
                        .opacity(isNight ? 0 : 1)
                        .animation(.easeInOut(duration: 0.8), value: isNight)

                    // Moon arc — fades in at night
                    ArcShape(progress: moonProgress, accentColor: Color(red: 0.70, green: 0.82, blue: 1.00), bodyIcon: moonIcon, bodyIconColor: Color(red: 0.85, green: 0.92, blue: 1.00))
                        .opacity(isNight ? 1 : 0)
                        .animation(.easeInOut(duration: 0.8), value: isNight)
                }
            }
            .frame(height: 35)

            // Labels row
            if isNight {
                // Night: moonrise | illumination% | sunrise countdown
                HStack {
                    Text(fmtTime(moonrise))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.6))
                    Spacer()
                    Text("\(illumination)% lit")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundColor(Color(red: 0.75, green: 0.88, blue: 1.00).opacity(0.85))
                    Spacer()
                    Text(sunriseCountdown)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.6))
                }
                .padding(.horizontal, 10)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.6), value: isNight)
            } else {
                // Day: sunrise | moonset
                HStack {
                    Text(fmtTime(sunrise))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.6))
                    Spacer()
                    Text(fmtTime(sunset))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.6))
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

// Shared arc drawing — reused for both sun and moon
private struct ArcShape: View {
    var progress: Double
    var accentColor: Color
    var bodyIcon: String
    var bodyIconColor: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let r = min(w / 2, h)
            let cx = w / 2, cy = h
            let angle = Double.pi + (progress * Double.pi)

            ZStack {
                // Track
                Path { p in
                    p.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                             startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                }
                .stroke(style: StrokeStyle(lineWidth: 1, dash: [2]))
                .foregroundColor(.white.opacity(0.2))

                // Filled progress
                Path { p in
                    p.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                             startAngle: .degrees(180),
                             endAngle: .degrees(180 + (progress * 180)), clockwise: false)
                }
                .stroke(accentColor, lineWidth: 2)

                // Moving icon
                Image(systemName: bodyIcon)
                    .foregroundColor(bodyIconColor)
                    .font(.system(size: 12))
                    .position(
                        x: cx + CGFloat(cos(angle)) * r,
                        y: cy + CGFloat(sin(angle)) * r
                    )
            }
        }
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
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .background(
                ZStack {
                    Color.black.opacity(0.25)
                    severityColor.opacity(0.08)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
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
    @AppStorage("myName")      private var myName      = "Me"
    @AppStorage("partnerName") private var partnerName = "Them"

    var body: some View {
        ZStack {
            Color(red:0.06,green:0.07,blue:0.12).ignoresSafeArea()
            VStack(spacing:20) {
                HStack { Image(systemName:"aqi.low").foregroundColor(.auroMint); Text("Air Quality").font(.headline).foregroundColor(.white); Spacer() }
                ScrollView(showsIndicators:false) {
                    VStack(spacing:25) {
                        aqiBlock(name:myName, city:myCity, data:myAQIForecast, offset:myOffset, color:.skyBlue)
                        Divider().background(Color.white.opacity(0.1))
                        aqiBlock(name:partnerName, city:herCity, data:herAQIForecast, offset:herOffset, color:.roseLight)
                    }
                }
            }.padding(28)
        }
    }

    func aqiBlock(name:String, city:String, data:[AQIData], offset:Int, color:Color) -> some View {
        let aqi = data.first?.main.aqi ?? 2
        return VStack(alignment:.leading, spacing:12) {
            HStack(spacing:5) {
                Text(name.uppercased()).font(.caption).bold().foregroundColor(color)
                Text("·").foregroundColor(.white.opacity(0.3))
                Text(city.uppercased()).font(.caption2).foregroundColor(.white.opacity(0.5))
            }
            HStack(alignment:.firstTextBaseline) {
                Text("\(aqi)/5").font(.system(.title, design:.rounded).bold()).foregroundColor(getAQIColor(aqi))
                Spacer(); Text(getAQIText(aqi)).font(.headline).foregroundColor(.white)
            }
            AQIChart(data:Array(data.prefix(12)), offset:offset)
            if let c = data.first?.components {
                let cols=[GridItem(.flexible()),GridItem(.flexible()),GridItem(.flexible())]
                LazyVGrid(columns:cols, spacing:8) {
                    comp(n:"PM2.5", v: c["pm2_5"] ?? 0); comp(n:"PM10", v: c["pm10"] ?? 0)
                    comp(n:"O₃",   v: c["o3"]    ?? 0); comp(n:"NO₂",  v: c["no2"]  ?? 0)
                    comp(n:"SO₂",  v: c["so2"]   ?? 0); comp(n:"CO",   v: c["co"]   ?? 0)
                }
            }
        }
        .padding(18).background(Color.white.opacity(0.05)).cornerRadius(18)
        .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.white.opacity(0.08), lineWidth:1))
    }

    func comp(n:String, v:Double) -> some View {
        VStack(alignment:.leading, spacing:2) {
            Text(n).font(.system(size:8)).bold().foregroundColor(.white.opacity(0.4))
            Text(String(format:"%.1f",v)).font(.system(size:12,weight:.bold)).foregroundColor(.white)
            Text("μg/m³").font(.system(size:6)).foregroundColor(.white.opacity(0.3))
        }.padding(8).frame(maxWidth:.infinity, alignment:.leading).background(Color.white.opacity(0.04)).cornerRadius(8)
    }
}

struct AQIChart: View {
    let data:[AQIData]; let offset:Int
    var chartData:[AQIData] { Array(data.prefix(12)) }
    var xVals:[Date] { chartData.enumerated().compactMap { i,item in i%3==0 ? shiftedDate(unix:item.dt,offset:offset):nil } }
    var body: some View {
        if chartData.isEmpty {
            Text("No data").font(.system(size:11)).foregroundColor(.white.opacity(0.3))
                .frame(maxWidth:.infinity).frame(height:90)
        } else {
            Chart(chartData, id:\.dt) { item in
                let d = shiftedDate(unix:item.dt, offset:offset)
                let a = item.main.aqi
                let c = getAQIColor(a)
                AreaMark(x:.value("T",d), y:.value("AQI", Double(a)))
                    .foregroundStyle(LinearGradient(colors:[c.opacity(0.40),.clear], startPoint:.top, endPoint:.bottom))
                    .interpolationMethod(.monotone)
                LineMark(x:.value("T",d), y:.value("AQI", Double(a)))
                    .foregroundStyle(c)
                    .lineStyle(StrokeStyle(lineWidth:2.5, lineCap:.round))
                    .interpolationMethod(.monotone)
                PointMark(x:.value("T",d), y:.value("AQI", Double(a)))
                    .foregroundStyle(c)
                    .symbolSize(20)
            }
            .frame(height:90).chartYScale(domain:0...6)
            .chartPlotStyle { $0.background(Color.white.opacity(0.02)).cornerRadius(8) }
            .chartYAxis { AxisMarks(values:[1,2,3,4,5]) { v in
                AxisGridLine(stroke:StrokeStyle(lineWidth:0.5,dash:[3])).foregroundStyle(Color.white.opacity(0.07))
                AxisValueLabel { if let n=v.as(Int.self) { Text("\(n)").font(.system(size:9)).foregroundColor(.white.opacity(0.4)) } }
            }}
            .chartXAxis { AxisMarks(values:xVals) { v in
                if let d=v.as(Date.self) {
                    AxisValueLabel(anchor:.top) {
                        Text(getChartTime(d)).font(.system(size:9,weight:.bold)).foregroundStyle(.white.opacity(0.5)).fixedSize()
                    }
                }
            }}
        }
    }
}

struct RainDetailSheet: View {
    let myCity:String; let herCity:String
    let myForecast:[HourlyWeather]; let herForecast:[HourlyWeather]
    let myOffset:Int; let herOffset:Int
    @AppStorage("myName")      private var myName      = "Me"
    @AppStorage("partnerName") private var partnerName = "Them"
    var body: some View {
        ZStack {
            Color(red:0.06,green:0.07,blue:0.12).ignoresSafeArea()
            VStack(spacing:20) {
                HStack { Image(systemName:"drop.fill").foregroundColor(.skyBlue); Text("Rain Forecast").font(.headline).foregroundColor(.white); Spacer() }
                ScrollView(showsIndicators:false) {
                    VStack(spacing:20) {
                        chartBlock(name:myName, city:myCity, forecast:myForecast, offset:myOffset, color:.skyBlue)
                        chartBlock(name:partnerName, city:herCity, forecast:herForecast, offset:herOffset, color:.roseLight)
                    }
                }
            }.padding(28)
        }
    }
    func chartBlock(name:String, city:String, forecast:[HourlyWeather], offset:Int, color:Color) -> some View {
        let maxR = forecast.prefix(12).compactMap{$0.pop}.max() ?? 0
        return VStack(alignment:.leading, spacing:12) {
            HStack(spacing:5) {
                Text(name.uppercased()).font(.caption).bold().foregroundColor(color)
                Text("·").foregroundColor(.white.opacity(0.3))
                Text(city.uppercased()).font(.caption2).foregroundColor(.white.opacity(0.5))
                Spacer()
                Text(maxR > 0 ? "Rain Expected" : "Clear Skies").font(.caption2).bold().foregroundColor(maxR > 0 ? .skyBlue : .white.opacity(0.3))
            }
            RainChart(forecast:Array(forecast.prefix(12)), offset:offset)
        }.padding(18).background(Color.white.opacity(0.05)).cornerRadius(18)
         .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.white.opacity(0.08),lineWidth:1))
    }
}

struct RainChart: View {
    let forecast:[HourlyWeather]; let offset:Int
    var data:[HourlyWeather] { Array(forecast.prefix(12)) }
    var xVals:[Date] { data.enumerated().compactMap { i,item in i%3==0 ? shiftedDate(unix:item.dt,offset:offset):nil } }
    var body: some View {
        Chart(data, id:\.dt) { item in
            let d=shiftedDate(unix:item.dt,offset:offset); let p=(item.pop ?? 0)*100
            AreaMark(x:.value("T",d),y:.value("R",p)).foregroundStyle(LinearGradient(stops:[.init(color:.skyBlue.opacity(0.5),location:0),.init(color:.skyBlue.opacity(0.05),location:1)],startPoint:.top,endPoint:.bottom)).interpolationMethod(.catmullRom)
            LineMark(x:.value("T",d),y:.value("R",p)).foregroundStyle(Color.skyBlue).lineStyle(StrokeStyle(lineWidth:2.5,lineCap:.round)).interpolationMethod(.catmullRom)
        }
        .frame(height:140).chartYScale(domain:0...100)
        .chartPlotStyle { $0.background(Color.white.opacity(0.02)).cornerRadius(8) }
        .chartYAxis { AxisMarks(values:[0,25,50,75,100]) { v in
            AxisGridLine(stroke:StrokeStyle(lineWidth:0.5,dash:[3])).foregroundStyle(Color.white.opacity(0.07))
            AxisValueLabel { if let n=v.as(Int.self) { Text("\(n)%").font(.system(size:9)).foregroundColor(.white.opacity(0.4)) } }
        }}
        .chartXAxis { AxisMarks(values:xVals) { v in if let d=v.as(Date.self) { AxisValueLabel(anchor:.top) { Text(getChartTime(d)).font(.system(size:9,weight:.bold)).foregroundStyle(.white.opacity(0.5)).fixedSize() } } }}
    }
}

struct WindDetailSheet: View {
    let myCity:String; let herCity:String
    let myForecast:[HourlyWeather]; let herForecast:[HourlyWeather]
    let myOffset:Int; let herOffset:Int
    @AppStorage("myName")      private var myName      = "Me"
    @AppStorage("partnerName") private var partnerName = "Them"
    var body: some View {
        ZStack {
            Color(red:0.06,green:0.07,blue:0.12).ignoresSafeArea()
            VStack(spacing:20) {
                HStack { Image(systemName:"wind").foregroundColor(.sunGold); Text("Wind Forecast").font(.headline).foregroundColor(.white); Spacer() }
                ScrollView(showsIndicators:false) {
                    VStack(spacing:20) {
                        chartBlock(name:myName, city:myCity, forecast:myForecast, offset:myOffset, color:.sunGold)
                        chartBlock(name:partnerName, city:herCity, forecast:herForecast, offset:herOffset, color:.roseLight)
                    }
                }
            }.padding(28)
        }
    }
    func chartBlock(name:String, city:String, forecast:[HourlyWeather], offset:Int, color:Color) -> some View {
        VStack(alignment:.leading, spacing:12) {
            HStack(spacing:5) {
                Text(name.uppercased()).font(.caption).bold().foregroundColor(color)
                Text("·").foregroundColor(.white.opacity(0.3))
                Text(city.uppercased()).font(.caption2).foregroundColor(.white.opacity(0.5))
            }
            WindChart(forecast:Array(forecast.prefix(12)), offset:offset)
        }.padding(18).background(Color.white.opacity(0.05)).cornerRadius(18)
         .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.white.opacity(0.08),lineWidth:1))
    }
}

struct WindChart: View {
    let forecast:[HourlyWeather]; let offset:Int
    @AppStorage("useFahrenheit") private var useImperial=false
    var data:[HourlyWeather] { Array(forecast.prefix(12)) }
    var xVals:[Date] { data.enumerated().compactMap { i,item in i%3==0 ? shiftedDate(unix:item.dt,offset:offset):nil } }
    var body: some View {
        Chart(data, id:\.dt) { item in
            let d=shiftedDate(unix:item.dt,offset:offset)
            let w=useImperial ? item.wind_speed*0.621371 : item.wind_speed
            AreaMark(x:.value("T",d),y:.value("W",w)).foregroundStyle(LinearGradient(colors:[Color.sunGold.opacity(0.4),.clear],startPoint:.top,endPoint:.bottom)).interpolationMethod(.catmullRom)
            LineMark(x:.value("T",d),y:.value("W",w)).foregroundStyle(Color.sunGold).lineStyle(StrokeStyle(lineWidth:2.5,lineCap:.round)).interpolationMethod(.catmullRom)
        }
        .frame(height:140)
        .chartPlotStyle { $0.background(Color.white.opacity(0.02)).cornerRadius(8) }
        .chartYAxis { AxisMarks { v in
            AxisGridLine(stroke:StrokeStyle(lineWidth:0.5,dash:[3])).foregroundStyle(Color.white.opacity(0.07))
            AxisValueLabel { if let n=v.as(Int.self) { Text("\(n)").font(.system(size:9)).foregroundColor(.white.opacity(0.4)) } }
        }}
        .chartXAxis { AxisMarks(values:xVals) { v in if let d=v.as(Date.self) { AxisValueLabel(anchor:.top) { Text(getChartTime(d)).font(.system(size:9,weight:.bold)).foregroundStyle(.white.opacity(0.5)).fixedSize() } } }}
    }
}

// MARK: - SETTINGS
struct SettingsView: View {
    @ObservedObject var weatherService: WeatherService
    @AppStorage("useFahrenheit")       private var useImperial           = false
    @AppStorage("liveActivityEnabled") private var isLiveActivityEnabled = true
    @AppStorage("myName")              private var storedMyName          = "Me"
    @AppStorage("partnerName")         private var storedPartnerName     = "Them"
    @State private var myDraft      = ""
    @State private var partnerDraft = ""

    var body: some View {
        NavigationStack {
            List {
                Section("People") {
                    HStack {
                        Label("Your Name", systemImage: "person.fill")
                        Spacer()
                        TextField("Your name", text: $myDraft)
                            .multilineTextAlignment(.trailing).foregroundColor(.skyBlue).frame(width:130)
                            .onSubmit { commit() }
                    }
                    HStack {
                        Label("Partner's Name", systemImage: "heart.fill")
                        Spacer()
                        TextField("Their name", text: $partnerDraft)
                            .multilineTextAlignment(.trailing).foregroundColor(.roseLight).frame(width:130)
                            .onSubmit { commit() }
                    }
                }
                Section("Preferences") {
                    Toggle(isOn: $useImperial) {
                        Label(useImperial ? "Imperial (°F, mph)" : "Metric (°C, km/h)", systemImage:"thermometer.medium")
                    }
                    Toggle(isOn: $isLiveActivityEnabled) {
                        Label("Live Activity", systemImage:"apps.iphone.badge.plus")
                    }.onChange(of: isLiveActivityEnabled) { _ in weatherService.updateLiveActivity() }
                }
                Section("About") {
                    HStack { Text("Version"); Spacer(); Text("1.0.0").foregroundColor(.gray) }
                }
            }
            .navigationTitle("Settings")
            .onAppear { myDraft = storedMyName; partnerDraft = storedPartnerName }
            .onDisappear { commit() }
        }
    }
    private func commit() {
        let a = myDraft.trimmingCharacters(in:.whitespaces)
        let b = partnerDraft.trimmingCharacters(in:.whitespaces)
        if !a.isEmpty { storedMyName = a }
        if !b.isEmpty { storedPartnerName = b }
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
    @FocusState private var focused:    Bool

    var body: some View {
        VStack(spacing: 0) {
            Text("Search Cities").font(.title2.bold()).foregroundColor(.white).padding(.top,20).padding(.bottom,12)
            HStack {
                Image(systemName:"magnifyingglass").foregroundColor(.white.opacity(0.6))
                TextField("Search city...", text:$completer.searchQuery)
                    .foregroundColor(.white).focused($focused).autocorrectionDisabled().textInputAutocapitalization(.words)
                if !completer.searchQuery.isEmpty {
                    Button { completer.searchQuery=""; focused=true } label: {
                        Image(systemName:"xmark.circle.fill").foregroundColor(.white.opacity(0.4))
                    }
                }
            }
            .padding(14).background(Color.white.opacity(0.08)).cornerRadius(14).padding(.horizontal,16).padding(.bottom,8)

            List {
                if completer.searchQuery.isEmpty {
                    if !weatherService.favoriteLocations.isEmpty {
                        Section(header:Text("FAVORITES").font(.caption).bold().foregroundColor(.white.opacity(0.4))) {
                            ForEach(weatherService.favoriteLocations, id:\.self) { cityRow($0) }
                        }
                    }
                    if !weatherService.recentSearches.isEmpty {
                        Section(header:HStack {
                            Text("RECENT").font(.caption).bold().foregroundColor(.white.opacity(0.4))
                            Spacer()
                            Button("Clear") { weatherService.clearRecentSearches() }.font(.caption).bold().foregroundColor(.roseLight)
                        }) {
                            ForEach(weatherService.recentSearches, id:\.self) { cityRow($0) }
                                .onDelete { weatherService.recentSearches.remove(atOffsets:$0) }
                        }
                    }
                } else {
                    Section {
                        ForEach(completer.completions, id:\.title) { r in
                            Button("\(r.title), \(r.subtitle)") {
                                let full="\(r.title), \(r.subtitle)"
                                weatherService.addRecentSearch(full)
                                pendingCity=r.title; fullSearch=full; showSheet=true
                            }.listRowBackground(Color.white.opacity(0.04)).foregroundColor(.white)
                        }
                    }
                }
            }.listStyle(InsetGroupedListStyle()).scrollContentBackground(.hidden)
        }
        .background(Color(red:0.06,green:0.07,blue:0.12).ignoresSafeArea())
        .sheet(isPresented:$showSheet) {
            CityActionSheet(city:pendingCity, full:fullSearch,
                            myQ:$mySearchQuery, herQ:$herSearchQuery,
                            tab:$selectedTab, shown:$showSheet,
                            service:weatherService) {
                completer.searchQuery=""
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to:nil, from:nil, for:nil)
            }
            .presentationDetents([.height(300)]).presentationDragIndicator(.hidden)
        }
    }

    @ViewBuilder func cityRow(_ city:String) -> some View {
        HStack {
            Button { pendingCity=city.components(separatedBy:",").first ?? city; fullSearch=city; showSheet=true }
                label: { Text(city).foregroundColor(.white) }
            Spacer()
            Button { UIImpactFeedbackGenerator(style:.medium).impactOccurred(); weatherService.toggleFavorite(city) }
                label: { Image(systemName:weatherService.favoriteLocations.contains(city) ? "star.fill":"star")
                    .foregroundColor(weatherService.favoriteLocations.contains(city) ? .sunGold:.white.opacity(0.3)) }
                .buttonStyle(PlainButtonStyle())
        }.listRowBackground(Color.white.opacity(0.04))
    }
}

// MARK: - CITY ACTION SHEET
struct CityActionSheet: View {
    let city:String; let full:String
    @Binding var myQ:String; @Binding var herQ:String
    @Binding var tab:Int; @Binding var shown:Bool
    @ObservedObject var service:WeatherService
    let onSet:()->Void
    @AppStorage("myName")      private var myName      = "Me"
    @AppStorage("partnerName") private var partnerName = "Them"

    var body: some View {
        VStack(spacing:20) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width:36,height:4).padding(.top,12)
            Text(city).font(.system(size:22,weight:.heavy,design:.rounded)).foregroundColor(.white)
            VStack(spacing:10) {
                btn("\(myName)'s City","person.fill",.skyBlue) { myQ=city; Task { await service.updateCity(cityName:full,isMe:true) }; onSet(); tab=0; shown=false }
                btn("\(partnerName)'s City","heart.fill",.roseLight) { herQ=city; Task { await service.updateCity(cityName:full,isMe:false) }; onSet(); tab=0; shown=false }
                if !service.favoriteLocations.contains(full) {
                    btn("Save to Favorites","star.fill",.sunGold) { service.toggleFavorite(full); shown=false }
                }
            }.padding(.horizontal,20)
            Spacer()
        }.background(Color(red:0.06,green:0.07,blue:0.12).ignoresSafeArea())
    }

    @ViewBuilder func btn(_ t:String,_ i:String,_ c:Color,_ a:@escaping()->Void) -> some View {
        Button(action:a) {
            HStack(spacing:14) {
                Image(systemName:i).font(.system(size:16)).foregroundColor(c).frame(width:22)
                Text(t).font(.system(size:15,weight:.bold,design:.rounded)).foregroundColor(.white)
                Spacer()
                Image(systemName:"chevron.right").font(.system(size:12,weight:.bold)).foregroundColor(.white.opacity(0.25))
            }
            .padding(16).background(Color.white.opacity(0.06)).cornerRadius(18)
            .overlay(RoundedRectangle(cornerRadius:18).stroke(c.opacity(0.2),lineWidth:1))
        }
    }
}

// MARK: - LOCATION COMPLETER
class LocationSearchCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var searchQuery = "" {
        didSet {
            if searchQuery.isEmpty { completions.removeAll(); completer.queryFragment="" }
            else { completer.queryFragment=searchQuery }
        }
    }
    @Published var completions:[MKLocalSearchCompletion]=[]
    private var completer=MKLocalSearchCompleter()
    override init() { super.init(); completer.delegate=self; completer.resultTypes = .address }
    func completerDidUpdateResults(_ c:MKLocalSearchCompleter) { completions=c.results }
    func completer(_ c:MKLocalSearchCompleter,didFailWithError e:Error) {}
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
struct OnboardingView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery:  String
    @Binding var herSearchQuery: String
    let onDone: () -> Void

    @AppStorage("myName")      private var myName      = "Me"
    @AppStorage("partnerName") private var partnerName = "Them"

    @State private var step        = 0   // 0 = welcome, 1 = your info, 2 = partner info, 3 = done
    @State private var nameDraft   = ""
    @State private var cityDraft   = ""
    @State private var isLoading   = false
    @State private var starOffset: CGFloat = 0

    var body: some View {
        ZStack {
            // Deep space background
            LinearGradient(colors: [
                Color(red: 0.04, green: 0.04, blue: 0.14),
                Color(red: 0.10, green: 0.05, blue: 0.18),
                Color(red: 0.04, green: 0.06, blue: 0.16)
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
            .ignoresSafeArea()

            // Floating stars
            Canvas { ctx, size in
                let positions: [(CGFloat, CGFloat, CGFloat)] = [
                    (0.12,0.08,1.5),(0.88,0.12,1.0),(0.25,0.22,1.2),(0.70,0.18,0.8),
                    (0.45,0.05,1.8),(0.60,0.30,1.1),(0.15,0.45,0.9),(0.80,0.40,1.3),
                    (0.35,0.55,1.0),(0.90,0.55,1.5),(0.05,0.70,1.2),(0.55,0.65,0.7),
                    (0.75,0.72,1.4),(0.20,0.80,1.0),(0.50,0.88,1.6),(0.92,0.82,0.9)
                ]
                for (fx, fy, r) in positions {
                    let x = fx * size.width
                    let y = fy * size.height + starOffset.truncatingRemainder(dividingBy: size.height)
                    let rect = CGRect(x: x-r, y: y-r, width: r*2, height: r*2)
                    ctx.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.6)))
                }
            }
            .ignoresSafeArea()
            .onAppear {
                withAnimation(.linear(duration: 20).repeatForever(autoreverses: false)) {
                    starOffset = 400
                }
            }

            // Moon glow
            Circle()
                .fill(RadialGradient(colors: [Color.roseLight.opacity(0.15), .clear],
                                     center: .center, startRadius: 0, endRadius: 200))
                .frame(width: 400, height: 400)
                .offset(x: 80, y: -250)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()
                stepContent
                Spacer()
                stepDots
                    .padding(.bottom, 50)
            }
            .padding(.horizontal, 32)
        }
    }

    @ViewBuilder var stepContent: some View {
        switch step {
        case 0: welcomeStep
        case 1: infoStep(isMe: true)
        case 2: infoStep(isMe: false)
        default: readyStep
        }
    }

    var welcomeStep: some View {
        VStack(spacing: 28) {
            Text("🌙")
                .font(.system(size: 72))
                .shadow(color: .roseLight.opacity(0.4), radius: 20)

            VStack(spacing: 12) {
                Text("OurSky")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("One sky. Two cities.\nOne love.")
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }

            nextButton(label: "Let's set it up →") { step = 1 }
        }
    }

    func infoStep(isMe: Bool) -> some View {
        let accent: Color = isMe ? .skyBlue : .roseLight
        let emoji  = isMe ? "🏠" : "💛"
        let title  = isMe ? "Your side of the sky" : "\(myName.isEmpty ? "Your partner's" : myName + "'s") side"
        let namePH = isMe ? "Your first name" : "Their first name"
        let cityPH = isMe ? "Your city" : "Their city"

        return VStack(spacing: 28) {
            Text(emoji).font(.system(size: 56))
            VStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text(isMe ? "So we know who's who." : "So you always feel close.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 14) {
                onboardingField(placeholder: namePH, text: $nameDraft,
                                icon: "person.fill", accent: accent)
                onboardingField(placeholder: cityPH, text: $cityDraft,
                                icon: "location.fill", accent: accent)
            }

            nextButton(label: isMe ? "Next →" : "Almost there →", loading: isLoading) {
                guard !nameDraft.trimmingCharacters(in: .whitespaces).isEmpty,
                      !cityDraft.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                isLoading = true
                let name = nameDraft.trimmingCharacters(in: .whitespaces)
                let city = cityDraft.trimmingCharacters(in: .whitespaces)
                if isMe {
                    myName       = name
                    mySearchQuery = city
                } else {
                    partnerName   = name
                    herSearchQuery = city
                }
                Task {
                    await weatherService.updateCity(cityName: city, isMe: isMe)
                    await MainActor.run {
                        isLoading  = false
                        nameDraft  = ""
                        cityDraft  = ""
                        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { step += 1 }
                    }
                }
            }
        }
        .onAppear { nameDraft = ""; cityDraft = "" }
    }

    var readyStep: some View {
        VStack(spacing: 28) {
            Text("☁️✨")
                .font(.system(size: 64))

            VStack(spacing: 12) {
                Text("You're all set")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("\(myName) & \(partnerName) —\nnow sharing the same sky.")
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }

            nextButton(label: "Open OurSky ☀️") {
                withAnimation(.easeOut(duration: 0.5)) { onDone() }
            }
        }
    }

    var stepDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { i in
                Circle()
                    .fill(i == step ? Color.white : Color.white.opacity(0.2))
                    .frame(width: i == step ? 8 : 5, height: i == step ? 8 : 5)
                    .animation(.spring(response: 0.3), value: step)
            }
        }
    }

    func onboardingField(placeholder: String, text: Binding<String>,
                         icon: String, accent: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(accent)
                .frame(width: 20)
            TextField(placeholder, text: text)
                .foregroundColor(.white)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.words)
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(accent.opacity(0.3), lineWidth: 1))
    }

    func nextButton(label: String, loading: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if loading {
                    ProgressView().tint(.black)
                } else {
                    Text(label)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Color.white)
            .foregroundColor(.black)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .disabled(loading)
    }
}

// MARK: - MOON PHASE CARD
struct MoonPhaseCard: View {
    let myPhase:      Double   // 0.0–1.0 from OpenWeather
    let herPhase:     Double
    let myName:       String
    let partnerName:  String
    let myCity:       String
    let herCity:      String

    // Moon phase 0/1 = new, 0.25 = first quarter, 0.5 = full, 0.75 = last quarter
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

    private func moonEmoji(_ p: Double) -> String {
        switch p {
        case 0..<0.03, 0.97...1.0: return "🌑"
        case 0.03..<0.22:          return "🌒"
        case 0.22..<0.28:          return "🌓"
        case 0.28..<0.47:          return "🌔"
        case 0.47..<0.53:          return "🌕"
        case 0.53..<0.72:          return "🌖"
        case 0.72..<0.78:          return "🌗"
        default:                   return "🌘"
        }
    }

    private var isSameMoon: Bool { abs(myPhase - herPhase) < 0.06 }
    private var isFullMoon: Bool { myPhase > 0.47 && myPhase < 0.53 }
    private var isNewMoon:  Bool { myPhase < 0.03 || myPhase > 0.97 }

    private var romanticCopy: String {
        if isSameMoon && isFullMoon {
            return "You're both under the same full moon tonight. Step outside — \(partnerName) is watching it too. 🌕"
        }
        if isSameMoon && isNewMoon {
            return "A new moon for both of you. New beginnings, shared intentions. 🌑"
        }
        if isSameMoon {
            return "Same moon, different cities. \(myName) & \(partnerName) sharing the same \(phaseName(myPhase).lowercased()) tonight. 🌙"
        }
        return "\(myName) sees a \(phaseName(myPhase).lowercased()) — \(partnerName) has a \(phaseName(herPhase).lowercased()). Different skies, same love. 🌙"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 6) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(red: 0.7, green: 0.75, blue: 1.0))
                Text("TONIGHT'S MOON")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                    .tracking(1.5)
            }

            // Two moon glyphs
            HStack(spacing: 0) {
                VStack(spacing: 6) {
                    Text(moonEmoji(myPhase))
                        .font(.system(size: 42))
                        .shadow(color: Color(red: 0.9, green: 0.9, blue: 1.0).opacity(0.5), radius: 10)
                    Text(phaseName(myPhase))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(.skyBlue)
                    Text(myCity.uppercased())
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.4))
                }
                .frame(maxWidth: .infinity)

                // Shared or different indicator
                VStack(spacing: 4) {
                    if isSameMoon {
                        Image(systemName: "heart.fill")
                            .foregroundColor(.roseLight)
                            .font(.system(size: 14))
                        Text("same\nmoon")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(.roseLight.opacity(0.8))
                            .multilineTextAlignment(.center)
                    } else {
                        Image(systemName: "arrow.left.arrow.right")
                            .foregroundColor(.white.opacity(0.2))
                            .font(.system(size: 12))
                    }
                }
                .frame(width: 60)

                VStack(spacing: 6) {
                    Text(moonEmoji(herPhase))
                        .font(.system(size: 42))
                        .shadow(color: Color(red: 1.0, green: 0.85, blue: 0.95).opacity(0.5), radius: 10)
                    Text(phaseName(herPhase))
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(.roseLight)
                    Text(herCity.uppercased())
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.4))
                }
                .frame(maxWidth: .infinity)
            }

            // Romantic copy
            Text(romanticCopy)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.75))
                .lineSpacing(3)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 4)
        }
        .padding(.horizontal, 20).padding(.vertical, 20)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(Color(red: 0.6, green: 0.65, blue: 1.0).opacity(0.2), lineWidth: 1))
    }
}

// MARK: - DISTANCE PILL
struct DistancePill: View {
    let label: String
    let onTap: () -> Void
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 6) {
            // Pulsing heartbeat dot
            ZStack {
                Circle()
                    .fill(Color.roseLight.opacity(0.3))
                    .frame(width: 14, height: 14)
                    .scaleEffect(pulse ? 1.6 : 1)
                    .opacity(pulse ? 0 : 0.6)
                Circle()
                    .fill(Color.roseLight)
                    .frame(width: 6, height: 6)
            }
            .onAppear {
                withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) {
                    pulse = true
                }
            }

            Text(label)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.6))

            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(.white.opacity(0.35))
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .onTapGesture { onTap() }
    }
}

// MARK: - SKELETON LOADING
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
func getWeatherIcon(for code:String)->String {
    switch code { case "01d": return "sun.max.fill"; case "01n": return "moon.stars.fill"
    case "02d": return "cloud.sun.fill"; case "02n": return "cloud.moon.fill"
    case "03d","03n","04d","04n": return "cloud.fill"
    case "09d","09n": return "cloud.drizzle.fill"
    case "10d": return "cloud.sun.rain.fill"; case "10n": return "cloud.moon.rain.fill"
    case "11d","11n": return "cloud.bolt.rain.fill"
    case "13d","13n": return "snowflake"; case "50d","50n": return "cloud.fog.fill"
    default: return "cloud.sun.fill" }
}
func getAQIColor(_ a:Int)->Color { switch a { case 1: return .green; case 2: return Color(red:0.6,green:0.9,blue:0.2); case 3: return .yellow; case 4: return .orange; case 5: return .red; default: return .gray } }
func getAQIText(_ a:Int)->String { switch a { case 1: return "Good"; case 2: return "Fair"; case 3: return "Moderate"; case 4: return "Poor"; case 5: return "Very Poor"; default: return "—" } }
func getShortDay(from unix:TimeInterval,offset:Int)->String { Fmt.shortDay(unix: unix, tz: offset) }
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
    // 50d — mist/fog: warm hazy cream-grey
    if icon.contains("50") {
        return isTop ? Color(red:0.58,green:0.62,blue:0.70) : Color(red:0.74,green:0.76,blue:0.82)
    }
    // fallback
    return isTop ? Color(red:0.28,green:0.52,blue:0.80) : Color(red:0.52,green:0.72,blue:0.94)
}
struct Line: Shape {
    func path(in rect:CGRect)->Path { var p=Path();p.move(to:.init(x:0,y:rect.midY));p.addLine(to:.init(x:rect.width,y:rect.midY));return p }
}
