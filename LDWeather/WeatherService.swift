import Foundation
import SwiftUI
import MapKit
import Combine

// MARK: - Data Models
struct WeatherResponse: Codable {
    let name: String
    let main: MainWeather
    let weather: [WeatherDesc]
    let wind: Wind
    let sys: SysData
    let timezone: Int
}

struct MainWeather: Codable {
    let temp: Double
    let feels_like: Double
    let temp_min: Double?
    let temp_max: Double?
}

struct WeatherDesc: Codable {
    let description: String
    let icon: String
}

struct Wind: Codable {
    let speed: Double
}

struct SysData: Codable {
    let sunrise: TimeInterval
    let sunset: TimeInterval
}

struct ForecastResponse: Codable {
    let list: [ForecastItem]
}

struct ForecastItem: Codable, Identifiable {
    let id = UUID()
    let dt_txt: String
    let main: MainWeather
    let weather: [WeatherDesc]
    let pop: Double?
    let wind: Wind // 🚨 ADDED THIS LINE 🚨
    
    enum CodingKeys: String, CodingKey {
        case dt_txt, main, weather, pop, wind // 🚨 ADDED WIND HERE TOO 🚨
    }
}

// NEW: Air Quality Models
struct AQIResponse: Codable {
    let list: [AQIData]
}

struct AQIData: Codable, Identifiable {
    let id = UUID()
    let dt: TimeInterval
    let main: AQIMain
    let components: [String: Double]
    
    enum CodingKeys: String, CodingKey {
        case dt, main, components
    }
}

struct AQIMain: Codable {
    let aqi: Int // 1 = Good, 2 = Fair, 3 = Moderate, 4 = Poor, 5 = Very Poor
}

// MARK: - Network Engine
class WeatherService: ObservableObject {
    @Published var myWeather: WeatherResponse?
    @Published var herWeather: WeatherResponse?
    
    @Published var myForecast: [ForecastItem] = []
    @Published var herForecast: [ForecastItem] = []
    
    // Store the current AQI (1 through 5)
    @Published var myAQI: Int = 1
    @Published var herAQI: Int = 1
    
    // Store AQI Forecasts
    @Published var myAQIForecast: [AQIData] = []
    @Published var herAQIForecast: [AQIData] = []
    
    @Published var distanceString: String = ""
    @Published var isRefreshing: Bool = false
    
    private let apiKey = "bf23645eac54adfe68a946cddcbee547" // 🚨 DON'T FORGET TO PASTE YOUR REAL KEY HERE!
    
    private func getCoordinates(for city: String) async throws -> (lat: Double, lon: Double) {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = city
        let search = MKLocalSearch(request: request)
        let response = try await search.start()
        guard let location = response.mapItems.first?.location else { throw URLError(.badURL) }
        return (location.coordinate.latitude, location.coordinate.longitude)
    }
    
    func fetchAllData(myCity: String, herCity: String) async {
        DispatchQueue.main.async { self.isRefreshing = true }
        do {
            let myCoords = try await getCoordinates(for: myCity)
            let herCoords = try await getCoordinates(for: herCity)
            
            let myLoc = CLLocation(latitude: myCoords.lat, longitude: myCoords.lon)
            let herLoc = CLLocation(latitude: herCoords.lat, longitude: herCoords.lon)
            let distanceInMeters = myLoc.distance(from: herLoc)
            
            async let fetchedMyWeather = fetchCurrent(lat: myCoords.lat, lon: myCoords.lon)
            async let fetchedHerWeather = fetchCurrent(lat: herCoords.lat, lon: herCoords.lon)
            async let fetchedMyForecast = fetchForecast(lat: myCoords.lat, lon: myCoords.lon)
            async let fetchedHerForecast = fetchForecast(lat: herCoords.lat, lon: herCoords.lon)
            
            // Fetching AQI Forecast (includes current AQI as the first item)
            async let fetchedMyAQI = fetchAQI(lat: myCoords.lat, lon: myCoords.lon)
            async let fetchedHerAQI = fetchAQI(lat: herCoords.lat, lon: herCoords.lon)
            
            let (myW, herW, myF, herF, myA, herA) = try await (fetchedMyWeather, fetchedHerWeather, fetchedMyForecast, fetchedHerForecast, fetchedMyAQI, fetchedHerAQI)
            
            DispatchQueue.main.async {
                self.myWeather = myW
                self.herWeather = herW
                self.myForecast = myF
                self.herForecast = herF
                
                // Safely assigning the AQI (defaults to 1 if it fails)
                self.myAQI = myA.list.first?.main.aqi ?? 1
                self.herAQI = herA.list.first?.main.aqi ?? 1
                
                self.myAQIForecast = myA.list
                self.herAQIForecast = herA.list
                
                self.distanceString = String(format: "%.0f km", distanceInMeters / 1000)
                self.isRefreshing = false
            }
        } catch {
            print("Error fetching data: \(error)")
            DispatchQueue.main.async { self.isRefreshing = false }
        }
    }
    
    private func fetchCurrent(lat: Double, lon: Double) async throws -> WeatherResponse {
        let urlString = "https://api.openweathermap.org/data/2.5/weather?lat=\(lat)&lon=\(lon)&appid=\(apiKey)&units=metric"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(WeatherResponse.self, from: data)
    }
    
    private func fetchForecast(lat: Double, lon: Double) async throws -> [ForecastItem] {
        let urlString = "https://api.openweathermap.org/data/2.5/forecast?lat=\(lat)&lon=\(lon)&appid=\(apiKey)&units=metric"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        let (data, _) = try await URLSession.shared.data(from: url)
        let response = try JSONDecoder().decode(ForecastResponse.self, from: data)
        return response.list
    }
    
    // Hits the Air Pollution Forecast endpoint to get current + hourly data
    private func fetchAQI(lat: Double, lon: Double) async throws -> AQIResponse {
        let urlString = "https://api.openweathermap.org/data/2.5/air_pollution/forecast?lat=\(lat)&lon=\(lon)&appid=\(apiKey)"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        let (data, _) = try await URLSession.shared.data(from: url)
        return try JSONDecoder().decode(AQIResponse.self, from: data)
    }
}
