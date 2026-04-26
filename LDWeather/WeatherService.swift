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

// ⬅️ REPLACED: This custom decoder will catch bad API decimals and stop the app from crashing
struct AQIMain: Codable {
    let aqi: Int
    
    enum CodingKeys: String, CodingKey {
        case aqi
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // 1. Decode as a Double first to catch unrounded server bugs (like 1.333)
        let rawDouble = try container.decodeIfPresent(Double.self, forKey: .aqi) ?? 1.0
        // 2. Safely round it back to the Integer your app expects
        self.aqi = Int(rawDouble.rounded())
    }
}

// MARK: - OPEN-METEO MODELS + MAPPER
private struct OpenMeteoResponse: Decodable {
    let latitude:           Double
    let longitude:          Double
    let timezone:           String
    let utc_offset_seconds: Int
    let current:            OMCurrent
    let hourly:             OMHourly
    let daily:              OMDaily?   // optional — HRRR call doesn't request daily

    // Map WMO weather code + is_day flag → OpenWeather icon string
    static func wmoIcon(_ code: Int, isDay: Bool) -> String {
        let d = isDay ? "d" : "n"
        switch code {
        case 0, 1:        return "01\(d)"
        case 2:           return "02\(d)"
        case 3:           return "03\(d)"
        case 45, 48:      return "50\(d)"
        case 51, 53, 55:  return "09\(d)"
        case 56, 57:      return "09\(d)"
        case 61, 63, 65:  return "10\(d)"
        case 66, 67:      return "13\(d)"
        case 71, 73, 75, 77: return "13\(d)"
        case 80, 81, 82:  return "09\(d)"
        case 85, 86:      return "13\(d)"
        case 95:          return "11\(d)"
        case 96, 99:      return "11\(d)"
        default:          return "03\(d)"
        }
    }

    static func wmoDescription(_ code: Int) -> String {
        switch code {
        case 0:        return "clear sky"
        case 1:        return "mainly clear"
        case 2:        return "partly cloudy"
        case 3:        return "overcast"
        case 45, 48:   return "fog"
        case 51, 53:   return "light drizzle"
        case 55:       return "drizzle"
        case 61, 63:   return "rain"
        case 65:       return "heavy rain"
        case 71, 73:   return "snow"
        case 75:       return "heavy snow"
        case 77:       return "snow grains"
        case 80, 81:   return "rain showers"
        case 82:       return "heavy showers"
        case 85, 86:   return "snow showers"
        case 95:       return "thunderstorm"
        case 96, 99:   return "thunderstorm with hail"
        default:       return "unknown"
        }
    }

    // ISO8601 date string → Unix TimeInterval
    // Parse Open-Meteo local-time strings (no timezone suffix) using the response's utc_offset_seconds
    static func iso(_ s: String, utcOffset: Int = 0) -> TimeInterval {
        let f = DateFormatter()
        f.timeZone = TimeZone(secondsFromGMT: 0)
        // Try datetime format first e.g. "2026-03-13T18:00"
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        if let d = f.date(from: s) {
            // String is local time — subtract offset to get UTC
            return d.timeIntervalSince1970 - Double(utcOffset)
        }
        // Date-only e.g. "2026-03-13"
        f.dateFormat = "yyyy-MM-dd"
        return (f.date(from: s)?.timeIntervalSince1970 ?? 0) - Double(utcOffset)
    }

