import Foundation
import SwiftUI
import MapKit
import Combine
import ActivityKit
@preconcurrency import UserNotifications
import CoreLocation
import WidgetKit // ⬅️ NEW: Required to trigger the home screen widget refresh!

// MARK: - ONE CALL 3.0 MODELS
struct OneCallResponse: Codable {
    let lat: Double
    let lon: Double
    let timezone: String
    let timezone_offset: Int
    let current: CurrentWeather
    let hourly: [HourlyWeather]
    let daily: [DailyWeather]
    let alerts: [AlertWeather]?
}

struct AlertWeather: Codable, Identifiable {
    var id: TimeInterval { start }
    let sender_name: String
    let event: String
    let start: TimeInterval
    let end: TimeInterval
    let description: String
}

struct CurrentWeather: Codable {
    let dt: TimeInterval
    let sunrise: TimeInterval?
    let sunset: TimeInterval?
    let temp: Double
    let feels_like: Double
    let wind_speed: Double
    let weather: [WeatherDescription]
}

struct HourlyWeather: Codable, Identifiable {
    var id: TimeInterval { dt }
    let dt: TimeInterval
    let temp: Double
    let feels_like: Double
    let pop: Double?
    let wind_speed: Double
    let wind_deg: Double?
    let weather: [WeatherDescription]
}

struct DailyWeather: Codable, Identifiable {
    var id: TimeInterval { dt }
    let dt: TimeInterval
    let sunrise: TimeInterval?
    let sunset: TimeInterval?
    let temp: DailyTemp
    let pop: Double?
    let wind_speed: Double
    let uvi: Double
    let humidity: Int
    let moon_phase: Double?
    let moonrise: TimeInterval?
    let moonset: TimeInterval?
    let weather: [WeatherDescription]
}

struct DailyTemp: Codable {
    let min: Double
    let max: Double
    let day: Double
}

struct WeatherDescription: Codable {
    let description: String
    let icon: String
}

// MARK: - AQI MODELS
struct AQIResponse: Codable { let list: [AQIData] }
struct AQIData: Codable { let main: AQIMain; let components: [String: Double]; let dt: TimeInterval }
struct AQIMain: Codable { let aqi: Int }

// MARK: - Network Engine
@MainActor
class WeatherService: ObservableObject {
    @Published var myWeather: OneCallResponse?
    @Published var herWeather: OneCallResponse?
    
    @Published var myAQIForecast: [AQIData] = []
    @Published var herAQIForecast: [AQIData] = []

    // Human-readable city names — kept in sync with geocoding, used in notifications
    @Published var myCity:  String = UserDefaults.standard.string(forKey: "lastMyCity")      ?? "Mississauga"
    @Published var herCity: String = UserDefaults.standard.string(forKey: "lastHerCity")     ?? "Chicago"
    
    @Published var recentSearches: [String] = UserDefaults.standard.stringArray(forKey: "recentSearches") ?? [] {
        didSet { UserDefaults.standard.set(recentSearches, forKey: "recentSearches") }
    }
    @Published var favoriteLocations: [String] = UserDefaults.standard.stringArray(forKey: "favoriteLocations") ?? [] {
        didSet { UserDefaults.standard.set(favoriteLocations, forKey: "favoriteLocations") }
    }
    
    // ⚠️ IMPORTANT: Paste your actual OpenWeather API key here
    private let apiKey = "bf23645eac54adfe68a946cddcbee547"
    
    private var myLat = 43.5890       // Mississauga
    private var myLon = -79.6441
    private var herLat = 41.8781      // Chicago
    private var herLon = -87.6298

