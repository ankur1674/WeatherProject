import Foundation
import SwiftUI
import Combine

// MARK: - Request Model

struct VibeRequest: Codable {
    let isMe: Bool
    let myCity: String
    let herCity: String
    let myName: String
    let herName: String
    let myTemp: Int
    let herTemp: Int
    let myDesc: String
    let herDesc: String
    let myHumidity: Int
    let herHumidity: Int
    let myWind: Int
    let herWind: Int
    let isImperial: Bool
}

// MARK: - Response Model

struct VibeResponse: Codable {
    let reading: String?
    let error: String?
}

// MARK: - AIService

class AIService: ObservableObject {

    static let shared = AIService()

    private let workerURL = "https://worker.ankurdeshpande10.workers.dev/"
    private let appToken  = "oursky-weather-2026"

    // Published properties for SwiftUI binding
    @Published var myVibeMessage:  String? = nil
    @Published var herVibeMessage: String? = nil
    @Published var isLoading: Bool = false
    @Published var skyReading: String = ""
    @Published var lastFetchDate: Date? = nil

    // Cache keys
    private let myVibeCacheKey    = "aiMyVibe"
    private let herVibeCacheKey   = "aiHerVibe"
    private let myCondCacheKey    = "aiMyLastCond"
    private let herCondCacheKey   = "aiHerLastCond"
    private let myTempCacheKey    = "aiMyLastTemp"
    private let herTempCacheKey   = "aiHerLastTemp"
    private let myDateCacheKey    = "aiMyLastDate"
    private let herDateCacheKey   = "aiHerLastDate"

    // How stale a message can be before forcing refresh (3 hours)
    private let maxAgeSeconds: TimeInterval = 3 * 3600

    // Temp change threshold in degrees before forcing refresh
    private let tempDeltaThreshold = 2

    init() {
        let ud = UserDefaults(suiteName: "group.com.ankur.LDWeather")
        myVibeMessage  = ud?.string(forKey: myVibeCacheKey)
        herVibeMessage = ud?.string(forKey: herVibeCacheKey)
    }

    // MARK: - Smart fetch — called after fetchAllData()
    func fetchVibesIfNeeded(
        myCity: String, herCity: String,
        myName: String, herName: String,
        myTemp: Int, herTemp: Int,
        myDesc: String, herDesc: String,
        myHumidity: Int, herHumidity: Int,
        myWind: Int, herWind: Int,
        isImperial: Bool
    ) {
        let ud = UserDefaults(suiteName: "group.com.ankur.LDWeather")

        // Check if refresh needed for each person independently
        let myNeedsRefresh  = needsRefresh(
            isMe: true, newTemp: myTemp, newDesc: myDesc,
            tempKey: myTempCacheKey, condKey: myCondCacheKey, dateKey: myDateCacheKey, ud: ud
        )
        let herNeedsRefresh = needsRefresh(
            isMe: false, newTemp: herTemp, newDesc: herDesc,
            tempKey: herTempCacheKey, condKey: herCondCacheKey, dateKey: herDateCacheKey, ud: ud
        )

        if myNeedsRefresh {
            Task {
                await fetchVibe(
                    isMe: true,
                    myCity: myCity, herCity: herCity,
                    myName: myName, herName: herName,
                    myTemp: myTemp, herTemp: herTemp,
                    myDesc: myDesc, herDesc: herDesc,
                    myHumidity: myHumidity, herHumidity: herHumidity,
                    myWind: myWind, herWind: herWind,
                    isImperial: isImperial
                )
            }
        }

        if herNeedsRefresh {
            Task {
                await fetchVibe(
                    isMe: false,
                    myCity: myCity, herCity: herCity,
                    myName: myName, herName: herName,
                    myTemp: myTemp, herTemp: herTemp,
                    myDesc: myDesc, herDesc: herDesc,
                    myHumidity: myHumidity, herHumidity: herHumidity,
                    myWind: myWind, herWind: herWind,
                    isImperial: isImperial
                )
            }
        }
    }

