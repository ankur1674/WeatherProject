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

// MARK: - LOCATION STATE ENUM
enum LocationState: String, Codable {
    case standard
    case transit
    case proximity
}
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
    var pressure: Double?
    var visibility: Double?
    var humidity: Int?
    var uvi: Double? = nil
}

struct HourlyWeather: Codable, Identifiable {
    var id: TimeInterval { dt }
    let dt: TimeInterval
    let temp: Double
    let feels_like: Double
    let pop: Double?
    let wind_speed: Double
    let wind_deg: Double?
    let wind_gust: Double?
    let dew_point: Double?
    let weather: [WeatherDescription]
    var visibility: Double?
    var precip_mm: Double?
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
    let wind_gust_max: Double?

    init(dt: TimeInterval, sunrise: TimeInterval?, sunset: TimeInterval?,
         temp: DailyTemp, pop: Double?, wind_speed: Double, uvi: Double,
         humidity: Int, moon_phase: Double?, moonrise: TimeInterval?,
         moonset: TimeInterval?, weather: [WeatherDescription],
         precip_mm: Double? = nil, wind_gust_max: Double? = nil) {
        self.dt = dt; self.sunrise = sunrise; self.sunset = sunset
        self.temp = temp; self.pop = pop; self.wind_speed = wind_speed
        self.uvi = uvi; self.humidity = humidity; self.moon_phase = moon_phase
        self.moonrise = moonrise; self.moonset = moonset; self.weather = weather
        self.precip_mm = precip_mm; self.wind_gust_max = wind_gust_max
    }

    enum CodingKeys: String, CodingKey {
        case dt, sunrise, sunset, temp, pop, wind_speed, uvi, humidity
        case moon_phase, moonrise, moonset, weather, precip_mm, wind_gust_max
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dt            = try c.decode(TimeInterval.self,          forKey: .dt)
        sunrise       = try c.decodeIfPresent(TimeInterval.self, forKey: .sunrise)
        sunset        = try c.decodeIfPresent(TimeInterval.self, forKey: .sunset)
        temp          = try c.decode(DailyTemp.self,             forKey: .temp)
        pop           = try c.decodeIfPresent(Double.self,       forKey: .pop)
        wind_speed    = try c.decode(Double.self,                forKey: .wind_speed)
        uvi           = try c.decode(Double.self,                forKey: .uvi)
        humidity      = try c.decode(Int.self,                   forKey: .humidity)
        moon_phase    = try c.decodeIfPresent(Double.self,       forKey: .moon_phase)
        moonrise      = try c.decodeIfPresent(TimeInterval.self, forKey: .moonrise)
        moonset       = try c.decodeIfPresent(TimeInterval.self, forKey: .moonset)
        weather       = try c.decode([WeatherDescription].self,  forKey: .weather)
        precip_mm     = try c.decodeIfPresent(Double.self,       forKey: .precip_mm)
        wind_gust_max = try c.decodeIfPresent(Double.self,       forKey: .wind_gust_max)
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

struct AQIMain: Codable {
    let aqi: Int
    enum CodingKeys: String, CodingKey { case aqi }
    init(aqi: Int) { self.aqi = aqi }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawDouble = try container.decodeIfPresent(Double.self, forKey: .aqi) ?? 1.0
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
    let daily:              OMDaily?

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

    static func iso(_ s: String, utcOffset: Int = 0) -> TimeInterval {
        let f = DateFormatter()
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        if let d = f.date(from: s) { return d.timeIntervalSince1970 - Double(utcOffset) }
        f.dateFormat = "yyyy-MM-dd"
        return (f.date(from: s)?.timeIntervalSince1970 ?? 0) - Double(utcOffset)
    }

    func toOneCallResponse(dailyOverride: OMDaily? = nil, uvOverride: Double? = nil, hourlyFill: OMHourlyFill? = nil) -> OneCallResponse {
        let isDay  = (current.is_day ?? 1) == 1
        let offset = utc_offset_seconds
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
            )],
            pressure:   current.pressure_msl ?? current.surface_pressure,  // sea-level, like other weather apps
            visibility: (hourly.visibility?.first ?? nil) ?? (hourlyFill?.visibility?.first ?? nil),
            humidity:   current.relative_humidity_2m,
            uvi:        current.uv_index ?? uvOverride
        )

        // Both requests use timezone=auto, so local time strings line up across them.
        var popFill: [String: Int] = [:], visFill: [String: Double] = [:]
        if let fill = hourlyFill {
            for (i, t) in fill.time.enumerated() {
                if let p = fill.precipitation_probability, i < p.count, let v = p[i] { popFill[t] = v }
                if let vs = fill.visibility, i < vs.count, let v = vs[i] { visFill[t] = v }
            }
        }

        let now = Date().timeIntervalSince1970
        let allHourly: [HourlyWeather] = hourly.time.indices.compactMap { i in
            let ts = Self.iso(hourly.time[i], utcOffset: offset)
            guard ts >= now - 3600 else { return nil }
            guard let temp     = hourly.temperature_2m[i],
                  let feels    = hourly.apparent_temperature[i],
                  let windSpd  = hourly.wind_speed_10m[i],
                  let code     = hourly.weather_code[i] else { return nil }
            let hr = Calendar.current.component(.hour, from: Date(timeIntervalSince1970: ts))
            let dayHour = hr >= 6 && hr < 21
            let gust: Double?
            if let gusts = hourly.wind_gusts_10m, i < gusts.count { gust = gusts[i] } else { gust = nil }
            let dewPt: Double?
            if let dps = hourly.dew_point_2m, i < dps.count { dewPt = dps[i] } else { dewPt = nil }
            let vis: Double?
            if let viss = hourly.visibility, i < viss.count, let v = viss[i] { vis = v } else { vis = visFill[hourly.time[i]] }
            let precipAmt: Double?
            if let precips = hourly.precipitation, i < precips.count { precipAmt = precips[i] } else { precipAmt = nil }
            return HourlyWeather(
                dt:         ts,
                temp:       temp,
                feels_like: feels,
                pop:        (hourly.precipitation_probability[i] ?? popFill[hourly.time[i]]).map { Double($0) / 100.0 },
                wind_speed: windSpd,
                wind_deg:   hourly.wind_direction_10m[i].map { Double($0) },
                wind_gust:  gust,
                dew_point:  dewPt,
                weather:    [WeatherDescription(
                    description: Self.wmoDescription(code),
                    icon:        Self.wmoIcon(code, isDay: dayHour)
                )],
                visibility: vis,
                precip_mm:  precipAmt
            )
        }
        let hourlyWeather = Array(allHourly.prefix(168))

