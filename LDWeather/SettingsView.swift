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

// MARK: - SETTINGS LAYOUT
// One grouped glass card per section, rows split by hairlines — the same
// SkyGlass as the dashboard cards, over the same sky, so Settings feels like
// part of OurSky rather than a separate page.
private struct SettingsGroup<Content: View>: View {
    let title: String
    var footer: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.76))
                .tracking(1)
                .padding(.leading, 6)
            VStack(spacing: 0) { content }
                .background(SkyGlass())
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 1))
            if let footer {
                Text(footer)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
                    .padding(.horizontal, 6)
            }
        }
    }
}

private struct SettingsRow<Trailing: View>: View {
    let icon: String
    let tint: Color
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}

private struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 0.5)
            .padding(.leading, 58)
    }
}

private struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.white.opacity(0.58))
    }
}

/// Current value + up/down chevrons, used as the label of a Menu picker
private struct ValuePill: View {
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            Text(text)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .opacity(0.6)
        }
        .foregroundColor(tint)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(tint.opacity(0.14), in: Capsule())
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
    @State private var editingPerson: Person?
    @AppStorage(Relation.storeKey) private var relationRaw = Relation.partner.rawValue
    private var relation: Relation { Relation(rawValue: relationRaw) ?? .partner }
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
        ("15 min", 15), ("30 min", 30), ("1 hour", 60), ("2 hours", 120), ("Off", 0),
    ]

    private var selectedSource: WeatherSource {
        WeatherSource(rawValue: weatherSourceRaw) ?? .openMeteo
    }

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–"
        return "Version \(v) (\(b))"
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    // Same title treatment as the dashboard's "OurSky" header
                    Text("Settings")
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.top, 10)
                        .padding(.leading, 4)

                    // MARK: Partner pairing — hidden for now (kept in code)
                    if FeatureFlags.partnerLocationSharing {
                        PairCodeSection(myAccent: myAccent, partnerAccent: partnerAccent,
                                        onDisconnect: { weatherService.clearPartnerData() },
                                        onConnect:    { weatherService.clearPartnerData() })
                    }

                    peopleSection
                    displaySection
                    NotificationSettingsSection(weatherService: weatherService, myAccent: myAccent)
                    premiumSection
                    advancedSection
                    appSection
                }
                .padding(16)
                .padding(.bottom, 110)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .environment(\.skyTint, .live(weatherService))
            .background(
                ZStack {
                    // The dashboard's sky, held still — Settings lives in the same world
                    SkyBackdrop(weatherService: weatherService, live: false)
                    // A whisper of shade for the section titles that sit on the sky
                    Color.black.opacity(0.12)
                }
                .ignoresSafeArea()
            )
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                myDraft       = storedMyName
                partnerDraft  = storedPartnerName
                myAccent      = Color(hex: myAccentHex)
                partnerAccent = Color(hex: partnerAccentHex)
            }
            .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
            .onChange(of: partnerAccentHex) {
                partnerAccent = Color(hex: $0)
                if weatherService.people.count <= 1 { weatherService.syncSelectedPerson() }
            }
            .onDisappear { commit() }
            .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
            .sheet(isPresented: $showPrivacyPolicy) { PrivacyPolicyView() }
            .sheet(isPresented: $showPaywall) { PaywallView() }
        }
    }

    // MARK: People — both of you in one card, joined by the meeting thread
    private var peopleSection: some View {
        SettingsGroup(title: "PEOPLE") {
            personRow(draft: $myDraft, accentHex: $myAccentHex,
                      label: "You", placeholder: "Your name", icon: "person.fill")
            MeetingThread()
                .padding(.horizontal, 18)
            // One other person: edit them inline, as always. More: a list, each opening an editor.
            if weatherService.people.count <= 1 {
                personRow(draft: $partnerDraft, accentHex: $partnerAccentHex,
                          label: "Them", placeholder: "Their name", icon: relation.icon)
                if let only = weatherService.people.first {
                    RowDivider()
                    SettingsRow(icon: relation.icon, tint: partnerAccent, title: "Relationship",
                                subtitle: relation == .partner ? "Love touches on" : "Warm, without the romance") {
                        Menu {
                            ForEach(Relation.allCases) { r in
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    weatherService.setRelation(r, for: only.id)
                                } label: {
                                    if r == relation { Label(r.label, systemImage: "checkmark") } else { Text(r.label) }
                                }
                            }
                        } label: {
                            ValuePill(text: relation.label, tint: partnerAccent)
                        }
                    }
                }
            } else {
                ForEach(Array(weatherService.people.enumerated()), id: \.element.id) { i, p in
                    if i > 0 { RowDivider() }
                    personListRow(p)
                }
            }
            RowDivider()
            addPersonRow
            RowDivider()
            nextVisitRow
        }
        .sheet(item: $editingPerson) { p in
            PersonEditorSheet(weatherService: weatherService, person: p)
        }
    }

    private func personListRow(_ p: Person) -> some View {
        let accent = Color(hex: p.accentHex)
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            editingPerson = p
        } label: {
            HStack(spacing: 12) {
                Text(p.initials.isEmpty ? "?" : p.initials)
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 32)
                    .background(LinearGradient(colors: [accent, accent.opacity(0.6)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                    Text(p.city)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundColor(.white.opacity(0.7))
                }
                Spacer(minLength: 8)
                Chevron()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Two people (you + one) are free; more is Premium, up to eight including you
    private var addPersonRow: some View {
        let count = weatherService.people.count
        let atMax = count >= Person.maxOthers
        let locked = !premium.isPremium && count >= Person.freeOthers
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if locked { showPaywall = true } else { editingPerson = Person.blank(avoiding: weatherService.people) }
        } label: {
            SettingsRow(icon: "person.badge.plus", tint: myAccent, title: "Add Person",
                        subtitle: atMax ? "Up to 8 people, including you" : "Family, friends, anyone far away") {
                if locked {
                    Text("Premium")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.black.opacity(0.8))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill(Color.sunGold))
                } else {
                    Chevron()
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(atMax)
        .opacity(atMax ? 0.5 : 1)
    }

    // MARK: Display
    private var displaySection: some View {
        SettingsGroup(title: "DISPLAY") {
            SettingsRow(icon: "thermometer.medium", tint: myAccent, title: "Imperial Units",
                        subtitle: useImperial ? "°F, mph" : "°C, km/h") { toggle($useImperial) }
            RowDivider()
            SettingsRow(icon: "clock", tint: myAccent, title: "24-Hour Time",
                        subtitle: use24HourClock ? "14:30, 23:00" : "2:30 PM, 11:00 PM") { toggle($use24HourClock) }
            RowDivider()
            SettingsRow(icon: "gauge.with.dots.needle.33percent", tint: myAccent, title: "Pressure in inHg",
                        subtitle: pressureInHg ? "29.92 inHg" : "1013 hPa") {
                toggle(Binding(get: { pressureInHg },
                               set: { pressureUnit = $0 ? "inHg" : "hPa" }))
            }
            RowDivider()
            SettingsRow(icon: "sparkles", tint: myAccent, title: "Animated Sky",
                        subtitle: animatedSky ? "Live weather background" : "Still background") { toggle($animatedSky) }
            RowDivider()
            SettingsRow(icon: "iphone.radiowaves.left.and.right", tint: myAccent, title: "Haptics",
                        subtitle: hapticsEnabled ? "Touch feedback on" : "Touch feedback off") { toggle($hapticsEnabled) }
            RowDivider()
            NavigationLink(destination: CardCustomizationView()) {
                SettingsRow(icon: "rectangle.3.group.fill", tint: myAccent, title: "Customize Cards",
                            subtitle: "Show, hide and reorder dashboard cards") { Chevron() }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Premium — gold, the app's existing "special" colour
    @ViewBuilder
    private var premiumSection: some View {
        if premium.isPremium {
            SettingsGroup(title: "PREMIUM") {
                SettingsRow(icon: "checkmark.seal.fill", tint: .sunGold, title: "OurSky Premium",
                            subtitle: "Active subscription") { EmptyView() }
                RowDivider()
                // Opens Apple's native manage/cancel sheet in-app.
                // (Apps can't cancel a subscription directly — only Apple can.)
                Button { showManageSubscriptions = true } label: {
                    SettingsRow(icon: "creditcard.fill", tint: .sunGold,
                                title: "Manage or Cancel Subscription") { Chevron() }
                }
                .buttonStyle(.plain)
            }
        } else {
            SettingsGroup(title: "PREMIUM") {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showPaywall = true
                } label: {
                    SettingsRow(icon: "sparkles", tint: .sunGold, title: "Upgrade to Premium",
                                subtitle: "AI Vibe Check, Storm Radar, alerts in their city") { Chevron() }
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Advanced — tucked away so Settings stays calm
    private var advancedSection: some View {
        VStack(alignment: .leading, spacing: 24) {
            SettingsGroup(title: "ADVANCED") {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showAdvanced.toggle() }
                } label: {
                    SettingsRow(icon: "gearshape.2.fill", tint: .white.opacity(0.75), title: "Advanced Settings",
                                subtitle: "Weather source, refresh, Live Activity") {
                        Chevron().rotationEffect(.degrees(showAdvanced ? 90 : 0))
                    }
                }
                .buttonStyle(.plain)
            }

            if showAdvanced {
                SettingsGroup(title: "SYSTEM",
                              footer: "iOS may adjust background refresh based on usage patterns.") {
                    SettingsRow(icon: "apps.iphone.badge.plus", tint: myAccent, title: "Live Activity",
                                subtitle: "Dynamic Island & Lock Screen") { toggle($isLiveActivityEnabled) }
                        .onChange(of: isLiveActivityEnabled) { enabled in
                            if enabled { weatherService.updateLiveActivity() }
                            else { weatherService.endLiveActivity() }
                        }
                    RowDivider()
                    SettingsRow(icon: "leaf", tint: myAccent, title: "Seasonal Icon",
                                subtitle: seasonalIconEnabled ? "App icon changes with the season" : "Always use the default icon") {
                        toggle($seasonalIconEnabled)
                    }
                    .onChange(of: seasonalIconEnabled) { enabled in
                        if enabled {
                            SeasonalIconManager.syncIfNeeded()
                        } else {
                            SeasonalIconManager.resetToDefault()
                        }
                    }
                    RowDivider()
                    SettingsRow(icon: "arrow.clockwise", tint: myAccent, title: "Refresh Interval") {
                        Menu {
                            ForEach(refreshOptions, id: \.minutes) { option in
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    refreshInterval = option.minutes
                                    weatherService.scheduleBackgroundRefresh()
                                } label: {
                                    if option.minutes == refreshInterval {
                                        Label(option.label, systemImage: "checkmark")
                                    } else {
                                        Text(option.label)
                                    }
                                }
                            }
                        } label: {
                            ValuePill(text: refreshOptions.first(where: { $0.minutes == refreshInterval })?.label ?? "",
                                      tint: myAccent)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))

                SettingsGroup(title: "WEATHER SOURCE", footer: sourceFootnote) {
                    ForEach(Array(WeatherSource.allCases.enumerated()), id: \.element) { i, source in
                        let isSelected = source == selectedSource
                        if i > 0 { RowDivider() }
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            weatherSourceRaw = source.rawValue
                            weatherService.myWeatherSource  = source.rawValue
                            weatherService.herWeatherSource = source.rawValue
                            UserDefaults.standard.set(source.rawValue, forKey: "myWeatherSource")
                            UserDefaults.standard.set(source.rawValue, forKey: "herWeatherSource")
                            Task { await weatherService.fetchAllData() }
                        } label: {
                            SettingsRow(icon: source.icon, tint: isSelected ? myAccent : .white.opacity(0.55),
                                        title: source.displayName, subtitle: source.description) {
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(myAccent)
                                        .transition(.scale.combined(with: .opacity))
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isSelected)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var sourceFootnote: String {
        switch selectedSource {
        case .weatherKit: return "Most accurate. Moon phase & AQI still use OpenWeather."
        case .openMeteo:  return "Free, no API key. HRDPS in Canada, HRRR in the US. Alerts from Apple Weather."
        case .google:     return "Forecast & alerts from Google. Widgets and Watch use Open-Meteo."
        case .metNorway:  return "Data from MET Norway (CC BY 4.0). Alerts from Apple Weather. Widgets and Watch use Open-Meteo."
        }
    }

    // MARK: App — tips, privacy policy, rate, version
    private var appSection: some View {
        VStack(spacing: 14) {
            SettingsGroup(title: "APP") {
                // Tips & gestures — re-shows the first-launch guide
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    interactionGuideSeen = false
                } label: {
                    SettingsRow(icon: "hand.tap.fill", tint: myAccent, title: "Tips & Gestures") { Chevron() }
                }
                .buttonStyle(.plain)
                RowDivider()
                // Privacy Policy — shown in-app, not opened in Safari
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showPrivacyPolicy = true
                } label: {
                    SettingsRow(icon: "lock.shield.fill", tint: myAccent, title: "Privacy Policy") { Chevron() }
                }
                .buttonStyle(.plain)
                RowDivider()
                Button {
                    if let scene = UIApplication.shared.connectedScenes
                        .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene {
                        SKStoreReviewController.requestReview(in: scene)
                    }
                } label: {
                    SettingsRow(icon: "star.fill", tint: Color(hex: "FFD966"), title: "Rate OurSky") { EmptyView() }
                }
                .buttonStyle(.plain)
                RowDivider()
                SettingsRow(icon: "cloud.sun.fill", tint: .white.opacity(0.8), title: "OurSky",
                            subtitle: appVersion) { sourceCredit }
            }
            WeatherKitAttributionView()
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var sourceCredit: some View {
        Group {
            switch selectedSource {
            case .weatherKit:
                HStack(spacing: 4) {
                    Image(systemName: "apple.logo").font(.system(size: 10))
                    Text("Apple Weather")
                }
            case .google:    Text("Powered by Google")
            case .metNorway: Text("Data: MET Norway")
            case .openMeteo: EmptyView()
            }
        }
        .font(.system(size: 11, design: .rounded))
        .foregroundColor(.white.opacity(0.64))
    }

    // MARK: Rows
    private func toggle(_ isOn: Binding<Bool>) -> some View {
        Toggle("", isOn: isOn)
            .labelsHidden()
            .tint(myAccent)
    }

    /// Avatar + editable name, with the accent swatches underneath
    private func personRow(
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

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [accent, accent.opacity(0.6)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 46, height: 46)
                        .shadow(color: accent.opacity(0.35), radius: 8, y: 3)
                    if initials.isEmpty {
                        Image(systemName: icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                    } else {
                        Text(initials)
                            .font(.system(size: initials.count == 1 ? 20 : 16, weight: .black, design: .rounded))
                            .foregroundColor(.white)
                    }
                }
                .animation(.spring(response: 0.3), value: accentHex.wrappedValue)
                .animation(.spring(response: 0.3), value: draft.wrappedValue)

                VStack(alignment: .leading, spacing: 2) {
                    Text(label.uppercased())
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundColor(accent)
                        .tracking(1)
                    TextField(placeholder, text: draft)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .onSubmit { commit() }
                }
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.61))
            }
            inlineSwatches(selectedHex: accentHex)
                .padding(.leading, 58)
        }
        .padding(14)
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
            SettingsRow(icon: "airplane", tint: partnerAccent, title: "Next Visit", subtitle: subtitle) { Chevron() }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showVisitEditor) {
            VisitEditorSheet(partnerName: name, accent: partnerAccent) {
                weatherService.refreshNotifications()
            }
            .presentationDetents([.large])
        }
    }

    /// Inline colored swatch row — shows actual colors, tap to select
    private func inlineSwatches(selectedHex: Binding<String>) -> some View {
        HStack(spacing: 9) {
            ForEach(swatches, id: \.hex) { swatch in
                let isSelected = selectedHex.wrappedValue.uppercased() == swatch.hex
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                        selectedHex.wrappedValue = swatch.hex
                    }
                } label: {
                    Circle()
                        .fill(Color(hex: swatch.hex))
                        .frame(width: 26, height: 26)
                        .overlay(Circle().stroke(Color.white, lineWidth: isSelected ? 2.5 : 0).padding(1))
                        .scaleEffect(isSelected ? 1.12 : 1.0)
                        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: selectedHex.wrappedValue)
                }
                .buttonStyle(.plain)
            }

            ColorPicker("", selection: Binding(
                get: { Color(hex: selectedHex.wrappedValue) },
                set: { selectedHex.wrappedValue = $0.toHex() }
            ), supportsOpacity: false)
            .labelsHidden()
            .frame(width: 26, height: 26)
        }
    }

    private func commit() {
        let a = myDraft.trimmingCharacters(in: .whitespaces)
        let b = partnerDraft.trimmingCharacters(in: .whitespaces)
        if !a.isEmpty { storedMyName = a }
        // The inline "Them" row only exists with one other person; with more, each
        // person is edited in their own sheet, so never overwrite the selected one here
        if !b.isEmpty && weatherService.people.count <= 1 {
            storedPartnerName = b
            weatherService.syncSelectedPerson()
        }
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
    @AppStorage("skyEventsEnabled")     private var skyEventsEnabled     = true
    @AppStorage("visitNotifEnabled")    private var visitNotifEnabled    = true
    @AppStorage("morningReportHour")    private var morningReportHour    = 8
    @StateObject private var premium  = PremiumManager.shared
    @State private var showPaywall    = false

    private let hours = Array(4...11) // 4am to 11am

    var body: some View {
        SettingsGroup(title: "NOTIFICATIONS",
                      footer: "Their sky, same weather and sky moments stay quiet from 10 PM to 7 AM.") {
            SettingsRow(icon: "sun.horizon.fill", tint: myAccent, title: "Morning Report",
                        subtitle: "Daily forecast for both cities") {
                Toggle("", isOn: $morningReportEnabled)
                    .labelsHidden()
                    .tint(myAccent)
            }
            .onChange(of: morningReportEnabled) { _ in
                weatherService.refreshNotifications()
            }

            // Time picker — only shown when enabled
            if morningReportEnabled {
                RowDivider()
                SettingsRow(icon: "clock.fill", tint: myAccent, title: "Send At") {
                    Menu {
                        ForEach(hours, id: \.self) { h in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                morningReportHour = h
                                UserDefaults.standard.set(0, forKey: "notificationsLastScheduled")
                                weatherService.refreshNotifications()
                            } label: {
                                if h == morningReportHour {
                                    Label(hourLabel(h), systemImage: "checkmark")
                                } else {
                                    Text(hourLabel(h))
                                }
                            }
                        }
                    } label: {
                        ValuePill(text: hourLabel(morningReportHour), tint: myAccent)
                    }
                }
                .transition(.opacity)
            }

            RowDivider()
            notifRow(icon: "heart.circle.fill", color: .roseLight,
                     title: "Same Weather", subtitle: "When rain, snow or clear skies hit both cities",
                     isOn: $sameWeatherEnabled)
            RowDivider()
            notifRow(icon: "cloud.snow.fill", color: .auroMint,
                     title: "Their Sky", subtitle: "When rain, snow or a storm starts where they are",
                     isOn: $partnerSkyEnabled)
            RowDivider()
            notifRow(icon: "exclamationmark.triangle.fill", color: .sunGold,
                     title: "Alerts in Their City", subtitle: "Instant push the moment one posts in their city",
                     isOn: $partnerAlertsEnabled, locked: !premium.isPremium)
            RowDivider()
            notifRow(icon: "moon.stars.fill", color: .sunGold,
                     title: "Same Sky Moments", subtitle: "Shared moonlight, sunsets and sunrises",
                     isOn: $skyMomentsEnabled)
            RowDivider()
            notifRow(icon: "star.fill", color: Color(red: 0.78, green: 0.70, blue: 1.0),
                     title: "Sky Events", subtitle: "Meteor showers, eclipses and auroras you can both see",
                     isOn: $skyEventsEnabled)
            RowDivider()
            notifRow(icon: "airplane", color: myAccent,
                     title: "Visit Countdown", subtitle: "First forecast look, the night before, the day of",
                     isOn: $visitNotifEnabled)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: morningReportEnabled)
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }

    private func hourLabel(_ h: Int) -> String {
        h < 12 ? "\(h):00 AM" : "12:00 PM"
    }

    @ViewBuilder
    private func notifRow(icon: String, color: Color, title: String, subtitle: String,
                          isOn: Binding<Bool>, locked: Bool = false) -> some View {
        if locked {
            Button { showPaywall = true } label: {
                SettingsRow(icon: icon, tint: color, title: title, subtitle: subtitle) {
                    Text("Unlock")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.black.opacity(0.8))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill(Color.sunGold))
                }
            }
            .buttonStyle(.plain)
        } else {
            SettingsRow(icon: icon, tint: color, title: title, subtitle: subtitle) {
                Toggle("", isOn: isOn)
                    .labelsHidden()
                    .tint(color)
                    .onChange(of: isOn.wrappedValue) { _ in weatherService.refreshNotifications() }
            }
        }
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
        return "Them"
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
                    .foregroundColor(.white.opacity(0.64))
                Text("PARTNER SYNC")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundColor(.white.opacity(0.64))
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
                            .foregroundColor(.white.opacity(0.61))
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
                            .foregroundColor(.white.opacity(0.67))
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
                                    .foregroundColor(.white.opacity(0.64))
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
                                    .foregroundColor(.white.opacity(0.58))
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
                                Text("Waiting for them...")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(.orange)
                                Text("They'll connect automatically when they open the app.")
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundColor(.white.opacity(0.61))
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
                                .foregroundColor(.white.opacity(0.55))
                            Text("Only one person needs to enter a code — the other person connects automatically once they open the app.")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundColor(.white.opacity(0.55))
                        }
                    }

                } else if premium.isPremium {
                    // ── ENTRY STATE ───────────────────────────────────────
                    VStack(spacing: 8) {
                        HStack(spacing: 10) {
                            TextField("Enter their code", text: $enteredCode)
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
                                .foregroundColor(.white.opacity(0.55))
                            Text("Share your 6-digit code above with them. Then enter theirs here — only one of you needs to do this.")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundColor(.white.opacity(0.55))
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
                                Text("Location Sync requires Premium")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white)
                                Text("Tap to unlock real-time location sharing")
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundColor(.white.opacity(0.64))
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white.opacity(0.55))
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
