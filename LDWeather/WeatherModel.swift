import Foundation

// MARK: - Current Weather Model
struct WeatherResponse: Codable {
    let main: MainWeather
    let weather: [WeatherDetail]
    let name: String
    let timezone: Int
}

struct MainWeather: Codable {
    let temp: Double
}

struct WeatherDetail: Codable {
    let description: String
    let icon: String
}

// MARK: - 5-Day Forecast Model (NEW)
struct ForecastResponse: Codable {
    let list: [ForecastItem]
}

struct ForecastItem: Codable, Identifiable {
    var id: Int { dt } // Required so SwiftUI can put this in a List
    let dt: Int
    let main: MainWeather
    let weather: [WeatherDetail]
    let dt_txt: String // Looks like "2026-02-19 15:00:00"
}