        guard let src = dailyOverride ?? daily else {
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
                moon_phase: nil,
                moonrise:   nil,
                moonset:    nil,
                weather:    [WeatherDescription(
                    description: Self.wmoDescription(code),
                    icon:        Self.wmoIcon(code, isDay: true)
                )],
                precip_mm:     i < src.precipitation_sum.count ? src.precipitation_sum[i] : nil,
                wind_gust_max: i < (src.wind_gusts_10m_max?.count ?? 0) ? src.wind_gusts_10m_max![i] : nil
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

private struct OpenMeteoDailyResponse: Decodable {
    struct UV: Decodable { let uv_index: Double? }
    let daily: OMDaily; let current: UV?; let hourly: OMHourlyFill?
}
/// best_match hourly fields used to patch gaps in the short-range model (HRDPS has no
/// precipitation probability or visibility).
private struct OMHourlyFill: Decodable {
    let time: [String]; let precipitation_probability: [Int?]?; let visibility: [Double?]?
}
private struct OMCurrent: Decodable {
    let temperature_2m: Double; let apparent_temperature: Double; let relative_humidity_2m: Int
    let wind_speed_10m: Double; let wind_direction_10m: Int; let weather_code: Int; let is_day: Int?
    let surface_pressure: Double?; let pressure_msl: Double?; let uv_index: Double?
}
private struct OMHourly: Decodable {
    let time: [String]; let temperature_2m: [Double?]; let apparent_temperature: [Double?]
    let precipitation_probability: [Int?]; let wind_speed_10m: [Double?]; let wind_direction_10m: [Int?]; let weather_code: [Int?]
    let wind_gusts_10m: [Double?]?; let dew_point_2m: [Double?]?; let visibility: [Double?]?; let precipitation: [Double?]?
}
private struct OMDaily: Decodable {
    let time: [String]; let weather_code: [Int]; let temperature_2m_max: [Double]; let temperature_2m_min: [Double]
    let temperature_2m_mean: [Double]; let precipitation_probability_max: [Int]; let wind_speed_10m_max: [Double]
    let uv_index_max: [Double]; let relative_humidity_2m_mean: [Int]; let sunrise: [String]; let sunset: [String]
    let precipitation_sum: [Double]; let wind_gusts_10m_max: [Double]?
}

private func lenientDecode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
    guard let raw = String(data: data, encoding: .utf8) else { return try JSONDecoder().decode(type, from: data) }
    let sanitised = stripOWMExtras(raw)
    let cleanData = sanitised.data(using: .utf8) ?? data
    return try JSONDecoder().decode(type, from: cleanData)
}

private let owmRegexes: [(NSRegularExpression, String)] = {
    let numPat = #"-?\d+(?:\.\d+)?"#
    let patterns: [(String, String)] = [
        (#""wind_gust"\s*:\s*"# + numPat, ""),
        (#""dew_point"\s*:\s*"# + numPat, ""),
        (#""clouds"\s*:\s*"# + numPat, ""),
        (#""rain"\s*:\s*\{[^}]*\}"#, ""),
        (#""rain"\s*:\s*"# + numPat, ""),
        (#""snow"\s*:\s*\{[^}]*\}"#, ""),
        (#""snow"\s*:\s*"# + numPat, ""),
        (#",(\s*,)+"#, ","),
        (#",(\s*[}\]])"#, "$1"),
        (#"([{\[])(\s*),"#, "$1$2")
    ]
    return patterns.compactMap { try? (NSRegularExpression(pattern: $0.0, options: []), $0.1) }
}()

private func stripOWMExtras(_ json: String) -> String {
    var s = json
    for (regex, template) in owmRegexes {
        let range = NSRange(location: 0, length: s.utf16.count)
        s = regex.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: template)
    }
    return s
}

// MARK: - Network Engine
@MainActor
class WeatherService: ObservableObject {
    @Published var myWeather: OneCallResponse?
    @Published var herWeather: OneCallResponse?
    /// Upcoming shared-sky windows (moon / golden hour), recomputed after each fetch.
    @Published var skyMoments: [SkyMoment] = []
    /// Meteor showers, lunar eclipses and aurora chances visible from both cities.
    @Published var skyEvents: [SkyEvent] = []
    /// Latest NOAA Kp forecast (cached by AuroraForecast).
    private var auroraKp: [KpSlot] = []
    
    @Published var myAQIForecast: [AQIData] = []
    @Published var herAQIForecast: [AQIData] = []

    @Published var myMinuteForecast:  [MinuteWeather]? = nil
    @Published var herMinuteForecast: [MinuteWeather]? = nil

    @Published var myCity:  String = UserDefaults.standard.string(forKey: "lastMyCity")  ?? ""
    @Published var herCity: String = UserDefaults.standard.string(forKey: "lastHerCity") ?? ""
    
    // NEW PIPELINE PROPERTIES FOR LIVE TRAVEL STATIONS
    @Published var locationState: LocationState = .standard
    @Published var activeTransitDistanceKm: Int = 0
    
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
    var manualGPSTap: Bool = false
    @Published var isManualLocationSet: Bool = UserDefaults.standard.bool(forKey: "isManualLocationSet") {
        didSet { UserDefaults.standard.set(isManualLocationSet, forKey: "isManualLocationSet") }
    }
    @Published var lastGPSUpdate: Date = .distantPast
    @Published var weatherSourceNote: String? = nil
    @Published var isFetching:        Bool    = false
    // Coordinates of the in-flight/last fetch, to dedupe concurrent same-location refreshes
    private var lastFetchedCoords: [Double] = []
    @Published var fetchError:        String? = nil
    @Published var myWeatherSource: String = UserDefaults.standard.string(forKey: "myWeatherSource") ?? "open_meteo"
    @Published var herWeatherSource: String = UserDefaults.standard.string(forKey: "herWeatherSource") ?? "open_meteo"
    @Published var pendingSourcePicker: (isMe: Bool, cityName: String, lat: Double, lon: Double)? = nil

    // MARK: - People
    /// Everyone you follow besides yourself. The selected person is mirrored into the
    /// "her" fields above, so the whole two-person dashboard works unchanged for them.
    @Published var people: [Person] = Person.loadAll() {
        didSet { Person.saveAll(people) }
    }
    @Published var selectedPersonID: UUID? = UserDefaults.standard.string(forKey: "selectedPersonID").flatMap(UUID.init) {
        didSet { UserDefaults.standard.set(selectedPersonID?.uuidString, forKey: "selectedPersonID") }
    }
    /// Who's on the dashboard right now, in order (up to Person.maxOnScreen). The
    /// first is the selected person that widgets and notifications follow.
    @Published var visiblePeopleIDs: [UUID] = (UserDefaults.standard.stringArray(forKey: "visiblePeople") ?? []).compactMap(UUID.init) {
        didSet { UserDefaults.standard.set(visiblePeopleIDs.map(\.uuidString), forKey: "visiblePeople") }
    }
    /// Current weather per person, so anyone can appear on screen instantly
    @Published var peopleWeather: [UUID: OneCallResponse] = [:]
    /// Current US AQI per person, for the group dashboard
    @Published var peopleAQI: [UUID: Int] = [:]

    // Public properties to allow access from views
    var myLat = 0.0
    var myLon = 0.0
    var herLat = 0.0
    var herLon = 0.0

    static func isOutsideHRRR(lat: Double, lon: Double) -> Bool {
        !(lat >= 15 && lat <= 60 && lon >= -170 && lon <= -50)
    }

    // MARK: - Place lookup (country + time zone)
    // Reverse-geocoded once per ~1 km cell and cached, since the country decides
    // the short-range model and MET Norway needs the local zone to build days.
    private static func placeKey(lat: Double, lon: Double) -> String {
        String(format: "%.2f,%.2f", lat, lon)
    }

    static func cachedPlace(lat: Double, lon: Double) -> (country: String?, timeZone: TimeZone?)? {
        guard let raw = (UserDefaults.standard.dictionary(forKey: "placeCache") as? [String: String])?[placeKey(lat: lat, lon: lon)] else { return nil }
        let parts = raw.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        return (parts.first.flatMap { $0.isEmpty ? nil : $0 },
                parts.count > 1 ? TimeZone(identifier: parts[1]) : nil)
    }

    static func place(lat: Double, lon: Double) async -> (country: String?, timeZone: TimeZone?) {
        if let hit = cachedPlace(lat: lat, lon: lon) { return hit }
        guard let request = MKReverseGeocodingRequest(location: CLLocation(latitude: lat, longitude: lon)),
              let item = try? await request.mapItems.first else { return (nil, nil) }
        let country = item.addressRepresentations?.region?.identifier
        let tz = item.timeZone
        var cache = (UserDefaults.standard.dictionary(forKey: "placeCache") as? [String: String]) ?? [:]
        if cache.count > 200 { cache.removeAll() }
        cache[placeKey(lat: lat, lon: lon)] = "\(country ?? "")|\(tz?.identifier ?? "")"
        UserDefaults.standard.set(cache, forKey: "placeCache")
        return (country, tz)
    }

    /// High-res model for Open-Meteo's first 48h: HRDPS in Canada, HRRR elsewhere in
    /// North America, none outside. Falls back to the HRRR box if the country is unknown.
    static func shortRangeModel(lat: Double, lon: Double, country: String?) -> String? {
        if country == "CA" { return "gem_hrdps_continental" }
        return isOutsideHRRR(lat: lat, lon: lon) ? nil : "gfs_hrrr"
    }

    init() {
        if UserDefaults.standard.object(forKey: "lastMyLat") != nil {
            myLat = UserDefaults.standard.double(forKey: "lastMyLat")
            myLon = UserDefaults.standard.double(forKey: "lastMyLon")
        }
        if UserDefaults.standard.object(forKey: "lastHerLat") != nil {
            herLat = UserDefaults.standard.double(forKey: "lastHerLat")
            herLon = UserDefaults.standard.double(forKey: "lastHerLon")
        }
        // Existing two-person installs: turn the saved partner into the first person
        syncSelectedPerson()

        locationManager.$location
            .filter { $0 == nil }
            .sink { [weak self] _ in
                self?.isLocating = false
                self?.manualGPSTap = false
            }
            .store(in: &cancellables)

        locationCancellable = locationManager.$location
            .compactMap { $0 }
            .removeDuplicates { [weak self] prev, curr in
                guard let self else { return false }
                if self.manualGPSTap {
                    self.manualGPSTap = false
                    return false
                }
                return prev.distance(from: curr) < 200
            }
            .sink { [weak self] newLocation in
                guard let self else { return }
                
                // If the user manually set a city, ignore background GPS updates
                // UNLESS they explicitly tapped the GPS button.
                if self.isManualLocationSet && !self.manualGPSTap {
                    return
                }
                
                let coord = newLocation.coordinate
                self.myLat = coord.latitude
                self.myLon = coord.longitude
                self.lastGPSUpdate = Date()

                UserDefaults.standard.set(coord.latitude,  forKey: "lastMyLat")
                UserDefaults.standard.set(coord.longitude, forKey: "lastMyLon")

                CLGeocoder().reverseGeocodeLocation(newLocation) { placemarks, _ in
                    guard let p = placemarks?.first else { return }
                    let streetNumber  = p.subThoroughfare ?? ""
                    let streetName    = p.thoroughfare ?? ""
                    let neighbourhood = p.subLocality ?? ""
                    let city          = p.locality ?? ""

                    let label: String
                    if !streetNumber.isEmpty && !streetName.isEmpty { label = "\(streetNumber) \(streetName)" }
                    else if !streetName.isEmpty { label = streetName }
                    else if !neighbourhood.isEmpty { label = neighbourhood }
                    else { label = city }

                    guard !label.isEmpty else { return }
                    DispatchQueue.main.async {
                        self.myCity = label
                        UserDefaults.standard.set(label, forKey: "lastMyCity")
                        Task {
                            guard !UserDefaults.standard.bool(forKey: "pauseLocationSharing") else { return }
                            await PartnerLocationService.shared.pushMyLocation(
                                lat: coord.latitude,
                                lon: coord.longitude,
                                cityName: label
                            )
                        }
                    }
                }

                Task { @MainActor in
                    await self.fetchAllData()
                    self.isLocating = false
                }
            }

        locationManager.$authorizationStatus
            .map { $0 == .denied || $0 == .restricted }
            .assign(to: &$locationDenied)

        WeatherService.registerBackgroundRefreshIfNeeded(target: self)
        scheduleBackgroundRefresh()

        // Re-fetch partner location whenever a CloudKit silent push arrives
        NotificationCenter.default.publisher(for: .partnerLocationUpdated)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in await self?.refreshFromPartnerLocation() }
            }
            .store(in: &cancellables)

        // Subscribe to CloudKit updates and do an initial partner sync
        let _pls = PartnerLocationService.shared
        Task {
            await _pls.subscribeToPartnerUpdates()
            await refreshFromPartnerLocation()
        }
    }

    func refreshFromPartnerLocation() async {
        guard let loc = await PartnerLocationService.shared.fetchPartnerLocation(),
              loc.lat != 0, loc.lon != 0 else { return }
        herLat  = loc.lat
        herLon  = loc.lon
        herCity = loc.cityName.isEmpty ? herCity : loc.cityName
        UserDefaults.standard.set(loc.lat,  forKey: "lastHerLat")
        UserDefaults.standard.set(loc.lon,  forKey: "lastHerLon")
        if !loc.cityName.isEmpty {
            UserDefaults.standard.set(loc.cityName, forKey: "lastHerCity")
        }
        syncSelectedPerson()
        await fetchAllData()
    }

    func requestLocationPermission() {
        isLocating = true
        manualGPSTap = true
        isManualLocationSet = false
        locationManager.requestLocation()
    }

    func detectMyLocation() {
        isLocating = true
        manualGPSTap = true
        isManualLocationSet = false
        locationManager.requestLocation()
    }

    func fetchAllData(skipPartnerFetch: Bool = false) async {
        // Fire CloudKit partner fetch concurrently so weather starts immediately.
        // skipPartnerFetch = true when the caller just manually set herLat/herLon.
        let pls = PartnerLocationService.shared
        // Location sync belongs to the first person; never let it overwrite someone else
        let shouldFetchPartner = !skipPartnerFetch && isFirstPersonSelected
        if shouldFetchPartner {
            Task { [weak self] in
                guard let self else { return }
                guard let loc = await pls.fetchPartnerLocation(),
                      loc.lat != 0, loc.lon != 0 else { return }
                let changed = abs(loc.lat - self.herLat) > 0.001 || abs(loc.lon - self.herLon) > 0.001
                self.herLat = loc.lat
                self.herLon = loc.lon
                if !loc.cityName.isEmpty {
                    self.herCity = loc.cityName
                    UserDefaults.standard.set(loc.cityName, forKey: "lastHerCity")
                }
                UserDefaults.standard.set(loc.lat, forKey: "lastHerLat")
                UserDefaults.standard.set(loc.lon, forKey: "lastHerLon")
                self.syncSelectedPerson()
                // Only re-fetch weather if partner moved (avoids redundant network call)
                if changed { await self.fetchAllData(skipPartnerFetch: true) }
            }
        }

        let lat1 = myLat, lon1 = myLon
        let lat2 = herLat, lon2 = herLon

        // No location yet — return before touching isFetching so the spinner can't
        // get stuck on (this early-return previously left isFetching = true forever).
        guard !(lat1 == 0 && lon1 == 0) else { return }

        // Coalesce overlapping refreshes of the SAME coordinates (the foreground /
        // pull-to-refresh flood). A fetch whose coordinates changed — a city edit or
        // the partner moving — always goes through, since it carries new data.
        let coords = [lat1, lon1, lat2, lon2]
        if isFetching && coords == lastFetchedCoords { return }
        lastFetchedCoords = coords

        isFetching = true
        fetchError = nil

        let herReady = !(lat2 == 0 && lon2 == 0)

        // STATE RESOLUTION: proximity when physically together, standard otherwise.
        // Transit is intentionally NOT triggered by static distance — two nearby cities
        // don't mean anyone is traveling. Transit activates only when CloudKit reports
        // the partner is actively moving (distance decreasing since last fetch).
        let computedDistance = haversineKm(lat1: lat1, lon1: lon1, lat2: lat2, lon2: lon2)
        let previousDistance = activeTransitDistanceKm
        activeTransitDistanceKm = computedDistance

        if herReady && computedDistance <= 5 {
            locationState = .proximity
        } else if herReady && previousDistance > 0 && computedDistance < previousDistance
                    && computedDistance < 600 {
            // Someone is actively closing the gap — show transit progress bar
            locationState = .transit
        } else if locationState == .transit && herReady && computedDistance < 600 {
            // Stay in transit until they arrive or move away
            locationState = .transit
        } else {
            locationState = .standard
        }

        do {
            let srcMe   = myWeatherSource
            let srcHer  = herWeatherSource

            // Moon (phase + rise/set) is now computed locally, so no source needs
            // the OpenWeather key. WeatherKit and Google carry their own alerts;
            // Open-Meteo and MET Norway borrow WeatherKit's. Any legacy "open_weather"
            // preference falls through to Open-Meteo.
            func fetchFrom(lat: Double, lon: Double, source: String) async throws -> OneCallResponse {
                switch source {
                case "weather_kit":
                    let base = try await WeatherService.staticFetchWeatherKit(lat: lat, lon: lon)
                    return WeatherService.injectLocalMoon(into: base, lat: lat, lon: lon)
                case "google_weather":
                    let base = try await WeatherService.staticFetchGoogle(lat: lat, lon: lon)
                    return WeatherService.injectLocalMoon(into: base, lat: lat, lon: lon)
                case "met_norway":
                    async let alerts = WeatherService.staticFetchWeatherKitAlerts(lat: lat, lon: lon)
                    let tz = await WeatherService.place(lat: lat, lon: lon).timeZone
                    let base = try await WeatherService.staticFetchMETNorway(lat: lat, lon: lon, timeZone: tz)
                    return WeatherService.injectLocalMoon(into: WeatherService.withAlerts(base, await alerts), lat: lat, lon: lon)
                default:
                    async let alerts = WeatherService.staticFetchWeatherKitAlerts(lat: lat, lon: lon)
                    let country = await WeatherService.place(lat: lat, lon: lon).country
                    let model = WeatherService.shortRangeModel(lat: lat, lon: lon, country: country)
                    let base = try await WeatherService.staticFetchOpenMeteo(lat: lat, lon: lon, shortRangeModel: model)
                    return WeatherService.injectLocalMoon(into: WeatherService.withAlerts(base, await alerts), lat: lat, lon: lon)
                }
            }

            // If the chosen source fails (e.g. a WeatherKit outage or signing problem),
            // fall back to Open-Meteo instead of blanking the whole screen.
            func fetchOne(lat: Double, lon: Double, source: String) async throws -> OneCallResponse {
                guard source != "open_meteo" && source != "open_weather" else {
                    return try await fetchFrom(lat: lat, lon: lon, source: source)
                }
                do {
                    return try await fetchFrom(lat: lat, lon: lon, source: source)
                } catch {
                    #if DEBUG
                    print("[WeatherService] \(source) failed (\(error)); falling back to Open-Meteo")
                    #endif
                    return try await fetchFrom(lat: lat, lon: lon, source: "open_meteo")
                }
            }

            let (myNewWeather, herNewWeather, myNewAQI, herNewAQI) = try await Task.detached(priority: .userInitiated) {
                async let weatherA = fetchOne(lat: lat1, lon: lon1, source: srcMe)
                async let weatherB = herReady ? fetchOne(lat: lat2, lon: lon2, source: srcHer) : fetchOne(lat: lat1, lon: lon1, source: srcMe)
                async let aqiA     = (try? await WeatherService.staticFetchAQIOpenMeteo(lat: lat1, lon: lon1)) ?? AQIResponse(list: [])
                async let aqiB     = herReady ? ((try? await WeatherService.staticFetchAQIOpenMeteo(lat: lat2, lon: lon2)) ?? AQIResponse(list: [])) : ((try? await WeatherService.staticFetchAQIOpenMeteo(lat: lat1, lon: lon1)) ?? AQIResponse(list: []))
                return try await (weatherA, weatherB, aqiA, aqiB)
            }.value

            myWeather = myNewWeather
            if herReady { herWeather = herNewWeather }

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
            weatherSourceNote = nil

            if srcMe == "weather_kit" { myMinuteForecast = await WeatherService.staticFetchMinuteForecast(lat: lat1, lon: lon1) } else { myMinuteForecast = nil }
            if srcHer == "weather_kit" && herReady { herMinuteForecast = await WeatherService.staticFetchMinuteForecast(lat: lat2, lon: lon2) } else { herMinuteForecast = nil }

            updateLiveActivity()
            recomputeSkyMoments()
            refreshNotifications()
            refreshAuroraForecast()
            if herReady, let id = selectedPersonID { peopleWeather[id] = patchedHerWeather }
            if people.count >= 2 { Task { await fetchPeopleWeather() } }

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
                sharedDefaults.set(Int((myNewWeather.hourly.first?.pop  ?? 0) * 100),  forKey: "myPop")
                sharedDefaults.set(Int((herNewWeather.hourly.first?.pop ?? 0) * 100), forKey: "herPop")
                sharedDefaults.set(Int(myNewWeather.current.wind_speed),  forKey: "myWind")
                sharedDefaults.set(Int(herNewWeather.current.wind_speed), forKey: "herWind")
                sharedDefaults.set(myNewAQI.list.first?.main.aqi  ?? 1, forKey: "myAQI")
                sharedDefaults.set(herNewAQI.list.first?.main.aqi ?? 1, forKey: "herAQI")
                sharedDefaults.set(getWeatherIcon(for: myNewWeather.current.weather.first?.icon  ?? "01d"), forKey: "myIcon")
                sharedDefaults.set(getWeatherIcon(for: herNewWeather.current.weather.first?.icon ?? "01d"), forKey: "herIcon")
                sharedDefaults.set(myNewWeather.current.weather.first?.icon  ?? "01d", forKey: "myIconCode")
                sharedDefaults.set(herNewWeather.current.weather.first?.icon ?? "01d", forKey: "herIconCode")

                let stdDefaults = UserDefaults.standard
                sharedDefaults.set(stdDefaults.string(forKey: "myAccentColorHex")  ?? "7CB98A", forKey: "myAccentHex")
                sharedDefaults.set(stdDefaults.string(forKey: "partnerAccentHex") ?? "FF99BF", forKey: "herAccentHex")
                sharedDefaults.set(stdDefaults.string(forKey: "myName")           ?? "Me",     forKey: "myName")
                sharedDefaults.set(stdDefaults.string(forKey: "partnerName")      ?? "Them",   forKey: "herName")
                sharedDefaults.set(myNewWeather.daily.first?.moon_phase  ?? 0.0, forKey: "myMoonPhase")
                sharedDefaults.set(herNewWeather.daily.first?.moon_phase ?? 0.0, forKey: "herMoonPhase")
                sharedDefaults.set(herNewWeather.timezone, forKey: "herTimezone")
                sharedDefaults.set(stdDefaults.bool(forKey: "use24HourClock"), forKey: "use24HourClock")
                // For Siri / Shortcuts answers (SiriShortcuts.swift)
                sharedDefaults.set(herNewWeather.current.weather.first?.description ?? "", forKey: "herDesc")
                sharedDefaults.set(myNewWeather.timezone, forKey: "myTimezone")
                sharedDefaults.set(Date().timeIntervalSince1970, forKey: "weatherUpdatedAt")

                let diff     = abs(myNewWeather.current.temp - herNewWeather.current.temp)
                let myIconStr  = getWeatherIcon(for: myNewWeather.current.weather.first?.icon  ?? "")
                let herIconStr = getWeatherIcon(for: herNewWeather.current.weather.first?.icon ?? "")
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
                sharedDefaults.set(myWeatherSource,  forKey: "myWeatherSource")
                sharedDefaults.set(herWeatherSource, forKey: "herWeatherSource")
                WidgetCenter.shared.reloadTimelines(ofKind: "DistanceWidget")
                WidgetCenter.shared.reloadTimelines(ofKind: "BedsideWidget")
                // Keep the Apple Watch complication's inputs fresh
                WatchSync.shared.push(myLat: myLat, myLon: myLon,
                                      herLat: herLat, herLon: herLon,
                                      myCity: myCity, herCity: herCity)
            }
            isFetching = false
        } catch {
            isFetching = false
            fetchError = friendlyError(error)
        }
    }

    private func friendlyError(_ error: Error) -> String {
        let msg = error.localizedDescription.lowercased()
        if msg.contains("offline") || msg.contains("internet") || msg.contains("network") || msg.contains("connection") { return "No internet connection" }
        if msg.contains("timed out") || msg.contains("timeout") { return "Request timed out" }
        return "Couldn\'t load weather"
    }

    @MainActor
    private func resolveTimezone(lat: Double, lon: Double) async -> TimeZone {
        if let placemark = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lon)).first, let tz = placemark.timeZone { return tz }
        return TimeZone(identifier: "UTC")!
    }

    static func staticFetchWeatherKit(lat: Double, lon: Double) async throws -> OneCallResponse {
        let location  = CLLocation(latitude: lat, longitude: lon)
        let wkService = WeatherKit.WeatherService()
        let weather = try await wkService.weather(for: location, including: .current, .daily, .hourly, .alerts)
        let cur      = weather.0
        let daily    = weather.1
        let hourly   = weather.2
        let wkAlerts = weather.3

        func wkIcon(_ condition: WeatherCondition, isDaytime: Bool) -> String {
            let d = isDaytime ? "d" : "n"
            switch condition {
            case .clear, .mostlyClear:                       return "01\(d)"
            case .partlyCloudy:                              return "02\(d)"
            case .mostlyCloudy, .cloudy:                     return "03\(d)"
            case .foggy, .haze, .smoky, .blowingDust:        return "50\(d)"
            case .drizzle, .freezingDrizzle:                 return "09\(d)"
            case .rain, .heavyRain, .sunShowers:             return "10\(d)"
            case .freezingRain, .sleet, .wintryMix:          return "13\(d)"
            case .snow, .heavySnow, .blizzard, .flurries:    return "13\(d)"
            default:                                         return "03\(d)"
            }
        }

        let currentWeather = CurrentWeather(
            dt:         Date().timeIntervalSince1970,
            sunrise:    daily.forecast.first?.sun.sunrise?.timeIntervalSince1970,
            sunset:     daily.forecast.first?.sun.sunset?.timeIntervalSince1970,
            temp:       cur.temperature.converted(to: .celsius).value,
            feels_like: cur.apparentTemperature.converted(to: .celsius).value,
            wind_speed: cur.wind.speed.converted(to: .kilometersPerHour).value,
            weather:    [WeatherDescription(description: cur.condition.description, icon: wkIcon(cur.condition, isDaytime: cur.isDaylight))],
            pressure:   cur.pressure.converted(to: .hectopascals).value,
            visibility: cur.visibility.converted(to: .meters).value,
            humidity:   Int(cur.humidity * 100),
            uvi:        Double(cur.uvIndex.value)
        )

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
                    wind_gust:  h.wind.gust?.converted(to: .kilometersPerHour).value,
                    dew_point:  h.dewPoint.converted(to: .celsius).value,
                    weather:    [WeatherDescription(description: h.condition.description, icon: wkIcon(h.condition, isDaytime: h.isDaylight))],
                    visibility: h.visibility.converted(to: .meters).value,
                    precip_mm:  h.precipitationAmount.converted(to: .millimeters).value
                )
            }

        func wkMoonPhase(_ phase: MoonPhase) -> Double {
            switch phase {
            case .new:            return 0.0
            case .waxingCrescent: return 0.125
            case .firstQuarter:   return 0.25
            case .waxingGibbous:  return 0.375
            case .full:           return 0.5
            case .waningGibbous:  return 0.625
            case .lastQuarter:    return 0.75
            case .waningCrescent: return 0.875
            default:              return 0.0
            }
        }

        let dailyWeather: [DailyWeather] = daily.forecast.prefix(7).map { d in
            DailyWeather(
                dt:            d.date.timeIntervalSince1970,
                sunrise:       d.sun.sunrise?.timeIntervalSince1970,
                sunset:        d.sun.sunset?.timeIntervalSince1970,
                temp:          DailyTemp(min: d.lowTemperature.converted(to: .celsius).value, max: d.highTemperature.converted(to: .celsius).value, day: d.highTemperature.converted(to: .celsius).value),
                pop:           d.precipitationChance,
                wind_speed:    d.wind.speed.converted(to: .kilometersPerHour).value,
                uvi:           Double(d.uvIndex.value),
                humidity:      Int(cur.humidity * 100),
                moon_phase:    wkMoonPhase(d.moon.phase), moonrise: nil, moonset: nil,
                weather:       [WeatherDescription(description: d.condition.description, icon: wkIcon(d.condition, isDaytime: true))],
                precip_mm:     d.precipitationAmount.converted(to: .millimeters).value,
                wind_gust_max: d.wind.gust?.converted(to: .kilometersPerHour).value
            )
        }

        return OneCallResponse(lat: lat, lon: lon, timezone: "UTC", timezone_offset: 0, current: currentWeather, hourly: hourlyWeather, daily: dailyWeather, alerts: mapWeatherKitAlerts(wkAlerts))
    }

    private static func mapWeatherKitAlerts(_ alerts: [WeatherAlert]?) -> [AlertWeather]? {
        alerts?.map { a in
            AlertWeather(
                sender_name: a.source,
                event:       a.summary,
                start:       a.metadata.date.timeIntervalSince1970,
                end:         (a.metadata.expirationDate ?? a.metadata.date).timeIntervalSince1970,
                description: a.summary
            )
        }
    }

    /// Official alerts from WeatherKit, used for sources that have none of their own
    /// (Open-Meteo, MET Norway). Nil on failure so a forecast is never blocked by it.
    static func staticFetchWeatherKitAlerts(lat: Double, lon: Double) async -> [AlertWeather]? {
        let location = CLLocation(latitude: lat, longitude: lon)
        guard let alerts = try? await WeatherKit.WeatherService().weather(for: location, including: .alerts) else { return nil }
        return mapWeatherKitAlerts(alerts)
    }

    static func withAlerts(_ base: OneCallResponse, _ alerts: [AlertWeather]?) -> OneCallResponse {
        OneCallResponse(lat: base.lat, lon: base.lon, timezone: base.timezone,
                        timezone_offset: base.timezone_offset, current: base.current,
                        hourly: base.hourly, daily: base.daily, alerts: alerts)
    }

    static func staticFetchMinuteForecast(lat: Double, lon: Double) async -> [MinuteWeather]? {
        let location  = CLLocation(latitude: lat, longitude: lon)
        let wkService = WeatherKit.WeatherService()
        do { return try await wkService.weather(for: location, including: .minute)?.forecast.map { $0 } } catch { return nil }
    }

    // Air quality via Open-Meteo. OpenWeather's CAMS feed routinely over-reads PM2.5
    // by 5–9× vs ground stations (e.g. 334 vs ~40–64 µg/m³), so we source AQI here
    // instead. Adapts the hourly response into the existing [AQIData] shape: realistic
    // µg/m³ components + a 1–5 rating from the native European AQI bands.
    private struct OMAirQuality: Decodable {
        let hourly: Hourly
        struct Hourly: Decodable {
            let time: [String]
            let pm2_5: [Double?]?
            let pm10: [Double?]?
            let ozone: [Double?]?
            let nitrogen_dioxide: [Double?]?
            let sulphur_dioxide: [Double?]?
            let carbon_monoxide: [Double?]?
            let us_aqi: [Double?]?
        }
    }

    static func staticFetchAQIOpenMeteo(lat: Double, lon: Double) async throws -> AQIResponse {
        var comps = URLComponents(string: "https://air-quality-api.open-meteo.com/v1/air-quality")!
        comps.queryItems = [
            .init(name: "latitude",  value: "\(lat)"),
            .init(name: "longitude", value: "\(lon)"),
            .init(name: "hourly", value: "pm2_5,pm10,ozone,nitrogen_dioxide,sulphur_dioxide,carbon_monoxide,us_aqi"),
            .init(name: "timezone", value: "GMT"),        // UTC times → epoch via iso()
            .init(name: "forecast_days", value: "2"),
        ]
        guard let url = comps.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
        let om = try lenientDecode(OMAirQuality.self, from: data)
        let h = om.hourly

        func v(_ arr: [Double?]?, _ i: Int) -> Double {
            guard let arr, i < arr.count else { return 0 }
            return arr[i] ?? 0
        }

        // Open-Meteo returns from 00:00 today; keep the current hour onward so
        // list.first is "now" (matching the old OpenWeather forecast behaviour).
        let now = Date().timeIntervalSince1970
        var out: [AQIData] = []
        for i in 0..<h.time.count {
            let dt = OpenMeteoResponse.iso(h.time[i], utcOffset: 0)
            if dt < now - 3600 { continue }
            let components: [String: Double] = [
                "pm2_5": v(h.pm2_5, i),  "pm10": v(h.pm10, i),
                "o3":    v(h.ozone, i),  "no2":  v(h.nitrogen_dioxide, i),
                "so2":   v(h.sulphur_dioxide, i), "co": v(h.carbon_monoxide, i),
            ]
            out.append(AQIData(main: AQIMain(aqi: Int(v(h.us_aqi, i).rounded())),
                               components: components, dt: dt))
        }
        return AQIResponse(list: out)
    }

    static func staticFetchOpenMeteo(lat: Double, lon: Double, shortRangeModel: String?) async throws -> OneCallResponse {
        var gfsComps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        gfsComps.queryItems = [
            .init(name: "latitude", value: "\(lat)"), .init(name: "longitude", value: "\(lon)"),
            .init(name: "timezone", value: "auto"), .init(name: "models", value: "best_match"), .init(name: "forecast_days", value: "7"),
            .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,temperature_2m_mean,precipitation_probability_max,wind_speed_10m_max,wind_gusts_10m_max,uv_index_max,relative_humidity_2m_mean,sunrise,sunset,precipitation_sum"),
            .init(name: "current", value: "uv_index"),   // HRRR has no UV
            .init(name: "hourly", value: "precipitation_probability,visibility"),   // HRDPS has neither
            .init(name: "wind_speed_unit", value: "kmh")
        ]

        var hrrrComps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        hrrrComps.queryItems = [
            .init(name: "latitude", value: "\(lat)"), .init(name: "longitude", value: "\(lon)"),
            .init(name: "timezone", value: "auto"), .init(name: "models", value: shortRangeModel ?? "gfs_hrrr"),
            .init(name: "forecast_days", value: "2"),  // HRRR / HRDPS max is 48h
            .init(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,weather_code,is_day,surface_pressure,pressure_msl,uv_index"),
            .init(name: "hourly", value: "temperature_2m,apparent_temperature,precipitation_probability,precipitation,wind_speed_10m,wind_direction_10m,wind_gusts_10m,dew_point_2m,weather_code,visibility"),
            .init(name: "wind_speed_unit", value: "kmh")
        ]

        guard let gfsURL = gfsComps.url else { throw URLError(.badURL) }
        var gfsReq = URLRequest(url: gfsURL)
        gfsReq.cachePolicy = .reloadIgnoringLocalCacheData

        if shortRangeModel != nil, let hrrrURL = hrrrComps.url {
            var hrrrReq = URLRequest(url: hrrrURL)
            hrrrReq.cachePolicy = .reloadIgnoringLocalCacheData
            do {
                // Fetch HRRR/HRDPS (current+hourly) and GFS (daily) in parallel
                async let hrrrFetch = URLSession.shared.data(for: hrrrReq)
                async let gfsFetch  = URLSession.shared.data(for: gfsReq)
                let (hrrrData, hrrrResp) = try await hrrrFetch
                let (gfsData,  gfsResp)  = try await gfsFetch
                guard (hrrrResp as? HTTPURLResponse)?.statusCode == 200,
                      (gfsResp  as? HTTPURLResponse)?.statusCode == 200 else {
                    throw URLError(.badServerResponse)
                }
                let hrrrRaw = try lenientDecode(OpenMeteoResponse.self, from: hrrrData)
                let gfsRaw  = try lenientDecode(OpenMeteoDailyResponse.self, from: gfsData)
                return hrrrRaw.toOneCallResponse(dailyOverride: gfsRaw.daily, uvOverride: gfsRaw.current?.uv_index,
                                                 hourlyFill: gfsRaw.hourly)
            } catch { print("\(shortRangeModel ?? "") unavailable, falling back to GFS: \(error.localizedDescription)") }
        }

        var gfsFullComps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        gfsFullComps.queryItems = [
            .init(name: "latitude", value: "\(lat)"), .init(name: "longitude", value: "\(lon)"),
            .init(name: "timezone", value: "auto"), .init(name: "models", value: "best_match"), .init(name: "forecast_days", value: "7"),
            .init(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,weather_code,is_day,surface_pressure,pressure_msl,uv_index"),
            .init(name: "hourly", value: "temperature_2m,apparent_temperature,precipitation_probability,precipitation,wind_speed_10m,wind_direction_10m,wind_gusts_10m,dew_point_2m,weather_code,visibility"),
            .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,temperature_2m_mean,precipitation_probability_max,wind_speed_10m_max,wind_gusts_10m_max,uv_index_max,relative_humidity_2m_mean,sunrise,sunset,precipitation_sum"),
            .init(name: "wind_speed_unit", value: "kmh")
        ]
        guard let gfsFullURL = gfsFullComps.url else { throw URLError(.badURL) }
        var gfsFullReq = URLRequest(url: gfsFullURL)
        gfsFullReq.cachePolicy = .reloadIgnoringLocalCacheData
        let (gfsFullData, _) = try await URLSession.shared.data(for: gfsFullReq)
        return try lenientDecode(OpenMeteoResponse.self, from: gfsFullData).toOneCallResponse()
    }

    // Fills moon_phase / moonrise / moonset for each day from local astronomy,
    // replacing the old OpenWeather supplement. Everything else is left untouched.
    static func injectLocalMoon(into base: OneCallResponse, lat: Double, lon: Double) -> OneCallResponse {
        let daily = base.daily.map { d -> DailyWeather in
            let noon = Date(timeIntervalSince1970: d.dt + 43_200)   // mid-day: stable phase
            let rs = MoonMath.riseSet(lat: lat, lon: lon, date: Date(timeIntervalSince1970: d.dt))
            return DailyWeather(dt: d.dt, sunrise: d.sunrise, sunset: d.sunset, temp: d.temp,
                                pop: d.pop, wind_speed: d.wind_speed, uvi: d.uvi, humidity: d.humidity,
                                moon_phase: MoonMath.phase(at: noon), moonrise: rs.rise, moonset: rs.set,
                                weather: d.weather, precip_mm: d.precip_mm, wind_gust_max: d.wind_gust_max)
        }
        return OneCallResponse(lat: base.lat, lon: base.lon, timezone: base.timezone,
                               timezone_offset: base.timezone_offset, current: base.current,
                               hourly: base.hourly, daily: daily, alerts: base.alerts)
    }

    func updateLiveActivity() {
        guard let myW = myWeather, let herW = herWeather else { return }
        guard UserDefaults.standard.object(forKey: "liveActivityEnabled") as? Bool != false else { return }
        if #available(iOS 16.2, *) {
            let ud = UserDefaults.standard
            let myName      = ud.string(forKey: "myName")          ?? "Me"
            let herName     = ud.string(forKey: "partnerName")     ?? "Them"
            let myHex       = ud.string(forKey: "myAccentColorHex")  ?? "7CB98A"
            let herHex      = ud.string(forKey: "partnerAccentHex")  ?? "FF99BF"

            // Convert to the app's display unit here — the Live Activity renders these
            // ints verbatim, so sending raw °C while the app shows °F left them out of sync.
            let useImperial = ud.bool(forKey: "useFahrenheit")
            func disp(_ c: Double) -> Int {
                useImperial ? Int((c * 9 / 5 + 32).rounded()) : Int(c.rounded())
            }

            let attributes  = SharedWeatherAttributes(myCity: myCity, herCity: herCity)
            let dist        = haversineKm(lat1: myLat, lon1: myLon, lat2: herLat, lon2: herLon)
            let state       = SharedWeatherAttributes.ContentState(
                myTemp:       disp(myW.current.temp),
                herTemp:      disp(herW.current.temp),
                myFeelsLike:  disp(myW.current.feels_like),
                herFeelsLike: disp(herW.current.feels_like),
                myIcon:       getWeatherIcon(for: myW.current.weather.first?.icon  ?? "01d"),
                herIcon:      getWeatherIcon(for: herW.current.weather.first?.icon ?? "01d"),
                myIconCode:   myW.current.weather.first?.icon  ?? "01d",
                herIconCode:  herW.current.weather.first?.icon ?? "01d",
                myPop:        Int((myW.hourly.first?.pop  ?? 0) * 100),
                herPop:       Int((herW.hourly.first?.pop ?? 0) * 100),
                distanceKm:   dist,
                connectionBadge: "Under One Sky",
                badgeIcon:    "moon.stars.fill",
                myAccentHex:  myHex,
                herAccentHex: herHex,
                myName:       myName,
                herName:      herName
            )
            // Stale after the next expected refresh (+15 min grace), so iOS can dim
            // genuinely outdated content instead of presenting it as current.
            let interval = ud.object(forKey: "refreshIntervalMinutes") as? Int ?? 30
            let staleAfter = TimeInterval(max(3600, interval * 60 + 900))
            let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(staleAfter))
            Task {
                // Update existing activity if one is running
                if let existing = Activity<SharedWeatherAttributes>.activities.first {
                    await existing.update(content)
                    return
                }
                // Otherwise start a new one
                guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
                do {
                    _ = try Activity<SharedWeatherAttributes>.request(
                        attributes: attributes,
                        content: content,
                        pushType: nil
                    )
                } catch {
                    print("Live Activity start failed: \(error.localizedDescription)")
                }
            }
        }
    }

    func endLiveActivity() {
        if #available(iOS 16.2, *) {
            Task {
                for activity in Activity<SharedWeatherAttributes>.activities {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
    }
    
    func clearPartnerData() {
        herLat     = 0
        herLon     = 0
        herCity    = ""
        herWeather = nil
        herAQIForecast  = []
        herMinuteForecast = nil
        activeTransitDistanceKm = 0
        locationState = .standard
        UserDefaults.standard.removeObject(forKey: "lastHerLat")
        UserDefaults.standard.removeObject(forKey: "lastHerLon")
        UserDefaults.standard.removeObject(forKey: "lastHerCity")
        // Clear from widget shared defaults too
        let sharedDefaults = UserDefaults(suiteName: "group.com.ankur.LDWeather")
        sharedDefaults?.removeObject(forKey: "herLat")
        sharedDefaults?.removeObject(forKey: "herLon")
        sharedDefaults?.removeObject(forKey: "herCity")
        endLiveActivity()
    }

    func recomputeSkyMoments() {
        guard !(herLat == 0 && herLon == 0), let my = myWeather, let her = herWeather else {
            skyMoments = []; skyEvents = []; return
        }
        skyMoments = SkyMoments.upcoming(myLat: myLat, myLon: myLon, herLat: herLat, herLon: herLon,
                                         myHourly: my.hourly, herHourly: her.hourly)
        skyEvents = SkyEvents.upcoming(myLat: myLat, myLon: myLon, herLat: herLat, herLon: herLon,
                                       kp: auroraKp,
                                       myClear:  { WeatherService.nightClear(my,  at: $0) },
                                       herClear: { WeatherService.nightClear(her, at: $0) })
    }

    /// Clear or mostly clear at `date`: the hourly forecast when it reaches, else that day's summary.
    private static func nightClear(_ w: OneCallResponse, at date: Date) -> Bool? {
        if let h = SkyMoments.isClear(w.hourly, at: date) { return h }
        let t = date.timeIntervalSince1970
        guard let d = w.daily.min(by: { abs($0.dt - t) < abs($1.dt - t) }), abs(d.dt - t) <= 18 * 3600,
              let icon = d.weather.first?.icon else { return nil }
        return icon.hasPrefix("01") || icon.hasPrefix("02")
    }

    /// Pulls NOAA's Kp forecast (cached 3 h) and re-evaluates sky events when it changes.
    func refreshAuroraForecast() {
        Task { @MainActor [weak self] in
            let slots = await AuroraForecast.slots()
            guard let self, slots != self.auroraKp else { return }
            self.auroraKp = slots
            self.recomputeSkyMoments()
            self.refreshNotifications()
        }
    }

    /// Re-evaluates every local notification (see SkyNotifier).
    func refreshNotifications() { SkyNotifier.refresh(self) }
    
    func swapLocations() {
        swap(&myLat, &herLat); swap(&myLon, &herLon)
        swap(&myCity, &herCity)
        swap(&myWeather, &herWeather); swap(&myAQIForecast, &herAQIForecast)
        
        UserDefaults.standard.set(myLat, forKey: "lastMyLat")
        UserDefaults.standard.set(myLon, forKey: "lastMyLon")
        UserDefaults.standard.set(myCity, forKey: "lastMyCity")
        
        UserDefaults.standard.set(herLat, forKey: "lastHerLat")
        UserDefaults.standard.set(herLon, forKey: "lastHerLon")
        UserDefaults.standard.set(herCity, forKey: "lastHerCity")
        syncSelectedPerson()

        recomputeSkyMoments()
        updateLiveActivity()
    }
    
    func updateCityDirect(cityName: String, lat: Double, lon: Double, isMe: Bool, suppressPicker: Bool = false) async {
        if isMe {
            self.isManualLocationSet = true
            self.myLat = lat; self.myLon = lon; self.myCity = cityName
            UserDefaults.standard.set(lat, forKey: "lastMyLat")
            UserDefaults.standard.set(lon, forKey: "lastMyLon")
            UserDefaults.standard.set(cityName, forKey: "lastMyCity")
            if !UserDefaults.standard.bool(forKey: "pauseLocationSharing") {
                await PartnerLocationService.shared.pushMyLocation(lat: lat, lon: lon, cityName: cityName)
            }
        } else {
            self.herLat = lat; self.herLon = lon; self.herCity = cityName
            UserDefaults.standard.set(lat, forKey: "lastHerLat")
            UserDefaults.standard.set(lon, forKey: "lastHerLon")
            UserDefaults.standard.set(cityName, forKey: "lastHerCity")
            syncSelectedPerson()
        }
        // Manual city change — reset transit state so the distance comparison starts fresh
        activeTransitDistanceKm = 0
        locationState = .standard
        // Skip partner CloudKit fetch — user just set the partner location manually
        await fetchAllData(skipPartnerFetch: !isMe)
    }

    func updateCity(cityName: String, isMe: Bool, suppressPicker: Bool = false) async {
        // CLGeocoder handles city/country names far more reliably than MKLocalSearch
        let placemarks = try? await CLGeocoder().geocodeAddressString(cityName)
        guard let p = placemarks?.first, let loc = p.location else { return }
        let coord = loc.coordinate
        let displayName: String = {
            if let locality = p.locality, !locality.isEmpty { return locality }
            if let area = p.administrativeArea, !area.isEmpty { return area }
            if let country = p.country, !country.isEmpty { return country }
            return cityName
        }()
        if isMe {
            self.isManualLocationSet = true
            self.myLat = coord.latitude; self.myLon = coord.longitude; self.myCity = displayName
            UserDefaults.standard.set(coord.latitude,  forKey: "lastMyLat")
            UserDefaults.standard.set(coord.longitude, forKey: "lastMyLon")
            UserDefaults.standard.set(displayName,     forKey: "lastMyCity")
            if !UserDefaults.standard.bool(forKey: "pauseLocationSharing") {
                await PartnerLocationService.shared.pushMyLocation(lat: coord.latitude, lon: coord.longitude, cityName: displayName)
            }
        } else {
            self.herLat = coord.latitude; self.herLon = coord.longitude; self.herCity = displayName
            UserDefaults.standard.set(coord.latitude,  forKey: "lastHerLat")
            UserDefaults.standard.set(coord.longitude, forKey: "lastHerLon")
            UserDefaults.standard.set(displayName,     forKey: "lastHerCity")
            syncSelectedPerson()
        }
        // Manual city change — reset transit state so the distance comparison starts fresh
        activeTransitDistanceKm = 0
        locationState = .standard
        // Skip partner CloudKit fetch — user just set the partner location manually
        await fetchAllData(skipPartnerFetch: !isMe)
    }

    func confirmSourceAndFetch(isMe: Bool, source: String) async { await fetchAllData() }
    
    func addRecentSearch(_ query: String) {
        var searches = recentSearches
        searches.removeAll { $0 == query }
        searches.insert(query, at: 0)
        if searches.count > 20 { searches = Array(searches.prefix(20)) }
        recentSearches = searches
        UserDefaults.standard.set(searches, forKey: "recentSearches")
    }

    func toggleFavorite(_ query: String) {
        var favs = favoriteLocations
        if favs.contains(query) {
            favs.removeAll { $0 == query }
        } else {
            favs.append(query)
        }
        favoriteLocations = favs
        UserDefaults.standard.set(favs, forKey: "favoriteLocations")
    }

    func clearRecentSearches() {
        recentSearches.removeAll()
        UserDefaults.standard.removeObject(forKey: "recentSearches")
    }
    
    func removeRecentSearch(_ query: String) {
        var searches = recentSearches
        searches.removeAll { $0 == query }
        recentSearches = searches
        UserDefaults.standard.set(searches, forKey: "recentSearches")
    }    
    // MARK: Background refresh
    // Submits a BGAppRefreshTask so the Live Activity / widget keep updating while
    // the app is suspended (e.g. overnight on the Lock Screen). The task handler is
    // registered in AppDelegate; each run fetches fresh weather (which also updates
    // the Live Activity and reloads widget timelines) and chains the next request.
    static let refreshTaskID = "com.ankur.LDWeather.refresh"

    func scheduleBackgroundRefresh() {
        let minutes = UserDefaults.standard.object(forKey: "refreshIntervalMinutes") as? Int ?? 30
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshTaskID)
        guard minutes > 0 else { return }   // 0 = user chose "Off"
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: TimeInterval(minutes * 60))
        try? BGTaskScheduler.shared.submit(request)
    }

    // One-time BGTask registration. Registration must precede any submit() and must
    // happen before app launch finishes — the first WeatherService is created as an
    // AppDelegate stored property (during launch), so registering from init satisfies
    // both. The handler targets whichever instance registered most recently.
    private static weak var bgRefreshTarget: WeatherService?
    private static var bgRefreshRegistered = false

    static func registerBackgroundRefreshIfNeeded(target: WeatherService) {
        bgRefreshTarget = target
        guard !bgRefreshRegistered else { return }
        bgRefreshRegistered = true
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refreshTaskID, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false); return
            }
            let work = Task { @MainActor in
                guard let service = WeatherService.bgRefreshTarget else { return }
                service.scheduleBackgroundRefresh()   // chain the next run first
                await service.fetchAllData()
            }
            refresh.expirationHandler = { work.cancel() }
            Task {
                _ = await work.result
                refresh.setTaskCompleted(success: !work.isCancelled)
            }
        }
    }
}

