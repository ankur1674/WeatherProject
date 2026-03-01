import SwiftUI
import MapKit
import Combine
import SpriteKit
import ActivityKit
import Charts

// MARK: - THE ROUTER (Master Tab Controller)
struct ContentView: View {
    @StateObject private var weatherService = WeatherService()
    
    // Settings & State
    @AppStorage("useFahrenheit") private var useImperial = false
    @AppStorage("liveActivityEnabled") private var isLiveActivityEnabled = true
    
    @State private var mySearchQuery = "Mississauga"
    @State private var herSearchQuery = "Chicago"
    @State private var selectedTab = 0
    
    init() {
        let appearance = UITabBarAppearance()
        appearance.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }
    
    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(
                weatherService: weatherService,
                mySearchQuery: $mySearchQuery,
                herSearchQuery: $herSearchQuery
            )
            .tabItem { Label("Weather with You", systemImage: "cloud.sun.fill") }
            .tag(0)
            
            SearchView(
                weatherService: weatherService,
                mySearchQuery: $mySearchQuery,
                herSearchQuery: $herSearchQuery,
                selectedTab: $selectedTab
            )
            .tabItem { Label("Search", systemImage: "magnifyingglass") }
            .tag(1)
            
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(2)
        }
        .tint(.white)
        .preferredColorScheme(.dark)
    }
}

struct SettingsView: View {
    @AppStorage("useFahrenheit") private var useImperial = false
    @AppStorage("liveActivityEnabled") private var isLiveActivityEnabled = true
    
    var body: some View {
        NavigationStack {
            List {
                Section("Preferences") {
                    Toggle(isOn: $useImperial) {
                        Label(useImperial ? "Imperial (Units: °F, mph)" : "Metric (Units: °C, km/h)", systemImage: "thermometer.medium")
                    }
                    Toggle(isOn: $isLiveActivityEnabled) {
                        Label("Live Activity", systemImage: "apps.iphone.badge.plus")
                    }
                }
                
                Section("About") {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0").foregroundColor(.gray)
                    }
                }
            }
            .navigationTitle("Settings")
        }
    }
}

// MARK: - THE SEARCH TAB
struct SearchView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery: String
    @Binding var herSearchQuery: String
    @Binding var selectedTab: Int
    
    @StateObject private var completer = LocationSearchCompleter()
    @AppStorage("recentSearches") private var searchHistoryString = "Toronto,Chicago"
    
    @State private var showActionSheet = false
    @State private var pendingCity = ""
    
    var searchHistory: [String] {
        searchHistoryString.components(separatedBy: ",").filter { !$0.isEmpty }
    }
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Search Cities").font(.title2).bold().foregroundColor(.white).padding(.top, 20)
            
            // Search Bar
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.white.opacity(0.7))
                TextField("Enter city name...", text: $completer.searchQuery)
                    .foregroundColor(.white)
                if !completer.searchQuery.isEmpty {
                    Button(action: { completer.searchQuery = "" }) {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.white.opacity(0.5))
                    }
                }
            }
            .padding(15).background(Color.white.opacity(0.1)).cornerRadius(15).padding(.horizontal, 20)
            
            List {
                // Live Auto-Complete Results
                if !completer.completions.isEmpty {
                    Section(header: Text("Results").foregroundColor(.white.opacity(0.5))) {
                        ForEach(completer.completions, id: \.title) { res in
                            Button(action: { handleCitySelection("\(res.title), \(res.subtitle)") }) {
                                VStack(alignment: .leading) {
                                    Text(res.title).font(.body).foregroundColor(.white)
                                    if !res.subtitle.isEmpty { Text(res.subtitle).font(.caption).foregroundColor(.white.opacity(0.5)) }
                                }
                            }
                            .listRowBackground(Color.white.opacity(0.05))
                        }
                    }
                }
                
                // Search History
                Section(header: Text("Recent Searches").foregroundColor(.white.opacity(0.5))) {
                    ForEach(searchHistory, id: \.self) { city in
                        Button(action: { handleCitySelection(city) }) {
                            HStack {
                                Image(systemName: "clock.arrow.circlepath").foregroundColor(.white.opacity(0.5))
                                Text(city).font(.body).foregroundColor(.white)
                                Spacer()
                            }
                        }
                        .listRowBackground(Color.white.opacity(0.05))
                    }
                    .onDelete(perform: deleteHistory)
                }
            }
            .listStyle(InsetGroupedListStyle())
            .scrollContentBackground(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.05, green: 0.05, blue: 0.15).ignoresSafeArea())
        .confirmationDialog("Assign \(pendingCity)", isPresented: $showActionSheet, titleVisibility: .visible) {
            Button("Set as Your City") { assignCity(isMe: true) }
            Button("Set as Her City") { assignCity(isMe: false) }
            Button("Cancel", role: .cancel) {}
        }
    }
    
    func handleCitySelection(_ city: String) {
        pendingCity = city
        showActionSheet = true
        completer.searchQuery = "" // Clear the search bar
    }
    
    func assignCity(isMe: Bool) {
        if isMe { mySearchQuery = pendingCity } else { herSearchQuery = pendingCity }
        
        var history = searchHistory
        if let index = history.firstIndex(of: pendingCity) { history.remove(at: index) }
        history.insert(pendingCity, at: 0)
        if history.count > 10 { history.removeLast() }
        searchHistoryString = history.joined(separator: ",")
        
        Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
        selectedTab = 0
    }
    
    func deleteHistory(at offsets: IndexSet) {
        var history = searchHistory
        history.remove(atOffsets: offsets)
        searchHistoryString = history.joined(separator: ",")
    }
}

