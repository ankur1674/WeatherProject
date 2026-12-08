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
    @AppStorage(Relation.storeKey) private var relationRaw = Relation.partner.rawValue
    private var relation: Relation { Relation(rawValue: relationRaw) ?? .partner }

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
    @State private var showBedside         = false
    @AppStorage(Visit.dayKey)       private var visitDay       = ""
    @AppStorage(Visit.toPartnerKey) private var visitToPartner = true

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    headerSection
                    // Everyone you follow — tap to put more people on screen
                    if !weatherService.people.isEmpty {
                        PeopleBar(weatherService: weatherService)
                    }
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
                    if weatherSourceRaw == WeatherSource.weatherKit.rawValue {
                        WeatherKitAttributionView().padding(.top, 6)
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
            .environment(\.skyTint, .live(weatherService))
            // Cards dissolve into the sky at the top edge instead of being cut off
            .scrollEdgeEffectStyle(.soft, for: .top)
            .onPreferenceChange(SkyScrollKey.self) { scrollOffset = $0 }
            .refreshable {
                await weatherService.fetchAllData()
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                fetchVibes(force: true)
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
            fetchVibes(force: false)
        }
        // Load AI vibes and re-arm partner weather alerts the moment someone upgrades
        // (both are skipped while locked)
        .onChange(of: premium.isPremium) { unlocked in
            if unlocked {
                fetchVibes(force: false)
                weatherService.refreshNotifications()
            }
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
        .fullScreenCover(isPresented: $showBedside) {
            BedsideView(partnerName: partnerName,
                        herCity: herSearchQuery,
                        myCity: mySearchQuery,
                        herTimeZone: weatherService.herWeather.flatMap { TimeZone(identifier: $0.timezone) } ?? .current,
                        herWeather: weatherService.herWeather,
                        nextEvent: weatherService.skyEvents.first,
                        partnerAccent: partnerAccent,
                        formatTemp: formatTemp,
                        onClose: { showBedside = false })
        }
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
        case "sky_events": skyEventsSection
        default:          EmptyView()
        }
    }

    // MARK: Background — Living Sky (animated), scrolled as a backdrop
    var backgroundLayer: some View {
        SkyBackdrop(weatherService: weatherService, scrollOffset: scrollOffset, stretch: 1.35)
    }

    // MARK: Header
    var headerSection: some View {
        HStack(spacing: 6) {
            Image("BrandHeart")
                .resizable()
                .scaledToFit()
                .frame(width: 30)
                .accessibilityHidden(true)
            Text("OURSKY")
                .brandStyle(22)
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
                .background(SkyGlass())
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
            // Bedside mode — their clock and sky, dimmed for the night
            if weatherService.herWeather != nil, !weatherService.herCity.isEmpty {
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showBedside = true
                }) {
                    Image(systemName: "moon.zzz.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(partnerAccent)
                        .frame(width: 30, height: 30)
                        .background(SkyGlass())
                        .clipShape(Circle())
                }
                .accessibilityLabel("Bedside mode")
            }
            // Feels / Actual toggle pill
            Button(action: {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showFeelsLike.toggle()
            }) {
                // Drops to the icon alone when the header is short on room (never wraps)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        Image(systemName: showFeelsLike ? "hand.raised.fill" : "thermometer.medium")
                            .font(.system(size: 11))
                        Text(showFeelsLike ? "Feels" : "Actual")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .padding(.horizontal, 10)
                    Image(systemName: showFeelsLike ? "hand.raised.fill" : "thermometer.medium")
                        .font(.system(size: 11))
                        .frame(width: 16)
                        .padding(.horizontal, 7)
                }
                .padding(.vertical, 7)
                .background(SkyGlass())
                .foregroundColor(showFeelsLike ? .sunGold : .white)
                .clipShape(Capsule())
            }
            .accessibilityLabel(showFeelsLike ? "Showing feels-like temperature" : "Showing actual temperature")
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
                .background(SkyGlass()).clipShape(Capsule())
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
                            .foregroundColor(.white.opacity(0.91))
                        Spacer()
                        Image(systemName: showAlerts ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.64))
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
                .foregroundColor(.white.opacity(0.55))
                .padding(.bottom, 10)
            }
            .background(SkyGlass())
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
            Image(systemName: relation.icon)
                .font(.system(size: 36))
                .foregroundColor(.roseLight)
                .padding(.top, 12)
            
            Text("Under the Same Sky")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
            
            Text("You're both in \(mySearchQuery) right now!")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.82))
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
        .background(SkyGlass())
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
                Text(mySearchQuery).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.76))
                Spacer()
                Text(herSearchQuery).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.76))
            }
        }
        .padding(28)
        .background(SkyGlass())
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
        .background(SkyGlass())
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

    // MARK: AI Vibes
    /// AI Vibe Check is premium-only, so free users never trigger AI worker calls.
    private func fetchVibes(force: Bool) {
        guard premium.isPremium,
              let myW = weatherService.myWeather, let herW = weatherService.herWeather else { return }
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
            forceRefresh: force
        )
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

    @ViewBuilder var skyEventsSection: some View {
        if weatherService.myWeather != nil, weatherService.herWeather != nil, !weatherService.herCity.isEmpty,
           weatherService.locationState != .proximity {
            SkyEventsCard(events: weatherService.skyEvents,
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
        if same                { return ("Sharing the Sky", relation.matchIcon, .roseLight) }
        return nil
    }

    var loveNote: (message: String, label: String, icon: String)? {
        guard let hers = weatherService.herWeather else { return nil }
        let temp = hers.current.temp; let desc = hers.current.weather.first?.description.lowercased() ?? ""
        let city = herSearchQuery; let name = partnerName
        // Love notes for a partner; warm check-ins for family and friends
        let love = relation == .partner
        if desc.contains("bolt") || desc.contains("thunder") { return (love ? "Stay safe in the storm in \(city)! ⚡️❤️" : "Stay safe in the storm in \(city)! ⚡️", "Send \(name) a storm note", "cloud.bolt.fill") }
        if desc.contains("snow") { return ("It's snowing in \(city)! Stay warm. ❄️☕️", "Send \(name) a cozy note", "snowflake") }
        if desc.contains("rain") { return (love ? "Raining in \(city). Thinking of you. ☔️💕" : "Raining in \(city) today. Hope you're staying dry! ☔️", "Send \(name) a rainy note", "cloud.rain.fill") }
        if temp > 32 { return ("So hot in \(city)! 🍦 Sending cool vibes.", "Send \(name) a 'stay cool' note", "sun.max.fill") }
        if temp < 0  { return (love ? "Freezing in \(city)! Sending a warm hug. 🧣" : "Freezing in \(city)! Bundle up. 🧣", love ? "Send \(name) a warm hug" : "Send \(name) a warm note", "thermometer.snowflake") }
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
        case "google_weather": return "Google"
        case "met_norway":  return "MET Norway"
        case "open_meteo":
            switch WeatherService.shortRangeModel(lat: lat, lon: lon, country: WeatherService.cachedPlace(lat: lat, lon: lon)?.country) {
            case "gem_hrdps_continental": return "HRDPS"
            case "gfs_hrrr":              return "HRRR+GFS"
            default:                      return "Open-Meteo"   // best_match picks the regional model
            }
        default:            return "OWM"
        }
    }
}
