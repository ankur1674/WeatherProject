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
                    .foregroundColor(.white.opacity(0.7))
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
                            .foregroundColor(.white.opacity(0.64))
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
                                    .foregroundColor(.white.opacity(0.58))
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
                                                .foregroundColor(.white.opacity(0.67))
                                        }
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.white.opacity(0.52))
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
            Text(title).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.7))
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
    @AppStorage(Relation.storeKey) private var relationRaw = Relation.partner.rawValue
    private var relation: Relation { Relation(rawValue: relationRaw) ?? .partner }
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
                        .foregroundColor(.white.opacity(0.61))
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
                        icon: relation.icon,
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
                        .foregroundColor(.white.opacity(0.64))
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
