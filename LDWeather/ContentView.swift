import SwiftUI
import MapKit
import Combine
import SpriteKit
import ActivityKit
import Charts
import UIKit

// MARK: - GLOBAL ENUMS
enum ComparisonMetric: String, CaseIterable { case temp, rain, wind }

// MARK: - THE ROUTER
struct ContentView: View {
    @StateObject private var weatherService = WeatherService()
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
            .tabItem { Label("OurSky", systemImage: "cloud.sun.fill") }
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

// MARK: - THE DASHBOARD
struct DashboardView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery: String
    @Binding var herSearchQuery: String
    @AppStorage("useFahrenheit") private var useImperial = false
    
    @State private var showAQIDetails = false
    @State private var showRainDetails = false
    @State private var planeRotation: Double = 0
    @State private var showMyVibe = false
    @State private var showHerVibe = false
    @State private var showFeelsLike = false // NEW: Global Context Toggle
    
    @State private var activeMetric: ComparisonMetric = .temp
    @Namespace private var animation
    
    var body: some View {
        NavigationStack {
            ZStack {
                backgroundLayer
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        headerSection
                        unifiedHeroCard
                        carePromptSection
                        sunArcsSection
                        dataGridSection
                        hourlySection
                        fiveDayComparisonSection
                    }
                    .padding(20)
                }
                .refreshable { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showAQIDetails) {
                AQIDetailSheet(myCity: weatherService.myWeather?.name ?? "Me", herCity: weatherService.herWeather?.name ?? "Her", myAQIForecast: weatherService.myAQIForecast, herAQIForecast: weatherService.herAQIForecast).presentationDetents([.fraction(0.75)])
            }
            .sheet(isPresented: $showRainDetails) {
                RainDetailSheet(myCity: weatherService.myWeather?.name ?? "Me", herCity: weatherService.herWeather?.name ?? "Her", myForecast: weatherService.myForecast, herForecast: weatherService.herForecast).presentationDetents([.fraction(0.6)])
            }
        }
        .task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
    }
    
    // MARK: - DASHBOARD VIEW CHUNKS
    var backgroundLayer: some View {
            // Grabs the actual weather condition icons (e.g., "01d" for day, "01n" for night)
            let myIcon = weatherService.myWeather?.weather.first?.icon ?? "01d"
            let herIcon = weatherService.herWeather?.weather.first?.icon ?? "01d"
            
            let mySky = getSkyColors(for: myIcon).first ?? Color(red: 0.1, green: 0.15, blue: 0.3)
            let herSky = getSkyColors(for: herIcon).last ?? Color(red: 0.05, green: 0.05, blue: 0.15)
            
            return ZStack {
                // 1. The Dynamic Day/Night Gradient
                LinearGradient(colors: [mySky, herSky], startPoint: .topLeading, endPoint: .bottomTrailing)
                
                // 2. The Realtime Particle Overlays (Stars, Rain, Snow)
                WeatherAtmosphere(myIcon: myIcon, herIcon: herIcon)
            }
            .ignoresSafeArea()
        }
    
    var headerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("OurSky").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundColor(.white)
                Spacer()
                
                // NEW: Feels Like Context Toggle
                Button(action: {
                    let impact = UIImpactFeedbackGenerator(style: .light); impact.impactOccurred()
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { showFeelsLike.toggle() }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: showFeelsLike ? "wind" : "thermometer")
                        Text(showFeelsLike ? "Feels" : "Actual")
                    }
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(showFeelsLike ? Color.orange.opacity(0.2) : Color.white.opacity(0.15))
                    .foregroundColor(showFeelsLike ? .orange : .white)
                    .clipShape(Capsule())
                }
                
                // Existing Unit Toggle
                Button(action: {
                    let impact = UIImpactFeedbackGenerator(style: .light); impact.impactOccurred()
                    withAnimation(.easeInOut(duration: 0.3)) { useImperial.toggle() }
                }) {
                    HStack(spacing: 6) {
                        Text("°C").foregroundColor(useImperial ? .white.opacity(0.3) : .white)
                        Text("|").foregroundColor(.white.opacity(0.15))
                        Text("°F").foregroundColor(useImperial ? .white : .white.opacity(0.3))
                    }
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.white.opacity(0.15)).clipShape(Capsule())
                }
            }
            
            if let badge = connectionBadge {
                HStack(spacing: 4) {
                    Image(systemName: badge.icon).foregroundColor(badge.color)
                    Text(badge.text).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(.white)
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.white.opacity(0.1)).clipShape(Capsule())
            }
        }.padding(.top, 10)
    }
    
    var unifiedHeroCard: some View {
            VStack(spacing: 0) {
                HeroLocationRow(isMe: true, query: mySearchQuery, service: weatherService, showVibe: $showMyVibe)
                
                // TIGHTENED FLIGHT DIVIDER
                VStack(spacing: 4) { // Reduced spacing from 8 to 4
                    if !weatherService.distanceString.isEmpty {
                        Text(weatherService.distanceString).font(.system(size: 10, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.5)).tracking(1)
                    }
                    HStack(spacing: 8) { // Reduced spacing from 12 to 8
                        Circle().frame(width: 4, height: 4).foregroundColor(.white.opacity(0.15))
                        Line().stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4])).frame(height: 1).foregroundColor(.white.opacity(0.1))
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.6)) { planeRotation += 360 }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                let tempCity = mySearchQuery; mySearchQuery = herSearchQuery; herSearchQuery = tempCity
                                Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
                            }
                        }) {
                            Image(systemName: "airplane").font(.system(size: 14)).foregroundColor(.white.opacity(0.4)).rotation3DEffect(.degrees(planeRotation), axis: (x: 0, y: 1, z: 0))
                        }
                        Line().stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4])).frame(height: 1).foregroundColor(.white.opacity(0.1))
                        Circle().frame(width: 4, height: 4).foregroundColor(.white.opacity(0.15))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8) // Reduced vertical gap from 15 to 8
                .background(Color.white.opacity(0.03))
                
                HeroLocationRow(isMe: false, query: herSearchQuery, service: weatherService, showVibe: $showHerVibe)
            }
            .padding(.vertical, 12) // Tighter outer card padding
            .background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.1), lineWidth: 1))
        }
    
    @ViewBuilder
    var carePromptSection: some View {
        if let note = loveNote {
            Button(action: { sendText(message: note.message) }) {
                HStack(spacing: 12) {
                    Image(systemName: note.icon).font(.system(size: 16))
                    Text(note.label).font(.system(size: 14, weight: .bold, design: .rounded))
                    Spacer()
                    Image(systemName: "paperplane.fill").font(.system(size: 14))
                }
                .foregroundColor(.white).padding(16).background(Color.pink.opacity(0.5))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.pink.opacity(0.8), lineWidth: 1))
            }
        }
    }
    
    var sunArcsSection: some View {
        HStack(spacing: 15) {
            if let mySys = weatherService.myWeather?.sys, let myTz = weatherService.myWeather?.timezone {
                SunArcView(title: "YOUR SUN", sunrise: mySys.sunrise, sunset: mySys.sunset, timezoneOffset: myTz)
            }
            Divider().background(Color.white.opacity(0.2)).frame(height: 50)
            if let herSys = weatherService.herWeather?.sys, let herTz = weatherService.herWeather?.timezone {
                SunArcView(title: "HER SUN", sunrise: herSys.sunrise, sunset: herSys.sunset, timezoneOffset: herTz)
            }
        }
        .padding(20).background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }
    
    var dataGridSection: some View {
        HStack(spacing: 15) {
            Button(action: { showAQIDetails.toggle() }) {
                GridStatCard(title: "AIR QUALITY", icon: "wind", iconColor: getAQIColor(weatherService.myAQI), myValue: getAQIText(weatherService.myAQI), herValue: getAQIText(weatherService.herAQI), myColor: getAQIColor(weatherService.myAQI), herColor: getAQIColor(weatherService.herAQI))
            }.buttonStyle(PlainButtonStyle())
            
            Button(action: { showRainDetails.toggle() }) {
                let myPop = Int((weatherService.myForecast.prefix(8).map { $0.pop ?? 0 }.max() ?? 0) * 100)
                let herPop = Int((weatherService.herForecast.prefix(8).map { $0.pop ?? 0 }.max() ?? 0) * 100)
                GridStatCard(title: "PRECIPITATION", icon: "drop.fill", iconColor: .cyan, myValue: "\(myPop)%", herValue: "\(herPop)%")
            }.buttonStyle(PlainButtonStyle())
        }
    }
    
    var hourlySection: some View {
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    Image(systemName: "clock.fill").foregroundColor(.white.opacity(0.5))
                    Text("HOURLY FORECAST").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.5))
                }.padding(.horizontal, 20).padding(.top, 20)
                
                VStack(spacing: 15) {
                    HStack { Text(weatherService.myWeather?.name ?? "Me").font(.caption2).bold().foregroundColor(.white.opacity(0.6)); Spacer() }.padding(.horizontal, 20)
                    // Pass your specific timezone offset
                    hourlyScroll(forecast: weatherService.myForecast, timezoneOffset: weatherService.myWeather?.timezone ?? 0)
                    
                    Divider().background(Color.white.opacity(0.1)).padding(.horizontal, 20)
                    
                    HStack { Text(weatherService.herWeather?.name ?? "Her").font(.caption2).bold().foregroundColor(.white.opacity(0.6)); Spacer() }.padding(.horizontal, 20)
                    // Pass her specific timezone offset
                    hourlyScroll(forecast: weatherService.herForecast, timezoneOffset: weatherService.herWeather?.timezone ?? 0)
                }.padding(.bottom, 20)
            }
            .background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.1), lineWidth: 1))
        }
        
        @ViewBuilder
        func hourlyScroll(forecast: [ForecastItem], timezoneOffset: Int) -> some View {
            // Filter out past timestamps so it starts at the CURRENT hour
            let currentUnix = Date().timeIntervalSince1970
            let validForecasts = forecast.filter { $0.dt >= currentUnix - 7200 }
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 20) {
                    ForEach(Array(validForecasts.prefix(12))) { item in
                        VStack(spacing: 8) {
                            Text(getCityTime(unix: item.dt, offset: timezoneOffset))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.white.opacity(0.7))
                            
                            Image(systemName: getWeatherIcon(for: item.weather.first?.icon ?? "01d"))
                                .font(.system(size: 16))
                                .symbolRenderingMode(.multicolor)
                            
                            // Dynamically swaps between actual and feels like
                            let displayTemp = showFeelsLike ? item.main.feels_like : item.main.temp
                            Text(formatTemp(displayTemp))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(showFeelsLike ? .orange : .white)
                        }
                    }
                }.padding(.horizontal, 20)
            }
        }
        
        // Make sure this helper is directly beneath your hourlyScroll function
        func getCityTime(unix: TimeInterval, offset: Int) -> String {
            let f = DateFormatter()
            f.timeZone = TimeZone(secondsFromGMT: offset)
            f.dateFormat = "ha" // e.g., "4PM"
            return f.string(from: Date(timeIntervalSince1970: unix))
        }
    
    @ViewBuilder
    var fiveDayComparisonSection: some View {
        let myDaily = getFiveDayForecast(from: weatherService.myForecast)
        let herDaily = getFiveDayForecast(from: weatherService.herForecast)
        let count = min(myDaily.count, herDaily.count)
        
        if count > 0 {
            VStack(spacing: 15) {
                if let match = sharedWeatherMatch {
                    HStack {
                        Image(systemName: "calendar.badge.clock").foregroundColor(.pink)
                        Text(match).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(.white)
                        Spacer()
                    }
                    Divider().background(Color.white.opacity(0.2))
                }
                
                HStack {
                    Text("5-DAY COMPARISON").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.5))
                    Spacer()
                    HStack(spacing: 0) {
                        ForEach(ComparisonMetric.allCases, id: \.self) { metric in
                            let icon = metric == .temp ? "thermometer.medium" : (metric == .rain ? "drop.fill" : "wind")
                            Button(action: { withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { activeMetric = metric } }) {
                                Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundColor(activeMetric == metric ? .black : .white.opacity(0.5)).frame(width: 40, height: 26)
                                    .background(ZStack { if activeMetric == metric { Capsule().fill(Color.white).matchedGeometryEffect(id: "metricTab", in: animation) } })
                            }.buttonStyle(PlainButtonStyle())
                        }
                    }.background(Color.white.opacity(0.1)).clipShape(Capsule())
                }.padding(.bottom, 5)
                
                HStack {
                    Spacer().frame(width: 40)
                    Text("YOU").font(.system(size: 10, weight: .bold)).foregroundColor(.white.opacity(0.5)).frame(width: 60, alignment: .trailing)
                    Spacer().frame(width: 15); Spacer().frame(width: 50); Spacer().frame(width: 15)
                    Text("HER").font(.system(size: 10, weight: .bold)).foregroundColor(.white.opacity(0.5)).frame(width: 60, alignment: .leading)
                }
                
                ForEach(0..<count, id: \.self) { i in
                    FiveDayRowView(dateString: myDaily[i].dt_txt, myDaily: myDaily[i], herDaily: herDaily[i], activeMetric: activeMetric, showFeelsLike: showFeelsLike)
                    if i < count - 1 { Divider().background(Color.white.opacity(0.1)) }
                }
            }
            .padding(20).background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.1), lineWidth: 1))
        }
    }
    
    // MARK: - LOGIC HELPERS
    var connectionBadge: (text: String, icon: String, color: Color)? {
        guard let mine = weatherService.myWeather, let hers = weatherService.herWeather else { return nil }
        let tempDiff = abs(mine.main.temp - hers.main.temp)
        let myIcon = getWeatherIcon(for: mine.weather.first?.description ?? "")
        let herIcon = getWeatherIcon(for: hers.weather.first?.description ?? "")
        let isSameWeather = (myIcon == herIcon)
        
        if isSameWeather && tempDiff <= 1 { return ("The Perfect Match", "sparkles", .pink) }
        else if tempDiff <= 2 { return ("Thermal Twins", "thermometer.sun.fill", .orange) }
        else if (myIcon.contains("rain") || myIcon.contains("snow") || myIcon.contains("bolt")) && (herIcon.contains("rain") || herIcon.contains("snow") || herIcon.contains("bolt")) { return ("Weathering the Storm", "cloud.bolt.rain.fill", .purple) }
        else if isSameWeather { return ("Sharing the same sky", "heart.fill", .pink) }
        return nil
    }
    
    var loveNote: (message: String, label: String, icon: String)? {
        guard let hers = weatherService.herWeather else { return nil }
        let temp = hers.main.temp; let desc = hers.weather.first?.description.lowercased() ?? ""; let city = hers.name
        if desc.contains("bolt") || desc.contains("thunder") { return ("Stay safe and cozy during the storm in \(city). Thinking of you! ⚡️❤️", "Send a storm safety note", "cloud.bolt.fill") }
        if desc.contains("snow") { return ("It's snowing in \(city)! Wish I could be there to keep you warm. ❄️☕️", "Send a cozy snow note", "snowflake") }
        if desc.contains("rain") { return ("Listen to the rain in \(city) and know I'm thinking of you. ☔️💕", "Send a rainy day note", "cloud.rain.fill") }
        if temp > 32 { return ("It's so hot in \(city)! Sending you a virtual ice cream and lots of love. 🍦☀️", "Send a 'stay cool' note", "sun.max.fill") }
        if temp < 0 { return ("Keep warm in \(city) today! I'm sending you a big warm hug. 🧣❤️", "Send a warm hug", "thermometer.snowflake") }
        if desc.contains("clear") && temp > 18 && temp < 26 { return ("It's such a perfect day in \(city)! Hope it's as beautiful as you are. 🌸✨", "Send a 'perfect day' note", "sun.max.fill") }
        return nil
    }
    
    var sharedWeatherMatch: String? {
        let myDaily = getFiveDayForecast(from: weatherService.myForecast)
        let herDaily = getFiveDayForecast(from: weatherService.herForecast)
        let count = min(myDaily.count, herDaily.count)
        for i in 0..<count {
            let myIcon = getWeatherIcon(for: myDaily[i].weather.first?.description ?? "")
            let herIcon = getWeatherIcon(for: herDaily[i].weather.first?.description ?? "")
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
    
    
    func formatTemp(_ temp: Double) -> String { return useImperial ? "\((Int(temp) * 9/5) + 32)°" : "\(Int(temp))°" }
}

// MARK: - FIVE DAY ROW VIEW
struct FiveDayRowView: View {
    var dateString: String
    var myDaily: ForecastItem
    var herDaily: ForecastItem
    var activeMetric: ComparisonMetric
    var showFeelsLike: Bool
    @AppStorage("useFahrenheit") private var useImperial = false
    
    var body: some View {
        // Dynamically grabs feels like vs actual based on the toggle
        let myTemp = showFeelsLike ? myDaily.main.feels_like : myDaily.main.temp
        let herTemp = showFeelsLike ? herDaily.main.feels_like : herDaily.main.temp
        let myRain = Int((myDaily.pop ?? 0) * 100); let herRain = Int((herDaily.pop ?? 0) * 100)
        let myWind = myDaily.wind.speed; let herWind = herDaily.wind.speed
        
        HStack(spacing: 0) {
            Text(getShortDay(from: dateString)).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundColor(.white).frame(width: 40, alignment: .leading)
            Spacer()
            
            if activeMetric == .temp {
                Text(formatTemp(myTemp)).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundColor(showFeelsLike ? .orange : .white).frame(width: 60, alignment: .trailing)
                Spacer().frame(width: 15)
                tensionBar(val1: myTemp, val2: herTemp, color: .orange, type: .temp)
                Spacer().frame(width: 15)
                Text(formatTemp(herTemp)).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundColor(showFeelsLike ? .orange : .white).frame(width: 60, alignment: .leading)
            } else if activeMetric == .rain {
                Text("\(myRain)%").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundColor(.cyan).frame(width: 60, alignment: .trailing)
                Spacer().frame(width: 15)
                tensionBar(val1: Double(myRain), val2: Double(herRain), color: .cyan, type: .rain)
                Spacer().frame(width: 15)
                Text("\(herRain)%").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundColor(.cyan).frame(width: 60, alignment: .leading)
            } else if activeMetric == .wind {
                Text(formatWind(myWind)).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(.yellow).frame(width: 60, alignment: .trailing)
                Spacer().frame(width: 15)
                tensionBar(val1: myWind, val2: herWind, color: .yellow, type: .wind)
                Spacer().frame(width: 15)
                Text(formatWind(herWind)).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(.yellow).frame(width: 60, alignment: .leading)
            }
            Spacer()
        }
    }
    
    @ViewBuilder
    func tensionBar(val1: Double, val2: Double, color: Color, type: ComparisonMetric) -> some View {
        let diff = val2 - val1; let absDiff = abs(diff)
        let maxDiff: Double = type == .temp ? 15 : (type == .rain ? 100 : 30)
        let normalized = min(1.0, absDiff / maxDiff)
        let barWidth = max(6, 35 * normalized)
        
        HStack(spacing: 0) {
            if absDiff <= (type == .temp ? 1.0 : 0.0) { Circle().fill(color.opacity(0.4)).frame(width: 5, height: 5) }
            else if diff > 0 { Circle().fill(color.opacity(0.2)).frame(width: 5, height: 5); Spacer(); Capsule().fill(color.opacity(0.8)).frame(width: barWidth, height: 4) }
            else { Capsule().fill(color.opacity(0.8)).frame(width: barWidth, height: 4); Spacer(); Circle().fill(color.opacity(0.2)).frame(width: 5, height: 5) }
        }.frame(width: 50)
    }
    func formatTemp(_ temp: Double) -> String { return useImperial ? "\((Int(temp) * 9/5) + 32)°" : "\(Int(temp))°" }
    func formatWind(_ speed: Double) -> String { return useImperial ? "\(Int(speed * 0.621371)) mph" : "\(Int(speed)) km/h" }
}

// MARK: - HERO LOCATION ROW
struct HeroLocationRow: View {
    var isMe: Bool
    var query: String
    @ObservedObject var service: WeatherService
    @Binding var showVibe: Bool
    @AppStorage("useFahrenheit") private var useImperial = false
    
    var body: some View {
        let weather = isMe ? service.myWeather : service.herWeather
        let temp = weather?.main.temp ?? 0
        let feelsLike = weather?.main.feels_like ?? temp
        let high = weather?.main.temp_max ?? temp
        let low = weather?.main.temp_min ?? temp
        let wind = weather?.wind.speed ?? 0
        let iconCode = weather?.weather.first?.icon ?? "01d"
        let desc = weather?.weather.first?.description ?? ""
        
        // EXPLICIT TYPES: Stopping Xcode from guessing
        let hAlign = isMe ? HorizontalAlignment.leading : HorizontalAlignment.trailing
        let zAlign = isMe ? Alignment.leading : Alignment.trailing
        let sAnchor = isMe ? UnitPoint.leading : UnitPoint.trailing
        
        let cityName = weather?.name.uppercased() ?? query.uppercased()
        let localTime = getCurrentTime(timezoneOffset: weather?.timezone ?? 0)
        
        HStack {
            if !isMe { weatherIcon(iconCode: iconCode); Spacer() }
            
            ZStack(alignment: zAlign) {
                VStack(alignment: hAlign, spacing: 6) {
                    Text("\(cityName) • \(localTime)").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.5)).tracking(1)
                    
                    HStack(alignment: .center, spacing: 14) {
                        if !isMe {
                            VStack(alignment: hAlign, spacing: 4) {
                                Text(desc.capitalized).font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                                Text("Feels like \(formatTemp(feelsLike))").font(.system(size: 12, weight: .bold)).foregroundColor(.white.opacity(0.8))
                                Text("H:\(formatTemp(high)) L:\(formatTemp(low))").font(.system(size: 11, weight: .medium)).foregroundColor(.white.opacity(0.5))
                            }
                        }
                        
                        Text(formatTemp(temp)).font(.system(size: 54, weight: .semibold, design: .rounded)).foregroundColor(.white)
                        
                        if isMe {
                            VStack(alignment: hAlign, spacing: 4) {
                                Text(desc.capitalized).font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                                Text("Feels like \(formatTemp(feelsLike))").font(.system(size: 12, weight: .bold)).foregroundColor(.white.opacity(0.8))
                                Text("H:\(formatTemp(high)) L:\(formatTemp(low))").font(.system(size: 11, weight: .medium)).foregroundColor(.white.opacity(0.5))
                            }
                        }
                    }
                    Text("Wind \(formatWind(wind))").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.4))
                }
                .opacity(showVibe ? 0 : 1).compositingGroup().blur(radius: showVibe ? 10 : 0)
                .scaleEffect(showVibe ? 0.95 : 1, anchor: sAnchor) // Explicit anchor
                
                VibeCheckView(isMe: isMe, temp: temp, desc: desc, city: weather?.name ?? "", weather: weather)
                    .frame(maxWidth: 220, alignment: zAlign)
                    .opacity(showVibe ? 1 : 0).compositingGroup().blur(radius: showVibe ? 0 : 10)
                    .scaleEffect(showVibe ? 1 : 1.05, anchor: sAnchor) // Explicit anchor
            }
            
            if isMe { Spacer(); weatherIcon(iconCode: iconCode) }
        }.padding(.horizontal, 24).padding(.vertical, 10)
    }
    
    @ViewBuilder
    func weatherIcon(iconCode: String) -> some View {
        Button(action: {
            let impact = UIImpactFeedbackGenerator(style: .medium); impact.impactOccurred()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { showVibe.toggle() }
        }) {
            Image(systemName: getWeatherIcon(for: iconCode))
                .font(.system(size: 45))
                .symbolRenderingMode(.multicolor)
                .compositingGroup()
                .shadow(color: showVibe ? .white.opacity(0.3) : .black.opacity(0.2), radius: showVibe ? 15 : 5)
                .scaleEffect(showVibe ? 1.1 : 1.0)
        }.buttonStyle(PlainButtonStyle())
    }
    func getCurrentTime(timezoneOffset: Int) -> String { let f = DateFormatter(); f.timeZone = TimeZone(secondsFromGMT: timezoneOffset); f.dateFormat = "h:mm a"; return f.string(from: Date()) }
    func formatTemp(_ temp: Double) -> String { return useImperial ? "\((Int(temp) * 9/5) + 32)°" : "\(Int(temp))°" }
    func formatWind(_ speed: Double) -> String { return useImperial ? "\(Int(speed * 0.621371)) mph" : "\(Int(speed)) km/h" }
}