// MARK: - THE STABILIZED DASHBOARD
struct DashboardView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery: String
    @Binding var herSearchQuery: String
    
    @AppStorage("useFahrenheit") private var useImperial = false
    @AppStorage("liveActivityEnabled") private var isLiveActivityEnabled = true
    
    @State private var isFlipped = false
    @State private var planeRotation: Double = 0
    
    @State private var showAQIDetails = false
    @State private var showRainDetails = false
    @State private var showWindDetails = false
    
    @Environment(\.scenePhase) var scenePhase
    
    // Relationship Logic Engines
    var connectionBadge: (text: String, icon: String, color: Color)? {
        guard let mine = weatherService.myWeather, let hers = weatherService.herWeather else { return nil }
        let tempDiff = abs(mine.main.temp - hers.main.temp)
        let myIcon = getWeatherIcon(for: mine.weather.first?.description ?? "")
        let herIcon = getWeatherIcon(for: hers.weather.first?.description ?? "")
        let isSameWeather = (myIcon == herIcon)
        
        if isSameWeather && tempDiff <= 1 { return ("The Perfect Match", "sparkles", .pink) }
        else if tempDiff <= 2 { return ("Thermal Twins", "thermometer.sun.fill", .orange) }
        else if (myIcon.contains("rain") || myIcon.contains("snow") || myIcon.contains("bolt")) && (herIcon.contains("rain") || herIcon.contains("snow") || herIcon.contains("bolt")) {
            return ("Weathering the Storm", "cloud.bolt.rain.fill", .purple) }
        else if isSameWeather { return ("Sharing the same sky", "heart.fill", .pink) }
        return nil
    }
    
    var loveNote: (message: String, label: String, icon: String)? {
        guard let hers = weatherService.herWeather else { return nil }
        let temp = hers.main.temp; let desc = hers.weather.first?.description.lowercased() ?? ""; let herCity = hers.name
        
        if desc.contains("bolt") || desc.contains("thunder") {
            return ("Stay safe and cozy during the storm in \(herCity). Thinking of you! ⚡️❤️", "Send a storm safety note", "cloud.bolt.fill")
        }
        if desc.contains("snow") {
            return ("It's snowing in \(herCity)! Wish I could be there to keep you warm. ❄️☕️", "Send a cozy snow note", "snowflake")
        }
        if desc.contains("rain") {
            return ("Listen to the rain in \(herCity) and know I'm thinking of you. ☔️💕", "Send a rainy day note", "cloud.rain.fill")
        }
        if temp > 32 {
            return ("It's so hot in \(herCity)! Sending you a virtual ice cream and lots of love. 🍦☀️", "Send a 'stay cool' note", "sun.max.fill")
        }
        if temp < 0 {
            return ("Keep warm in \(herCity) today! I'm sending you a big warm hug. 🧣❤️", "Send a warm hug", "thermometer.snowflake")
        }
        if desc.contains("clear") && temp > 18 && temp < 26 {
            return ("It's such a perfect day in \(herCity)! Hope it's as beautiful as you are. 🌸✨", "Send a 'perfect day' note", "sun.max.fill")
        }
        return ("Thinking of you and the weather in \(herCity). Miss you! 💕", "Send a thinking of you note", "heart.fill")
    }
    
    var sharedWeatherMatch: String? {
        let myDaily = getFiveDayForecast(from: weatherService.myForecast)
        let herDaily = getFiveDayForecast(from: weatherService.herForecast)
        let count = min(myDaily.count, herDaily.count)
        
        for i in 0..<count {
            let myIcon = getWeatherIcon(for: myDaily[i].weather.first?.description ?? ""); let herIcon = getWeatherIcon(for: herDaily[i].weather.first?.description ?? "")
            if myIcon == herIcon {
                let dayName = getShortDay(from: myDaily[i].dt_txt)
                if myIcon.contains("rain") { return "You'll both be listening to the rain this \(dayName) 🌧️" }
                if myIcon.contains("sun") { return "Sharing sunny skies this \(dayName) ☀️" }
                if myIcon.contains("snow") { return "A shared snow day is coming up on \(dayName) ❄️" }
                if myIcon.contains("cloud") { return "Matching cozy clouds this \(dayName) ☁️" }
                return "Matching weather coming up on \(dayName)!"
            }
        }
        return "Skies are looking different this week."
    }
    
    var body: some View {
        let mySky = getSkyColors(for: weatherService.myWeather?.weather.first?.icon).first ?? .blue
        let herSky = getSkyColors(for: weatherService.herWeather?.weather.first?.icon).first ?? .blue
        
        ZStack {
            // LAYER 1: Background
            ZStack {
                Image("AppBackground")
                    .resizable().aspectRatio(contentMode: .fill).ignoresSafeArea()
                LinearGradient(gradient: Gradient(colors: [mySky.opacity(0.8), herSky.opacity(0.8)]), startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 1.0), value: weatherService.myWeather?.main.temp)
            }
            
            // LAYER 2: Subtle Ambient Glow (Optional, keeping it clean)
            Color.clear
            
            // LAYER 3: Centered Dashboard
            GeometryReader { outerGeo in
                ZStack {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            
                            // Header (Completely clear of Island)
                            VStack(spacing: 10) {
                                Text("OurSky! 💕")
                                    .font(.system(.title2, design: .rounded))
                                    .bold()
                                    .foregroundColor(.white)
                                
                                if let badge = connectionBadge {
                                    HStack(spacing: 4) { 
                                        Image(systemName: badge.icon).foregroundColor(badge.color)
                                        Text(badge.text).font(.system(.caption, design: .rounded)).bold().foregroundColor(.white) 
                                    }
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(.ultraThinMaterial)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(Color.white.opacity(0.2), lineWidth: 0.5))
                                }
                            }
                            .padding(.top, 50) // More safe space
                            .padding(.bottom, 20)
                            
                            Spacer(minLength: 10)

                            // 3D Flipping Card
                            GeometryReader { geo in
                                let availableHeight = max(0, geo.size.height - 40)
                                let cardHeight = min(availableHeight, 600)

                                ZStack {
                                    RoundedRectangle(cornerRadius: 40, style: .continuous)
                                        .fill(.ultraThinMaterial)
                                        .shadow(color: .black.opacity(0.4), radius: 25, x: 0, y: 15)

                                    ZStack {
                                        if !isFlipped {
                                            cardBackgroundSplit()
                                        }
                                        
                                        frontOfTicket()
                                            .opacity(isFlipped ? 0 : 1)
                                            .rotation3DEffect(.degrees(isFlipped ? -180 : 0), axis: (x: 0, y: 1, z: 0))

                                        backOfTicket()
                                            .opacity(isFlipped ? 1 : 0)
                                            .rotation3DEffect(.degrees(isFlipped ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
                                    
                                    // Subtle hint icon
                                    VStack {
                                        HStack {
                                            Spacer()
                                            Image(systemName: isFlipped ? "xmark.circle.fill" : "info.circle.fill")
                                                .font(.system(size: 18))
                                                .foregroundColor(.white.opacity(0.3))
                                                .padding(20)
                                        }
                                        Spacer()
                                    }
                                }
                                .aspectRatio(1/1.65, contentMode: .fit)
                                .frame(height: cardHeight)
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 20)
                                .onTapGesture {
                                    withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) {
                                        isFlipped.toggle()
                                    }
                                }
                            }
                            .frame(height: 620)
                            
                            // Visual Cue for users
                            Text("Tap card for details")
                                .font(.system(.caption2, design: .rounded))
                                .foregroundColor(.white.opacity(0.4))
                                .padding(.top, 5)
                            
                            Spacer(minLength: 20)
                        }
                        .frame(width: outerGeo.size.width)
                        .frame(minHeight: outerGeo.size.height)
                    }
                    .refreshable {
                        await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery)
                    }
                    
                    // LOVE-THEMED REFRESH OVERLAY
                    if weatherService.isRefreshing {
                        ZStack {
                            Color.black.opacity(0.3).ignoresSafeArea()
                            VStack(spacing: 15) {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 60))
                                    .foregroundColor(.pink)
                                    .symbolEffect(.bounce, options: .repeat(.continuous))
                                    .shadow(color: .pink.opacity(0.5), radius: 10)
                                
                                Text("Syncing our skies...")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .italic()
                            }
                            .padding(30)
                            .background(.ultraThinMaterial)
                            .cornerRadius(25)
                            .shadow(radius: 20)
                        }
                        .transition(.opacity.combined(with: .scale))
                    }
                }
                .animation(.spring(), value: weatherService.isRefreshing)
            }
        }
        .task {
            await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery)
            if isLiveActivityEnabled { startLiveActivity() }
        }
        .onChange(of: weatherService.myWeather?.name) {
            if isLiveActivityEnabled { startLiveActivity() }
        }
        .onChange(of: isLiveActivityEnabled) {
            if isLiveActivityEnabled {
                startLiveActivity()
            } else {
                Task {
                    for activity in Activity<SharedWeatherAttributes>.activities {
                        await activity.end(nil, dismissalPolicy: .immediate)
                    }
                }
            }
        }
        .sheet(isPresented: $showAQIDetails) {
            AQIDetailSheet(myCity: weatherService.myWeather?.name ?? "Me", herCity: weatherService.herWeather?.name ?? "Her", myAQIForecast: weatherService.myAQIForecast, herAQIForecast: weatherService.herAQIForecast).presentationDetents([.fraction(0.7)])
        }
        .sheet(isPresented: $showRainDetails) {
            RainDetailSheet(myCity: weatherService.myWeather?.name ?? "Me", herCity: weatherService.herWeather?.name ?? "Her", myForecast: weatherService.myForecast, herForecast: weatherService.herForecast).presentationDetents([.fraction(0.55)])
        }
        .sheet(isPresented: $showWindDetails) {
            WindDetailSheet(myCity: weatherService.myWeather?.name ?? "Me", herCity: weatherService.herWeather?.name ?? "Her", myForecast: weatherService.myForecast, herForecast: weatherService.herForecast).presentationDetents([.fraction(0.55)])
        }
    }
    
    // MARK: - FRONT OF TICKET
    @ViewBuilder
    func frontOfTicket() -> some View {
        VStack(spacing: 0) {
            
            // TOP HALF: YOU
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(weatherService.myWeather?.name.uppercased() ?? mySearchQuery.uppercased())
                            .font(.system(.subheadline, design: .rounded)).bold().foregroundColor(.white.opacity(0.6)).tracking(2)
                        
                        if let timezone = weatherService.myWeather?.timezone {
                            Text(getLocalTime(offset: timezone)).font(.system(.caption, design: .rounded)).bold().foregroundColor(.white.opacity(0.8))
                        }
                        
                        Text(formatTemp(weatherService.myWeather?.main.temp ?? 0))
                            .font(.system(size: 72, weight: .bold, design: .rounded)).foregroundColor(.white).shadow(color: .black.opacity(0.2), radius: 10)
                        
                        Text(weatherService.myWeather?.weather.first?.description.capitalized ?? "Loading...")
                            .font(.system(.subheadline, design: .rounded)).foregroundColor(.white)
                        
                        let myTemp = weatherService.myWeather?.main.temp ?? 0
                        let myWind = weatherService.myWeather?.wind.speed ?? 0
                        Text("H: \(formatTemp(myTemp + 3)) • L: \(formatTemp(myTemp - 3)) • Wind \(formatWind(myWind))")
                            .font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.6))
                        
                        outfitBadge(for: myTemp)
                    }
                    Spacer()
                    Image(systemName: getWeatherIcon(for: weatherService.myWeather?.weather.first?.description ?? ""))
                        .font(.system(size: 55)).symbolRenderingMode(.multicolor).shadow(radius: 8)
                }
                .padding(.top, 35).padding(.horizontal, 30)
                Spacer()
            }
            .frame(maxHeight: .infinity)
            
            // BOTTOM HALF: HER
            VStack(spacing: 0) {
                // MANDATORY GAP: Ensures Chicago stays below the flight path
                Spacer(minLength: 50) 
                
                HStack(alignment: .bottom) {
                    Image(systemName: getWeatherIcon(for: weatherService.herWeather?.weather.first?.description ?? ""))
                        .font(.system(size: 55)).symbolRenderingMode(.multicolor).shadow(radius: 8)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(weatherService.herWeather?.name.uppercased() ?? herSearchQuery.uppercased())
                            .font(.system(.subheadline, design: .rounded)).bold().foregroundColor(.white.opacity(0.6)).tracking(2)
                        
                        if let timezone = weatherService.herWeather?.timezone {
                            Text(getLocalTime(offset: timezone)).font(.system(.caption, design: .rounded)).bold().foregroundColor(.white.opacity(0.8))
                        }
                        
                        Text(formatTemp(weatherService.herWeather?.main.temp ?? 0))
                            .font(.system(size: 72, weight: .bold, design: .rounded)).foregroundColor(.white).shadow(color: .black.opacity(0.2), radius: 10)
                        
                        Text(weatherService.herWeather?.weather.first?.description.capitalized ?? "Loading...")
                            .font(.system(.subheadline, design: .rounded)).foregroundColor(.white)
                        
                        let herTemp = weatherService.herWeather?.main.temp ?? 0
                        let herWind = weatherService.herWeather?.wind.speed ?? 0
                        Text("H: \(formatTemp(herTemp + 3)) • L: \(formatTemp(herTemp - 3)) • Wind \(formatWind(herWind))")
                            .font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.6))
                        
                        outfitBadge(for: herTemp)
                    }
                }
                .padding(.horizontal, 30)
                
                Spacer(minLength: 15)
                
                // Action Area
                VStack(spacing: 0) {
                    if let note = loveNote {
                        Button(action: { sendText(message: note.message) }) {
                            HStack(spacing: 10) {
                                Image(systemName: note.icon).font(.system(size: 14))
                                Text(note.label).font(.system(size: 14, design: .rounded)).bold()
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 24).padding(.vertical, 14)
                            .background(Color.pink.opacity(0.8))
                            .clipShape(Capsule())
                            .shadow(color: .pink.opacity(0.3), radius: 10)
                        }
                    }
                }
                .padding(.bottom, 30)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(
            // THE FLIGHT PATH DIVIDER
            VStack(spacing: 6) {
                if !weatherService.distanceString.isEmpty {
                    Text(weatherService.distanceString)
                        .font(.system(.caption2, design: .rounded)).bold().foregroundColor(.white.opacity(0.7)).tracking(1)
                }
                
                HStack(spacing: 12) {
                    Circle().frame(width: 5, height: 5).foregroundColor(.white.opacity(0.3))
                    ZStack {
                        Line().stroke(style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])).frame(height: 1).foregroundColor(.white.opacity(0.2))
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.6)) { planeRotation += 360 }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                let tempCity = mySearchQuery; mySearchQuery = herSearchQuery; herSearchQuery = tempCity
                                Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
                            }
                        }) {
                            Image(systemName: "airplane").font(.system(size: 18, weight: .bold)).foregroundColor(.white).rotation3DEffect(.degrees(planeRotation), axis: (x: 0, y: 1, z: 0)).shadow(radius: 5)
                        }
                    }
                    Circle().frame(width: 5, height: 5).foregroundColor(.white.opacity(0.3))
                }
                .padding(.horizontal, 40)
            }
        )
    }

    @ViewBuilder
    func outfitBadge(for temp: Double) -> some View {
        let outfit = getOutfit(for: temp)
        HStack(spacing: 6) {
            Image(systemName: outfit.icon).font(.caption2)
            Text(outfit.text).font(.system(.caption2, design: .rounded)).bold()
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
        .foregroundColor(.yellow)
        .padding(.top, 4)
    }
    
    // MARK: - BACK OF TICKET
    @ViewBuilder
    func backOfTicket() -> some View {
        VStack {
            HStack {
                Text("Forecast Data").font(.title2).bold().foregroundColor(.white)
                Spacer()
            }.padding(.bottom, 10)
            
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    
                    VStack(spacing: 12) {
                        if let match = sharedWeatherMatch {
                            HStack {
                                Image(systemName: "calendar.badge.clock").foregroundColor(.pink)
                                Text(match).font(.caption).bold().foregroundColor(.white)
                                Spacer()
                            }
                            Divider().background(Color.white.opacity(0.3))
                        }
                        
                        HStack(spacing: 15) {
                            if let mySys = weatherService.myWeather?.sys, let myTz = weatherService.myWeather?.timezone {
                                SunArcView(title: "YOUR SUN", sunrise: mySys.sunrise, sunset: mySys.sunset, timezoneOffset: myTz)
                            }
                            Divider().background(Color.white.opacity(0.3)).frame(height: 50)
                            if let herSys = weatherService.herWeather?.sys, let herTz = weatherService.herWeather?.timezone {
                                SunArcView(title: "HER SUN", sunrise: herSys.sunrise, sunset: herSys.sunset, timezoneOffset: herTz)
                            }
                        }.padding(.vertical, 5)
                        
                        if let herSys = weatherService.herWeather?.sys, let herTz = weatherService.herWeather?.timezone {
                            Text("Best FaceTime lighting: \(getGoldenHour(sunset: herSys.sunset, offset: herTz))").font(.caption2).bold().foregroundColor(.orange)
                        }
                    }.padding().background(Color.white.opacity(0.1)).cornerRadius(15)
                    
                    HStack(spacing: 15) {
                        Button(action: { showAQIDetails.toggle() }) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack { 
                                    Image(systemName: "aqi.medium")
                                    Text("AQI").font(.system(size: 10, weight: .bold)) 
                                }.foregroundColor(.white.opacity(0.7))
                                
                                HStack(alignment: .lastTextBaseline, spacing: 4) {
                                    Text("\(weatherService.myAQI)").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundColor(getAQIColor(weatherService.myAQI))
                                    Text("/ 5").font(.system(size: 10)).foregroundColor(.white.opacity(0.4))
                                    Spacer()
                                    Text("\(weatherService.herAQI)").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundColor(getAQIColor(weatherService.herAQI))
                                    Text("/ 5").font(.system(size: 10)).foregroundColor(.white.opacity(0.4))
                                }
                                
                                // Number Zone Scale
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.1)).frame(height: 4)
                                    HStack(spacing: 0) {
                                        ForEach(1...5, id: \.self) { i in
                                            Circle().fill(getAQIColor(i)).frame(width: 4, height: 4)
                                            if i < 5 { Spacer() }
                                        }
                                    }
                                }
                                .padding(.top, 2)
                                
                                Text(getAQIText(weatherService.myAQI)).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.6))
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity)
                            .frame(height: 100)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(15)
                        }.buttonStyle(PlainButtonStyle())
                        
                        Button(action: { showWindDetails.toggle() }) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack { 
                                    Image(systemName: "wind")
                                    Text("WIND").font(.system(size: 10, weight: .bold)) 
                                }.foregroundColor(.white.opacity(0.7))
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("YOU").font(.system(size: 8)).foregroundColor(.white.opacity(0.4))
                                        Spacer()
                                        Text("\(Int(useImperial ? (weatherService.myWeather?.wind.speed ?? 0) * 0.621371 : (weatherService.myWeather?.wind.speed ?? 0)))").font(.system(size: 18, weight: .bold, design: .rounded)) + Text(useImperial ? " mph" : " km/h").font(.system(size: 8)).foregroundColor(.white.opacity(0.6))
                                    }
                                    HStack {
                                        Text("HER").font(.system(size: 8)).foregroundColor(.white.opacity(0.4))
                                        Spacer()
                                        Text("\(Int(useImperial ? (weatherService.herWeather?.wind.speed ?? 0) * 0.621371 : (weatherService.herWeather?.wind.speed ?? 0)))").font(.system(size: 18, weight: .bold, design: .rounded)) + Text(useImperial ? " mph" : " km/h").font(.system(size: 8)).foregroundColor(.white.opacity(0.6))
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity)
                            .frame(height: 100)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(15)
                        }.buttonStyle(PlainButtonStyle())
                    }
                    
                    Button(action: { showRainDetails.toggle() }) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack { Image(systemName: "cloud.rain.fill"); Text("RAIN CHANCE").font(.caption2).bold(); Spacer(); Text("Forecast").font(.system(size: 9)).foregroundColor(.white.opacity(0.5)) }.foregroundColor(.white.opacity(0.7))
                            HStack {
                                VStack(alignment: .leading) {
                                    Text("YOU").font(.system(size: 9)).foregroundColor(.white.opacity(0.5))
                                    let myPop = Int((weatherService.myForecast.first?.pop ?? 0) * 100)
                                    Text("\(myPop)%").font(.caption).bold().foregroundColor(.white)
                                }
                                Spacer()
                                VStack(alignment: .trailing) {
                                    Text("HER").font(.system(size: 9)).foregroundColor(.white.opacity(0.5))
                                    let herPop = Int((weatherService.herForecast.first?.pop ?? 0) * 100)
                                    Text("\(herPop)%").font(.caption).bold().foregroundColor(.white)
                                }
                            }
                        }.padding(12).background(Color.white.opacity(0.1)).cornerRadius(15)
                    }.buttonStyle(PlainButtonStyle())
                    
                    VStack(alignment: .leading) {
                        Text(weatherService.myWeather?.name ?? "Me").font(.caption).bold().foregroundColor(.white.opacity(0.6))
                        hourlyScroll(forecast: weatherService.myForecast)
                        Divider().background(Color.white.opacity(0.3)).padding(.vertical, 5)
                        Text(weatherService.herWeather?.name ?? "Her").font(.caption).bold().foregroundColor(.white.opacity(0.6))
                        hourlyScroll(forecast: weatherService.herForecast)
                    }.padding().background(Color.white.opacity(0.1)).cornerRadius(15)
                    
                    let myDaily = getFiveDayForecast(from: weatherService.myForecast); let herDaily = getFiveDayForecast(from: weatherService.herForecast)
                    let count = min(myDaily.count, herDaily.count)
                    
                    if count > 0 {
                        VStack(spacing: 12) {
                            HStack {
                                Text("DAY").font(.caption2).bold().foregroundColor(.white.opacity(0.5)).frame(width: 40, alignment: .leading)
                                Spacer()
                                Text("YOU").font(.caption2).bold().foregroundColor(.white.opacity(0.5)).frame(width: 80, alignment: .center)
                                Spacer()
                                Text("HER").font(.caption2).bold().foregroundColor(.white.opacity(0.5)).frame(width: 80, alignment: .center)
                            }.padding(.bottom, 5)
                            
                            ForEach(0..<count, id: \.self) { i in
                                HStack {
                                    Text(getShortDay(from: myDaily[i].dt_txt)).font(.subheadline).bold().foregroundColor(.white).frame(width: 40, alignment: .leading)
                                    Spacer()
                                    weatherRow(item: myDaily[i])
                                    Spacer()
                                    weatherRow(item: herDaily[i])
                                }
                                if i < count - 1 { Divider().background(Color.white.opacity(0.2)) }
                            }
                        }.padding().background(Color.white.opacity(0.1)).cornerRadius(15)
                    }
                }
            }
        }.padding(25)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - Sub-Components & Helpers
    @ViewBuilder
    func hourlyScroll(forecast: [ForecastItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 15) {
                ForEach(Array(forecast.prefix(8))) { item in
                    VStack(spacing: 6) {
                        Text(getShortTime(from: item.dt_txt)).font(.caption2).foregroundColor(.white.opacity(0.7))
                        Image(systemName: getWeatherIcon(for: item.weather.first?.description ?? "")).font(.body).symbolRenderingMode(.multicolor)
                        Text(formatTemp(item.main.temp)).font(.caption).bold().foregroundColor(.white)
                    }
                }
            }
        }
    }
    
    func weatherRow(item: ForecastItem) -> some View {
        HStack(spacing: 5) {
            Image(systemName: getWeatherIcon(for: item.weather.first?.description ?? "")).symbolRenderingMode(.multicolor)
            Text(formatTemp(item.main.temp)).font(.subheadline).bold().foregroundColor(.white)
        }.frame(width: 80, alignment: .center)
    }
    
    func getWeatherIcon(for d: String) -> String {
        let desc = d.lowercased()
        if desc.contains("clear") { return "sun.max.fill" }
        if desc.contains("cloud") { return "cloud.fill" }
        if desc.contains("rain") { return "cloud.rain.fill" }
        if desc.contains("snow") { return "snowflake" }
        if desc.contains("bolt") || desc.contains("thunder") { return "cloud.bolt.fill" }
        return "cloud.sun.fill"
    }
    
    func getOutfit(for temp: Double) -> (text: String, icon: String) {
        if temp <= 5 { return ("Heavy Coat", "snowflake") }
        else if temp <= 14 { return ("Light Jacket", "wind") }
        else if temp <= 22 { return ("T-Shirt", "tshirt.fill") }
        else { return ("Shorts & Shades", "sun.max.fill") }
    }
    
    func getSkyColors(for i: String?) -> [Color] {
        guard let icon = i else { return [.blue, .indigo] }
        if icon.contains("01") { return [Color.orange, Color.yellow] } // Sunny
        if icon.contains("02") || icon.contains("03") || icon.contains("04") { return [Color.gray, Color(white: 0.4)] } // Cloudy
        if icon.contains("09") || icon.contains("10") { return [Color.blue, Color(red: 0.1, green: 0.2, blue: 0.4)] } // Rain
        if icon.contains("11") { return [Color.purple, Color.black] } // Thunder
        if icon.contains("13") { return [Color.cyan, Color.white.opacity(0.8)] } // Snow
        return (icon.hasSuffix("n")) ? [.indigo, .black] : [.blue, .cyan]
    }
    
    @ViewBuilder
    func cardBackgroundSplit() -> some View {
        VStack(spacing: 0) {
            weatherHalf(icon: weatherService.myWeather?.weather.first?.icon, desc: weatherService.myWeather?.weather.first?.description)
            weatherHalf(icon: weatherService.herWeather?.weather.first?.icon, desc: weatherService.herWeather?.weather.first?.description)
        }
    }

    @ViewBuilder
    func weatherHalf(icon: String?, desc: String?) -> some View {
        let colors = getSkyColors(for: icon)
        ZStack {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom).opacity(0.25)
            if let desc = desc {
                SpriteView(scene: WeatherScene(weatherType: desc), options: [.allowsTransparency])
                    .opacity(desc.contains("snow") ? 0.8 : 0.4)
                    .blendMode(.screen)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    func getLocalTime(offset: Int) -> String { let f = DateFormatter(); f.timeZone = TimeZone(secondsFromGMT: offset); f.dateFormat = "h:mm a"; return f.string(from: Date()) }
    func getShortTime(from d: String) -> String { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; guard let date = f.date(from: d) else { return "" }; f.dateFormat = "h a"; return f.string(from: date) }
    func getShortDay(from d: String) -> String { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; guard let date = f.date(from: d) else { return "" }; f.dateFormat = "EEE"; return f.string(from: date) }
    func getFiveDayForecast(from f: [ForecastItem]) -> [ForecastItem] { f.filter { $0.dt_txt.contains("15:00:00") } }
    func getAQIText(_ aqi: Int) -> String { switch aqi { case 1: return "Good"; case 2: return "Fair"; case 3: return "Moderate"; case 4: return "Poor"; case 5: return "Very Poor"; default: return "Unknown" } }
    func getAQIColor(_ aqi: Int) -> Color { switch aqi { case 1: return .green; case 2: return .yellow; case 3: return .orange; case 4: return .red; case 5: return .purple; default: return .gray } }
    func sendText(message: String) { let encodedMessage = message.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""; if let url = URL(string: "sms:&body=\(encodedMessage)") { UIApplication.shared.open(url) } }
    
    func getGoldenHour(sunset: TimeInterval, offset: Int) -> String {
        let date = Date(timeIntervalSince1970: sunset).addingTimeInterval(-3600); let f = DateFormatter(); f.timeZone = TimeZone(secondsFromGMT: offset); f.dateFormat = "h:mm a"; return f.string(from: date)
    }
    
    func formatTemp(_ temp: Double) -> String {
        let rounded = Int(temp)
        if useImperial {
            let f = (rounded * 9/5) + 32
            return "\(f)°"
        }
        return "\(rounded)°"
    }

    func formatWind(_ speed: Double) -> String {
        if useImperial {
            let mph = Int(speed * 0.621371)
            return "\(mph) mph"
        }
        return "\(Int(speed)) km/h"
    }
    
    func startLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = SharedWeatherAttributes(myCity: mySearchQuery, herCity: herSearchQuery)
        let contentState = SharedWeatherAttributes.ContentState(
            myTemp: Int(weatherService.myWeather?.main.temp ?? 0),
            myIcon: getWeatherIcon(for: weatherService.myWeather?.weather.first?.description ?? ""),
            herTemp: Int(weatherService.herWeather?.main.temp ?? 0),
            herIcon: getWeatherIcon(for: weatherService.herWeather?.weather.first?.description ?? "")
        )
        Task {
            let activityContent = ActivityContent(state: contentState, staleDate: nil)
            for activity in Activity<SharedWeatherAttributes>.activities { await activity.end(activityContent, dismissalPolicy: .immediate) }
            do { let _ = try Activity.request(attributes: attributes, content: activityContent) } catch { print("Failed to launch Island: \(error)") }
        }
    }
}

