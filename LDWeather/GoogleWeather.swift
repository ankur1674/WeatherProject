import Foundation

// MARK: - GOOGLE WEATHER (Maps Platform) ADAPTER
// Fetches current / hourly / daily / alerts from Google's Weather API and maps
// them into the shared OneCallResponse shape. Requests go through the Cloudflare
// worker (route: /google-weather/...), which holds the Maps Platform key — the key
// is never shipped in the app. Main app only; widget + watch stay on Open-Meteo.

private let googleProxyBase = "https://worker.ankurdeshpande10.workers.dev/google-weather/"
private let googleProxyToken = "oursky-secret-2026"

// Hourly pages are capped at 24 by the API, so 168h = 7 billable requests per location.
private let googleHourlyHours = 168
private let googleDailyDays = 7

// MARK: Response models
nonisolated private struct GWValue: Decodable { let value: Double? }
nonisolated private struct GWTemp: Decodable { let degrees: Double? }
nonisolated private struct GWText: Decodable { let text: String? }
nonisolated private struct GWCondition: Decodable {
    let type: String?
    let description: GWText?
}
nonisolated private struct GWPrecip: Decodable {
    struct Probability: Decodable { let percent: Double? }
    struct QPF: Decodable { let quantity: Double? }
    let probability: Probability?
    let qpf: QPF?
}
nonisolated private struct GWWind: Decodable {
    struct Direction: Decodable { let degrees: Double? }
    let direction: Direction?
    let speed: GWValue?
    let gust: GWValue?
}
nonisolated private struct GWVisibility: Decodable { let distance: Double? }
nonisolated private struct GWPressure: Decodable { let meanSeaLevelMillibars: Double? }
nonisolated private struct GWTimeZone: Decodable { let id: String? }
nonisolated private struct GWInterval: Decodable { let startTime: String?; let endTime: String? }

nonisolated private struct GWCurrent: Decodable {
    let timeZone: GWTimeZone?
    let isDaytime: Bool?
    let weatherCondition: GWCondition?
    let temperature: GWTemp?
    let feelsLikeTemperature: GWTemp?
    let relativeHumidity: Int?
    let uvIndex: Double?
    let airPressure: GWPressure?
    let wind: GWWind?
    let visibility: GWVisibility?
}

nonisolated private struct GWHour: Decodable {
    let interval: GWInterval?
    let isDaytime: Bool?
    let weatherCondition: GWCondition?
    let temperature: GWTemp?
    let feelsLikeTemperature: GWTemp?
    let dewPoint: GWTemp?
    let precipitation: GWPrecip?
    let wind: GWWind?
    let visibility: GWVisibility?
}
nonisolated private struct GWHoursPage: Decodable {
    let forecastHours: [GWHour]?
    let timeZone: GWTimeZone?
    let nextPageToken: String?
}

nonisolated private struct GWDay: Decodable {
    struct DisplayDate: Decodable { let year: Int; let month: Int; let day: Int }
    struct Part: Decodable {
        let weatherCondition: GWCondition?
        let precipitation: GWPrecip?
        let wind: GWWind?
        let uvIndex: Double?
        let relativeHumidity: Int?
    }
    struct SunEvents: Decodable { let sunriseTime: String?; let sunsetTime: String? }
    let displayDate: DisplayDate?
    let daytimeForecast: Part?
    let nighttimeForecast: Part?
    let maxTemperature: GWTemp?
    let minTemperature: GWTemp?
    let sunEvents: SunEvents?
}
nonisolated private struct GWDaysPage: Decodable {
    let forecastDays: [GWDay]?
    let timeZone: GWTimeZone?
    let nextPageToken: String?
}

nonisolated private struct GWAlert: Decodable {
    struct Source: Decodable { let name: String? }
    let alertTitle: GWText?
    let description: String?
    let startTime: String?
    let expirationTime: String?
    let dataSource: Source?
}
nonisolated private struct GWAlertsPage: Decodable { let weatherAlerts: [GWAlert]? }

extension WeatherService {