// MARK: - VIBE CHECK VIEW
struct VibeCheckView: View {
    var isMe: Bool
    var temp: Double
    var desc: String
    var city: String
    var weather: WeatherResponse?
    
    var body: some View {
        let vibe = getVibeAdvice(temp: temp, desc: desc, city: city)
        
        // EXPLICIT TYPES: Stopping Xcode from guessing
        let hAlign = isMe ? HorizontalAlignment.leading : HorizontalAlignment.trailing
        let tAlign = isMe ? TextAlignment.leading : TextAlignment.trailing
        
        VStack(alignment: hAlign, spacing: 10) {
            VStack(alignment: hAlign, spacing: 4) {
                Text("VIBE CHECK").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundColor(.pink).tracking(1)
                Text(vibe.text)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.white)
                    .lineSpacing(2)
                    .multilineTextAlignment(tAlign) // Explicit text alignment
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let actionLabel = vibe.action, !isMe {
                Button(action: { let impact = UIImpactFeedbackGenerator(style: .medium); impact.impactOccurred(); sendText(message: generateLoveNote(for: weather)) }) {
                    HStack(spacing: 6) { Text(actionLabel); Image(systemName: "arrow.right") }
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Color.pink.opacity(0.3)).foregroundColor(.white).clipShape(Capsule())
                }
            }
        }
    }
    
    func getVibeAdvice(temp: Double, desc: String, city: String) -> (text: String, action: String?) {
        let d = desc.lowercased()
        if isMe {
            if d.contains("rain") { return ("Perfect for Lo-fi beats and hot tea. ☕️ Watch the rain in \(city) and stay cozy.", nil) }
            if d.contains("snow") { return ("It's a winter wonderland! ❄️ Bundle up in your warmest knits.", nil) }
            if temp < 0 { return ("Frosty out there! 🧣 Wrap up extra tight and maybe put on a movie.", nil) }
            return ("Looking good in \(city)! ☁️ A light jacket is all you need to stay comfortable.", nil)
        } else {
            if d.contains("rain") { return ("It's pouring in Chicago. ☔️ Maybe she needs a text to brighten her day?", "Send a rainy day note") }
            if d.contains("snow") { return ("Big snow vibes in \(city)! ❄️ Ask her if she's staying warm.", "Check in on her") }
            if temp < 0 { return ("Chicago is freezing! 🧤 Remind her to bundle up before she heads out.", "Send a warm hug") }
            if temp > 25 { return ("A beautiful hot day for her! 🍦 Suggest she grabs an iced coffee.", "Suggest a cold drink") }
            return ("The weather is lovely for her in \(city). ✨ Perfect time for a quick FaceTime.", "Facetime her")
        }
    }
    func generateLoveNote(for weather: WeatherResponse?) -> String {
        guard let d = weather?.weather.first?.description.lowercased(), let city = weather?.name else { return "Thinking of you! ❤️" }
        if d.contains("bolt") { return "Stay safe in the storm in \(city)! ⚡️❤️" }
        if d.contains("snow") { return "Snowing in \(city)! Stay warm! ❄️☕️" }
        if d.contains("rain") { return "Thinking of you in the rain in \(city). ☔️💕" }
        if (weather?.main.temp ?? 0) < 0 { return "Freezing in \(city)! Sending a hug. 🧣❤️" }
        return "Thinking of you! ❤️"
    }
}