// MARK: - Safe External Sub-Views (No changes here, just keeping them safe)
struct RainDetailSheet: View {
    var myCity: String; var herCity: String; var myForecast: [ForecastItem]; var herForecast: [ForecastItem]
    struct ChartDataPoint: Identifiable { let id = UUID(); let time: String; let rain: Double; let wind: Double }
    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Image(systemName: "cloud.rain.fill").foregroundColor(.cyan); Text("Precipitation & Wind").font(.headline).foregroundColor(.white); Spacer()
                HStack(spacing: 10) { HStack(spacing: 4) { Circle().fill(.cyan).frame(width: 8); Text("Rain %").font(.caption2).foregroundColor(.white) }; HStack(spacing: 4) { Circle().fill(.yellow).frame(width: 8); Text("Wind").font(.caption2).foregroundColor(.white) } }
            }
            ScrollView(showsIndicators: false) { VStack(spacing: 35) { cityChart(city: myCity, forecast: myForecast); cityChart(city: herCity, forecast: herForecast) } }
        }.padding(30).frame(maxWidth: .infinity, maxHeight: .infinity).background(LinearGradient(colors: [Color(red: 0.1, green: 0.1, blue: 0.25), Color(red: 0.05, green: 0.05, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
    }
    @ViewBuilder func cityChart(city: String, forecast: [ForecastItem]) -> some View {
        let chartData: [ChartDataPoint] = forecast.prefix(8).map { item in ChartDataPoint(time: getShortTime(from: item.dt_txt), rain: (item.pop ?? 0.0) * 100.0, wind: item.wind.speed) }
        VStack(alignment: .leading) {
            Text(city.uppercased()).font(.caption).bold().foregroundColor(.white.opacity(0.7))
            Chart(chartData) { dataPoint in
                BarMark(x: .value("Time", dataPoint.time), y: .value("Rain %", dataPoint.rain)).foregroundStyle(LinearGradient(colors: [.cyan, .blue], startPoint: .top, endPoint: .bottom)).cornerRadius(4)
                LineMark(x: .value("Time", dataPoint.time), y: .value("Wind", dataPoint.wind)).foregroundStyle(.yellow).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).interpolationMethod(.catmullRom)
            }.frame(height: 120).chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { AxisGridLine().foregroundStyle(.white.opacity(0.2)); AxisValueLabel().foregroundStyle(.white.opacity(0.7)) } }.chartXAxis { AxisMarks { AxisValueLabel().foregroundStyle(.white.opacity(0.7)) } }
        }
    }
    func getShortTime(from d: String) -> String { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; guard let date = f.date(from: d) else { return "" }; f.dateFormat = "ha"; return f.string(from: date) }
}