    func fetchAllData() async {
        // Capture coords on MainActor before leaving
        let lat1 = myLat, lon1 = myLon
        let lat2 = herLat, lon2 = herLon

        do {
            // Run all 4 network calls off the MainActor
            let (myNewWeather, herNewWeather, myNewAQI, herNewAQI) = try await Task.detached(priority: .userInitiated) {
                async let a = WeatherService.staticFetchOneCall(lat: lat1, lon: lon1, key: "bf23645eac54adfe68a946cddcbee547")
                async let b = WeatherService.staticFetchOneCall(lat: lat2, lon: lon2, key: "bf23645eac54adfe68a946cddcbee547")
                async let c = WeatherService.staticFetchAQI(lat: lat1, lon: lon1, key: "bf23645eac54adfe68a946cddcbee547")
                async let d = WeatherService.staticFetchAQI(lat: lat2, lon: lon2, key: "bf23645eac54adfe68a946cddcbee547")
                return try await (a, b, c, d)
            }.value

            // Back on MainActor — update published properties
            myWeather      = myNewWeather
            herWeather     = herNewWeather
            myAQIForecast  = myNewAQI.list
            herAQIForecast = herNewAQI.list
            updateLiveActivity()
            scheduleMorningReports()

            if let sharedDefaults = UserDefaults(suiteName: "group.com.ankur.LDWeather") {
                sharedDefaults.set(myCity,  forKey: "myCity")
                sharedDefaults.set(herCity, forKey: "herCity")
                sharedDefaults.set(Int(myNewWeather.current.temp),        forKey: "myTemp")
                sharedDefaults.set(Int(herNewWeather.current.temp),       forKey: "herTemp")
                sharedDefaults.set(Int(myNewWeather.current.feels_like),  forKey: "myFeelsLike")
                sharedDefaults.set(Int(herNewWeather.current.feels_like), forKey: "herFeelsLike")
                let myPop  = Int((myNewWeather.hourly.first?.pop  ?? 0) * 100)
                let herPop = Int((herNewWeather.hourly.first?.pop ?? 0) * 100)
                sharedDefaults.set(myPop,  forKey: "myPop")
                sharedDefaults.set(herPop, forKey: "herPop")
                sharedDefaults.set(Int(myNewWeather.current.wind_speed),  forKey: "myWind")
                sharedDefaults.set(Int(herNewWeather.current.wind_speed), forKey: "herWind")
                sharedDefaults.set(getWeatherIcon(for: myNewWeather.current.weather.first?.icon  ?? "01d"), forKey: "myIcon")
                sharedDefaults.set(getWeatherIcon(for: herNewWeather.current.weather.first?.icon ?? "01d"), forKey: "herIcon")
                WidgetCenter.shared.reloadTimelines(ofKind: "DistanceWidget")
            }
        } catch {
            print("API 3.0 Fetch Failed: \(error.localizedDescription)")
        }
    }

    // Static helpers so Task.detached closure can call them without capturing self (which is MainActor)
    private static func staticFetchOneCall(lat: Double, lon: Double, key: String) async throws -> OneCallResponse {
        let urlString = "https://api.openweathermap.org/data/3.0/onecall?lat=\(lat)&lon=\(lon)&units=metric&exclude=minutely&appid=\(key)"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(OneCallResponse.self, from: data)
    }

    private static func staticFetchAQI(lat: Double, lon: Double, key: String) async throws -> AQIResponse {
        let urlString = "https://api.openweathermap.org/data/2.5/air_pollution/forecast?lat=\(lat)&lon=\(lon)&appid=\(key)"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(AQIResponse.self, from: data)
    }
    
    private func fetchOneCall(lat: Double, lon: Double) async throws -> OneCallResponse {
        let urlString = "https://api.openweathermap.org/data/3.0/onecall?lat=\(lat)&lon=\(lon)&units=metric&exclude=minutely&appid=\(apiKey)"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(OneCallResponse.self, from: data)
    }
    
    private func fetchAQI(lat: Double, lon: Double) async throws -> AQIResponse {
        let urlString = "https://api.openweathermap.org/data/2.5/air_pollution/forecast?lat=\(lat)&lon=\(lon)&appid=\(apiKey)"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(AQIResponse.self, from: data)
    }
    