// MARK: - DETAIL SHEETS
struct AQIDetailSheet: View {
    var myCity: String; var herCity: String; var myAQIForecast: [AQIData]; var herAQIForecast: [AQIData]
    var body: some View {
        VStack(spacing: 20) {
            HStack { Image(systemName: "wind").foregroundColor(.green); Text("Air Quality Detail").font(.headline).foregroundColor(.white); Spacer() }
            ScrollView(showsIndicators: false) { VStack(spacing: 30) { aqiBlock(city: myCity, data: myAQIForecast); Divider().background(Color.white.opacity(0.2)); aqiBlock(city: herCity, data: herAQIForecast) } }
        }.padding(30).background(Color(red: 0.08, green: 0.09, blue: 0.15).ignoresSafeArea())
    }
    @ViewBuilder func aqiBlock(city: String, data: [AQIData]) -> some View {
        let aqi = data.first?.main.aqi ?? 1
        VStack(alignment: .leading, spacing: 15) {
            Text(city.uppercased()).font(.caption).bold().foregroundColor(.white.opacity(0.6))
            HStack(alignment: .firstTextBaseline) { Text("\(aqi)/5").font(.system(.title, design: .rounded).bold()).foregroundColor(getAQIColor(aqi)); Spacer(); Text(getAQIText(aqi)).font(.headline).foregroundColor(.white) }
            Chart(Array(data.prefix(12)), id: \.dt) { item in let time = DateFormatter.localizedString(from: Date(timeIntervalSince1970: item.dt), dateStyle: .none, timeStyle: .short); BarMark(x: .value("Time", time), y: .value("AQI", item.main.aqi)).foregroundStyle(getAQIColor(item.main.aqi).gradient).cornerRadius(4) }.frame(height: 80).chartYAxis(.hidden)
            if let c = data.first?.components {
                let cols = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
                LazyVGrid(columns: cols, spacing: 10) { aqiComp(n: "PM2.5", v: c["pm2_5"] ?? 0); aqiComp(n: "PM10", v: c["pm10"] ?? 0); aqiComp(n: "O₃", v: c["o3"] ?? 0); aqiComp(n: "NO₂", v: c["no2"] ?? 0); aqiComp(n: "SO₂", v: c["so2"] ?? 0); aqiComp(n: "CO", v: c["co"] ?? 0) }
            }
        }
    }
    @ViewBuilder func aqiComp(n: String, v: Double) -> some View { VStack(alignment: .leading, spacing: 2) { Text(n).font(.system(size: 8)).bold().foregroundColor(.white.opacity(0.4)); Text(String(format: "%.1f", v)).font(.system(size: 12, weight: .bold)).foregroundColor(.white); Text("μg/m³").font(.system(size: 6)).foregroundColor(.white.opacity(0.3)) }.padding(8).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.05)).cornerRadius(8) }
}