    func toOneCallResponse(dailyOverride: OMDaily? = nil) -> OneCallResponse {
        let isDay  = (current.is_day ?? 1) == 1
        let offset = utc_offset_seconds
        // Sunrise/sunset: prefer dailyOverride (GFS) since HRRR call has no daily
        let srSrc  = dailyOverride ?? daily
        let currentWeather = CurrentWeather(
            dt:         Date().timeIntervalSince1970,
            sunrise:    srSrc?.sunrise.first.map { Self.iso($0, utcOffset: offset) } ?? nil,
            sunset:     srSrc?.sunset.first.map  { Self.iso($0, utcOffset: offset) } ?? nil,
            temp:       current.temperature_2m,
            feels_like: current.apparent_temperature,
            wind_speed: current.wind_speed_10m,
            weather:    [WeatherDescription(
                description: Self.wmoDescription(current.weather_code),
                icon:        Self.wmoIcon(current.weather_code, isDay: isDay)
            )]
        )

        // Build hourly from HRRR (capped at 48hrs)
        // Filter to only future hours from now
        let now = Date().timeIntervalSince1970
        let allHourly: [HourlyWeather] = hourly.time.indices.compactMap { i in
            let ts = Self.iso(hourly.time[i], utcOffset: offset)
            guard ts >= now - 3600 else { return nil } // skip past hours
            // Skip null slots (HRRR only covers ~48hrs, rest are null in 7-day request)
            guard let temp     = hourly.temperature_2m[i],
                  let feels    = hourly.apparent_temperature[i],
                  let windSpd  = hourly.wind_speed_10m[i],
                  let code     = hourly.weather_code[i] else { return nil }
            let hr = Calendar.current.component(.hour, from: Date(timeIntervalSince1970: ts))
            let dayHour = hr >= 6 && hr < 21
            return HourlyWeather(
                dt:         ts,
                temp:       temp,
                feels_like: feels,
                pop:        hourly.precipitation_probability[i].map { Double($0) / 100.0 },
                wind_speed: windSpd,
                wind_deg:   hourly.wind_direction_10m[i].map { Double($0) },
                weather:    [WeatherDescription(
                    description: Self.wmoDescription(code),
                    icon:        Self.wmoIcon(code, isDay: dayHour)
                )]
            )
        }
        let hourlyWeather = Array(allHourly.prefix(168))

        // Build daily — use GFS override if provided, else fall back to self.daily
        guard let src = dailyOverride ?? daily else {
            // No daily data at all — return with empty daily
            return OneCallResponse(lat: latitude, lon: longitude, timezone: timezone,
                                   timezone_offset: utc_offset_seconds, current: currentWeather,
                                   hourly: hourlyWeather, daily: [], alerts: nil)
        }
        let dayCount = min(src.time.count, 7)
        let dailyWeather: [DailyWeather] = (0..<dayCount).map { i in
            let code = src.weather_code[i]
            return DailyWeather(
                dt:         Self.iso(src.time[i],    utcOffset: offset),
                sunrise:    Self.iso(src.sunrise[i], utcOffset: offset),
                sunset:     Self.iso(src.sunset[i],  utcOffset: offset),
                temp:       DailyTemp(
                    min: src.temperature_2m_min[i],
                    max: src.temperature_2m_max[i],
                    day: src.temperature_2m_mean[i]
                ),
                pop:        Double(src.precipitation_probability_max[i]) / 100.0,
                wind_speed: src.wind_speed_10m_max[i],
                uvi:        src.uv_index_max[i],
                humidity:   src.relative_humidity_2m_mean[i],
                moon_phase: nil,   // filled in by mergeOWMData
                moonrise:   nil,
                moonset:    nil,
                weather:    [WeatherDescription(
                    description: Self.wmoDescription(code),
                    icon:        Self.wmoIcon(code, isDay: true)
                )],
                precip_mm:  i < src.precipitation_sum.count ? src.precipitation_sum[i] : nil
            )
        }

        return OneCallResponse(
            lat:             latitude,
            lon:             longitude,
            timezone:        timezone,
            timezone_offset: utc_offset_seconds,
            current:         currentWeather,
            hourly:          hourlyWeather,
            daily:           dailyWeather,
            alerts:          nil
        )
    }
}

// Lightweight response for GFS daily-only call (no current/hourly fields)
private struct OpenMeteoDailyResponse: Decodable {
    let daily: OMDaily
}

private struct OMCurrent: Decodable {
    let temperature_2m:      Double
    let apparent_temperature: Double
    let relative_humidity_2m: Int
    let wind_speed_10m:      Double
    let wind_direction_10m:  Int
    let weather_code:        Int
    let is_day:              Int?
}

private struct OMHourly: Decodable {
    let time:                     [String]
    let temperature_2m:           [Double?]
    let apparent_temperature:     [Double?]
    let precipitation_probability:[Int?]
    let wind_speed_10m:           [Double?]
    let wind_direction_10m:       [Int?]
    let weather_code:             [Int?]
}

private struct OMDaily: Decodable {
    let time:                          [String]
    let weather_code:                  [Int]
    let temperature_2m_max:            [Double]
    let temperature_2m_min:            [Double]
    let temperature_2m_mean:           [Double]
    let precipitation_probability_max: [Int]
    let wind_speed_10m_max:            [Double]
    let uv_index_max:                  [Double]
    let relative_humidity_2m_mean:     [Int]
    let sunrise:                       [String]
    let sunset:                        [String]
    let precipitation_sum:             [Double]
}