    // MARK: - LIVE ACTIVITY ENGINE
    func updateLiveActivity() {
        guard let myW = myWeather, let herW = herWeather else { return }
        let isEnabled = UserDefaults.standard.object(forKey: "liveActivityEnabled") as? Bool ?? true
        
        if #available(iOS 16.2, *) {
            if !isEnabled {
                Task {
                    for activity in Activity<SharedWeatherAttributes>.activities {
                        await activity.end(nil, dismissalPolicy: .immediate)
                    }
                }
                return
            }
            
            let attributes = SharedWeatherAttributes(myCity: myCity.uppercased(), herCity: herCity.uppercased())
            let dist = haversineKm(lat1: myLat, lon1: myLon, lat2: herLat, lon2: herLon)
            let contentState = SharedWeatherAttributes.ContentState(
                myTemp: Int(myW.current.temp), herTemp: Int(herW.current.temp),
                myIcon: getWeatherIcon(for: myW.current.weather.first?.icon ?? "01d"),
                herIcon: getWeatherIcon(for: herW.current.weather.first?.icon ?? "01d"),
                distanceKm: dist
            )
            
            Task {
                let content = ActivityContent(state: contentState, staleDate: nil)
                if let currentActivity = Activity<SharedWeatherAttributes>.activities.first {
                    await currentActivity.update(content)
                } else {
                    do { let _ = try Activity.request(attributes: attributes, content: content) }
                    catch { print("Failed to start Live Activity: \(error.localizedDescription)") }
                }
            }
        }
    }
    
    // MARK: - THE REAL 8:00 AM NOTIFICATION LOOP
    func scheduleMorningReports() {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            center.removeAllPendingNotificationRequests()
            guard let myDaily = self.myWeather?.daily, let herDaily = self.herWeather?.daily else { return }
            
            let daysToSchedule = min(5, min(myDaily.count, herDaily.count))
            
            for i in 0..<daysToSchedule {
                let myDay = myDaily[i]
                let herDay = herDaily[i]
                
                let content = UNMutableNotificationContent()
                content.title = "Good Morning from OurSky ⛅️"
                
                let myDesc = myDay.weather.first?.description.capitalized ?? "Clear"
                let herDesc = herDay.weather.first?.description.capitalized ?? "Clear"
                
                content.body = "\(self.myCity): H:\(Int(myDay.temp.max))° L:\(Int(myDay.temp.min))° (\(myDesc)). \(self.herCity): H:\(Int(herDay.temp.max))° L:\(Int(herDay.temp.min))° (\(herDesc))."
                content.sound = .default
                
                let forecastDate = Date(timeIntervalSince1970: myDay.dt)
                var dateComponents = Calendar.current.dateComponents([.year, .month, .day], from: forecastDate)
                dateComponents.hour = 8
                dateComponents.minute = 0
                
                if let triggerDate = Calendar.current.date(from: dateComponents), triggerDate < Date() { continue }
                
                let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: false)
                let request = UNNotificationRequest(identifier: "MorningReport_\(i)", content: content, trigger: trigger)
                center.add(request)
            }
        }
    }
    
    func swapLocations() {
        // Swap coordinates
        swap(&myLat, &herLat)
        swap(&myLon, &herLon)

        // Swap city names + persist
        swap(&myCity, &herCity)
        UserDefaults.standard.set(myCity,  forKey: "lastMyCity")
        UserDefaults.standard.set(herCity, forKey: "lastHerCity")

        // Swap all weather data so UI reflects the new assignment immediately
        swap(&myWeather,     &herWeather)
        swap(&myAQIForecast, &herAQIForecast)

        updateLiveActivity()
        scheduleMorningReports()
    }
    
    // MARK: - GEOCODING (Text to Coordinates)
        func updateCity(cityName: String, isMe: Bool) async {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = cityName
            let search = MKLocalSearch(request: request)
            
            do {
                let response = try await search.start()
                guard let mapItem = response.mapItems.first else { return }
                let coordinate = mapItem.location.coordinate
                
                if isMe {
                    self.myLat  = coordinate.latitude
                    self.myLon  = coordinate.longitude
                } else {
                    self.herLat = coordinate.latitude
                    self.herLon = coordinate.longitude
                }

                // Persist the clean display name (use locality if available, else the query)
                let displayName = mapItem.placemark.locality ?? cityName
                if isMe {
                    self.myCity = displayName
                    UserDefaults.standard.set(displayName, forKey: "lastMyCity")
                } else {
                    self.herCity = displayName
                    UserDefaults.standard.set(displayName, forKey: "lastHerCity")
                }

                await fetchAllData()
                
            } catch {
                print("Failed to find coordinates for \(cityName): \(error.localizedDescription)")
            }
        }
    
    // MARK: - SEARCH MEMORY MANAGEMENT
        func addRecentSearch(_ query: String) {
            if !recentSearches.contains(query) {
                recentSearches.insert(query, at: 0)
                if recentSearches.count > 10 { recentSearches.removeLast() }
            }
        }
        
        func toggleFavorite(_ query: String) {
            if let index = favoriteLocations.firstIndex(of: query) {
                favoriteLocations.remove(at: index)
            } else {
                favoriteLocations.append(query)
            }
        }
        
        func clearRecentSearches() {
            recentSearches.removeAll()
        }
}

// MARK: - MATH UTILITIES
func haversineKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Int {
    let r = 6371.0
    let dLat = (lat2 - lat1) * .pi / 180.0
    let dLon = (lon2 - lon1) * .pi / 180.0
    let a = sin(dLat/2) * sin(dLat/2) + cos(lat1 * .pi / 180.0) * cos(lat2 * .pi / 180.0) * sin(dLon/2) * sin(dLon/2)
    let c = 2 * atan2(sqrt(a), sqrt(1-a))
    return Int(r * c)
}
