import Foundation
import SwiftUI
import MapKit // NEW: Replaced CoreLocation with MapKit!
import Combine

class WeatherService: ObservableObject {
    @Published var myWeather: WeatherResponse?
    @Published var herWeather: WeatherResponse?
    
    @Published var myForecast: [ForecastItem] = []
    @Published var herForecast: [ForecastItem] = []
    
    private let apiKey = "bf23645eac54adfe68a946cddcbee547" // 🚨 KEEP YOUR API KEY HERE
    
    // MARK: - UPDATED: iOS 26 MapKit Geocoder
        private func getCoordinates(for city: String) async throws -> (lat: Double, lon: Double) {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = city
            
            let search = MKLocalSearch(request: request)
            let response = try await search.start()
            
            // iOS 26 Update: We now bypass 'placemark' and ask for the 'location' directly
            guard let location = response.mapItems.first?.location else {
                throw URLError(.badURL)
            }
            
            return (location.coordinate.latitude, location.coordinate.longitude)
        }
    
    // MARK: - Network Call
    func fetchAllData(myCity: String, herCity: String) async {
        do {
            let myCoords = try await getCoordinates(for: myCity)
            let herCoords = try await getCoordinates(for: herCity)
            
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
        return response.list.filter { $0.dt_txt.contains("15:00:00") }
    }
}
