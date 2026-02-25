import SwiftUI
import Charts
import MapKit
import Combine

struct ContentView: View {
    @StateObject private var weatherService = WeatherService()
    @StateObject private var locationCompleter = LocationSearchCompleter()
    
    @State private var expandedCard: String? = nil
    
    @State private var mySearchQuery = "Toronto"
    @State private var herSearchQuery = "Chicago"
    
    // NEW: Separate UI toggles so SwiftUI doesn't panic
    @State private var isSearchingMe = false
    @State private var isSearchingHer = false
    
    enum SearchField: Hashable {
        case me, her
    }
    @FocusState private var focusedField: SearchField?
    
    // MARK: - Connection Engine
    var connectionBadge: (text: String, icon: String, color: Color)? {
        guard let mine = weatherService.myWeather, let hers = weatherService.herWeather else { return nil }
        let tempDiff = abs(mine.main.temp - hers.main.temp)
        let myIcon = getWeatherIcon(for: mine.weather.first?.description ?? "")
        let herIcon = getWeatherIcon(for: hers.weather.first?.description ?? "")
        let isSameWeather = (myIcon == herIcon)
        
        if isSameWeather && tempDiff <= 1 { return ("The Perfect Match", "sparkles", .pink) }
        else if tempDiff <= 2 { return ("Thermal Twins", "thermometer.sun.fill", .orange) }
        else if (myIcon.contains("rain") || myIcon.contains("snow") || myIcon.contains("bolt")) &&
                (herIcon.contains("rain") || herIcon.contains("snow") || herIcon.contains("bolt")) {
            return ("Weathering the Storm", "cloud.bolt.rain.fill", .purple) }
        else if isSameWeather { return ("Sharing the same sky", "heart.fill", .pink) }
        return nil
    }
    
    var body: some View {
        let mySky = getSkyColor(for: weatherService.myWeather?.weather.first?.icon)
        let herSky = getSkyColor(for: weatherService.herWeather?.weather.first?.icon)
        
        ZStack {
            LinearGradient(gradient: Gradient(colors: [mySky, herSky]), startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 1.0), value: weatherService.myWeather?.main.temp)
            
            VStack {
                HStack {
                    Image(systemName: getWeatherIcon(for: weatherService.myWeather?.weather.first?.description ?? ""))
                        .font(.system(size: 220)).foregroundStyle(.white.opacity(0.15)).offset(x: -40, y: 60)
                        .symbolEffect(.pulse, options: .repeating)
                    Spacer()
                }
                Spacer()
                HStack {
                    Spacer()
                    Image(systemName: getWeatherIcon(for: weatherService.herWeather?.weather.first?.description ?? ""))
                        .font(.system(size: 220)).foregroundStyle(.white.opacity(0.15)).offset(x: 40, y: -20)
                        .symbolEffect(.pulse, options: .repeating)
                }
            }.ignoresSafeArea().allowsHitTesting(false)
            
            ScrollView {
                VStack(spacing: 30) {
                    Text("Distance Weather").font(.largeTitle).bold().foregroundColor(.white)
                    
                    if let badge = connectionBadge {
                        HStack {
                            Image(systemName: badge.icon).foregroundColor(badge.color)
                            Text(badge.text).font(.headline).foregroundColor(.white)
                        }
                        .padding(.horizontal, 20).padding(.vertical, 10).background(.ultraThinMaterial).cornerRadius(20)
                    } else { Color.clear.frame(height: 44) }
                    
                    HStack(alignment: .top, spacing: 20) {
                        // MARK: - Left Card
                        VStack(spacing: 12) {
                            if isSearchingMe {
                                // --- SEARCH MODE ---
                                HStack {
                                    Image(systemName: "magnifyingglass").font(.caption).foregroundColor(.white.opacity(0.7))
                                    TextField("Search city...", text: $locationCompleter.searchQuery)
                                        .focused($focusedField, equals: .me)
                                        .onAppear { focusedField = .me } // NEW: Safely triggers keyboard after UI loads
                                        .font(.headline)
                                        .foregroundColor(.white)
                                        .submitLabel(.search)
                                        .onSubmit {
                                            if let first = locationCompleter.completions.first {
                                                mySearchQuery = "\(first.title), \(first.subtitle)"
                                            } else if !locationCompleter.searchQuery.isEmpty {
                                                mySearchQuery = locationCompleter.searchQuery
                                            }
                                            isSearchingMe = false
                                            focusedField = nil
                                            Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
                                        }
                                }
                                
                                Text("Current: \(weatherService.myWeather?.name ?? mySearchQuery)")
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.6))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.bottom, 5)
                                
                                ScrollView {
                                    VStack(alignment: .leading, spacing: 10) {
                                        ForEach(locationCompleter.completions, id: \.title) { completion in
                                            VStack(alignment: .leading) {
                                                Text(completion.title).font(.subheadline).foregroundColor(.white)
                                                if !completion.subtitle.isEmpty {
                                                    Text(completion.subtitle).font(.caption2).foregroundColor(.white.opacity(0.7))
                                                }
                                                Divider().background(Color.white.opacity(0.3))
                                            }
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                mySearchQuery = "\(completion.title), \(completion.subtitle)"
                                                isSearchingMe = false
                                                focusedField = nil
                                                Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
                                            }
                                        }
                                    }
                                }
                                .frame(maxHeight: 150)
                                
                            } else {
                                // --- NORMAL WEATHER MODE ---
                                HStack {
                                    Text(weatherService.myWeather?.name ?? mySearchQuery).font(.headline)
                                    Spacer()
                                    Image(systemName: "magnifyingglass")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.9))
                                        .padding(6)
                                        .background(Color.white.opacity(0.2))
                                        .clipShape(Circle())
                                        .onTapGesture {
                                            expandedCard = nil
                                            locationCompleter.searchQuery = ""
                                            isSearchingMe = true // Triggers the UI switch
                                        }
                                }
                                