// MARK: - LOCATION MANAGER
class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    @Published var location: CLLocation?
    @Published var authorizationStatus: CLAuthorizationStatus

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func requestLocation() {
        if authorizationStatus == .notDetermined {
            manager.requestAlwaysAuthorization()
        } else if authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways {
            manager.requestLocation()
        }
    }

    func startSignificantLocationMonitoring() {
        guard authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways else { return }
        manager.startMonitoringSignificantLocationChanges()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways {
            manager.requestLocation()
            manager.startMonitoringSignificantLocationChanges()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        self.location = location
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location manager failed: \(error.localizedDescription)")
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

// MARK: - SYSTEM DEFAULTS HELPERS
func getWeatherIcon(for iconCode: String) -> String {
    switch iconCode {
    case "01d": return "sun.max.fill"
    case "01n": return "moon.stars.fill"
    case "02d": return "cloud.sun.fill"
    case "02n": return "cloud.moon.fill"
    case "03d", "03n", "04d", "04n": return "cloud.fill"
    case "09d", "09n": return "cloud.heavyrain.fill"
    case "10d": return "cloud.sun.rain.fill"
    case "10n": return "cloud.moon.rain.fill"
    case "11d", "11n": return "cloud.bolt.rain.fill"
    case "13d", "13n": return "snowflake"
    case "50d", "50n": return "cloud.fog.fill"
    default: return "cloud.fill"
    }
}
