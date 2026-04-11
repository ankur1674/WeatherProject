//
//  LDWeatherApp.swift
//  LDWeather
//
//  Created by Ankur Deshpande on 2026-02-19.
//

import SwiftUI

@main
struct LDWeatherApp: App {
    @StateObject private var weatherService = WeatherService()
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(weatherService)
        }
    }
}