struct AQIDetailSheet: View {
    var myCity: String; var herCity: String; var myAQIForecast: [AQIData]; var herAQIForecast: [AQIData]
    @AppStorage("useFahrenheit") private var useImperial = false
    
    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Image(systemName: "wind").foregroundColor(.green)
                Text("Air Quality Deep Dive").font(.headline).foregroundColor(.white)
                Spacer()
                Text("Hourly Forecast").font(.caption2).foregroundColor(.white.opacity(0.5))
            }
            
            ScrollView(showsIndicators: false) {
                VStack(spacing: 25) {
                    aqiSection(city: myCity, forecast: myAQIForecast)
                    Divider().background(Color.white.opacity(0.2))
                    aqiSection(city: herCity, forecast: herAQIForecast)
                }
                .padding(.vertical, 10)
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [Color(red: 0.1, green: 0.15, blue: 0.2), Color(red: 0.05, green: 0.05, blue: 0.1)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
    }
    
    @ViewBuilder
    func aqiSection(city: String, forecast: [AQIData]) -> some View {
        let current = forecast.first
        let aqi = current?.main.aqi ?? 1
        
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .firstTextBaseline) {
                Text(city.uppercased()).font(.caption).bold().foregroundColor(.white.opacity(0.7))
                Spacer()
                Text("Safety Level:").font(.system(.caption2, design: .rounded)).foregroundColor(.white.opacity(0.5))
                Text("\(aqi)").font(.system(.title3, design: .rounded)).bold().foregroundColor(getAQIColor(aqi))
                Text("/ 5").font(.system(.caption2, design: .rounded)).foregroundColor(.white.opacity(0.5))
            }
            
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(getAQIText(aqi))
                        .font(.system(size: 32, weight: .black, design: .rounded))
                        .foregroundColor(getAQIColor(aqi))
                    Text(getHealthMessage(aqi))
                        .font(.system(.caption, design: .rounded))
                        .foregroundColor(.white.opacity(0.8))
                        .lineLimit(2)
                }
                Spacer()
                ZStack {
                    Circle()
                        .stroke(getAQIColor(aqi).opacity(0.2), lineWidth: 8)
                        .frame(width: 70, height: 70)
                    Circle()
                        .trim(from: 0, to: CGFloat(aqi) / 5.0)
                        .stroke(getAQIColor(aqi), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .frame(width: 70, height: 70)
                        .rotationEffect(.degrees(-90))
                    Text("\(aqi)")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
            }
            
            // Hourly Chart
            VStack(alignment: .leading, spacing: 8) {
                Text("12-HOUR TREND").font(.system(size: 9)).bold().foregroundColor(.white.opacity(0.4))
                Chart(forecast.prefix(12)) { item in
                    BarMark(
                        x: .value("Time", getShortTime(from: item.dt)),
                        y: .value("AQI", item.main.aqi)
                    )
                    .foregroundStyle(getAQIColor(item.main.aqi).gradient)
                    .cornerRadius(4)
                    .annotation(position: .top) {
                        Text("\(item.main.aqi)")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(.white.opacity(0.8))
                    }
                }
                .frame(height: 80)
                .chartYAxis(.hidden)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 6)) {
                        AxisValueLabel().foregroundStyle(.white.opacity(0.5)).font(.system(size: 10))
                    }
                }
            }
            .padding(12)
            .background(Color.white.opacity(0.05))
            .cornerRadius(12)
            
            // Components Grid
            if let components = current?.components {
                let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
                LazyVGrid(columns: columns, spacing: 10) {
                    componentView(label: "PM2.5", value: components["pm2_5"] ?? 0)
                    componentView(label: "PM10", value: components["pm10"] ?? 0)
                    componentView(label: "NO₂", value: components["no2"] ?? 0)
                    componentView(label: "O₃", value: components["o3"] ?? 0)
                    componentView(label: "CO", value: components["co"] ?? 0)
                    componentView(label: "SO₂", value: components["so2"] ?? 0)
                }
            }
        }
    }
    
    @ViewBuilder
    func componentView(label: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 8)).bold().foregroundColor(.white.opacity(0.4))
            Text(String(format: "%.1f", value)).font(.system(size: 12, weight: .medium)).foregroundColor(.white)
            Text("μg/m³").font(.system(size: 6)).foregroundColor(.white.opacity(0.3))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(Color.white.opacity(0.03))
        .cornerRadius(8)
    }
    
    func getShortTime(from d: TimeInterval) -> String {
        let date = Date(timeIntervalSince1970: d)
        let f = DateFormatter()
        f.dateFormat = "ha"
        return f.string(from: date)
    }
    
    func getAQIText(_ aqi: Int) -> String { switch aqi { case 1: return "Excellent"; case 2: return "Fair"; case 3: return "Moderate"; case 4: return "Poor"; case 5: return "Very Poor"; default: return "Unknown" } }
    func getAQIColor(_ aqi: Int) -> Color { switch aqi { case 1: return .green; case 2: return Color(red: 0.6, green: 0.9, blue: 0.2); case 3: return .yellow; case 4: return .orange; case 5: return .red; default: return .gray } }
    func getHealthMessage(_ aqi: Int) -> String { switch aqi { case 1: return "Air is fresh and clean!"; case 2: return "Generally good for most."; case 3: return "Sensitive groups take care."; case 4: return "Health effects may occur."; case 5: return "Health warning: emergency!"; default: return "Fetching..." } }
}