// MARK: - PREMIUM RAIN SHEET
struct RainDetailSheet: View {
    var myCity: String
    var herCity: String
    var myForecast: [ForecastItem]
    var herForecast: [ForecastItem]
    
    struct ChartDataPoint: Identifiable { let id = UUID(); let time: String; let rain: Double }
    
    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Image(systemName: "drop.fill").foregroundColor(.cyan)
                Text("Precipitation Forecast").font(.headline).foregroundColor(.white)
                Spacer()
            }
            
            ScrollView(showsIndicators: false) {
                VStack(spacing: 25) {
                    cityChart(city: myCity, forecast: myForecast)
                    cityChart(city: herCity, forecast: herForecast)
                }
            }
        }
        .padding(30)
        .background(Color(red: 0.08, green: 0.09, blue: 0.15).ignoresSafeArea())
    }
    
    @ViewBuilder
    func cityChart(city: String, forecast: [ForecastItem]) -> some View {
        let chartData: [ChartDataPoint] = forecast.prefix(8).map {
            ChartDataPoint(time: getShortTime(from: $0.dt_txt), rain: ($0.pop ?? 0) * 100)
        }
        let maxRain = chartData.map { $0.rain }.max() ?? 0
        
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(city.uppercased()).font(.caption).bold().foregroundColor(.white.opacity(0.6))
                Spacer()
                if maxRain > 0 {
                    Text("Rain Expected").font(.caption2).bold().foregroundColor(.cyan)
                } else {
                    Text("Clear Skies").font(.caption2).foregroundColor(.white.opacity(0.3))
                }
            }
            
            Chart(chartData) { dataPoint in
                // 1. The glowing gradient wave
                AreaMark(
                    x: .value("Time", dataPoint.time),
                    y: .value("Rain %", dataPoint.rain)
                )
                .foregroundStyle(LinearGradient(colors: [.cyan.opacity(0.5), .blue.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.catmullRom) // Makes the wave smoothly curved
                
                // 2. The crisp line riding on top of the wave
                LineMark(
                    x: .value("Time", dataPoint.time),
                    y: .value("Rain %", dataPoint.rain)
                )
                .foregroundStyle(Color.cyan)
                .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.catmullRom) // Matches the curve
                
                // 3. The pinpoint dots
                PointMark(
                    x: .value("Time", dataPoint.time),
                    y: .value("Rain %", dataPoint.rain)
                )
                .foregroundStyle(.white)
                .symbolSize(30)
            }
            .frame(height: 140)
            .chartYScale(domain: 0...100) // Forces the chart to always show 0 to 100%
            .chartYAxis {
                AxisMarks(values: [0, 50, 100]) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [4])).foregroundStyle(Color.white.opacity(0.1))
                    AxisValueLabel() {
                        if let intVal = value.as(Int.self) {
                            Text("\(intVal)%").font(.system(size: 10)).foregroundColor(.white.opacity(0.5))
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks { _ in AxisValueLabel().font(.system(size: 10)).foregroundStyle(.white.opacity(0.7)) }
            }
        }
        .padding(20)
        .background(Color.white.opacity(0.05))
        .cornerRadius(20)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }
    
    func getShortTime(from d: String) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        guard let date = f.date(from: d) else { return "" }
        f.dateFormat = "ha"; return f.string(from: date)
    }
}
// MARK: - OTHER COMPONENTS
struct GridStatCard: View {
    var title: String; var icon: String; var iconColor: Color; var myValue: String; var herValue: String; var myColor: Color = .white; var herColor: Color = .white
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Image(systemName: icon).foregroundColor(iconColor); Text(title).font(.system(size: 10, weight: .bold, design: .rounded)) }.foregroundColor(.white.opacity(0.5))
            VStack(spacing: 8) {
                HStack { Text("YOU").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.3)); Spacer(); Text(myValue).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundColor(myColor) }
                Divider().background(Color.white.opacity(0.1))
                HStack { Text("HER").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.3)); Spacer(); Text(herValue).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundColor(herColor) }
            }
            Spacer(minLength: 0)
        }.padding(16).frame(height: 110).background(.ultraThinMaterial).cornerRadius(20).overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.1)))
    }
}

