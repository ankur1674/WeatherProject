import SwiftUI
import MapKit
import Combine
import SpriteKit
import ActivityKit // NEW: Required for the Dynamic Island!

struct ContentView: View {
    @StateObject private var weatherService = WeatherService()
    
    @StateObject private var myCompleter = LocationSearchCompleter()
    @StateObject private var herCompleter = LocationSearchCompleter()
    
    @State private var mySearchQuery = "Toronto"
    @State private var herSearchQuery = "Chicago"
    @State private var isSearchingMe = false
    @State private var isSearchingHer = false
    
    @State private var isFlipped = false
    @State private var planeRotation: Double = 0
    
    // NEW: Watches for when you swipe home!
    @Environment(\.scenePhase) var scenePhase
    
    enum SearchField: Hashable { case me, her }
    @FocusState private var focusedField: SearchField?
    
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
            
            // 1. NEW: We wrap the ENTIRE app inside the GeometryReader to lock the screen dimensions
            GeometryReader { geo in
                ZStack {
                    // LAYER 1: Cinematic Background Image + Color Tint
                    ZStack {
                        Image("AppBackground")
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            // 2. NEW: We force the image to exactly match the phone screen and clip the excess!
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .ignoresSafeArea()
                        
                        LinearGradient(gradient: Gradient(colors: [mySky.opacity(0.7), herSky.opacity(0.7)]), startPoint: .top, endPoint: .bottom)
                            .ignoresSafeArea()
                            .animation(.easeInOut(duration: 1.0), value: weatherService.myWeather?.main.temp)
                    }
                    
                    // LAYER 2: Split-Screen Particles
                    HStack(spacing: 0) {
                        if let myDesc = weatherService.myWeather?.weather.first?.description {
                            SpriteView(scene: WeatherScene(weatherType: myDesc), options: [.allowsTransparency])
                                .frame(maxWidth: .infinity, maxHeight: .infinity).transition(.opacity)
                        }
                        if let herDesc = weatherService.herWeather?.weather.first?.description {
                            SpriteView(scene: WeatherScene(weatherType: herDesc), options: [.allowsTransparency])
                                .frame(maxWidth: .infinity, maxHeight: .infinity).transition(.opacity)
                        }
                    }
                    .ignoresSafeArea().allowsHitTesting(false)
                    .id("\(weatherService.myWeather?.name ?? "")-\(weatherService.herWeather?.name ?? "")")
                    
                    // LAYER 3: The 3D Flippable Boarding Pass
                    VStack {
                        Text("Distance Weather").font(.largeTitle).bold().foregroundColor(.white).padding(.top, 20)
                        
                        if let badge = connectionBadge {
                            HStack {
                                Image(systemName: badge.icon).foregroundColor(badge.color)
                                Text(badge.text).font(.headline).foregroundColor(.white)
                            }
                            .padding(.horizontal, 20).padding(.vertical, 10).background(.ultraThinMaterial).cornerRadius(20)
                        } else { Color.clear.frame(height: 44) }
                        
                        Spacer()
                        
                        ZStack {
                            frontOfTicket(size: geo.size).opacity(isFlipped ? 0 : 1)
                            backOfTicket(size: geo.size).opacity(isFlipped ? 1 : 0)
                                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                        }
                        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                        .animation(.spring(response: 0.6, dampingFraction: 0.8, blendDuration: 0), value: isFlipped)
                        
                        Spacer()
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
            .onChange(of: scenePhase) { oldPhase, newPhase in
                if newPhase == .background {
                    startLiveActivity()
                }
            }
        }
    
    // MARK: - FRONT OF TICKET (The Romance)
    @ViewBuilder
    func frontOfTicket(size: CGSize) -> some View {
        VStack {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(weatherService.myWeather?.name.uppercased() ?? mySearchQuery.uppercased())
                        .font(.headline).bold().foregroundColor(.white.opacity(0.7)).tracking(2)
                    
                    if let timezone = weatherService.myWeather?.timezone {
                        Text(getLocalTime(offset: timezone)).font(.subheadline).bold().foregroundColor(.white.opacity(0.9))
                    }
                    
                    Text("\(Int(weatherService.myWeather?.main.temp ?? 0))°")
                        .font(.system(size: 50, weight: .bold)).foregroundColor(.white).shadow(radius: 5)
                    
                    Text(weatherService.myWeather?.weather.first?.description.capitalized ?? "Loading...")
                        .font(.subheadline).foregroundColor(.white)
                    
                    Text("Feels like \(Int(weatherService.myWeather?.main.feels_like ?? 0))° • Wind \(Int(weatherService.myWeather?.wind.speed ?? 0)) km/h")
                        .font(.caption2).foregroundColor(.white.opacity(0.6))
                    
                    let myOutfit = getOutfit(for: weatherService.myWeather?.main.temp ?? 0)
                    HStack(spacing: 4) {
                        Image(systemName: myOutfit.icon)
                        Text(myOutfit.text)
                    }.font(.caption2).bold().foregroundColor(.yellow).padding(.top, 2)
                }
                Spacer()
                Image(systemName: getWeatherIcon(for: weatherService.myWeather?.weather.first?.description ?? ""))
                    .font(.system(size: 45)).symbolRenderingMode(.multicolor).shadow(radius: 5)
            }
            
            Spacer()
            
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
            
            Spacer()
            
            HStack(alignment: .bottom) {
                Image(systemName: getWeatherIcon(for: weatherService.herWeather?.weather.first?.description ?? ""))
                    .font(.system(size: 45)).symbolRenderingMode(.multicolor).shadow(radius: 5)
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(weatherService.herWeather?.name.uppercased() ?? herSearchQuery.uppercased())
                        .font(.headline).bold().foregroundColor(.white.opacity(0.7)).tracking(2)
                    
                    if let timezone = weatherService.herWeather?.timezone {
                        Text(getLocalTime(offset: timezone)).font(.subheadline).bold().foregroundColor(.white.opacity(0.9))
                    }
                    
                    Text("\(Int(weatherService.herWeather?.main.temp ?? 0))°")
                        .font(.system(size: 50, weight: .bold)).foregroundColor(.white).shadow(radius: 5)
                    
                    Text(weatherService.herWeather?.weather.first?.description.capitalized ?? "Loading...")
                        .font(.subheadline).foregroundColor(.white)
                    
                    Text("Feels like \(Int(weatherService.herWeather?.main.feels_like ?? 0))° • Wind \(Int(weatherService.herWeather?.wind.speed ?? 0)) km/h")
                        .font(.caption2).foregroundColor(.white.opacity(0.6))
                    
                    let herOutfit = getOutfit(for: weatherService.herWeather?.main.temp ?? 0)
                    HStack(spacing: 4) {
                        Text(herOutfit.text)
                        Image(systemName: herOutfit.icon)
                    }.font(.caption2).bold().foregroundColor(.yellow).padding(.top, 2)
                }
            }
            
            Spacer()
            
            Button(action: { isFlipped.toggle() }) {
                HStack {
                    Text("Deep Dive").bold()
                    Image(systemName: "arrow.triangle.2.circlepath")
                }
                .foregroundColor(.white).padding(.horizontal, 20).padding(.vertical, 10)
                .background(Color.white.opacity(0.2)).clipShape(Capsule())
            }
        }
        .padding(30)
        .frame(width: size.width * 0.9, height: size.height * 0.62)
        .background(.ultraThinMaterial).cornerRadius(35)
        .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
    }
    
    // MARK: - BACK OF TICKET (The Data)
    @ViewBuilder
    func backOfTicket(size: CGSize) -> some View {
        VStack {
            HStack {
                Text("Forecast Data").font(.title2).bold().foregroundColor(.white)
                Spacer()
                Button(action: { isFlipped.toggle() }) { Image(systemName: "xmark.circle.fill").font(.title).foregroundColor(.white.opacity(0.7)) }
            }.padding(.bottom, 10)
            
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    HStack(spacing: 15) {
                        searchField(isMe: true, completer: myCompleter, query: $mySearchQuery, searching: $isSearchingMe)
                        searchField(isMe: false, completer: herCompleter, query: $herSearchQuery, searching: $isSearchingHer)
                    }
                    
                    VStack(alignment: .leading) {
                        Text(weatherService.myWeather?.name ?? "Me").font(.caption).bold().foregroundColor(.white.opacity(0.6))
                        hourlyScroll(forecast: weatherService.myForecast)
                        Divider().background(Color.white.opacity(0.3)).padding(.vertical, 5)
                        Text(weatherService.herWeather?.name ?? "Her").font(.caption).bold().foregroundColor(.white.opacity(0.6))
                        hourlyScroll(forecast: weatherService.herForecast)
                    }
                    .padding().background(Color.white.opacity(0.1)).cornerRadius(15)
                    
                    let myDaily = getFiveDayForecast(from: weatherService.myForecast)
                    let herDaily = getFiveDayForecast(from: weatherService.herForecast)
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
                        }
                        .padding().background(Color.white.opacity(0.1)).cornerRadius(15)
                    }
                }
            }
        }
        .padding(30)
        .frame(width: size.width * 0.9, height: size.height * 0.62)
        .background(.ultraThinMaterial).cornerRadius(35)
        .shadow(color: .black.opacity(0.3), radius: 20, x: 0, y: 10)
    }
    
    // MARK: - Sub-Components
    @ViewBuilder
    func searchField(isMe: Bool, completer: LocationSearchCompleter, query: Binding<String>, searching: Binding<Bool>) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Image(systemName: "magnifyingglass").font(.caption).foregroundColor(.white.opacity(0.7))
                TextField(isMe ? "Your City" : "Her City", text: Binding(get: { completer.searchQuery }, set: { completer.searchQuery = $0 }))
                .focused($focusedField, equals: isMe ? .me : .her)
                .font(.caption).foregroundColor(.white).submitLabel(.search)
                .onSubmit {
                    if let first = completer.completions.first { query.wrappedValue = "\(first.title), \(first.subtitle)" }
                    else if !completer.searchQuery.isEmpty { query.wrappedValue = completer.searchQuery }
                    focusedField = nil
                    Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
                }
            }
            .padding(10).background(Color.white.opacity(0.2)).cornerRadius(10)
            
            if !completer.completions.isEmpty && focusedField == (isMe ? .me : .her) {
                ScrollView {
                    VStack(alignment: .leading) {
                        ForEach(completer.completions.prefix(3), id: \.title) { res in
                            Text(res.title).font(.caption2).foregroundColor(.white).padding(.vertical, 2)
                                .onTapGesture {
                                    query.wrappedValue = "\(res.title), \(res.subtitle)"
                                    focusedField = nil
                                    completer.searchQuery = ""
                                    Task { await weatherService.fetchAllData(myCity: mySearchQuery, herCity: herSearchQuery) }
                                }
                            Divider()
                        }
                    }
                }.frame(height: 60)
            }
        }
    }
    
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
    
    // MARK: - Helpers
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
    func getLocalTime(offset: Int) -> String {
        let f = DateFormatter(); f.timeZone = TimeZone(secondsFromGMT: offset); f.dateFormat = "h:mm a"
        return f.string(from: Date())
    }
    func getShortTime(from d: String) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        guard let date = f.date(from: d) else { return "" }
        f.dateFormat = "h a"; return f.string(from: date)
    }
    func getShortDay(from d: String) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        guard let date = f.date(from: d) else { return "" }
        f.dateFormat = "EEE"; return f.string(from: date)
    }
    func getFiveDayForecast(from f: [ForecastItem]) -> [ForecastItem] { f.filter { $0.dt_txt.contains("15:00:00") } }
    
    // MARK: - Dynamic Island Auto-Launch
    func startLiveActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        
        // Prevents launching duplicate islands
        if Activity<SharedWeatherAttributes>.activities.isEmpty {
            let attributes = SharedWeatherAttributes(myCity: mySearchQuery, herCity: herSearchQuery)
            let contentState = SharedWeatherAttributes.ContentState(
                myTemp: Int(weatherService.myWeather?.main.temp ?? 0),
                myIcon: getWeatherIcon(for: weatherService.myWeather?.weather.first?.description ?? ""),
                herTemp: Int(weatherService.herWeather?.main.temp ?? 0),
                herIcon: getWeatherIcon(for: weatherService.herWeather?.weather.first?.description ?? "")
            )
            
            do {
                let activityContent = ActivityContent(state: contentState, staleDate: nil)
                let _ = try Activity.request(attributes: attributes, content: activityContent)
            } catch {
                print("Failed to launch Island: \(error)")
            }
        }
    }
} // <--- THIS IS THE CRITICAL BRACKET THAT WAS MISSING!

// MARK: - Utilities and Sub-Classes
struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.width, y: rect.midY))
        return path
    }
}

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
        cancellable = $searchQuery.debounce(for: .milliseconds(300), scheduler: RunLoop.main).sink { [weak self] query in
            if query.isEmpty { self?.completions = [] } else { self?.completer.queryFragment = query }
        }
    }
    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { self.completions = completer.results }
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {}
}
