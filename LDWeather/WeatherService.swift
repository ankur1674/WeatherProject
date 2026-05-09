import Foundation
import SwiftUI
import MapKit
import Combine
import ActivityKit
import WeatherKit
@preconcurrency import UserNotifications
import CoreLocation
import BackgroundTasks
import WidgetKit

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
    let precip_mm: Double?

    init(dt: TimeInterval, sunrise: TimeInterval?, sunset: TimeInterval?,
         temp: DailyTemp, pop: Double?, wind_speed: Double, uvi: Double,
         humidity: Int, moon_phase: Double?, moonrise: TimeInterval?,
         moonset: TimeInterval?, weather: [WeatherDescription],
         precip_mm: Double? = nil) {
        self.dt = dt; self.sunrise = sunrise; self.sunset = sunset
        self.temp = temp; self.pop = pop; self.wind_speed = wind_speed
        self.uvi = uvi; self.humidity = humidity; self.moon_phase = moon_phase
        self.moonrise = moonrise; self.moonset = moonset; self.weather = weather
        self.precip_mm = precip_mm
    }

    enum CodingKeys: String, CodingKey {
        case dt, sunrise, sunset, temp, pop, wind_speed, uvi, humidity
        case moon_phase, moonrise, moonset, weather, precip_mm
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dt         = try c.decode(TimeInterval.self,          forKey: .dt)
        sunrise    = try c.decodeIfPresent(TimeInterval.self, forKey: .sunrise)
        sunset     = try c.decodeIfPresent(TimeInterval.self, forKey: .sunset)
        temp       = try c.decode(DailyTemp.self,             forKey: .temp)
        pop        = try c.decodeIfPresent(Double.self,       forKey: .pop)
        wind_speed = try c.decode(Double.self,                forKey: .wind_speed)
        uvi        = try c.decode(Double.self,                forKey: .uvi)
        humidity   = try c.decode(Int.self,                   forKey: .humidity)
        moon_phase = try c.decodeIfPresent(Double.self,       forKey: .moon_phase)
        moonrise   = try c.decodeIfPresent(TimeInterval.self, forKey: .moonrise)
        moonset    = try c.decodeIfPresent(TimeInterval.self, forKey: .moonset)
        weather    = try c.decode([WeatherDescription].self,  forKey: .weather)
        precip_mm  = try c.decodeIfPresent(Double.self,       forKey: .precip_mm)
    }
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

    // Minute-by-minute precipitation — WeatherKit only, nil for other sources
    @Published var myMinuteForecast:  [MinuteWeather]? = nil
    @Published var herMinuteForecast: [MinuteWeather]? = nil

    // Human-readable city names — kept in sync with geocoding, used in notifications
    @Published var myCity:  String = UserDefaults.standard.string(forKey: "lastMyCity")  ?? ""
    @Published var herCity: String = UserDefaults.standard.string(forKey: "lastHerCity") ?? ""
    
    @Published var recentSearches: [String] = UserDefaults.standard.stringArray(forKey: "recentSearches") ?? [] {
        didSet { UserDefaults.standard.set(recentSearches, forKey: "recentSearches") }
    }
    @Published var favoriteLocations: [String] = UserDefaults.standard.stringArray(forKey: "favoriteLocations") ?? [] {
        didSet { UserDefaults.standard.set(favoriteLocations, forKey: "favoriteLocations") }
    }
    
    // MARK: - GPS Engine
    let locationManager = LocationManager()
    private var locationCancellable: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()
    @Published var locationDenied: Bool = false
    @Published var isLocating: Bool = false
    var manualGPSTap: Bool = false   // set true on manual tap so removeDuplicates lets it through
    @Published var lastGPSUpdate: Date = .distantPast
    @Published var weatherSourceNote: String? = nil   // shows fallback info to user
    @Published var isFetching:        Bool    = false
    @Published var fetchError:        String? = nil
    @Published var myWeatherSource: String = UserDefaults.standard.string(forKey: "myWeatherSource") ?? UserDefaults.standard.string(forKey: "weatherSource") ?? "open_meteo"
    @Published var herWeatherSource: String = UserDefaults.standard.string(forKey: "herWeatherSource") ?? UserDefaults.standard.string(forKey: "weatherSource") ?? "open_meteo"
    @Published var pendingSourcePicker: (isMe: Bool, cityName: String, lat: Double, lon: Double)? = nil

    init() {
        // Restore saved coords — fall back to hardcoded defaults so fresh installs
        // always have something to fetch and never get stuck on the skeleton
        if UserDefaults.standard.object(forKey: "lastMyLat") != nil {
            myLat = UserDefaults.standard.double(forKey: "lastMyLat")
            myLon = UserDefaults.standard.double(forKey: "lastMyLon")
        }
        if UserDefaults.standard.object(forKey: "lastHerLat") != nil {
            herLat = UserDefaults.standard.double(forKey: "lastHerLat")
            herLon = UserDefaults.standard.double(forKey: "lastHerLon")
        }

        // Reset isLocating spinner if GPS fails (location publishes nil)
        locationManager.$location
            .filter { $0 == nil }
            .sink { [weak self] _ in
                self?.isLocating = false
                self?.manualGPSTap = false
            }
            .store(in: &cancellables)

        // Subscribe to GPS updates → reverse geocode → update myLat/myLon → fetch weather
        locationCancellable = locationManager.$location
            .compactMap { $0 }
            .removeDuplicates { [weak self] prev, curr in
                // Skip duplicates UNLESS it was a manual tap — that should always go through
                guard let self else { return false }
                if self.manualGPSTap {
                    self.manualGPSTap = false   // consume the flag
                    return false                 // always allow manual tap through
                }
                // Passive update: suppress if within 200m (prevents double-fetch on launch)
                return prev.distance(from: curr) < 200
            }
            .sink { [weak self] newLocation in
                guard let self else { return }
                let coord = newLocation.coordinate
                self.myLat = coord.latitude
                self.myLon = coord.longitude
                self.lastGPSUpdate = Date()

                // Persist raw coords so next cold-launch has them
                UserDefaults.standard.set(coord.latitude,  forKey: "lastMyLat")
                UserDefaults.standard.set(coord.longitude, forKey: "lastMyLon")

                // Reverse geocode → city name
                CLGeocoder().reverseGeocodeLocation(newLocation) { placemarks, _ in
                    guard let p = placemarks?.first else { return }
                    let streetNumber  = p.subThoroughfare ?? ""
                    let streetName    = p.thoroughfare ?? ""
                    let neighbourhood = p.subLocality ?? ""
                    let city          = p.locality ?? ""

                    let label: String
                    if !streetNumber.isEmpty && !streetName.isEmpty {
                        label = "\(streetNumber) \(streetName)"
                    } else if !streetName.isEmpty {
                        label = streetName
                    } else if !neighbourhood.isEmpty {
                        label = neighbourhood
                    } else {
                        label = city
                    }

                    guard !label.isEmpty else { return }
                    DispatchQueue.main.async {
                        self.myCity = label
                        UserDefaults.standard.set(label, forKey: "lastMyCity")
                    }
                }

                // Kick off weather fetch — isLocating resets when fetch completes
                Task { @MainActor in
                    await self.fetchAllData()
                    self.isLocating = false   // reset AFTER fetch, not before
                }
            }

        // ⚠️ Do NOT call locationManager.requestLocation() here!
        // requestWhenInUseAuthorization() gets silently ignored if called before
        // the app's first window is visible. Call requestLocationPermission()
        // from .onAppear or .task in the UI instead.

        // Mirror authorization status → locationDenied
        locationManager.$authorizationStatus
            .map { $0 == .denied || $0 == .restricted }
            .assign(to: &$locationDenied)

        // Register background refresh so Live Activity + widgets update without app open
        registerBackgroundRefresh()
        scheduleBackgroundRefresh()
    }

    /// Convenience wrapper so UI code doesn't need to reach into locationManager
    func requestLocationPermission() {
        isLocating = true
        manualGPSTap = true
        locationManager.requestLocation()
    }

    /// Alias used by LocatingCard / CityActionSheet
    func detectMyLocation() {
        isLocating = true
        locationManager.requestLocation()
    }
    
    // ⚠️ IMPORTANT: Paste your actual OpenWeather API key here
    private let apiKey = "bf23645eac54adfe68a946cddcbee547"
    
    private var myLat = 0.0   // set by GPS or updateCity — no hardcoded default
    private var myLon = 0.0
    private var herLat = 0.0  // set by updateCity — no hardcoded default
    private var herLon = 0.0

    static func isOutsideHRRR(lat: Double, lon: Double) -> Bool {
        !(lat >= 15 && lat <= 60 && lon >= -170 && lon <= -50)
    }

    func fetchAllData() async {
        do {
            async let myData = fetchOneCall(lat: myLat, lon: myLon)
            async let herData = fetchOneCall(lat: herLat, lon: herLon)
            
            async let myAQIData = fetchAQI(lat: myLat, lon: myLon)
            async let herAQIData = fetchAQI(lat: herLat, lon: herLon)
            
            let (myNewWeather, herNewWeather, myNewAQI, herNewAQI) = try await (myData, herData, myAQIData, herAQIData)
            
            DispatchQueue.main.async {
                self.myWeather = myNewWeather
                self.herWeather = herNewWeather
                self.myAQIForecast = myNewAQI.list
                self.herAQIForecast = herNewAQI.list
                self.updateLiveActivity()
                self.scheduleMorningReports()
                
                if let sharedDefaults = UserDefaults(suiteName: "group.com.ankur.LDWeather") {
                    sharedDefaults.set(self.myCity,  forKey: "myCity")
                    sharedDefaults.set(self.herCity, forKey: "herCity")
                    
                    sharedDefaults.set(Int(myNewWeather.current.temp),       forKey: "myTemp")
                    sharedDefaults.set(Int(herNewWeather.current.temp),      forKey: "herTemp")
                    sharedDefaults.set(Int(myNewWeather.current.feels_like), forKey: "myFeelsLike")
                    sharedDefaults.set(Int(herNewWeather.current.feels_like),forKey: "herFeelsLike")
                    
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
            }
            
        } catch { print("API 3.0 Fetch Failed: \(error.localizedDescription)") }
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
        return try lenientDecode(OneCallResponse.self, from: data)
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
        return try lenientDecode(AQIResponse.self, from: data)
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

            // Compute connection badge
            let myIconStr  = getWeatherIcon(for: myW.current.weather.first?.icon ?? "01d")
            let herIconStr = getWeatherIcon(for: herW.current.weather.first?.icon ?? "01d")
            let diff = abs(myW.current.temp - herW.current.temp)
            let sameIcon = myIconStr == herIconStr
            let stormy = { (i: String) in i.contains("rain") || i.contains("snow") || i.contains("bolt") }

            let (badge, badgeIcon): (String, String) = {
                if sameIcon && diff <= 1  { return ("Perfect Match", "sparkles") }
                if diff <= 2              { return ("Thermal Twins", "thermometer.sun.fill") }
                if stormy(myIconStr) && stormy(herIconStr) { return ("Same Storm", "cloud.bolt.rain.fill") }
                if sameIcon               { return ("Sharing the Sky", "heart.fill") }
                return ("Under One Sky", "moon.stars.fill")
            }()

            let contentState = SharedWeatherAttributes.ContentState(
                myTemp:          Int(myW.current.temp),
                herTemp:         Int(herW.current.temp),
                myFeelsLike:     Int(myW.current.feels_like),
                herFeelsLike:    Int(herW.current.feels_like),
                myIcon:          myIconStr,
                herIcon:         herIconStr,
                myIconCode:      myW.current.weather.first?.icon  ?? "01d",
                herIconCode:     herW.current.weather.first?.icon ?? "01d",
                myPop:           Int((myW.hourly.first?.pop  ?? 0) * 100),
                herPop:          Int((herW.hourly.first?.pop ?? 0) * 100),
                distanceKm:      dist,
                connectionBadge: badge,
                badgeIcon:       badgeIcon,
                myAccentHex:     UserDefaults.standard.string(forKey: "myAccentColorHex")  ?? "73C7FF",
                herAccentHex:    UserDefaults.standard.string(forKey: "partnerAccentHex") ?? "FF99BF",
                myName:          UserDefaults.standard.string(forKey: "myName")           ?? "Me",
                herName:         UserDefaults.standard.string(forKey: "partnerName")      ?? "Them"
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
    // MARK: - Same Weather Alert
    // Fires a local notification when both cities share the same weather condition.
    // Cooldown: will not fire again for 4 hours after the last alert, and only
    // if the matched condition is different from the last one we alerted on.
    func checkSameWeatherAlert(my: OneCallResponse, her: OneCallResponse) {
        guard UserDefaults.standard.object(forKey: "sameWeatherEnabled") as? Bool ?? true else { return }
        let myIcon  = my.current.weather.first?.icon  ?? ""
        let herIcon = her.current.weather.first?.icon ?? ""

        // Normalise to condition category (strip day/night suffix)
        func category(_ icon: String) -> String {
            if icon.contains("11") { return "storm" }
            if icon.contains("09") || icon.contains("10") { return "rain" }
            if icon.contains("13") { return "snow" }
            if icon.contains("50") { return "fog" }
            if icon.contains("01") { return "clear" }
            if icon.contains("02") || icon.contains("03") || icon.contains("04") { return "clouds" }
            return "other"
        }

        let myCat  = category(myIcon)
        let herCat = category(herIcon)

        // Only alert if both cities share the same condition
        guard myCat == herCat else { return }

        let defaults = UserDefaults.standard
        let lastAlertTime      = defaults.double(forKey: "sameWeatherLastAlertTime")
        let lastAlertCondition = defaults.string(forKey: "sameWeatherLastCondition") ?? ""
        let now                = Date().timeIntervalSince1970
        let cooldown: Double   = 4 * 3600  // 4 hours

        // Don't re-fire if same condition within cooldown window
        if myCat == lastAlertCondition && now - lastAlertTime < cooldown { return }

        // Build the message
        let myDesc  = my.current.weather.first?.description.capitalized  ?? "Same weather"
        let myTemp  = Int(my.current.temp)
        let herTemp = Int(her.current.temp)
        let tempDiff = abs(myTemp - herTemp)

        let (title, body): (String, String) = {
            switch myCat {
            case "storm":
                return ("⚡️ Same Storm", "You and \(herCity) are both in a thunderstorm right now. Stay safe out there.")
            case "rain":
                return ("🌧 Both in the Rain", "It's raining in \(myCity) and \(herCity). \(tempDiff <= 3 ? "Almost the same temperature too." : "Different temperatures though.")")
            case "snow":
                return ("❄️ Shared Snow Day", "Snow is falling in both \(myCity) and \(herCity). Wish you were together.")
            case "fog":
                return ("🌫 Foggy for Both", "Both cities are under fog right now.")
            case "clear":
                return ("☀️ Same Clear Sky", "Both \(myCity) and \(herCity) are looking at the same clear sky right now.")
            case "clouds":
                return ("☁️ Same Cloudy Sky", "Overcast in both cities. At least you're under the same clouds.")
            default:
                return ("🌤 Matching Skies", "\(myDesc) in both \(myCity) and \(herCity) right now.")
            }
        }()

        // Schedule the notification immediately (0.1s delay)
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body  = body
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
            let request = UNNotificationRequest(
                identifier: "SameWeather_\(Int(now))",
                content: content,
                trigger: trigger
            )
            center.add(request)

            // Save state so we don't re-fire until condition changes or cooldown expires
            DispatchQueue.main.async {
                defaults.set(now,   forKey: "sameWeatherLastAlertTime")
                defaults.set(myCat, forKey: "sameWeatherLastCondition")
            }
        }
    }

    func scheduleMorningReports() {
        // Respect notification enabled setting
        let notifsEnabled = UserDefaults.standard.object(forKey: "morningReportEnabled") as? Bool ?? true
        guard notifsEnabled else {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:
                (0..<5).map { "MorningReport_\($0)" })
            return
        }
        let lastScheduled = UserDefaults.standard.double(forKey: "notificationsLastScheduled")
        let dayAgo = Date().timeIntervalSince1970 - 86400
        guard lastScheduled < dayAgo else { return }

        // Capture NOW — baked into notification text at schedule time, not when they fire
        let capturedMyCity  = self.myCity.isEmpty  ? "Your city"  : self.myCity
        let capturedHerCity = self.herCity.isEmpty ? "Their city" : self.herCity
        let capturedMyName  = UserDefaults.standard.string(forKey: "myName")      ?? "You"
        let capturedHerName = UserDefaults.standard.string(forKey: "partnerName") ?? "Them"

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "notificationsLastScheduled")
            center.removeAllPendingNotificationRequests()
            guard let myDaily = self.myWeather?.daily, let herDaily = self.herWeather?.daily else { return }

            let daysToSchedule = min(5, min(myDaily.count, herDaily.count))

            for i in 0..<daysToSchedule {
                let myDay  = myDaily[i]
                let herDay = herDaily[i]

                let myDesc  = myDay.weather.first?.description.capitalized  ?? "Clear"
                let herDesc = herDay.weather.first?.description.capitalized ?? "Clear"

                let content = UNMutableNotificationContent()
                content.title = "Good Morning ⛅️ — OurSky"
                content.body  = "\(capturedMyName) in \(capturedMyCity): \(myDesc), H:\(Int(myDay.temp.max))° L:\(Int(myDay.temp.min))°  ·  \(capturedHerName) in \(capturedHerCity): \(herDesc), H:\(Int(herDay.temp.max))° L:\(Int(herDay.temp.min))°"
                content.sound = .default

                let forecastDate = Date(timeIntervalSince1970: myDay.dt)
                var dateComponents = Calendar.current.dateComponents([.year, .month, .day], from: forecastDate)
                let notifHour = UserDefaults.standard.integer(forKey: "morningReportHour")
                dateComponents.hour   = notifHour > 0 ? notifHour : 8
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

        /// Called when coords come from Nominatim — skips MKLocalSearch entirely
        func updateCityDirect(cityName: String, lat: Double, lon: Double, isMe: Bool, suppressPicker: Bool = false) async {
            if isMe {
                self.myLat = lat; self.myLon = lon
                self.myCity = cityName
                UserDefaults.standard.set(cityName, forKey: "lastMyCity")
                UserDefaults.standard.set(lat, forKey: "lastMyLat")
                UserDefaults.standard.set(lon, forKey: "lastMyLon")
            } else {
                self.herLat = lat; self.herLon = lon
                self.herCity = cityName
                UserDefaults.standard.set(cityName, forKey: "lastHerCity")
                UserDefaults.standard.set(lat, forKey: "lastHerLat")
                UserDefaults.standard.set(lon, forKey: "lastHerLon")
            }

            let currentSource = isMe ? myWeatherSource : herWeatherSource
            if !suppressPicker && currentSource == "open_meteo" && WeatherService.isOutsideHRRR(lat: lat, lon: lon) {
                pendingSourcePicker = (isMe: isMe, cityName: cityName, lat: lat, lon: lon)
                return
            }
            await fetchAllData()
        }

        func updateCity(cityName: String, isMe: Bool, suppressPicker: Bool = false) async {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = cityName
            // Global region — prevents device location from biasing results toward nearby cities
            request.region = MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                span:   MKCoordinateSpan(latitudeDelta: 180, longitudeDelta: 360)
            )
            let search = MKLocalSearch(request: request)

            do {
                let response = try await search.start()
                guard let mapItem = response.mapItems.first else { return }
                let coordinate = mapItem.location.coordinate
                let lat = coordinate.latitude
                let lon = coordinate.longitude

                if isMe {
                    self.myLat = lat; self.myLon = lon
                    UserDefaults.standard.set(lat, forKey: "lastMyLat")
                    UserDefaults.standard.set(lon, forKey: "lastMyLon")
                } else {
                    self.herLat = coordinate.latitude
                    self.herLon = coordinate.longitude
                }

                // Persist the clean display name (use locality if available, else the query)
                let displayName = mapItem.placemark.locality ?? cityName
                DispatchQueue.main.async {
                    if isMe {
                        self.myCity = displayName
                        UserDefaults.standard.set(displayName, forKey: "lastMyCity")
                    } else {
                        self.herCity = displayName
                        UserDefaults.standard.set(displayName, forKey: "lastHerCity")
                    }
                }

                await fetchAllData()

            } catch {
                print("Failed to find coordinates for \(cityName): \(error.localizedDescription)")
            }
        }

        /// Called by ContentView after the user picks a source from the sheet
        func confirmSourceAndFetch(isMe: Bool, source: String) async {
            if isMe {
                myWeatherSource = source
                UserDefaults.standard.set(source, forKey: "myWeatherSource")
            } else {
                herWeatherSource = source
                UserDefaults.standard.set(source, forKey: "herWeatherSource")
            }
            await fetchAllData()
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

    // MARK: - Background App Refresh
    // Info.plist: add BGTaskSchedulerPermittedIdentifiers → Array → com.ankur.LDWeather.refresh

    static let bgTaskIdentifier = "com.ankur.LDWeather.refresh"

    private static var bgTaskRegistered = false

    func registerBackgroundRefresh() {
        guard !WeatherService.bgTaskRegistered else { return }
        WeatherService.bgTaskRegistered = true
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: WeatherService.bgTaskIdentifier,
            using: nil
        ) { [weak self] task in
            self?.handleBackgroundRefresh(task: task as! BGAppRefreshTask)
        }
    }

    func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: WeatherService.bgTaskIdentifier)
        // Read refresh interval from Settings (in minutes), default 30
        let minutes = UserDefaults.standard.integer(forKey: "refreshIntervalMinutes")
        let interval = minutes > 0 ? TimeInterval(minutes * 60) : 30 * 60
        request.earliestBeginDate = Date(timeIntervalSinceNow: interval)
        try? BGTaskScheduler.shared.submit(request)
    }

    private func handleBackgroundRefresh(task: BGAppRefreshTask) {
        scheduleBackgroundRefresh()
        let fetchTask = Task { [weak self] in
            await self?.fetchAllData()
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = {
            fetchTask.cancel()
            task.setTaskCompleted(success: false)
        }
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

// MARK: - CORE LOCATION MANAGER
class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    let manager = CLLocationManager()
    
    @Published var location: CLLocation?
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer // Saves battery
        self.authorizationStatus = manager.authorizationStatus
    }
    
    func requestLocation() {
        if manager.authorizationStatus == .notDetermined {
            // Only request authorization — locationManagerDidChangeAuthorization
            // will call requestLocation() once permission is granted.
            manager.requestWhenInUseAuthorization()
            return
        }
        manager.requestLocation()
    }
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        DispatchQueue.main.async {
            self.authorizationStatus = manager.authorizationStatus
            if manager.authorizationStatus == .authorizedWhenInUse ||
               manager.authorizationStatus == .authorizedAlways {
                manager.requestLocation()
            }
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        DispatchQueue.main.async { self.location = loc }
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("CoreLocation failed: \(error.localizedDescription)")
        DispatchQueue.main.async { self.location = nil }
    }
}
