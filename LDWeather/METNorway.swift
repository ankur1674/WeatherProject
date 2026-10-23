import Foundation

// MARK: - MET NORWAY (yr.no) ADAPTER
// Locationforecast 2.0 "complete", mapped into OneCallResponse. MET's terms forbid
// apps calling api.met.no from every device, so requests go through the Cloudflare
// worker (route: /met-norway), which sets the required User-Agent and caches per
// MET's Expires header. Data is CC BY 4.0 — credited in Settings.
//
// Gaps vs other sources: no visibility anywhere; precipitation probability and gusts
// only in the Nordics; hourly steps for ~2.5 days, then 6-hourly (expanded below).

private let metProxyURL = "https://worker.ankurdeshpande10.workers.dev/met-norway"
private let metProxyToken = "oursky-secret-2026"

private struct METResponse: Decodable {
    struct Props: Decodable { let timeseries: [Step] }
    struct Step: Decodable { let time: String; let data: StepData }
    struct StepData: Decodable {
        let instant: Instant
        let next_1_hours: Period?
        let next_6_hours: Period?
    }
    struct Instant: Decodable { let details: Details }
    struct Details: Decodable {
        let air_temperature: Double?
        let apparent_air_temperature: Double?
        let relative_humidity: Double?
        let wind_speed: Double?
        let wind_speed_of_gust: Double?
        let wind_from_direction: Double?
        let dew_point_temperature: Double?
        let air_pressure_at_sea_level: Double?
        let ultraviolet_index_clear_sky: Double?
    }
    struct Period: Decodable { let summary: Summary?; let details: PeriodDetails? }
    struct Summary: Decodable { let symbol_code: String }
    struct PeriodDetails: Decodable {
        let precipitation_amount: Double?
        let probability_of_precipitation: Double?
    }
    let properties: Props
}

/// One hour of forecast after expanding MET's mixed 1h / 6h steps.
private struct METHour {
    let dt: TimeInterval
    let temp: Double
    let feels: Double
    let humidity: Double?
    let windKmh: Double
    let windDeg: Double?
    let gustKmh: Double?
    let dewPoint: Double?
    let pressure: Double?
    let uvClearSky: Double?
    let symbol: String
    let precipMM: Double?
    let pop: Double?          // 0…1
}

extension WeatherService {