                                VStack(spacing: 12) {
                                    if let weather = weatherService.myWeather {
                                        Text(getLocalTime(offset: weather.timezone)).font(.caption).foregroundColor(.white.opacity(0.8)).padding(.bottom, 5)
                                        let description = weather.weather.first?.description ?? ""
                                        Image(systemName: getWeatherIcon(for: description)).font(.system(size: 40)).symbolRenderingMode(.multicolor)
                                        Text("\(Int(weather.main.temp))°C").font(.system(size: 45, weight: .bold))
                                        Text(description.capitalized).font(.subheadline).multilineTextAlignment(.center)
                                        Divider().background(Color.white.opacity(0.5)).padding(.horizontal, 10)
                                        let outfit = getOutfit(for: weather.main.temp)
                                        HStack(spacing: 6) {
                                            Image(systemName: outfit.icon)
                                            Text(outfit.text).font(.caption).fontWeight(.medium).lineLimit(2).minimumScaleFactor(0.6)
                                        }.foregroundColor(.white.opacity(0.9))
                                    } else { ProgressView() }
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                                        expandedCard = expandedCard == "Me" ? nil : "Me"
                                    }
                                }
                            }
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity)
                        .background(.ultraThinMaterial)
                        .overlay(RoundedRectangle(cornerRadius: 25).stroke(expandedCard == "Me" ? Color.white : Color.clear, lineWidth: 2))
                        .cornerRadius(25)
                        
                        // MARK: - Right Card
                        VStack(spacing: 12) {
                            if isSearchingHer {
                                // --- SEARCH MODE ---
                                HStack {
                                    Image(systemName: "magnifyingglass").font(.caption).foregroundColor(.white.opacity(0.7))
                                    TextField("Search city...", text: $locationCompleter.searchQuery)
                                        .focused($focusedField, equals: .her)
                                        .onAppear { focusedField = .her }
                                        .font(.headline)
                                        .foregroundColor(.white)
                                        .submitLabel(.search)
                                        .onSubmit {
                                            if let first = locationCompleter.completions.first {
                                                herSearchQuery = "\(first.title), \(first.subtitle)"
                                            } else if !locationCompleter.searchQuery.isEmpty {
                                                herSearchQuery = locationCompleter.searchQuery
                                            }
                                            isSearchingHer = false
                                            focusedField = nil
                                            Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
                                        }
                                }
                                
                                Text("Current: \(weatherService.herWeather?.name ?? herSearchQuery)")
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.6))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.bottom, 5)
                                
                                ScrollView {
                                    VStack(alignment: .leading, spacing: 10) {
                                        ForEach(locationCompleter.completions, id: \.title) { completion in
                                            VStack(alignment: .leading) {
                                                Text(completion.title).font(.subheadline).foregroundColor(.white)
                                                if !completion.subtitle.isEmpty {
                                                    Text(completion.subtitle).font(.caption2).foregroundColor(.white.opacity(0.7))
                                                }
                                                Divider().background(Color.white.opacity(0.3))
                                            }
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                herSearchQuery = "\(completion.title), \(completion.subtitle)"
                                                isSearchingHer = false
                                                focusedField = nil
                                                Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
                                            }
                                        }
                                    }
                                }
                                .frame(maxHeight: 150)
                                
                            } else {
                                // --- NORMAL WEATHER MODE ---
                                HStack {
                                    Text(weatherService.herWeather?.name ?? herSearchQuery).font(.headline)
                                    Spacer()
                                    Image(systemName: "magnifyingglass")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.9))
                                        .padding(6)
                                        .background(Color.white.opacity(0.2))
                                        .clipShape(Circle())
                                        .onTapGesture {
                                            expandedCard = nil
                                            locationCompleter.searchQuery = ""
                                            isSearchingHer = true
                                        }
                                }
                                
                                VStack(spacing: 12) {
                                    if let weather = weatherService.herWeather {
                                        Text(getLocalTime(offset: weather.timezone)).font(.caption).foregroundColor(.white.opacity(0.8)).padding(.bottom, 5)
                                        let description = weather.weather.first?.description ?? ""
                                        Image(systemName: getWeatherIcon(for: description)).font(.system(size: 40)).symbolRenderingMode(.multicolor)
                                        Text("\(Int(weather.main.temp))°C").font(.system(size: 45, weight: .bold))
                                        Text(description.capitalized).font(.subheadline).multilineTextAlignment(.center)
                                        Divider().background(Color.white.opacity(0.5)).padding(.horizontal, 10)
                                        let outfit = getOutfit(for: weather.main.temp)
                                        HStack(spacing: 6) {
                                            Image(systemName: outfit.icon)
                                            Text(outfit.text).font(.caption).fontWeight(.medium).lineLimit(2).minimumScaleFactor(0.6)
                                        }.foregroundColor(.white.opacity(0.9))
                                    } else { ProgressView() }
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
                                        expandedCard = expandedCard == "Her" ? nil : "Her"
                                    }
                                }
                            }
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity)
                        .background(.ultraThinMaterial)
                        .overlay(RoundedRectangle(cornerRadius: 25).stroke(expandedCard == "Her" ? Color.white : Color.clear, lineWidth: 2))
                        .cornerRadius(25)
                    }.padding(.horizontal)
                    
                    // MARK: - Expanded Chart
                    if let expanded = expandedCard {
                        let chartData = expanded == "Me" ? weatherService.myForecast : weatherService.herForecast
                        let chartColor = expanded == "Me" ? Color.cyan : Color.pink
                        
                        if !chartData.isEmpty {
                            VStack(alignment: .leading, spacing: 15) {
                                HStack {
                                    Text("5-Day Trend")
                                        .font(.headline)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Image(systemName: "chart.xyaxis.line")
                                        .foregroundColor(.white.opacity(0.7))
                                }
                                
                                Chart(chartData) { item in
                                    LineMark(x: .value("Day", getShortDay(from: item.dt_txt)), y: .value("Temp", item.main.temp))
                                        .interpolationMethod(.catmullRom).foregroundStyle(chartColor.gradient).lineStyle(StrokeStyle(lineWidth: 3))
                                    PointMark(x: .value("Day", getShortDay(from: item.dt_txt)), y: .value("Temp", item.main.temp))
                                        .foregroundStyle(.white).annotation(position: .top) { Text("\(Int(item.main.temp))°").font(.caption2).fontWeight(.bold).foregroundColor(.white) }
                                }
                                .frame(height: 140)
                                .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(.white.opacity(0.9)) } }
                                .chartYAxis(.hidden)
                            }
                            .padding(20).background(.ultraThinMaterial).cornerRadius(25).padding(.horizontal)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    
                }.padding(.top, 20)
            }.refreshable {
                await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery)
            }
        }
        .task {
            await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery)
        }
    }
    
    // MARK: - Helper Functions
    func getWeatherIcon(for description: String) -> String {
        let desc = description.lowercased()
        if desc.contains("clear") { return "sun.max.fill" }
        else if desc.contains("broken") || desc.contains("scattered") { return "cloud.sun.fill" }
        else if desc.contains("cloud") || desc.contains("overcast") { return "cloud.fill" }
        else if desc.contains("rain") || desc.contains("drizzle") { return "cloud.rain.fill" }
        else if desc.contains("thunderstorm") { return "cloud.bolt.rain.fill" }
        else if desc.contains("snow") { return "snowflake" }
        else { return "cloud.sun.fill" }
    }
    func getOutfit(for temp: Double) -> (text: String, icon: String) {
        if temp <= 5 { return ("Heavy Coat", "snowflake") }
        else if temp <= 14 { return ("Light Jacket", "wind") }
        else if temp <= 22 { return ("T-Shirt", "tshirt.fill") }
        else { return ("Shorts & Shades", "sun.max.fill") }
    }
    func getSkyColor(for icon: String?) -> Color {
        guard let iconCode = icon else { return Color.blue.opacity(0.6) }
        if iconCode.hasSuffix("n") { return Color.indigo.opacity(0.8) }
        else { return Color.cyan.opacity(0.6) }
    }
    func getLocalTime(offset: Int) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: offset)
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: Date())
    }
    func getShortDay(from dateString: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        if let date = formatter.date(from: dateString) {
            formatter.dateFormat = "EEE"; return formatter.string(from: date)
        }
        return ""
    }
}

// MARK: - The Autocomplete Engine
class LocationSearchCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var searchQuery = ""
    @Published var completions: [MKLocalSearchCompletion] = []
    
    private var completer: MKLocalSearchCompleter
    private var cancellable: AnyCancellable?
    
    override init() {
        completer = MKLocalSearchCompleter()
        completer.resultTypes = .address
        super.init()
        completer.delegate = self
        
        cancellable = $searchQuery
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [weak self] query in
                if query.isEmpty {
                    self?.completions = []
                } else {
                    self?.completer.queryFragment = query
                }
            }
    }
    
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        self.completions = completer.results
    }
    
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        // Ignored to keep console clean
    }
}

#Preview {
    ContentView()
}