    static func staticFetchGoogle(lat: Double, lon: Double) async throws -> OneCallResponse {
        let loc: [URLQueryItem] = [
            .init(name: "location.latitude", value: "\(lat)"),
            .init(name: "location.longitude", value: "\(lon)"),
        ]
        let metric = URLQueryItem(name: "unitsSystem", value: "METRIC")

        async let currentFetch = googleGet(GWCurrent.self, path: "v1/currentConditions:lookup", query: loc + [metric])
        async let hoursFetch = googlePagedHours(loc + [metric, .init(name: "hours", value: "\(googleHourlyHours)"), .init(name: "pageSize", value: "24")])
        async let daysFetch = googlePagedDays(loc + [metric, .init(name: "days", value: "\(googleDailyDays)"), .init(name: "pageSize", value: "\(googleDailyDays)")])
        // Alert coverage varies by country — a failure here shouldn't sink the forecast.
        async let alertsFetch = try? googleGet(GWAlertsPage.self, path: "v1/publicAlerts:lookup", query: loc)

        let cur = try await currentFetch
        let (hours, hoursTZ) = try await hoursFetch
        let (days, daysTZ) = try await daysFetch
        let alertsPage = await alertsFetch

        let tzID = cur.timeZone?.id ?? hoursTZ ?? daysTZ ?? "UTC"
        let tz = TimeZone(identifier: tzID) ?? TimeZone(identifier: "UTC")!

        let firstSun = days.first?.sunEvents
        let currentWeather = CurrentWeather(
            dt:         Date().timeIntervalSince1970,
            sunrise:    rfc3339(firstSun?.sunriseTime),
            sunset:     rfc3339(firstSun?.sunsetTime),
            temp:       cur.temperature?.degrees ?? 0,
            feels_like: cur.feelsLikeTemperature?.degrees ?? cur.temperature?.degrees ?? 0,
            wind_speed: cur.wind?.speed?.value ?? 0,
            weather:    [describe(cur.weatherCondition, isDay: cur.isDaytime ?? true)],
            pressure:   cur.airPressure?.meanSeaLevelMillibars,
            visibility: cur.visibility?.distance.map { $0 * 1000 },   // km → m
            humidity:   cur.relativeHumidity,
            uvi:        cur.uvIndex
        )

        let now = Date().timeIntervalSince1970
        let hourlyWeather: [HourlyWeather] = hours.compactMap { h in
            guard let dt = rfc3339(h.interval?.startTime), dt >= now - 3600,
                  let temp = h.temperature?.degrees else { return nil }
            return HourlyWeather(
                dt:         dt,
                temp:       temp,
                feels_like: h.feelsLikeTemperature?.degrees ?? temp,
                pop:        h.precipitation?.probability?.percent.map { $0 / 100 },
                wind_speed: h.wind?.speed?.value ?? 0,
                wind_deg:   h.wind?.direction?.degrees,
                wind_gust:  h.wind?.gust?.value,
                dew_point:  h.dewPoint?.degrees,
                weather:    [describe(h.weatherCondition, isDay: h.isDaytime ?? true)],
                visibility: h.visibility?.distance.map { $0 * 1000 },
                precip_mm:  h.precipitation?.qpf?.quantity
            )
        }

        // Google's day interval runs 7am→7am local, so anchor dt to local midnight
        // of displayDate to line up with the other sources.
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let dailyWeather: [DailyWeather] = days.prefix(googleDailyDays).compactMap { d in
            guard let dd = d.displayDate,
                  let midnight = cal.date(from: DateComponents(year: dd.year, month: dd.month, day: dd.day)),
                  let hi = d.maxTemperature?.degrees, let lo = d.minTemperature?.degrees else { return nil }
            let day = d.daytimeForecast, night = d.nighttimeForecast
            let pops = [day?.precipitation?.probability?.percent, night?.precipitation?.probability?.percent].compactMap { $0 }
            let qpfs = [day?.precipitation?.qpf?.quantity, night?.precipitation?.qpf?.quantity].compactMap { $0 }
            let gusts = [day?.wind?.gust?.value, night?.wind?.gust?.value].compactMap { $0 }
            return DailyWeather(
                dt:            midnight.timeIntervalSince1970,
                sunrise:       rfc3339(d.sunEvents?.sunriseTime),
                sunset:        rfc3339(d.sunEvents?.sunsetTime),
                temp:          DailyTemp(min: lo, max: hi, day: hi),
                pop:           pops.max().map { $0 / 100 },
                wind_speed:    max(day?.wind?.speed?.value ?? 0, night?.wind?.speed?.value ?? 0),
                uvi:           day?.uvIndex ?? 0,
                humidity:      day?.relativeHumidity ?? night?.relativeHumidity ?? 0,
                moon_phase:    nil, moonrise: nil, moonset: nil,   // filled by injectLocalMoon
                weather:       [describe(day?.weatherCondition ?? night?.weatherCondition, isDay: true)],
                precip_mm:     qpfs.isEmpty ? nil : qpfs.reduce(0, +),
                wind_gust_max: gusts.max()
            )
        }

        let alerts: [AlertWeather]? = alertsPage?.weatherAlerts?.compactMap { a in
            guard let start = rfc3339(a.startTime) else { return nil }
            return AlertWeather(
                sender_name: a.dataSource?.name ?? "Google",
                event:       a.alertTitle?.text ?? "Weather alert",
                start:       start,
                end:         rfc3339(a.expirationTime) ?? start,
                description: a.description ?? a.alertTitle?.text ?? ""
            )
        }

        return OneCallResponse(lat: lat, lon: lon, timezone: tz.identifier,
                               timezone_offset: tz.secondsFromGMT(), current: currentWeather,
                               hourly: Array(hourlyWeather.prefix(168)), daily: dailyWeather,
                               alerts: alerts)
    }