    static func staticFetchMETNorway(lat: Double, lon: Double, timeZone: TimeZone?) async throws -> OneCallResponse {
        var comps = URLComponents(string: metProxyURL)!
        comps.queryItems = [
            .init(name: "lat", value: String(format: "%.4f", lat)),   // MET rejects > 4 decimals
            .init(name: "lon", value: String(format: "%.4f", lon)),
        ]
        guard let url = comps.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.setValue(metProxyToken, forHTTPHeaderField: "X-App-Token")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let met = try JSONDecoder().decode(METResponse.self, from: data)

        // Without a resolved zone, approximate from longitude so days still split sensibly.
        let tz = timeZone ?? TimeZone(secondsFromGMT: Int((lon / 15).rounded()) * 3600) ?? TimeZone(identifier: "UTC")!
        let hours = expandHours(met.properties.timeseries)
        let now = Date().timeIntervalSince1970
        let upcoming = hours.filter { $0.dt >= now - 3600 }
        guard let first = upcoming.first else { throw URLError(.cannotParseResponse) }

        func isDay(_ dt: TimeInterval) -> Bool {
            SunMath.altitudeDegrees(lat: lat, lon: lon, at: Date(timeIntervalSince1970: dt)) > -0.833
        }
        func describe(_ h: METHour) -> WeatherDescription {
            WeatherDescription(description: metDescription(h.symbol), icon: metIcon(h.symbol, isDay: isDay(h.dt)))
        }

        let hourlyWeather: [HourlyWeather] = upcoming.prefix(168).map { h in
            HourlyWeather(dt: h.dt, temp: h.temp, feels_like: h.feels, pop: h.pop,
                          wind_speed: h.windKmh, wind_deg: h.windDeg, wind_gust: h.gustKmh,
                          dew_point: h.dewPoint, weather: [describe(h)],
                          visibility: nil, precip_mm: h.precipMM)
        }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let today = cal.startOfDay(for: Date())
        var dailyWeather: [DailyWeather] = []
        for offset in 0..<7 {
            guard let start = cal.date(byAdding: .day, value: offset, to: today),
                  let end = cal.date(byAdding: .day, value: 1, to: start) else { break }
            let day = upcoming.filter { $0.dt >= start.timeIntervalSince1970 && $0.dt < end.timeIntervalSince1970 }
            guard !day.isEmpty else { break }

            let precip = day.compactMap(\.precipMM).reduce(0, +)
            // Wet day → its most common wet symbol; otherwise the most common daytime one.
            let wet = day.filter { metIsWet($0.symbol) }
            let daylight = day.filter { isDay($0.dt) }
            let pool = precip >= 1 && !wet.isEmpty ? wet : (daylight.isEmpty ? day : daylight)
            let counts = Dictionary(grouping: pool, by: { metIcon($0.symbol, isDay: true) })
            let rep = counts.max { $0.value.count < $1.value.count }?.value.first ?? day[0]

            let sun = sunTimes(lat: lat, lon: lon, dayStart: start.timeIntervalSince1970)
            let temps = day.map(\.temp)
            let hums = day.compactMap(\.humidity)
            dailyWeather.append(DailyWeather(
                dt:            start.timeIntervalSince1970,
                sunrise:       sun.rise,
                sunset:        sun.set,
                temp:          DailyTemp(min: temps.min()!, max: temps.max()!, day: temps.max()!),
                pop:           day.compactMap(\.pop).max(),
                wind_speed:    day.map(\.windKmh).max() ?? 0,
                uvi:           day.compactMap(\.uvClearSky).max() ?? 0,   // clear-sky UV: an upper bound
                humidity:      hums.isEmpty ? 0 : Int((hums.reduce(0, +) / Double(hums.count)).rounded()),
                moon_phase:    nil, moonrise: nil, moonset: nil,          // filled by injectLocalMoon
                weather:       [WeatherDescription(description: metDescription(rep.symbol),
                                                   icon: metIcon(rep.symbol, isDay: true))],
                precip_mm:     precip,
                wind_gust_max: day.compactMap(\.gustKmh).max()
            ))
        }

        let currentWeather = CurrentWeather(
            dt:         now,
            sunrise:    dailyWeather.first?.sunrise,
            sunset:     dailyWeather.first?.sunset,
            temp:       first.temp,
            feels_like: first.feels,
            wind_speed: first.windKmh,
            weather:    [describe(first)],
            pressure:   first.pressure,
            visibility: nil,
            humidity:   first.humidity.map { Int($0.rounded()) },
            uvi:        first.uvClearSky
        )

        return OneCallResponse(lat: lat, lon: lon, timezone: tz.identifier,
                               timezone_offset: tz.secondsFromGMT(), current: currentWeather,
                               hourly: hourlyWeather, daily: dailyWeather, alerts: nil)
    }

    // MARK: Hour expansion
    // Hourly steps pass through. A 6-hourly step becomes six hours: instant values
    // interpolated toward the next step, the period's symbol, precip spread evenly.
    private static func expandHours(_ steps: [METResponse.Step]) -> [METHour] {
        let iso = ISO8601DateFormatter()
        var out: [METHour] = []
        for (i, step) in steps.enumerated() {
            guard let t = iso.date(from: step.time)?.timeIntervalSince1970 else { continue }
            let a = step.data.instant.details
            guard let temp = a.air_temperature else { continue }

            func hour(at dt: TimeInterval, _ f: Double, _ b: METResponse.Details?, _ period: METResponse.Period, spread: Double) -> METHour {
                func lerp(_ x: Double?, _ y: Double?) -> Double? {
                    guard let x else { return nil }
                    guard let y else { return x }
                    return x + (y - x) * f
                }
                let tmp = lerp(temp, b?.air_temperature) ?? temp
                return METHour(
                    dt: dt,
                    temp: tmp,
                    feels: lerp(a.apparent_air_temperature, b?.apparent_air_temperature) ?? tmp,
                    humidity: lerp(a.relative_humidity, b?.relative_humidity),
                    windKmh: (lerp(a.wind_speed, b?.wind_speed) ?? 0) * 3.6,
                    windDeg: a.wind_from_direction,
                    gustKmh: lerp(a.wind_speed_of_gust, b?.wind_speed_of_gust).map { $0 * 3.6 },
                    dewPoint: lerp(a.dew_point_temperature, b?.dew_point_temperature),
                    pressure: lerp(a.air_pressure_at_sea_level, b?.air_pressure_at_sea_level),
                    uvClearSky: lerp(a.ultraviolet_index_clear_sky, b?.ultraviolet_index_clear_sky),
                    symbol: period.summary?.symbol_code ?? "cloudy",
                    precipMM: period.details?.precipitation_amount.map { $0 / spread },
                    pop: period.details?.probability_of_precipitation.map { $0 / 100 }
                )
            }

            if let p1 = step.data.next_1_hours {
                out.append(hour(at: t, 0, nil, p1, spread: 1))
            } else if let p6 = step.data.next_6_hours {
                let next = i + 1 < steps.count ? steps[i + 1].data.instant.details : nil
                for k in 0..<6 {
                    out.append(hour(at: t + Double(k) * 3600, Double(k) / 6, next, p6, spread: 6))
                }
            }
        }
        return out
    }

