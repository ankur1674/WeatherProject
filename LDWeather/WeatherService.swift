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
    let timezone: Int
}

struct MainWeather: Codable {
    let temp: Double
    let feels_like: Double
}

struct WeatherDesc: Codable {
    let description: String
    let icon: String
}

struct Wind: Codable {
    let speed: Double
}

struct ForecastResponse: Codable {
    let list: [ForecastItem]
}

struct ForecastItem: Codable, Identifiable {
    let id = UUID()
    let dt_txt: String
    let main: MainWeather
    let weather: [WeatherDesc]
    
    enum CodingKeys: String, CodingKey {
        case dt_txt, main, weather
    }
}

// MARK: - Network Engine
class WeatherService: ObservableObject {
    @Published var myWeather: WeatherResponse?
    @Published var herWeather: WeatherResponse?
    
    @Published var myForecast: [ForecastItem] = []
    @Published var herForecast: [ForecastItem] = []
    
    @Published var distanceString: String = ""
    
    private let apiKey = "bf23645eac54adfe68a946cddcbee547" // 🚨 PASTE YOUR API KEY HERE
    
    private func getCoordinates(for city: String) async throws -> (lat: Double, lon: Double) {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = city
        let search = MKLocalSearch(request: request)
        let response = try await search.start()
        guard let location = response.mapItems.first?.location else { throw URLError(.badURL) }
        return (location.coordinate.latitude, location.coordinate.longitude)
    }
    
    func fetchAllData(myCity: String, herCity: String) async {
        do {
            let myCoords = try await getCoordinates(for: myCity)
            let herCoords = try await getCoordinates(for: herCity)
            
            // Calculate exact physical distance using MapKit coordinates
            let myLoc = CLLocation(latitude: myCoords.lat, longitude: myCoords.lon)
            let herLoc = CLLocation(latitude: herCoords.lat, longitude: herCoords.lon)
            let distanceInMeters = myLoc.distance(from: herLoc)
            
            async let fetchedMyWeather = fetchCurrent(lat: myCoords.lat, lon: myCoords.lon)
            async let fetchedHerWeather = fetchCurrent(lat: herCoords.lat, lon: herCoords.lon)
            async let fetchedMyForecast = fetchForecast(lat: myCoords.lat, lon: myCoords.lon)
            async let fetchedHerForecast = fetchForecast(lat: herCoords.lat, lon: herCoords.lon)
            
            let (myW, herW, myF, herF) = try await (fetchedMyWeather, fetchedHerWeather, fetchedMyForecast, fetchedHerForecast)
            
            DispatchQueue.main.async {
                self.myWeather = myW
                self.herWeather = herW
                self.myForecast = myF
                self.herForecast = herF
                self.distanceString = String(format: "%.0f km", distanceInMeters / 1000)
            }
        } catch {
            print("Error fetching data: \(error)")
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
}