struct SunArcView: View {
    var title: String; var sunrise: TimeInterval; var sunset: TimeInterval; var timezoneOffset: Int
    var progress: Double { let now = Date().timeIntervalSince1970; let total = sunset - sunrise; return total <= 0 ? 0 : max(0, min(1, (now - sunrise) / total)) }
    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.system(size: 10, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.4))
            GeometryReader { geo in
                let w = geo.size.width; let h = geo.size.height; let r = min(w/2, h); let cx = w/2; let cy = h
                ZStack {
                    Path { p in p.addArc(center: CGPoint(x:cx,y:cy), radius: r, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false) }.stroke(style: StrokeStyle(lineWidth: 1, dash: [2])).foregroundColor(.white.opacity(0.2))
                    Path { p in p.addArc(center: CGPoint(x:cx,y:cy), radius: r, startAngle: .degrees(180), endAngle: .degrees(180 + (progress*180)), clockwise: false) }.stroke(Color.orange, lineWidth: 2)
                    let a = .pi + (progress * .pi); Image(systemName: "sun.max.fill").foregroundColor(.yellow).font(.system(size: 12)).position(x: cx + CGFloat(cos(a))*r, y: cy + CGFloat(sin(a))*r)
                }
            }.frame(height: 35)
            HStack { Text(getTime(sunrise)).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.6)); Spacer(); Text(getTime(sunset)).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.6)) }
        }
    }
    func getTime(_ time: TimeInterval) -> String { let f = DateFormatter(); f.timeZone = TimeZone(secondsFromGMT: timezoneOffset); f.dateFormat = "h:mm a"; return f.string(from: Date(timeIntervalSince1970: time)) }
}