    // MARK: Sun times
    // MET has no sunrise/sunset; find the -0.833° altitude crossings in 10-min steps.
    private static func sunTimes(lat: Double, lon: Double, dayStart: TimeInterval) -> (rise: TimeInterval?, set: TimeInterval?) {
        let h0 = -0.833
        func alt(_ t: TimeInterval) -> Double {
            SunMath.altitudeDegrees(lat: lat, lon: lon, at: Date(timeIntervalSince1970: t))
        }
        var rise: TimeInterval?, set: TimeInterval?
        var t = dayStart, prev = alt(t)
        while t < dayStart + 86_400 {
            let t1 = t + 600, cur = alt(t1)
            if (prev < h0) != (cur < h0) {
                let crossing = t + 600 * (h0 - prev) / (cur - prev)
                if cur > prev { rise = rise ?? crossing } else { set = set ?? crossing }
            }
            t = t1; prev = cur
        }
        return (rise, set)
    }

    // MARK: Symbols
    private static func metBase(_ symbol: String) -> String {
        symbol.replacingOccurrences(of: "_polartwilight", with: "")
              .replacingOccurrences(of: "_night", with: "")
              .replacingOccurrences(of: "_day", with: "")
    }

    private static func metIsWet(_ symbol: String) -> Bool {
        let b = metBase(symbol)
        return ["rain", "sleet", "snow", "thunder"].contains { b.contains($0) }
    }

    // Maps MET symbol codes onto the OpenWeather-style icon codes the UI uses.
    private static func metIcon(_ symbol: String, isDay: Bool) -> String {
        let d = isDay ? "d" : "n"
        let b = metBase(symbol)
        if b.contains("thunder")                     { return "11\(d)" }
        if b.contains("snow") || b.contains("sleet") { return "13\(d)" }
        if b.contains("showers")                     { return "09\(d)" }
        if b.contains("rain")                        { return "10\(d)" }
        switch b {
        case "clearsky", "fair": return "01\(d)"
        case "partlycloudy":     return "02\(d)"
        case "fog":              return "50\(d)"
        default:                 return "03\(d)"
        }
    }

    // "lightrainshowersandthunder" → "light rain showers and thunder"
    private static func metDescription(_ symbol: String) -> String {
        var b = metBase(symbol)
        switch b {
        case "clearsky":     return "clear sky"
        case "fair":         return "mainly clear"
        case "partlycloudy": return "partly cloudy"
        case "cloudy":       return "cloudy"
        case "fog":          return "fog"
        default: break
        }
        var words: [String] = []
        for prefix in ["heavy", "light"] where b.hasPrefix(prefix) {
            words.append(prefix); b.removeFirst(prefix.count)
        }
        let thunder = b.hasSuffix("andthunder")
        if thunder { b.removeLast("andthunder".count) }
        let showers = b.hasSuffix("showers")
        if showers { b.removeLast("showers".count) }
        words.append(b)
        if showers { words.append("showers") }
        if thunder { words.append("and thunder") }
        return words.joined(separator: " ")
    }
}
