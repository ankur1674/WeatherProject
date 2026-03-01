import SwiftUI
import MapKit
import Combine
import SpriteKit
import ActivityKit
import Charts

// MARK: - THE ROUTER (Master Tab Controller)
struct ContentView: View {
    @StateObject private var weatherService = WeatherService()
    
    // The Master State for the cities
    @State private var mySearchQuery = "Toronto"
    @State private var herSearchQuery = "Chicago"
    @State private var selectedTab = 0
    
    init() {
        let appearance = UITabBarAppearance()
        appearance.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        UITabBar.appearance().standardAppearance = appearance
        if #available(iOS 15.0, *) { UITabBar.appearance().scrollEdgeAppearance = appearance }
    }
    
    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView(
                weatherService: weatherService,
                mySearchQuery: $mySearchQuery,
                herSearchQuery: $herSearchQuery
            )
            .tabItem { Label("Dashboard", systemImage: "cloud.sun.fill") }
            .tag(0)
            
            SearchView(
                weatherService: weatherService,
                mySearchQuery: $mySearchQuery,
                herSearchQuery: $herSearchQuery,
                selectedTab: $selectedTab
            )
            .tabItem { Label("Search", systemImage: "magnifyingglass") }
            .tag(1)
        }
        .tint(.white)
        .preferredColorScheme(.dark)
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
    
    @State private var isFlipped = false
    @State private var planeRotation: Double = 0
    
    @State private var showAQIDetails = false
    @State private var showRainDetails = false
    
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
    
    var carePrompt: (message: String, label: String, icon: String)? {
        guard let hers = weatherService.herWeather else { return nil }
        let temp = hers.main.temp; let desc = hers.weather.first?.description.lowercased() ?? ""; let herCity = hers.name
        if temp < 0 { return ("Hey! I saw it's freezing in \(herCity) today. Please bundle up! ❤️", "Remind her to bundle up", "mitten.fill") }
        if temp > 30 { return ("It's super hot in \(herCity)! Stay hydrated today 💧", "Remind her to stay hydrated", "drop.fill") }
        if desc.contains("rain") { return ("Looks like rain in \(herCity)! Don't forget your umbrella ☔️", "Remind her to take an umbrella", "umbrella.fill") }
        if desc.contains("snow") { return ("It's snowing in \(herCity)! Wish we could build a snowman together ❄️", "Send a cozy snow text", "snowflake") }
        return nil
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
        let mySky = getSkyColor(for: weatherService.myWeather?.weather.first?.icon)
        let herSky = getSkyColor(for: weatherService.herWeather?.weather.first?.icon)
        
        ZStack {
            // LAYER 1: Background
            ZStack {
                Image("AppBackground")
                    .resizable().aspectRatio(contentMode: .fill).ignoresSafeArea()
                LinearGradient(gradient: Gradient(colors: [mySky.opacity(0.8), herSky.opacity(0.8)]), startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 1.0), value: weatherService.myWeather?.main.temp)
            }
            
            // LAYER 2: Particles
            HStack(spacing: 0) {
                if let myDesc = weatherService.myWeather?.weather.first?.description {
                    SpriteView(scene: WeatherScene(weatherType: myDesc), options: [.allowsTransparency]).frame(maxWidth: .infinity, maxHeight: .infinity).transition(.opacity)
                }
                if let herDesc = weatherService.herWeather?.weather.first?.description {
                    SpriteView(scene: WeatherScene(weatherType: herDesc), options: [.allowsTransparency]).frame(maxWidth: .infinity, maxHeight: .infinity).transition(.opacity)
                }
            }.ignoresSafeArea().allowsHitTesting(false).id("\(weatherService.myWeather?.name ?? "")-\(weatherService.herWeather?.name ?? "")")
            
            // LAYER 3: Centered Dashboard
            VStack(spacing: 0) {
                
                // Header (Sits safely below Dynamic Island)
                VStack(spacing: 5) {
                    Text("Distance Weather").font(.title2).bold().foregroundColor(.white).padding(.top, 10)
                    if let badge = connectionBadge {
                        HStack(spacing: 4) { Image(systemName: badge.icon).foregroundColor(badge.color); Text(badge.text).font(.caption).bold().foregroundColor(.white) }
                            .padding(.horizontal, 12).padding(.vertical, 6).background(Color.white.opacity(0.2)).clipShape(Capsule())
                    } else {
                        Color.clear.frame(height: 28)
                    }
                }
                .padding(.bottom, 15)
                
                Spacer(minLength: 12)

                // 3D Flipping Card - Responsive to available height
                GeometryReader { geo in
                    // Reserve some vertical space for header/footer
                    let availableHeight = max(0, geo.size.height - 40)
                    let cardHeight = min(availableHeight, 600)

                    ZStack {
                        RoundedRectangle(cornerRadius: 35)
                            .fill(.ultraThinMaterial)
                            .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)

                        ZStack {
                            frontOfTicket()
                                .opacity(isFlipped ? 0 : 1)
                                .rotation3DEffect(.degrees(isFlipped ? -180 : 0), axis: (x: 0, y: 1, z: 0))

                            backOfTicket()
                                .opacity(isFlipped ? 1 : 0)
                                .rotation3DEffect(.degrees(isFlipped ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                        }
                        .clipped()
                    }
                    .aspectRatio(1/1.55, contentMode: .fit)
                    .frame(height: cardHeight)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 25)
                    .animation(.spring(response: 0.6, dampingFraction: 0.8, blendDuration: 0), value: isFlipped)
                }
                .frame(maxHeight: 650)
                
                Spacer(minLength: 12)
            }
            .padding(.bottom, 12)
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 12)
            }
        }
        .task {
            await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery)
            startLiveActivity()
        }
        .onChange(of: weatherService.myWeather?.name) {
            startLiveActivity()
        }
        .sheet(isPresented: $showAQIDetails) {
            AQIDetailSheet(myCity: weatherService.myWeather?.name ?? "Me", herCity: weatherService.herWeather?.name ?? "Her", myAQI: weatherService.myAQI, herAQI: weatherService.herAQI).presentationDetents([.fraction(0.55)])
        }
        .sheet(isPresented: $showRainDetails) {
            RainDetailSheet(myCity: weatherService.myWeather?.name ?? "Me", herCity: weatherService.herWeather?.name ?? "Her", myForecast: weatherService.myForecast, herForecast: weatherService.herForecast).presentationDetents([.fraction(0.55)])
        }
    }
    
    // MARK: - FRONT OF TICKET
    @ViewBuilder
    func frontOfTicket() -> some View {
        VStack {
            Spacer(minLength: 10)
            
            // Top Left: You
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(weatherService.myWeather?.name.uppercased() ?? mySearchQuery.uppercased())
                        .font(.headline).bold().foregroundColor(.white.opacity(0.7)).tracking(2)
                    if let timezone = weatherService.myWeather?.timezone {
                        Text(getLocalTime(offset: timezone)).font(.subheadline).bold().foregroundColor(.white.opacity(0.9))
                    }
                    Text("\(Int(weatherService.myWeather?.main.temp ?? 0))°")
                        .font(.system(size: 60, weight: .bold)).foregroundColor(.white).shadow(radius: 5)
                    Text(weatherService.myWeather?.weather.first?.description.capitalized ?? "Loading...")
                        .font(.subheadline).foregroundColor(.white)
                    
                    let myHigh = Int((weatherService.myWeather?.main.temp ?? 0) + 3)
                    let myLow = Int((weatherService.myWeather?.main.temp ?? 0) - 3)
                    Text("H: \(myHigh)° • L: \(myLow)° • Wind \(Int(weatherService.myWeather?.wind.speed ?? 0)) km/h")
                        .font(.caption2).foregroundColor(.white.opacity(0.6))
                    
                    let myOutfit = getOutfit(for: weatherService.myWeather?.main.temp ?? 0)
                    HStack(spacing: 4) {
                        Image(systemName: myOutfit.icon)
                        Text(myOutfit.text)
                    }.font(.caption2).bold().foregroundColor(.yellow).padding(.top, 2)
                }
                Spacer()
                Image(systemName: getWeatherIcon(for: weatherService.myWeather?.weather.first?.description ?? ""))
                    .font(.system(size: 50)).symbolRenderingMode(.multicolor).shadow(radius: 5)
            }
            
            Spacer(minLength: 15)
            
            // Middle: Distance & Airplane
            VStack(spacing: 5) {
                if !weatherService.distanceString.isEmpty {
                    Text("\(weatherService.distanceString) apart")
                        .font(.caption2).fontWeight(.bold).foregroundColor(.white.opacity(0.8)).tracking(1)
                }
                HStack {
                    Circle().frame(width: 8, height: 8).foregroundColor(.white.opacity(0.8))
                    Line().stroke(style: StrokeStyle(lineWidth: 2, dash: [5])).frame(height: 2).foregroundColor(.white.opacity(0.5))
                    
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.5)) { planeRotation += 180 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            let tempCity = mySearchQuery
                            mySearchQuery = herSearchQuery
                            herSearchQuery = tempCity
                            Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
                        }
                    }) {
                        Image(systemName: "airplane")
                            .foregroundColor(.white.opacity(0.9))
                            .rotation3DEffect(.degrees(planeRotation), axis: (x: 1, y: 0, z: 0))
                            .padding(15)
                    }
                    
                    Line().stroke(style: StrokeStyle(lineWidth: 2, dash: [5])).frame(height: 2).foregroundColor(.white.opacity(0.5))
                    Circle().frame(width: 8, height: 8).foregroundColor(.white.opacity(0.8))
                }
            }
            
            Spacer(minLength: 15)
            
            // Bottom Right: Her
            HStack(alignment: .bottom) {
                Image(systemName: getWeatherIcon(for: weatherService.herWeather?.weather.first?.description ?? ""))
                    .font(.system(size: 50)).symbolRenderingMode(.multicolor).shadow(radius: 5)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(weatherService.herWeather?.name.uppercased() ?? herSearchQuery.uppercased())
                        .font(.headline).bold().foregroundColor(.white.opacity(0.7)).tracking(2)
                    if let timezone = weatherService.herWeather?.timezone {
                        Text(getLocalTime(offset: timezone)).font(.subheadline).bold().foregroundColor(.white.opacity(0.9))
                    }
                    Text("\(Int(weatherService.herWeather?.main.temp ?? 0))°")
                        .font(.system(size: 60, weight: .bold)).foregroundColor(.white).shadow(radius: 5)
                    Text(weatherService.herWeather?.weather.first?.description.capitalized ?? "Loading...")
                        .font(.subheadline).foregroundColor(.white)
                    
                    let herHigh = Int((weatherService.herWeather?.main.temp ?? 0) + 3)
                    let herLow = Int((weatherService.herWeather?.main.temp ?? 0) - 3)
                    Text("H: \(herHigh)° • L: \(herLow)° • Wind \(Int(weatherService.herWeather?.wind.speed ?? 0)) km/h")
                        .font(.caption2).foregroundColor(.white.opacity(0.6))
                    
                    let herOutfit = getOutfit(for: weatherService.herWeather?.main.temp ?? 0)
                    HStack(spacing: 4) {
                        Text(herOutfit.text)
                        Image(systemName: herOutfit.icon)
                    }.font(.caption2).bold().foregroundColor(.yellow).padding(.top, 2)
                    
                    if let prompt = carePrompt {
                        Button(action: { sendText(message: prompt.message) }) {
                            HStack(spacing: 4) {
                                Image(systemName: prompt.icon)
                                Text(prompt.label)
                            }
                            .font(.caption2).bold()
                            .foregroundColor(.white)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Color.white.opacity(0.3))
                            .clipShape(Capsule())
                        }.padding(.top, 5)
                    }
                }
            }
            
            Spacer(minLength: 10)
            
            Button(action: { isFlipped.toggle() }) {
                HStack {
                    Text("Deep Dive").bold()
                    Image(systemName: "arrow.triangle.2.circlepath")
                }
                .foregroundColor(.white).padding(.horizontal, 20).padding(.vertical, 10)
                .background(Color.white.opacity(0.2)).clipShape(Capsule())
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    
    // MARK: - BACK OF TICKET
    @ViewBuilder
    func backOfTicket() -> some View {
        VStack {
            HStack {
                Text("Forecast Data").font(.title2).bold().foregroundColor(.white)
                Spacer()
                Button(action: { isFlipped.toggle() }) { Image(systemName: "xmark.circle.fill").font(.title).foregroundColor(.white.opacity(0.7)) }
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
                            VStack(alignment: .leading, spacing: 10) {
                                HStack { Image(systemName: "aqi.medium"); Text("AIR QUALITY").font(.caption2).bold() }.foregroundColor(.white.opacity(0.7))
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text("YOU").font(.system(size: 9)).foregroundColor(.white.opacity(0.5))
                                        Text(getAQIText(weatherService.myAQI)).font(.caption).bold().foregroundColor(getAQIColor(weatherService.myAQI))
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing) {
                                        Text("HER").font(.system(size: 9)).foregroundColor(.white.opacity(0.5))
                                        Text(getAQIText(weatherService.herAQI)).font(.caption).bold().foregroundColor(getAQIColor(weatherService.herAQI))
                                    }
                                }
                            }.padding(12).background(Color.white.opacity(0.1)).cornerRadius(15)
                        }.buttonStyle(PlainButtonStyle())
                        
                        Button(action: { showRainDetails.toggle() }) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack { Image(systemName: "cloud.rain.fill"); Text("RAIN CHANCE").font(.caption2).bold() }.foregroundColor(.white.opacity(0.7))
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
                    }
                    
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
                        Text("\(Int(item.main.temp))°").font(.caption).bold().foregroundColor(.white)
                    }
                }
            }
        }
    }
    
    func weatherRow(item: ForecastItem) -> some View {
        HStack(spacing: 5) {
            Image(systemName: getWeatherIcon(for: item.weather.first?.description ?? "")).symbolRenderingMode(.multicolor)
            Text("\(Int(item.main.temp))°").font(.subheadline).bold().foregroundColor(.white)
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
    
    func getSkyColor(for i: String?) -> Color { (i?.hasSuffix("n") ?? false) ? .indigo : .blue }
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
                HStack(spacing: 10) { HStack(spacing: 4) { Circle().fill(.cyan).frame(width: 8); Text("Rain %").font(.caption2).foregroundColor(.white) }; HStack(spacing: 4) { Circle().fill(.yellow).frame(width: 8); Text("Wind km/h").font(.caption2).foregroundColor(.white) } }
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
    var myCity: String; var herCity: String; var myAQI: Int; var herAQI: Int
    var body: some View {
        VStack(spacing: 30) {
            HStack { Image(systemName: "wind").foregroundColor(.white); Text("Air Quality Deep Dive").font(.headline).foregroundColor(.white); Spacer() }
            VStack(spacing: 25) { aqiCard(city: myCity, aqi: myAQI); aqiCard(city: herCity, aqi: herAQI) }; Spacer()
        }.padding(30).frame(maxWidth: .infinity, maxHeight: .infinity).background(LinearGradient(colors: [Color(red: 0.1, green: 0.1, blue: 0.25), Color(red: 0.05, green: 0.05, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
    }
    @ViewBuilder func aqiCard(city: String, aqi: Int) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack { Text(city.uppercased()).font(.caption).bold().foregroundColor(.white.opacity(0.7)); Spacer(); Text("Index: \(aqi)/5").font(.caption2).foregroundColor(.white.opacity(0.5)) }
            HStack { Text(getAQIText(aqi)).font(.system(size: 28, weight: .bold)).foregroundColor(getAQIColor(aqi)); Spacer(); Image(systemName: "leaf.fill").font(.title).foregroundColor(getAQIColor(aqi).opacity(0.5)) }
            Text(getHealthMessage(aqi)).font(.caption).foregroundColor(.white.opacity(0.8))
            GeometryReader { geo in ZStack(alignment: .leading) { Capsule().fill(Color.white.opacity(0.1)).frame(height: 6); Capsule().fill(getAQIColor(aqi)).frame(width: geo.size.width * (CGFloat(aqi) / 5.0), height: 6) } }.frame(height: 6)
        }.padding(20).background(Color.white.opacity(0.05)).cornerRadius(20)
    }
    func getAQIText(_ aqi: Int) -> String { switch aqi { case 1: return "Good"; case 2: return "Fair"; case 3: return "Moderate"; case 4: return "Poor"; case 5: return "Very Poor"; default: return "Unknown" } }
    func getAQIColor(_ aqi: Int) -> Color { switch aqi { case 1: return .green; case 2: return .yellow; case 3: return .orange; case 4: return .red; case 5: return .purple; default: return .gray } }
    func getHealthMessage(_ aqi: Int) -> String { switch aqi { case 1, 2: return "Perfect for outdoor activities."; case 3: return "Acceptable, but sensitive groups should take care."; case 4, 5: return "Limit prolonged outdoor exertion."; default: return "Fetching data..." } }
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