// MARK: - SETTINGS & SEARCH TABS
struct SettingsView: View {
    @AppStorage("useFahrenheit") private var useImperial = false
    @AppStorage("liveActivityEnabled") private var isLiveActivityEnabled = true
    var body: some View {
        NavigationStack {
            List {
                Section("Preferences") {
                    Toggle(isOn: $useImperial) { Label(useImperial ? "Imperial (°F, mph)" : "Metric (°C, km/h)", systemImage: "thermometer.medium") }
                    Toggle(isOn: $isLiveActivityEnabled) { Label("Live Activity", systemImage: "apps.iphone.badge.plus") }
                }
                Section("About") { HStack { Text("Version"); Spacer(); Text("1.0.0").foregroundColor(.gray) } }
            }.navigationTitle("Settings")
        }
    }
}

struct SearchView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery: String; @Binding var herSearchQuery: String; @Binding var selectedTab: Int
    @StateObject private var completer = LocationSearchCompleter(); @State private var showActionSheet = false; @State private var pendingCity = ""
    var body: some View {
        VStack {
            Text("Search Cities").font(.title2).bold().foregroundColor(.white).padding(.top, 20)
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.white.opacity(0.7)); TextField("Search city...", text: $completer.searchQuery).foregroundColor(.white)
                if !completer.searchQuery.isEmpty { Button(action: { completer.searchQuery = "" }) { Image(systemName: "xmark.circle.fill").foregroundColor(.white.opacity(0.5)) } }
            }.padding().background(Color.white.opacity(0.1)).cornerRadius(10).padding()
            List(completer.completions, id: \.title) { res in
                Button("\(res.title), \(res.subtitle)") { pendingCity = res.title; showActionSheet = true }.listRowBackground(Color.white.opacity(0.05)).foregroundColor(.white)
            }.listStyle(InsetGroupedListStyle()).scrollContentBackground(.hidden)
        }.background(Color(red: 0.08, green: 0.09, blue: 0.15).ignoresSafeArea())
        .confirmationDialog("Set City", isPresented: $showActionSheet) {
            Button("Set as Your City") { mySearchQuery = pendingCity; Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }; selectedTab = 0 }
            Button("Set as Her City") { herSearchQuery = pendingCity; Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }; selectedTab = 0 }
            Button("Cancel", role: .cancel) {}
        }
    }
}

