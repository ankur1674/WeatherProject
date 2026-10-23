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

// MARK: - SETTINGS
enum WeatherSource: String, CaseIterable {
    case weatherKit   = "weather_kit"
    case openMeteo    = "open_meteo"
    case google       = "google_weather"
    case metNorway    = "met_norway"

    var displayName: String {
        switch self {
        case .weatherKit:  return "WeatherKit"
        case .openMeteo:   return "Open-Meteo"
        case .google:      return "Google Weather"
        case .metNorway:   return "MET Norway"
        }
    }
    var description: String {
        switch self {
        case .weatherKit:  return "Apple Weather — most accurate, native"
        case .openMeteo:   return "HRRR + GFS, free, no API key"
        case .google:      return "Google Maps Platform forecast"
        case .metNorway:   return "yr.no model, free, best in Europe"
        }
    }
    var icon: String {
        switch self {
        case .weatherKit:  return "apple.logo"
        case .openMeteo:   return "antenna.radiowaves.left.and.right"
        case .google:      return "globe"
        case .metNorway:   return "mountain.2.fill"
        }
    }
    var gradient: LinearGradient {
        switch self {
        case .weatherKit:  return LinearGradient(colors: [Color(red:0.4,green:0.7,blue:1.0), Color(red:0.2,green:0.5,blue:0.9)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .openMeteo:   return LinearGradient(colors: [Color(red:0.3,green:0.8,blue:0.6), Color(red:0.2,green:0.6,blue:0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .google:      return LinearGradient(colors: [Color(red:0.95,green:0.75,blue:0.3), Color(red:0.9,green:0.5,blue:0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .metNorway:   return LinearGradient(colors: [Color(red:0.55,green:0.6,blue:0.95), Color(red:0.4,green:0.4,blue:0.85)], startPoint: .topLeading, endPoint: .bottomTrailing)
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
    @AppStorage("pressureUnit")          private var pressureUnit          = ""
    private var pressureInHg: Bool { pressureUnit.isEmpty ? useImperial : pressureUnit == "inHg" }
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
    @State private var showPaywall = false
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

                        settingsToggleCard(
                            icon: "gauge.with.dots.needle.33percent",
                            iconColor: myAccent,
                            title: "Pressure in inHg",
                            subtitle: pressureInHg ? "29.92 inHg" : "1013 hPa",
                            isOn: Binding(get: { pressureInHg },
                                          set: { pressureUnit = $0 ? "inHg" : "hPa" })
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
                            ? "Free, no API key. HRDPS in Canada, HRRR in the US. Alerts from Apple Weather."
                            : selectedSource == .google
                            ? "Forecast & alerts from Google. Widgets and Watch use Open-Meteo."
                            : selectedSource == .metNorway
                            ? "Data from MET Norway (CC BY 4.0). Alerts from Apple Weather. Widgets and Watch use Open-Meteo."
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
                    } else {
                        VStack(spacing: 10) {
                            settingsSectionLabel("PREMIUM", icon: "sparkles")
                                .padding(.horizontal, 4)

                            VStack(spacing: 0) {
                                Button(action: {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    showPaywall = true
                                }) {
                                    HStack(spacing: 16) {
                                        ZStack {
                                            Circle()
                                                .fill(LinearGradient(
                                                    colors: [Color(red: 0.65, green: 0.35, blue: 1.0),
                                                             Color(red: 0.40, green: 0.65, blue: 1.0)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
                                                .frame(width: 44, height: 44)
                                            Image(systemName: "sparkles")
                                                .font(.system(size: 18, weight: .semibold))
                                                .foregroundColor(.white)
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text("Upgrade to Premium")
                                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                                .foregroundColor(.white)
                                            Text("Unlock everything below")
                                                .font(.system(size: 12, design: .rounded))
                                                .foregroundColor(.white.opacity(0.45))
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(.white.opacity(0.3))
                                    }
                                    .padding(14)
                                }
                                .buttonStyle(PressableCard())

                                Divider().background(Color.white.opacity(0.07)).padding(.horizontal, 14)
                                appRow(icon: "brain.head.profile", iconColor: Color(red: 0.65, green: 0.35, blue: 1.0),
                                       title: "AI Vibe Check", chevron: false)
                                Divider().background(Color.white.opacity(0.07)).padding(.horizontal, 14)
                                appRow(icon: "cloud.bolt.rain.fill", iconColor: Color(red: 1.0, green: 0.68, blue: 0.3),
                                       title: "Storm Radar", chevron: false)
                                Divider().background(Color.white.opacity(0.07)).padding(.horizontal, 14)
                                appRow(icon: "exclamationmark.triangle.fill", iconColor: Color(red: 1.0, green: 0.85, blue: 0.35),
                                       title: "Partner Weather Alerts", chevron: false)
                            }
                            .background(.ultraThinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(
                                    LinearGradient(colors: [Color(red: 0.65, green: 0.35, blue: 1.0).opacity(0.6),
                                                             Color(red: 0.40, green: 0.65, blue: 1.0).opacity(0.4)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                                    lineWidth: 1.5))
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
                                    Text("Version 1.0 build 8")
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
                                } else if selectedSource == .google {
                                    Text("Powered by Google").font(.system(size: 11, design: .rounded))
                                        .foregroundColor(.white.opacity(0.3))
                                } else if selectedSource == .metNorway {
                                    Text("Data: MET Norway").font(.system(size: 11, design: .rounded))
                                        .foregroundColor(.white.opacity(0.3))
                                }
                            }
                            .padding(14)
                        }
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1))

                        WeatherKitAttributionView().padding(.top, 6)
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
            .sheet(isPresented: $showPaywall) { PaywallView() }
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
    @StateObject private var premium  = PremiumManager.shared
    @State private var showTimePicker = false
    @State private var showPaywall    = false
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
                        title: "Partner Weather Alerts", subtitle: "Instant push the moment one posts in their city",
                        isOn: $partnerAlertsEnabled, locked: !premium.isPremium)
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
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }

    private func notifToggle(icon: String, color: Color, title: String, subtitle: String,
                             isOn: Binding<Bool>, locked: Bool = false) -> some View {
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
                HStack(spacing: 5) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Color(red: 0.65, green: 0.35, blue: 1.0))
                    }
                }
                Text(subtitle)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
            }
            Spacer()
            if locked {
                Text("Unlock")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Capsule().fill(Color(red: 0.65, green: 0.35, blue: 1.0)))
            } else {
                Toggle("", isOn: isOn)
                    .labelsHidden()
                    .tint(color)
                    .onChange(of: isOn.wrappedValue) { _ in weatherService.refreshNotifications() }
            }
        }
        .padding(14)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.12), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { if locked { showPaywall = true } }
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