    // MARK: - Refresh decision logic
    private func needsRefresh(
        isMe: Bool,
        newTemp: Int,
        newDesc: String,
        tempKey: String,
        condKey: String,
        dateKey: String,
        ud: UserDefaults?
    ) -> Bool {
        // No cached message at all → always fetch
        let cachedMessage = ud?.string(forKey: isMe ? myVibeCacheKey : herVibeCacheKey)
        if cachedMessage == nil || cachedMessage?.isEmpty == true { return true }

        // Condition changed (e.g. sunny → rainy) → fetch
        let lastCond = ud?.string(forKey: condKey) ?? ""
        let conditionCategory = weatherCategory(newDesc)
        if conditionCategory != weatherCategory(lastCond) { return true }

        // Temp shifted by more than threshold → fetch
        let lastTemp = ud?.integer(forKey: tempKey) ?? Int.min
        if abs(newTemp - lastTemp) > tempDeltaThreshold { return true }

        // More than 3 hours since last fetch → fetch
        let lastDate = ud?.double(forKey: dateKey) ?? 0
        if lastDate == 0 { return true }
        let age = Date().timeIntervalSince1970 - lastDate
        if age > maxAgeSeconds { return true }

        return false
    }

    // Bucket weather descriptions into broad categories so minor wording
    // changes (e.g. "light rain" vs "moderate rain") don't trigger a refetch
    private func weatherCategory(_ desc: String) -> String {
        let d = desc.lowercased()
        if d.contains("thunder") || d.contains("storm") { return "storm" }
        if d.contains("snow") || d.contains("sleet") || d.contains("blizzard") { return "snow" }
        if d.contains("rain") || d.contains("drizzle") || d.contains("shower") { return "rain" }
        if d.contains("fog") || d.contains("mist") || d.contains("haze") { return "fog" }
        if d.contains("cloud") || d.contains("overcast") { return "cloud" }
        if d.contains("clear") || d.contains("sun") { return "clear" }
        return "other"
    }

    // MARK: - API call
    @MainActor
    private func fetchVibe(
        isMe: Bool,
        myCity: String, herCity: String,
        myName: String, herName: String,
        myTemp: Int, herTemp: Int,
        myDesc: String, herDesc: String,
        myHumidity: Int, herHumidity: Int,
        myWind: Int, herWind: Int,
        isImperial: Bool
    ) async {
        isLoading = true
        
        guard let url = URL(string: workerURL) else {
            isLoading = false
            return
        }

        let req = VibeRequest(
            isMe: isMe,
            myCity: myCity, herCity: herCity,
            myName: myName, herName: herName,
            myTemp: myTemp, herTemp: herTemp,
            myDesc: myDesc, herDesc: herDesc,
            myHumidity: myHumidity, herHumidity: herHumidity,
            myWind: myWind, herWind: herWind,
            isImperial: isImperial
        )

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue(appToken, forHTTPHeaderField: "X-App-Token")
        urlRequest.timeoutInterval = 15

        do {
            urlRequest.httpBody = try JSONEncoder().encode(req)
            let (data, response) = try await URLSession.shared.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                isLoading = false
                return
            }
            let decoded = try JSONDecoder().decode(VibeResponse.self, from: data)
            guard let message = decoded.reading, !message.isEmpty else {
                isLoading = false
                return
            }

            let ud = UserDefaults(suiteName: "group.com.ankur.LDWeather")
            let now = Date().timeIntervalSince1970

            if isMe {
                myVibeMessage = message
                skyReading = message
                lastFetchDate = Date()
                ud?.set(message,                        forKey: myVibeCacheKey)
                ud?.set(myDesc,                         forKey: myCondCacheKey)
                ud?.set(myTemp,                         forKey: myTempCacheKey)
                ud?.set(now,                            forKey: myDateCacheKey)
            } else {
                herVibeMessage = message
                skyReading = message
                lastFetchDate = Date()
                ud?.set(message,                        forKey: herVibeCacheKey)
                ud?.set(herDesc,                        forKey: herCondCacheKey)
                ud?.set(herTemp,                        forKey: herTempCacheKey)
                ud?.set(now,                            forKey: herDateCacheKey)
            }
            
            isLoading = false

        } catch {
            print("AIService vibe error (\(isMe ? "me" : "her")): \(error)")
            isLoading = false
        }
    }
}
