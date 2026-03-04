import Foundation
import SwiftUI
import MapKit
import Combine
import ActivityKit

// MARK: - ONE CALL 3.0 MODELS
struct OneCallResponse: Codable {
    let lat: Double
    let lon: Double
    let timezone: String
    let timezone_offset: Int
    let current: CurrentWeather
    let hourly: [HourlyWeather]
    let daily: [DailyWeather] // ⬅️ NEW: True daily data unlocked!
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
    let weather: [WeatherDescription]
}

struct DailyWeather: Codable, Identifiable {
    var id: TimeInterval { dt }
    let dt: TimeInterval
    let temp: DailyTemp
    let pop: Double?
    let wind_speed: Double
    let weather: [WeatherDescription]
}

struct DailyTemp: Codable {
    let min: Double
    let max: Double
    let day: Double // Used for the 5-day comparison temp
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
class WeatherService: ObservableObject {
    @Published var myWeather: OneCallResponse?
    @Published var herWeather: OneCallResponse?
    
    // ⚠️ IMPORTANT: Paste your actual OpenWeather API key here
    private let apiKey = "ebda7eea4c959413b88d433646f9b0ae"
    
    private let myLat = 43.5890       // Mississauga
    private let myLon = -79.6441
    private let herLat = 41.8781      // Chicago
    private let herLon = -87.6298

    func fetchAllData() async {
        do {
            async let myData = fetchOneCall(lat: myLat, lon: myLon)
            async let herData = fetchOneCall(lat: herLat, lon: herLon)
            
            let (myNewWeather, herNewWeather) = try await (myData, herData)
            
            DispatchQueue.main.async {
                self.myWeather = myNewWeather
                self.herWeather = herNewWeather
                self.updateLiveActivity()
            }
        } catch { print("API 3.0 Fetch Failed: \(error.localizedDescription)") }
    }
    
    private func fetchOneCall(lat: Double, lon: Double) async throws -> OneCallResponse {
        // ⬅️ FIXED: Removed 'daily' from the exclude list
        let urlString = "https://api.openweathermap.org/data/3.0/onecall?lat=\(lat)&lon=\(lon)&units=metric&exclude=minutely,alerts&appid=\(apiKey)"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(OneCallResponse.self, from: data)
    }
    
    func updateLiveActivity() {
        guard let myW = myWeather, let herW = herWeather else { return }
        let attributes = SharedWeatherAttributes(myCity: "MISSISSAUGA", herCity: "CHICAGO")
        let contentState = SharedWeatherAttributes.ContentState(
            myTemp: Int(myW.current.temp), herTemp: Int(herW.current.temp),
            myIcon: getWeatherIcon(for: myW.current.weather.first?.icon ?? "01d"),
            herIcon: getWeatherIcon(for: herW.current.weather.first?.icon ?? "01d")
        )
        if #available(iOS 16.2, *) {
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
}