// MARK: - Lenient JSON decoder
// iOS ARM Foundation JSON tokenizer rejects decimals like 1.333 as
// "not representable in Swift". These come from OWM fields (rain, snow,
// wind_gust, dew_point etc.) not present in our Codable structs.
// Fix: ALWAYS strip those keys before any JSON parsing occurs.
private func lenientDecode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
    guard let raw = String(data: data, encoding: .utf8) else {
        return try JSONDecoder().decode(type, from: data)
    }
    let sanitised = stripOWMExtras(raw)
    let cleanData = sanitised.data(using: .utf8) ?? data
    return try JSONDecoder().decode(type, from: cleanData)
}

private func stripOWMExtras(_ json: String) -> String {
    var s = json
    // Strip OWM-specific fields not in our Codable structs.
    // These can contain decimal values like 1.333 that iOS ARM rejects.
    let numPat = #"-?\d+(?:\.\d+)?"#
    s = s.replacingOccurrences(of: #""wind_gust"\s*:\s*"# + numPat, with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: #""dew_point"\s*:\s*"# + numPat, with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: #""pressure"\s*:\s*"# + numPat, with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: #""visibility"\s*:\s*"# + numPat, with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: #""clouds"\s*:\s*"# + numPat, with: "", options: .regularExpression)
    // rain/snow can be nested {"1h": 1.333} or a plain number
    s = s.replacingOccurrences(of: #""rain"\s*:\s*\{[^}]*\}"#, with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: #""rain"\s*:\s*"# + numPat, with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: #""snow"\s*:\s*\{[^}]*\}"#, with: "", options: .regularExpression)
    s = s.replacingOccurrences(of: #""snow"\s*:\s*"# + numPat, with: "", options: .regularExpression)
    // Fix JSON punctuation left behind by removals
    s = s.replacingOccurrences(of: #",(\s*,)+"#, with: ",", options: .regularExpression)
    s = s.replacingOccurrences(of: #",(\s*[}\]])"#, with: "$1", options: .regularExpression)
    s = s.replacingOccurrences(of: #"([{\[])(\s*),"#, with: "$1$2", options: .regularExpression)
    return s
}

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
        let lat1 = myLat, lon1 = myLon
        let lat2 = herLat, lon2 = herLon

        print("🌤 fetchAllData — myLat:\(lat1) myLon:\(lon1) herLat:\(lat2) herLon:\(lon2) myCity:\(myCity) herCity:\(herCity) src:\(myWeatherSource)")
        isFetching = true
        fetchError = nil

        // Don't fetch if coords haven't been set yet (both must be 0 to skip)
        guard !(lat1 == 0 && lon1 == 0) else {
            print("🌤 ABORTED — coords are 0,0")
            return
        }
        // Only fetch partner weather if their city has been set
        let herReady = !(lat2 == 0 && lon2 == 0)

        do {
            let owmKey  = "bf23645eac54adfe68a946cddcbee547"
            let srcMe   = myWeatherSource
            let srcHer  = herWeatherSource

            func fetchOne(lat: Double, lon: Double, source: String) async throws -> OneCallResponse {
                switch source {
                case "weather_kit":
                    let base = try await WeatherService.staticFetchWeatherKit(lat: lat, lon: lon)
                    let owm  = try await WeatherService.staticFetchOneCall(lat: lat, lon: lon, key: owmKey)
                    return await WeatherService.mergeOWMData(base: base, owm: owm)
                case "open_meteo":
                    let skip = WeatherService.isOutsideHRRR(lat: lat, lon: lon)
                    let base = try await WeatherService.staticFetchOpenMeteo(lat: lat, lon: lon, skipHRRR: skip)
                    let owm  = try await WeatherService.staticFetchOneCall(lat: lat, lon: lon, key: owmKey)
                    return await WeatherService.mergeOWMData(base: base, owm: owm)
                default: // open_weather
                    return try await WeatherService.staticFetchOneCall(lat: lat, lon: lon, key: owmKey)
                }
            }

            let (myNewWeather, herNewWeather, myNewAQI, herNewAQI) = try await Task.detached(priority: .userInitiated) {
                async let weatherA = fetchOne(lat: lat1, lon: lon1, source: srcMe)
                async let weatherB = herReady ? fetchOne(lat: lat2, lon: lon2, source: srcHer) : fetchOne(lat: lat1, lon: lon1, source: srcMe)
                async let aqiA     = WeatherService.staticFetchAQI(lat: lat1, lon: lon1, key: owmKey)
                async let aqiB     = herReady ? WeatherService.staticFetchAQI(lat: lat2, lon: lon2, key: owmKey) : WeatherService.staticFetchAQI(lat: lat1, lon: lon1, key: owmKey)
                return try await (weatherA, weatherB, aqiA, aqiB)
            }.value

            myWeather = myNewWeather
            // Only publish partner weather if they have a city set
            if herReady { herWeather = herNewWeather }

            // For WeatherKit source, patch timezone_offset using CLGeocoder on MainActor.
            // CLGeocoder must NOT be called inside Task.detached — it requires main thread
            // for its internal Launch Services lookup (otherwise: "process may not map database").
            var patchedMyWeather  = myNewWeather
            var patchedHerWeather = herNewWeather
            if srcMe == "weather_kit" || srcHer == "weather_kit" {
                if srcMe == "weather_kit" {
                    let tz = await resolveTimezone(lat: lat1, lon: lon1)
                    patchedMyWeather = OneCallResponse(
                        lat: myNewWeather.lat, lon: myNewWeather.lon,
                        timezone: tz.identifier, timezone_offset: tz.secondsFromGMT(),
                        current: myNewWeather.current, hourly: myNewWeather.hourly,
                        daily: myNewWeather.daily, alerts: myNewWeather.alerts
                    )
                }
                if srcHer == "weather_kit" {
                    let tz = await resolveTimezone(lat: lat2, lon: lon2)
                    patchedHerWeather = OneCallResponse(
                        lat: herNewWeather.lat, lon: herNewWeather.lon,
                        timezone: tz.identifier, timezone_offset: tz.secondsFromGMT(),
                        current: herNewWeather.current, hourly: herNewWeather.hourly,
                        daily: herNewWeather.daily, alerts: herNewWeather.alerts
                    )
                }
            }

            myWeather = patchedMyWeather
            if herReady { herWeather = patchedHerWeather }
            myAQIForecast  = myNewAQI.list
            if herReady { herAQIForecast = herNewAQI.list }

            // weatherSourceNote cleared — user now explicitly chose their source
            weatherSourceNote = nil

            // Minute forecast — WeatherKit only, per person
            if srcMe == "weather_kit" {
                myMinuteForecast = await WeatherService.staticFetchMinuteForecast(lat: lat1, lon: lon1)
            } else {
                myMinuteForecast = nil
            }
            if srcHer == "weather_kit" && herReady {
                herMinuteForecast = await WeatherService.staticFetchMinuteForecast(lat: lat2, lon: lon2)
            } else {
                herMinuteForecast = nil
            }

            updateLiveActivity()
            scheduleMorningReports()
            checkSameWeatherAlert(my: myNewWeather, her: herNewWeather)

            if let sharedDefaults = UserDefaults(suiteName: "group.com.ankur.LDWeather") {
                sharedDefaults.set(lat1, forKey: "myLat")
                sharedDefaults.set(lon1, forKey: "myLon")
                sharedDefaults.set(lat2, forKey: "herLat")
                sharedDefaults.set(lon2, forKey: "herLon")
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
                sharedDefaults.set(myNewAQI.list.first?.main.aqi  ?? 1, forKey: "myAQI")
                sharedDefaults.set(herNewAQI.list.first?.main.aqi ?? 1, forKey: "herAQI")
                sharedDefaults.set(getWeatherIcon(for: myNewWeather.current.weather.first?.icon  ?? "01d"), forKey: "myIcon")
                sharedDefaults.set(getWeatherIcon(for: herNewWeather.current.weather.first?.icon ?? "01d"), forKey: "herIcon")
                // Raw OWM codes — used by widget for sky background colour
                sharedDefaults.set(myNewWeather.current.weather.first?.icon  ?? "01d", forKey: "myIconCode")
                sharedDefaults.set(herNewWeather.current.weather.first?.icon ?? "01d", forKey: "herIconCode")

                // Personalisation — accent colours + names
                let stdDefaults = UserDefaults.standard
                sharedDefaults.set(stdDefaults.string(forKey: "myAccentColorHex")  ?? "73C7FF", forKey: "myAccentHex")
                sharedDefaults.set(stdDefaults.string(forKey: "partnerAccentHex") ?? "FF99BF", forKey: "herAccentHex")
                sharedDefaults.set(stdDefaults.string(forKey: "myName")           ?? "Me",     forKey: "myName")
                sharedDefaults.set(stdDefaults.string(forKey: "partnerName")      ?? "Them",   forKey: "herName")

                // Moon phase for both cities
                sharedDefaults.set(myNewWeather.daily.first?.moon_phase  ?? 0.0, forKey: "myMoonPhase")
                sharedDefaults.set(herNewWeather.daily.first?.moon_phase ?? 0.0, forKey: "herMoonPhase")

                // Connection badge — computed once here so widget doesn't need to
                let diff     = abs(myNewWeather.current.temp - herNewWeather.current.temp)
                let myIconRaw  = myNewWeather.current.weather.first?.icon  ?? ""
                let herIconRaw = herNewWeather.current.weather.first?.icon ?? ""
                let myIconStr  = getWeatherIcon(for: myIconRaw)
                let herIconStr = getWeatherIcon(for: herIconRaw)
                let badge: String
                if myIconStr == herIconStr && diff <= 1 { badge = "Perfect Match" }
                else if diff <= 2 { badge = "Thermal Twins" }
                else {
                    let stormy = { (i: String) in i.contains("rain") || i.contains("snow") || i.contains("bolt") }
                    if stormy(myIconStr) && stormy(herIconStr) { badge = "Same Storm" }
                    else if myIconStr == herIconStr { badge = "Sharing the Sky" }
                    else { badge = "" }
                }
                sharedDefaults.set(badge, forKey: "connectionBadge")

                WidgetCenter.shared.reloadTimelines(ofKind: "DistanceWidget")
            }
            isFetching = false
        } catch {
            print("🔴 API 3.0 Fetch Failed: \(error.localizedDescription)")
            isFetching = false
            fetchError = friendlyError(error)
        }
    }

    private func friendlyError(_ error: Error) -> String {
        let msg = error.localizedDescription.lowercased()
        if msg.contains("offline") || msg.contains("internet") || msg.contains("network") || msg.contains("connection") { return "No internet connection" }
        if msg.contains("timed out") || msg.contains("timeout") { return "Request timed out" }
        if msg.contains("401") || msg.contains("403") { return "API key error" }
        if msg.contains("404") { return "Location not found" }
        if msg.contains("429") { return "Too many requests — try again shortly" }
        return "Couldn\'t load weather"
    }

    // MARK: - Timezone resolver
    @MainActor
    private func resolveTimezone(lat: Double, lon: Double) async -> TimeZone {
        if let placemark = try? await CLGeocoder().reverseGeocodeLocation(
            CLLocation(latitude: lat, longitude: lon)).first,
           let tz = placemark.timeZone {
            return tz
        }
        return TimeZone(identifier: "UTC")!
    }

    // MARK: - WeatherKit Fetch + Mapper
    // Uses Apple's native WeatherKit framework — no API key needed, 500k calls/month free
    // Moon phase not available in WeatherKit — merged from OpenWeather after
    static func staticFetchWeatherKit(lat: Double, lon: Double) async throws -> OneCallResponse {
        let location  = CLLocation(latitude: lat, longitude: lon)
        // Use WeatherKit.WeatherService() instance — avoid clash with our class name
        let wkService = WeatherKit.WeatherService()

        // Single call returning a tuple — order matches the including: parameters
        let weather = try await wkService.weather(
            for: location,
            including: .current, .daily, .hourly
        )
        let cur    = weather.0                          // CurrentWeather
        let daily  = weather.1                          // Forecast<DayWeather>
        let hourly = weather.2                          // Forecast<HourWeather>

        // Map WeatherCondition → OpenWeather icon code
        func wkIcon(_ condition: WeatherCondition, isDaytime: Bool) -> String {
            let d = isDaytime ? "d" : "n"
            switch condition {
            case .clear, .mostlyClear:                       return "01\(d)"
            case .partlyCloudy:                              return "02\(d)"
            case .mostlyCloudy, .cloudy:                     return "03\(d)"
            case .foggy, .haze, .smoky, .blowingDust:        return "50\(d)"
            case .breezy, .windy:                            return "03\(d)"
            case .drizzle, .freezingDrizzle:                 return "09\(d)"
            case .rain, .heavyRain, .sunShowers:             return "10\(d)"
            case .freezingRain, .sleet, .wintryMix:          return "13\(d)"
            case .snow, .heavySnow, .blizzard,
                 .flurries, .sunFlurries, .blowingSnow:      return "13\(d)"
            case .isolatedThunderstorms, .scatteredThunderstorms,
                 .thunderstorms, .strongStorms:              return "11\(d)"
            case .hurricane, .tropicalStorm:                 return "11\(d)"
            default:                                         return "03\(d)"
            }
        }

        // Build CurrentWeather — WeatherKit temp is already a Measurement<UnitTemperature>
        // .value gives the value in the default unit (Celsius on metric devices)
        // To guarantee Celsius we convert explicitly
        let currentWeather = CurrentWeather(
            dt:         Date().timeIntervalSince1970,
            sunrise:    daily.forecast.first?.sun.sunrise?.timeIntervalSince1970,
            sunset:     daily.forecast.first?.sun.sunset?.timeIntervalSince1970,
            temp:       cur.temperature.converted(to: .celsius).value,
            feels_like: cur.apparentTemperature.converted(to: .celsius).value,
            wind_speed: cur.wind.speed.converted(to: .kilometersPerHour).value,
            weather:    [WeatherDescription(
                description: cur.condition.description,
                icon:        wkIcon(cur.condition, isDaytime: cur.isDaylight)
            )]
        )

        // Build hourly — cap at 168 hours (7 days) from now
        let now = Date()
        let hourlyWeather: [HourlyWeather] = hourly.forecast
            .filter { $0.date >= now }
            .prefix(168)
            .map { h in
                HourlyWeather(
                    dt:         h.date.timeIntervalSince1970,
                    temp:       h.temperature.converted(to: .celsius).value,
                    feels_like: h.apparentTemperature.converted(to: .celsius).value,
                    pop:        h.precipitationChance,
                    wind_speed: h.wind.speed.converted(to: .kilometersPerHour).value,
                    wind_deg:   h.wind.direction.converted(to: .degrees).value,
                    weather:    [WeatherDescription(
                        description: h.condition.description,
                        icon:        wkIcon(h.condition, isDaytime: h.isDaylight)
                    )]
                )
            }

        // Build daily — cap at 7 days
        let dailyWeather: [DailyWeather] = daily.forecast.prefix(7).map { d in
            DailyWeather(
                dt:         d.date.timeIntervalSince1970,
                sunrise:    d.sun.sunrise?.timeIntervalSince1970,
                sunset:     d.sun.sunset?.timeIntervalSince1970,
                temp:       DailyTemp(
                    min: d.lowTemperature.converted(to: .celsius).value,
                    max: d.highTemperature.converted(to: .celsius).value,
                    day: d.highTemperature.converted(to: .celsius).value
                ),
                pop:        d.precipitationChance,
                wind_speed: d.wind.speed.converted(to: .kilometersPerHour).value,
                uvi:        Double(d.uvIndex.value),
                humidity:   Int(cur.humidity * 100),
                moon_phase: nil,   // not in WeatherKit — merged from OWM
                moonrise:   nil,
                moonset:    nil,
                weather:    [WeatherDescription(
                    description: d.condition.description,
                    icon:        wkIcon(d.condition, isDaytime: true)
                )],
                precip_mm:  d.precipitationAmount.converted(to: .millimeters).value
            )
        }

        // Derive timezone from the location without CLGeocoder (which requires main thread).
        // Use TimeZone(identifier:) via a lightweight identifier lookup.
        // CLGeocoder is called separately on MainActor in fetchAllData after the detached task.
        // Never use TimeZone.current — returns device timezone for every location.
        let locationTimezone = TimeZone(identifier: "UTC")!

        // Skip mapping WeatherKit alerts — alerts are merged from OpenWeather via mergeOWMData
        // WeatherKit alert Swift API properties vary by SDK version and alerts require countryCode

        return OneCallResponse(
            lat:             lat,
            lon:             lon,
            timezone:        locationTimezone.identifier,
            timezone_offset: locationTimezone.secondsFromGMT(),
            current:         currentWeather,
            hourly:          hourlyWeather,
            daily:           dailyWeather,
            alerts:          nil  // merged from OWM via mergeOWMData
        )
    }

    // Minute-by-minute precipitation for next ~60 mins — WeatherKit only
    // Returns nil silently if unavailable for the region
    static func staticFetchMinuteForecast(lat: Double, lon: Double) async -> [MinuteWeather]? {
        let location  = CLLocation(latitude: lat, longitude: lon)
        let wkService = WeatherKit.WeatherService()
        do {
            let forecast = try await wkService.weather(for: location, including: .minute)
            return forecast?.forecast.map { $0 }
        } catch {
            // Minute forecast unavailable in this region — fail silently
            return nil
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
        return try lenientDecode(OneCallResponse.self, from: data)
    }

    private static func staticFetchAQI(lat: Double, lon: Double, key: String) async throws -> AQIResponse {
        let urlString = "https://api.openweathermap.org/data/2.5/air_pollution/forecast?lat=\(lat)&lon=\(lon)&appid=\(key)"
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try lenientDecode(AQIResponse.self, from: data)
    }

    // MARK: - Open-Meteo Fetch + Mapper
    // Fetches from Open-Meteo and maps into OneCallResponse so all UI code stays unchanged.
    // Uses HRRR (1hr updates, 3km resolution) for current + hourly (best for N.America short-term)
    // Uses GFS for daily forecast (HRRR only covers 48hrs, GFS covers 7 days)
    // Falls back to GFS-only if HRRR fails (non-North American locations)
    // moon_phase, alerts kept from OpenWeather and merged in after.
    static func staticFetchOpenMeteo(lat: Double, lon: Double, skipHRRR: Bool = false) async throws -> OneCallResponse {
        // ── GFS call: daily 7-day forecast (always needed) ────────────────────
        var gfsComps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        gfsComps.queryItems = [
            .init(name: "latitude",        value: "\(lat)"),
            .init(name: "longitude",       value: "\(lon)"),
            .init(name: "timezone",        value: "auto"),
            .init(name: "models",          value: "gfs_seamless"),
            .init(name: "forecast_days",   value: "7"),
            .init(name: "daily",           value: "weather_code,temperature_2m_max,temperature_2m_min,temperature_2m_mean,precipitation_probability_max,wind_speed_10m_max,uv_index_max,relative_humidity_2m_mean,sunrise,sunset,precipitation_sum"),
            .init(name: "wind_speed_unit", value: "kmh"),
        ]

        // ── Try HRRR for current + hourly (high-res, N.America only) ──────────
        var hrrrComps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        hrrrComps.queryItems = [
            .init(name: "latitude",        value: "\(lat)"),
            .init(name: "longitude",       value: "\(lon)"),
            .init(name: "timezone",        value: "auto"),
            .init(name: "models",          value: "gfs_hrrr"),
            .init(name: "forecast_days",   value: "7"),
            .init(name: "current",         value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,weather_code,is_day"),
            .init(name: "hourly",          value: "temperature_2m,apparent_temperature,precipitation_probability,wind_speed_10m,wind_direction_10m,weather_code"),
            .init(name: "wind_speed_unit", value: "kmh"),
        ]

        guard let gfsURL = gfsComps.url else { throw URLError(.badURL) }
        let gfsReq: URLRequest = { var r = URLRequest(url: gfsURL); r.cachePolicy = .reloadIgnoringLocalCacheData; return r }()

        // Try HRRR first — only for North America, skip entirely if caller flagged it
        if !skipHRRR, let hrrrURL = hrrrComps.url {
            let hrrrReq: URLRequest = { var r = URLRequest(url: hrrrURL); r.cachePolicy = .reloadIgnoringLocalCacheData; return r }()
            do {
                async let hrrrFetch = URLSession.shared.data(for: hrrrReq)
                async let gfsFetch  = URLSession.shared.data(for: gfsReq)
                let (hrrrData, _) = try await hrrrFetch
                let (gfsData, _)  = try await gfsFetch

                let hrrrRaw = try lenientDecode(OpenMeteoResponse.self, from: hrrrData)
                let gfsRaw  = try lenientDecode(OpenMeteoDailyResponse.self, from: gfsData)

                return hrrrRaw.toOneCallResponse(dailyOverride: gfsRaw.daily)
            } catch {
                // HRRR failed — fall through to GFS-only
                print("HRRR unavailable for \(lat),\(lon) — falling back to GFS: \(error.localizedDescription)")
            }
        }

        // ── GFS fallback: current + hourly + daily all from GFS ───────────────
        var gfsFullComps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        gfsFullComps.queryItems = [
            .init(name: "latitude",        value: "\(lat)"),
            .init(name: "longitude",       value: "\(lon)"),
            .init(name: "timezone",        value: "auto"),
            .init(name: "models",          value: "gfs_seamless"),
            .init(name: "forecast_days",   value: "7"),
            .init(name: "current",         value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,weather_code,is_day"),
            .init(name: "hourly",          value: "temperature_2m,apparent_temperature,precipitation_probability,wind_speed_10m,wind_direction_10m,weather_code"),
            .init(name: "daily",           value: "weather_code,temperature_2m_max,temperature_2m_min,temperature_2m_mean,precipitation_probability_max,wind_speed_10m_max,uv_index_max,relative_humidity_2m_mean,sunrise,sunset,precipitation_sum"),
            .init(name: "wind_speed_unit", value: "kmh"),
        ]

        guard let gfsFullURL = gfsFullComps.url else { throw URLError(.badURL) }
        let gfsFullReq: URLRequest = { var r = URLRequest(url: gfsFullURL); r.cachePolicy = .reloadIgnoringLocalCacheData; return r }()
        let (gfsFullData, _) = try await URLSession.shared.data(for: gfsFullReq)
        let gfsFullRaw = try lenientDecode(OpenMeteoResponse.self, from: gfsFullData)

        return gfsFullRaw.toOneCallResponse()
    }

    // Merge moon_phase + alerts from OpenWeather into an Open-Meteo OneCallResponse
    static func mergeOWMData(base: OneCallResponse, owm: OneCallResponse) async -> OneCallResponse {
        // Rebuild daily array with moon data from OWM
        let merged = zip(base.daily, owm.daily).map { (omDay, owmDay) -> DailyWeather in
            DailyWeather(
                dt:         omDay.dt,
                sunrise:    omDay.sunrise,
                sunset:     omDay.sunset,
                temp:       omDay.temp,
                pop:        omDay.pop,
                wind_speed: omDay.wind_speed,
                uvi:        omDay.uvi,
                humidity:   omDay.humidity,
                moon_phase: owmDay.moon_phase,
                moonrise:   owmDay.moonrise,
                moonset:    owmDay.moonset,
                weather:    omDay.weather
            )
        }
        return OneCallResponse(
            lat:             base.lat,
            lon:             base.lon,
            timezone:        base.timezone,
            timezone_offset: base.timezone_offset,
            current:         base.current,
            hourly:          base.hourly,
            daily:           merged,
            alerts:          owm.alerts
        )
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
                    self.herLat = lat; self.herLon = lon
                    UserDefaults.standard.set(lat, forKey: "lastHerLat")
                    UserDefaults.standard.set(lon, forKey: "lastHerLon")
                }

                let p = mapItem.placemark
                let streetNumber  = p.subThoroughfare ?? ""
                let streetName    = p.thoroughfare ?? ""
                let neighbourhood = p.subLocality ?? ""
                let city          = p.locality ?? ""
                let displayName: String = {
                    if !streetNumber.isEmpty && !streetName.isEmpty { return "\(streetNumber) \(streetName)" }
                    if !streetName.isEmpty    { return streetName }
                    if !neighbourhood.isEmpty { return neighbourhood }
                    if !city.isEmpty          { return city }
                    return cityName
                }()
                if isMe {
                    self.myCity = displayName
                    UserDefaults.standard.set(displayName, forKey: "lastMyCity")
                } else {
                    self.herCity = displayName
                    UserDefaults.standard.set(displayName, forKey: "lastHerCity")
                }

                // If this person's source is Open-Meteo and location is outside HRRR,
                // pause and let the user pick a source before fetching
                let currentSource = isMe ? myWeatherSource : herWeatherSource
                if !suppressPicker && currentSource == "open_meteo" && WeatherService.isOutsideHRRR(lat: lat, lon: lon) {
                    pendingSourcePicker = (isMe: isMe, cityName: displayName, lat: lat, lon: lon)
                    return  // ContentView calls fetchAllData() after user picks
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