struct WindDetailSheet: View {
    var myCity: String; var herCity: String; var myForecast: [ForecastItem]; var herForecast: [ForecastItem]
    @AppStorage("useFahrenheit") private var useImperial = false
    
    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Image(systemName: "wind").foregroundColor(.yellow)
                Text("Wind Forecast").font(.headline).foregroundColor(.white)
                Spacer()
            }
            
            ScrollView(showsIndicators: false) {
                VStack(spacing: 25) {
                    windChart(city: myCity, forecast: myForecast)
                    windChart(city: herCity, forecast: herForecast)
                }
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [Color(red: 0.1, green: 0.1, blue: 0.25), Color(red: 0.05, green: 0.05, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
    }
    
    @ViewBuilder
    func windChart(city: String, forecast: [ForecastItem]) -> some View {
        let maxWind = forecast.prefix(12).map { $0.wind.speed }.max() ?? 0
        let displayMax = useImperial ? Int(maxWind * 0.621371) : Int(maxWind)
        
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(city.uppercased()).font(.caption).bold().foregroundColor(.white.opacity(0.7))
                Spacer()
                Text("Max: \(displayMax) \(useImperial ? "mph" : "km/h")").font(.caption2).bold().foregroundColor(.yellow)
            }
            
            Chart(forecast.prefix(12)) { item in
                let speed = useImperial ? item.wind.speed * 0.621371 : item.wind.speed
                BarMark(
                    x: .value("Time", getShortTime(from: item.dt_txt)),
                    y: .value("Wind Speed", speed)
                )
                .foregroundStyle(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                .cornerRadius(4)
            }
            .frame(height: 120)
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) {
                    AxisGridLine().foregroundStyle(.white.opacity(0.1))
                    AxisValueLabel().foregroundStyle(.white.opacity(0.7))
                }
            }
            .chartXAxis {
                AxisMarks {
                    AxisValueLabel().foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .padding(15)
        .background(Color.white.opacity(0.05))
        .cornerRadius(15)
    }
    
    func getShortTime(from d: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        guard let date = f.date(from: d) else { return "" }
        f.dateFormat = "ha"
        return f.string(from: date)
    }
}

struct SunArcView: View {
    var title: String; var sunrise: TimeInterval; var sunset: TimeInterval; var timezoneOffset: Int
    var progress: Double { let now = Date().timeIntervalSince1970; let total = sunset - sunrise; if total <= 0 { return 0 }; let elapsed = now - sunrise; return max(0, min(1, elapsed / total)) }
    var body: some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2).bold().foregroundColor(.white.opacity(0.7))
            GeometryReader { geo in
                let w = geo.size.width; let h = geo.size.height; let r = min(w / 2, h); let cx = w / 2; let cy = h
                ZStack(alignment: .topLeading) {
                    Path { path in path.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false) }.stroke(style: StrokeStyle(lineWidth: 2, dash: [4])).foregroundColor(.white.opacity(0.3))
                    Path { path in path.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: .degrees(180), endAngle: .degrees(180 + (progress * 180)), clockwise: false) }.stroke(Color.orange, lineWidth: 3)
                    let angle = .pi + (progress * .pi); let sunX = cx + CGFloat(cos(angle)) * r; let sunY = cy + CGFloat(sin(angle)) * r
                    Image(systemName: "sun.max.fill").font(.system(size: 14)).foregroundColor(.yellow).shadow(color: .orange, radius: 5).position(x: sunX, y: sunY)
                }
            }.frame(height: 40)
            HStack { Text(getTime(sunrise)).font(.system(size: 9)).foregroundColor(.white.opacity(0.6)); Spacer(); Text(getTime(sunset)).font(.system(size: 9)).foregroundColor(.white.opacity(0.6)) }
        }.padding(.horizontal, 5)
    }
    func getTime(_ time: TimeInterval) -> String { let f = DateFormatter(); f.timeZone = TimeZone(secondsFromGMT: timezoneOffset); f.dateFormat = "h:mm a"; return f.string(from: Date(timeIntervalSince1970: time)) }
}

struct Line: Shape { func path(in rect: CGRect) -> Path { var path = Path(); path.move(to: CGPoint(x: 0, y: rect.midY)); path.addLine(to: CGPoint(x: rect.width, y: rect.midY)); return path } }

class LocationSearchCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var searchQuery = ""; @Published var completions: [MKLocalSearchCompletion] = []
    private var completer: MKLocalSearchCompleter; private var cancellable: AnyCancellable?
    override init() {
        completer = MKLocalSearchCompleter(); completer.resultTypes = .address; super.init(); completer.delegate = self
        cancellable = $searchQuery.debounce(for: .milliseconds(300), scheduler: RunLoop.main).sink { [weak self] query in if query.isEmpty { self?.completions = [] } else { self?.completer.queryFragment = query } }
    }
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { self.completions = completer.results }
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {}
}