// MARK: - UTILS
func getWeatherIcon(for code: String) -> String {
    switch code {
    case "01d": return "sun.max.fill"
    case "01n": return "moon.stars.fill"
    case "02d": return "cloud.sun.fill"
    case "02n": return "cloud.moon.fill"
    case "03d", "03n", "04d", "04n": return "cloud.fill"
    case "09d", "09n": return "cloud.drizzle.fill"
    case "10d": return "cloud.sun.rain.fill"
    case "10n": return "cloud.moon.rain.fill"
    case "11d", "11n": return "cloud.bolt.rain.fill"
    case "13d", "13n": return "snowflake"
    case "50d", "50n": return "cloud.fog.fill"
    default: return "cloud.sun.fill"
    }
}
func getAQIColor(_ aqi: Int) -> Color { switch aqi { case 1: return .green; case 2: return Color(red: 0.6, green: 0.9, blue: 0.2); case 3: return .yellow; case 4: return .orange; case 5: return .red; default: return .gray } }
func getAQIText(_ aqi: Int) -> String { switch aqi { case 1: return "Good"; case 2: return "Fair"; case 3: return "Mod"; case 4: return "Poor"; case 5: return "Bad"; default: return "--" } }
func getShortTime(from d: String) -> String { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; guard let date = f.date(from: d) else { return "" }; f.dateFormat = "ha"; return f.string(from: date) }
func getShortDay(from d: String) -> String { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; guard let date = f.date(from: d) else { return "" }; f.dateFormat = "EEE"; return f.string(from: date) }
func getFiveDayForecast(from f: [ForecastItem]) -> [ForecastItem] { f.filter { $0.dt_txt.contains("15:00:00") } }
func sendText(message: String) { if let url = URL(string: "sms:&body=\(message.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") { UIApplication.shared.open(url) } }
// MARK: - WEATHER ATMOSPHERE ENGINE
struct WeatherAtmosphere: View {
    var myIcon: String
    var herIcon: String
    