    // MARK: Networking
    private static func googleGet<T: Decodable>(_ type: T.Type, path: String, query: [URLQueryItem]) async throws -> T {
        var comps = URLComponents(string: googleProxyBase + path)
        comps?.queryItems = query
        guard let url = comps?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(googleProxyToken, forHTTPHeaderField: "X-App-Token")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private static func googlePagedHours(_ query: [URLQueryItem]) async throws -> ([GWHour], String?) {
        var all: [GWHour] = [], token: String? = nil, tz: String? = nil
        repeat {
            let q = query + (token.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            let page = try await googleGet(GWHoursPage.self, path: "v1/forecast/hours:lookup", query: q)
            all += page.forecastHours ?? []
            tz = tz ?? page.timeZone?.id
            token = page.nextPageToken?.isEmpty == false ? page.nextPageToken : nil
        } while token != nil && all.count < googleHourlyHours
        return (all, tz)
    }

    private static func googlePagedDays(_ query: [URLQueryItem]) async throws -> ([GWDay], String?) {
        var all: [GWDay] = [], token: String? = nil, tz: String? = nil
        repeat {
            let q = query + (token.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            let page = try await googleGet(GWDaysPage.self, path: "v1/forecast/days:lookup", query: q)
            all += page.forecastDays ?? []
            tz = tz ?? page.timeZone?.id
            token = page.nextPageToken?.isEmpty == false ? page.nextPageToken : nil
        } while token != nil && all.count < googleDailyDays
        return (all, tz)
    }

    // MARK: Mapping helpers
    // Google timestamps carry up to 9 fractional digits, which ISO8601DateFormatter
    // rejects — drop the fraction before parsing.
    private static func rfc3339(_ s: String?) -> TimeInterval? {
        guard var s else { return nil }
        if let dot = s.firstIndex(of: ".") {
            let end = s[dot...].firstIndex(where: { $0 == "Z" || $0 == "+" || $0 == "-" }) ?? s.endIndex
            s.removeSubrange(dot..<end)
        }
        return ISO8601DateFormatter().date(from: s)?.timeIntervalSince1970
    }

    private static func describe(_ c: GWCondition?, isDay: Bool) -> WeatherDescription {
        WeatherDescription(description: c?.description?.text ?? "Unknown",
                           icon: googleIcon(c?.type ?? "", isDay: isDay))
    }

    // Maps WeatherCondition.Type onto the OpenWeather-style icon codes the UI uses.
    private static func googleIcon(_ type: String, isDay: Bool) -> String {
        let d = isDay ? "d" : "n"
        switch type {
        case "CLEAR", "MOSTLY_CLEAR":                    return "01\(d)"
        case "PARTLY_CLOUDY":                            return "02\(d)"
        case "MOSTLY_CLOUDY", "CLOUDY", "WINDY":         return "03\(d)"
        case _ where type.contains("THUNDER"):           return "11\(d)"
        case _ where type.contains("SNOW") || type.contains("HAIL"):
                                                         return "13\(d)"
        case _ where type.contains("SHOWER"), "LIGHT_RAIN":
                                                         return "09\(d)"
        case _ where type.contains("RAIN"):              return "10\(d)"
        default:                                         return "03\(d)"
        }
    }
}