    var body: some View {
        ZStack {
            // Show stars if either city is currently experiencing night
            if myIcon.hasSuffix("n") || herIcon.hasSuffix("n") { Starfield() }
            
            // Show snow if either city has snow
            if myIcon.contains("13") || herIcon.contains("13") { SnowEffect() }
            
            // Show rain if either city has rain or thunderstorms
            if myIcon.contains("09") || myIcon.contains("10") || myIcon.contains("11") ||
               herIcon.contains("09") || herIcon.contains("10") || herIcon.contains("11") {
                RainEffect()
            }
        }
        // Prevents the animations from slowing down the scroll view
        .compositingGroup()
    }
}

struct Starfield: View {
    @State private var twinkle = false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<50, id: \.self) { _ in
                    Circle()
                        .fill(Color.white)
                        .frame(width: CGFloat.random(in: 1...2.5), height: CGFloat.random(in: 1...2.5))
                        .position(x: CGFloat.random(in: 0...geo.size.width), y: CGFloat.random(in: 0...geo.size.height))
                        .opacity(twinkle ? Double.random(in: 0.1...1.0) : Double.random(in: 0.1...1.0))
                        .animation(.easeInOut(duration: Double.random(in: 1.0...3.0)).repeatForever(autoreverses: true).delay(Double.random(in: 0...2)), value: twinkle)
                }
            }
        }.onAppear { twinkle.toggle() }
    }
}

struct SnowEffect: View {
    @State private var fall = false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<40, id: \.self) { _ in
                    Circle()
                        .fill(Color.white.opacity(0.8))
                        .frame(width: CGFloat.random(in: 2...5), height: CGFloat.random(in: 2...5))
                        .position(x: CGFloat.random(in: 0...geo.size.width), y: fall ? geo.size.height + 50 : -50)
                        .animation(.linear(duration: Double.random(in: 3.0...8.0)).repeatForever(autoreverses: false).delay(Double.random(in: 0...5.0)), value: fall)
                }
            }
        }.onAppear { fall = true }
    }
}

struct RainEffect: View {
    @State private var fall = false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<60, id: \.self) { _ in
                    Capsule()
                        .fill(Color.white.opacity(0.3))
                        .frame(width: 1.5, height: CGFloat.random(in: 15...40))
                        .position(x: CGFloat.random(in: 0...geo.size.width), y: fall ? geo.size.height + 100 : -100)
                        .rotationEffect(.degrees(10)) // Slanted wind-swept rain
                        .animation(.linear(duration: Double.random(in: 0.5...1.2)).repeatForever(autoreverses: false).delay(Double.random(in: 0...1.0)), value: fall)
                }
            }
        }.onAppear { fall = true }
    }
}

func getSkyColors(for icon: String?) -> [Color] {
    guard let i = icon else { return [Color.blue.opacity(0.5), Color.black.opacity(0.8)] }
    
    // The API ends icons with 'd' for day and 'n' for night
    let isNight = i.hasSuffix("n")
    
    if i.contains("01") {
        return isNight ? [Color(red: 0.05, green: 0.08, blue: 0.15), .black] : [Color.blue.opacity(0.6), Color.cyan.opacity(0.5)]
    } // Clear Sky
    
    if i.contains("02") || i.contains("03") || i.contains("04") {
        return isNight ? [Color(red: 0.1, green: 0.1, blue: 0.15), .black] : [Color.gray.opacity(0.6), Color.blue.opacity(0.4)]
    } // Clouds
    
    if i.contains("09") || i.contains("10") || i.contains("11") {
        return isNight ? [Color.black, Color(red: 0.1, green: 0.1, blue: 0.2)] : [Color(red: 0.2, green: 0.3, blue: 0.4), .gray]
    } // Rain/Storm
    
    if i.contains("13") {
        return isNight ? [Color.black, Color.gray.opacity(0.3)] : [Color.cyan.opacity(0.3), .white]
    } // Snow
    
    return isNight ? [.black, .gray] : [.blue, .cyan]
}
struct Line: Shape { func path(in rect: CGRect) -> Path { var path = Path(); path.move(to: CGPoint(x: 0, y: rect.midY)); path.addLine(to: CGPoint(x: rect.width, y: rect.midY)); return path } }

class LocationSearchCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var searchQuery = ""; @Published var completions: [MKLocalSearchCompletion] = []; private var completer = MKLocalSearchCompleter()
    override init() { super.init(); completer.delegate = self }; func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { completions = completer.results }; func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {}
}
