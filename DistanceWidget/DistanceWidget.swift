import WidgetKit
import SwiftUI

/// MARK: - WIDGET NETWORK MODELS (Immune to decimal crashes)
struct WidgetWeatherResponse: Codable {
    let main: WidgetMain
    let weather: [WidgetWeather]
    let wind: WidgetWind
}
struct WidgetMain: Codable { let temp: Double; let feels_like: Double }
struct WidgetWeather: Codable { let icon: String }
struct WidgetWind: Codable { let speed: Double }

// Open-Meteo current weather response
private struct OMWidgetResponse: Codable {
    let current: OMWidgetCurrent
}
private struct OMWidgetCurrent: Codable {
    let temperature_2m: Double
    let apparent_temperature: Double
    let wind_speed_10m: Double
    let weather_code: Int
}

// Forecast endpoint — for rain probability (pop)
struct WidgetForecastResponse: Codable {
    let list: [WidgetForecastItem]
}
struct WidgetForecastItem: Codable {
    let pop: Double?
}

// AQI endpoint — Open-Meteo US AQI (0–500)
struct WidgetAQIResponse: Codable {
    let current: WidgetAQICurrent
}
struct WidgetAQICurrent: Codable {
    let us_aqi: Double?
}

// MARK: - DATA MODEL
struct WeatherEntry: TimelineEntry {
    let date: Date
    let myCity: String
    let herCity: String
    let myTemp: Int
    let herTemp: Int
    let myIcon: String      // SF Symbol name — for display
    let herIcon: String
    let myIconCode: String  // Raw OWM code e.g. "04d" — for background color
    let herIconCode: String
    let myFeelsLike: Int
    let herFeelsLike: Int
    let myPop: Int
    let herPop: Int
    let myWind: Int
    let herWind: Int
    let myAQI: Int
    let herAQI: Int
}

// MARK: - PROVIDER
struct WeatherProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeatherEntry {
        WeatherEntry(date: Date(), myCity: "Mississauga", herCity: "Chicago", myTemp: 2, herTemp: 7, myIcon: "cloud.fill", herIcon: "sun.max.fill", myIconCode: "04d", herIconCode: "01d", myFeelsLike: -3, herFeelsLike: 4, myPop: 0, herPop: 68, myWind: 18, herWind: 24, myAQI: 1, herAQI: 2)
    }

    func getSnapshot(in context: Context, completion: @escaping (WeatherEntry) -> ()) {
        let d = UserDefaults(suiteName: "group.com.ankur.LDWeather")
        let myCity = d?.string(forKey: "myCity") ?? ""
        guard !myCity.isEmpty else {
            completion(placeholder(in: context))
            return
        }
        completion(WeatherEntry(
            date: Date(),
            myCity: myCity,
            herCity: d?.string(forKey: "herCity") ?? "Their City",
            myTemp:       d?.integer(forKey: "myTemp")      ?? 0,
            herTemp:      d?.integer(forKey: "herTemp")     ?? 0,
            myIcon:       getWeatherIcon(for: d?.string(forKey: "myIconCode")  ?? "01d"),
            herIcon:      getWeatherIcon(for: d?.string(forKey: "herIconCode") ?? "01d"),
            myIconCode:   d?.string(forKey: "myIconCode")   ?? "01d",
            herIconCode:  d?.string(forKey: "herIconCode")  ?? "01d",
            myFeelsLike:  d?.integer(forKey: "myFeelsLike") ?? 0,
            herFeelsLike: d?.integer(forKey: "herFeelsLike") ?? 0,
            myPop:        d?.integer(forKey: "myPop")       ?? 0,
            herPop:       d?.integer(forKey: "herPop")      ?? 0,
            myWind:       d?.integer(forKey: "myWind")      ?? 0,
            herWind:      d?.integer(forKey: "herWind")     ?? 0,
            myAQI:        d?.integer(forKey: "myAQI")       ?? 1,
            herAQI:       d?.integer(forKey: "herAQI")      ?? 1
        ))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherEntry>) -> ()) {
        Task {
            let d = UserDefaults(suiteName: "group.com.ankur.LDWeather")
            
            // 1. Read cities, coords, and weather source from App Group
            let myCity    = d?.string(forKey: "myCity")  ?? "My City"
            let herCity   = d?.string(forKey: "herCity") ?? "Their City"
            let myLat     = d?.double(forKey: "myLat")   ?? 0.0
            let myLon     = d?.double(forKey: "myLon")   ?? 0.0
            let herLat    = d?.double(forKey: "herLat")  ?? 0.0
            let herLon    = d?.double(forKey: "herLon")  ?? 0.0
            let mySource  = d?.string(forKey: "myWeatherSource")  ?? "open_weather"
            let herSource = d?.string(forKey: "herWeatherSource") ?? "open_weather"

            // 2. Fetch using same source as the main app.
            // WeatherKit cannot run in a widget extension — falls back to OWM.
            async let myData = mySource == "open_meteo"
                ? fetchWidgetOpenMeteo(lat: myLat, lon: myLon)
                : fetchWidgetWeather(lat: myLat,  lon: myLon)
            async let herData = herSource == "open_meteo"
                ? fetchWidgetOpenMeteo(lat: herLat, lon: herLon)
                : fetchWidgetWeather(lat: herLat, lon: herLon)
            async let myPopData = fetchWidgetPop(lat: myLat,  lon: myLon)
            async let herPopData = fetchWidgetPop(lat: herLat, lon: herLon)
            async let myAQIData  = fetchWidgetAQI(lat: myLat,  lon: myLon)
            async let herAQIData = fetchWidgetAQI(lat: herLat, lon: herLon)

            let myResult   = await myData
            let herResult  = await herData
            let myPop      = await myPopData
            let herPop     = await herPopData
            let myAQIVal   = await myAQIData
            let herAQIVal  = await herAQIData

            // Build entry — fresh data with cached fallback if offline
            let entry = WeatherEntry(
                date: Date(),
                myCity: myCity,
                herCity: herCity,
                myTemp:       myResult?.temp       ?? d?.integer(forKey: "myTemp")       ?? 0,
                herTemp:      herResult?.temp      ?? d?.integer(forKey: "herTemp")      ?? 0,
                myIcon:       getWeatherIcon(for: myResult?.icon  ?? d?.string(forKey: "myIconCode")  ?? "01d"),
                herIcon:      getWeatherIcon(for: herResult?.icon ?? d?.string(forKey: "herIconCode") ?? "01d"),
                myIconCode:   myResult?.icon  ?? d?.string(forKey: "myIconCode")  ?? "01d",
                herIconCode:  herResult?.icon ?? d?.string(forKey: "herIconCode") ?? "01d",
                myFeelsLike:  myResult?.feelsLike  ?? d?.integer(forKey: "myFeelsLike")  ?? 0,
                herFeelsLike: herResult?.feelsLike ?? d?.integer(forKey: "herFeelsLike") ?? 0,
                myPop:        myPop,
                herPop:       herPop,
                myWind:       myResult?.wind       ?? d?.integer(forKey: "myWind")       ?? 0,
                herWind:      herResult?.wind      ?? d?.integer(forKey: "herWind")      ?? 0,
                myAQI:        myAQIVal,
                herAQI:       herAQIVal
            )

            // Refresh every 30 minutes
            let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date())!
            completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
        }
    }
    
    // Lightweight Network Engine strictly for the Widget
    private func fetchWidgetWeather(lat: Double, lon: Double) async -> (temp: Int, feelsLike: Int, wind: Int, icon: String)? {
        guard let url = URL(string: "https://api.openweathermap.org/data/2.5/weather?lat=\(lat)&lon=\(lon)&units=metric&appid=bf23645eac54adfe68a946cddcbee547"),
              let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        let cleanData = sanitiseWidgetJSON(data)
        guard let decoded = try? JSONDecoder().decode(WidgetWeatherResponse.self, from: cleanData) else { return nil }
        return (
            Int(decoded.main.temp.rounded()),
            Int(decoded.main.feels_like.rounded()),
            Int(decoded.wind.speed.rounded()),
            decoded.weather.first?.icon ?? "01d"
        )
    }

    // Open-Meteo fetch — used when app has open_meteo selected as source
    private func fetchWidgetOpenMeteo(lat: Double, lon: Double) async -> (temp: Int, feelsLike: Int, wind: Int, icon: String)? {
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        comps.queryItems = [
            .init(name: "latitude",         value: "\(lat)"),
            .init(name: "longitude",        value: "\(lon)"),
            .init(name: "current",          value: "temperature_2m,apparent_temperature,wind_speed_10m,weather_code"),
            .init(name: "wind_speed_unit",  value: "kmh"),
            .init(name: "temperature_unit", value: "celsius"),
            .init(name: "timeformat",       value: "unixtime"),
        ]
        guard let url = comps.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONDecoder().decode(OMWidgetResponse.self, from: data) else { return nil }
        let cur = json.current
        return (
            Int(cur.temperature_2m.rounded()),
            Int(cur.apparent_temperature.rounded()),
            Int(cur.wind_speed_10m.rounded()),
            omIcon(cur.weather_code)
        )
    }

    // Map Open-Meteo WMO weather code to OWM icon code
    private func omIcon(_ code: Int) -> String {
        switch code {
        case 0:        return "01d"
        case 1, 2:     return "02d"
        case 3:        return "04d"
        case 45, 48:   return "50d"
        case 51...67:  return "10d"
        case 71...77:  return "13d"
        case 80...82:  return "09d"
        case 95...99:  return "11d"
        default:       return "03d"
        }
    }

    // Fix 3: Fetch rain % and AQI from OWM forecast + air_pollution endpoints
    private func fetchWidgetPop(lat: Double, lon: Double) async -> Int {
        let urlStr = "https://api.openweathermap.org/data/2.5/forecast?lat=\(lat)&lon=\(lon)&cnt=1&units=metric&appid=bf23645eac54adfe68a946cddcbee547"
        guard let url = URL(string: urlStr),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONDecoder().decode(WidgetForecastResponse.self, from: data) else { return 0 }
        return Int((json.list.first?.pop ?? 0) * 100)
    }

    // US AQI (0–500) via Open-Meteo — matches the main app and IQAir. OpenWeather's
    // CAMS feed over-reads PM2.5 by 5–9×, so we don't use it for air quality anymore.
    private func fetchWidgetAQI(lat: Double, lon: Double) async -> Int {
        let urlStr = "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=\(lat)&longitude=\(lon)&current=us_aqi"
        guard let url = URL(string: urlStr),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONDecoder().decode(WidgetAQIResponse.self, from: data) else { return 0 }
        return Int((json.current.us_aqi ?? 0).rounded())
    }

    private let widgetRegexes: [(NSRegularExpression, String)] = {
        let n = #"-?\d+(?:\.\d+)?"#
        let patterns: [(String, String)] = [
            (#""wind_gust"\s*:\s*"# + n, ""),
            (#""dew_point"\s*:\s*"# + n, ""),
            (#""pressure"\s*:\s*"# + n, ""),
            (#""visibility"\s*:\s*"# + n, ""),
            (#""clouds"\s*:\s*"# + n, ""),
            (#""sea_level"\s*:\s*"# + n, ""),
            (#""grnd_level"\s*:\s*"# + n, ""),
            (#""rain"\s*:\s*\{[^}]*\}"#, ""),
            (#""snow"\s*:\s*\{[^}]*\}"#, ""),
            (#",(\s*,)+"#, ","),
            (#",(\s*[}\]])"#, "$1"),
            (#"([{\[])\s*,"#, "$1")
        ]
        return patterns.compactMap { try? (NSRegularExpression(pattern: $0.0, options: []), $0.1) }
    }()

    // Strips OWM fields that cause ARM IEEE 754 parse errors
    private func sanitiseWidgetJSON(_ data: Data) -> Data {
        guard var s = String(data: data, encoding: .utf8) else { return data }
        for (regex, template) in widgetRegexes {
            let range = NSRange(location: 0, length: s.utf16.count)
            s = regex.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: template)
        }
        return s.data(using: .utf8) ?? data
    }
    // SF Symbol Mapper
    private func getWeatherIcon(for iconCode: String) -> String {
        switch iconCode {
        case "01d": return "sun.max.fill"
        case "01n": return "moon.stars.fill"
        case "02d": return "cloud.sun.fill"
        case "02n": return "cloud.moon.fill"
        case "03d", "03n", "04d", "04n": return "cloud.fill"
        case "09d", "09n": return "cloud.drizzle.fill"
        case "10d", "10n": return "cloud.sun.rain.fill"
        case "11d", "11n": return "cloud.bolt.rain.fill"
        case "13d", "13n": return "snowflake"
        case "50d", "50n": return "cloud.fog.fill"
        default: return "cloud.sun.fill"
        }
    }
}
// MARK: - HELPERS
func wBgColors(icon: String) -> (Color, Color) {
    if icon.hasSuffix("n") {
        return (Color(red:0.04,green:0.04,blue:0.16), Color(red:0.08,green:0.06,blue:0.24))
    }
    if icon.contains("11") {
        return (Color(red:0.06,green:0.04,blue:0.20), Color(red:0.14,green:0.08,blue:0.28))
    }
    if icon.contains("13") {
        return (Color(red:0.12,green:0.16,blue:0.32), Color(red:0.20,green:0.26,blue:0.44))
    }
    if icon.contains("09") || icon.contains("10") {
        return (Color(red:0.06,green:0.10,blue:0.26), Color(red:0.10,green:0.16,blue:0.36))
    }
    return (Color(red:0.06,green:0.10,blue:0.30), Color(red:0.10,green:0.18,blue:0.44))
}

// US AQI (0–500) category, matching the main app
private func wAqiCategory(_ v: Int) -> Int {
    switch v { case ..<51: return 0; case ..<101: return 1; case ..<151: return 2
    case ..<201: return 3; case ..<301: return 4; default: return 5 }
}

func wAqiColor(_ v: Int) -> Color {
    [Color(red:0.30,green:0.78,blue:0.47), Color(red:0.98,green:0.80,blue:0.25),
     Color(red:1.00,green:0.60,blue:0.20), Color(red:0.95,green:0.30,blue:0.28),
     Color(red:0.65,green:0.35,blue:0.85), Color(red:0.65,green:0.15,blue:0.25)][wAqiCategory(v)]
}

func wAqiLabel(_ v: Int) -> String {
    // Widgets are tight on space — show the number itself (e.g. "96"), like IQAir.
    "\(v)"
}

func wFirstWord(_ s: String) -> String {
    s.components(separatedBy: " ").first ?? s
}

private let wMyAccent  = Color(red:0.55, green:0.82, blue:1.00)
private let wHerAccent = Color(red:1.00, green:0.65, blue:0.80)
private let wHeart     = Color(red:1.00, green:0.55, blue:0.75)
private let wGold      = Color(red:1.00, green:0.85, blue:0.40)

// MARK: - SMALL
struct SmallWidgetView: View {
    let entry: WeatherEntry

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red:0.25,green:0.45,blue:1.0).opacity(0.22))
                .frame(width: 130, height: 130).blur(radius: 40)
                .offset(x: -55, y: -45)
            Circle()
                .fill(Color(red:1.0,green:0.30,blue:0.60).opacity(0.18))
                .frame(width: 110, height: 110).blur(radius: 35)
                .offset(x: 55, y: 45)

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: entry.myIcon)
                        .font(.system(size: 20))
                        .symbolRenderingMode(.multicolor)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(wFirstWord(entry.myCity))
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundColor(wMyAccent).lineLimit(1)
                        Text("\(entry.myTemp)°")
                            .font(.system(size: 30, weight: .thin, design: .rounded))
                            .foregroundColor(.white)
                    }
                    Spacer()
                }

                Spacer()

                HStack(spacing: 5) {
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 7)).foregroundColor(wHeart)
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5)
                }

                Spacer()

                HStack(spacing: 8) {
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(wFirstWord(entry.herCity))
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundColor(wHerAccent).lineLimit(1)
                        Text("\(entry.herTemp)°")
                            .font(.system(size: 30, weight: .thin, design: .rounded))
                            .foregroundColor(.white)
                    }
                    Image(systemName: entry.herIcon)
                        .font(.system(size: 20))
                        .symbolRenderingMode(.multicolor)
                }

                Spacer()

                HStack {
                    HStack(spacing: 3) {
                        Image(systemName: "drop.fill").font(.system(size: 7)).foregroundColor(wMyAccent)
                        Text("\(entry.myPop)%")
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.45))
                    }
                    Spacer()
                    HStack(spacing: 3) {
                        Text("\(entry.herPop)%")
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.45))
                        Image(systemName: "drop.fill").font(.system(size: 7)).foregroundColor(wHerAccent)
                    }
                }
            }
            .padding(14)
        }
    }
}

// MARK: - MEDIUM
struct MediumWidgetView: View {
    let entry: WeatherEntry

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red:0.25,green:0.45,blue:1.0).opacity(0.20))
                .frame(width: 180, height: 180).blur(radius: 55)
                .offset(x: -120, y: -20)
            Circle()
                .fill(Color(red:1.0,green:0.30,blue:0.60).opacity(0.16))
                .frame(width: 160, height: 160).blur(radius: 50)
                .offset(x: 120, y: 20)

            HStack(spacing: 0) {
                // MY panel
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Image(systemName: entry.myIcon)
                            .font(.system(size: 22)).symbolRenderingMode(.multicolor)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(wFirstWord(entry.myCity))
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundColor(wMyAccent).tracking(1).lineLimit(1)
                            Text(entry.myCity)
                                .font(.system(size: 8, weight: .regular, design: .rounded))
                                .foregroundColor(.white.opacity(0.35)).lineLimit(1)
                        }
                    }
                    Text("\(entry.myTemp)°")
                        .font(.system(size: 40, weight: .thin, design: .rounded))
                        .foregroundColor(.white)
                    Text("Feels \(entry.myFeelsLike)°")
                        .font(.system(size: 9, weight: .regular, design: .rounded))
                        .foregroundColor(.white.opacity(0.38))
                    Spacer()
                    HStack(spacing: 4) {
                        medStat(icon: "drop.fill", val: "\(entry.myPop)%",      col: wMyAccent)
                        medStat(icon: "wind",      val: "\(entry.myWind)km",    col: wGold)
                        medStat(icon: "aqi.low",   val: wAqiLabel(entry.myAQI), col: wAqiColor(entry.myAQI))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Centre divider
                VStack {
                    Spacer()
                    Image(systemName: "heart.fill")
                        .font(.system(size: 9)).foregroundColor(wHeart).padding(.bottom, 4)
                    Rectangle()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 0.5, height: 60)
                    Spacer()
                }
                .frame(width: 16)

                // HER panel
                VStack(alignment: .trailing, spacing: 5) {
                    HStack(spacing: 6) {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(wFirstWord(entry.herCity))
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundColor(wHerAccent).tracking(1).lineLimit(1)
                            Text(entry.herCity)
                                .font(.system(size: 8, weight: .regular, design: .rounded))
                                .foregroundColor(.white.opacity(0.35)).lineLimit(1)
                        }
                        Image(systemName: entry.herIcon)
                            .font(.system(size: 22)).symbolRenderingMode(.multicolor)
                    }
                    Text("\(entry.herTemp)°")
                        .font(.system(size: 40, weight: .thin, design: .rounded))
                        .foregroundColor(.white)
                    Text("Feels \(entry.herFeelsLike)°")
                        .font(.system(size: 9, weight: .regular, design: .rounded))
                        .foregroundColor(.white.opacity(0.38))
                    Spacer()
                    HStack(spacing: 4) {
                        medStat(icon: "aqi.low",   val: wAqiLabel(entry.herAQI), col: wAqiColor(entry.herAQI))
                        medStat(icon: "wind",      val: "\(entry.herWind)km",    col: wGold)
                        medStat(icon: "drop.fill", val: "\(entry.herPop)%",      col: wHerAccent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
    }

    @ViewBuilder
    func medStat(icon: String, val: String, col: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 7, weight: .bold)).foregroundColor(col)
            Text(val).font(.system(size: 8, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.6))
        }
        .padding(.horizontal, 5).padding(.vertical, 2)
        .background(col.opacity(0.12))
        .clipShape(Capsule())
    }
}

// MARK: - LARGE
struct LargeWidgetView: View {
    let entry: WeatherEntry

    var connectionMessage: String {
        let diff    = abs(entry.myTemp - entry.herTemp)
        let myRain  = entry.myPop  > 50
        let herRain = entry.herPop > 50
        if diff <= 2 && entry.myIcon.prefix(3) == entry.herIcon.prefix(3) { return "Same sky, different cities ✦" }
        if myRain && herRain { return "You're both in the rain today ☔️" }
        if herRain { return "Rain in \(wFirstWord(entry.herCity)) — check in ☔️" }
        if myRain  { return "Raining here — \(wFirstWord(entry.herCity)) has the sun ☀️" }
        if diff >= 8 { return "Big temperature gap today 🌡" }
        return "Sharing the sky today 💫"
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red:0.25,green:0.45,blue:1.0).opacity(0.22))
                .frame(width: 240, height: 240).blur(radius: 70)
                .offset(x: -100, y: -130)
            Circle()
                .fill(Color(red:1.0,green:0.30,blue:0.60).opacity(0.17))
                .frame(width: 220, height: 220).blur(radius: 65)
                .offset(x: 100, y: 130)

            VStack(spacing: 0) {

                // Header
                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "cloud.sun.fill")
                            .font(.system(size: 9)).foregroundColor(.white.opacity(0.25))
                        Text("OurSky")
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(.white.opacity(0.25)).tracking(0.5)
                    }
                    Spacer()
                    Text(Date(), style: .time)
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.20))
                }
                .padding(.horizontal, 20).padding(.top, 16)

                Spacer()

                // Cities
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(wFirstWord(entry.myCity).uppercased())
                                .font(.system(size: 8, weight: .heavy, design: .rounded))
                                .foregroundColor(wMyAccent).tracking(2)
                            Text(entry.myCity)
                                .font(.system(size: 10, weight: .regular, design: .rounded))
                                .foregroundColor(.white.opacity(0.38)).lineLimit(1)
                        }
                        Image(systemName: entry.myIcon)
                            .font(.system(size: 28)).symbolRenderingMode(.multicolor)
                        Text("\(entry.myTemp)°")
                            .font(.system(size: 46, weight: .thin, design: .rounded))
                            .foregroundColor(.white)
                        Text("Feels \(entry.myFeelsLike)°")
                            .font(.system(size: 10, weight: .regular, design: .rounded))
                            .foregroundColor(.white.opacity(0.35))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 11)).foregroundColor(wHeart)
                        Rectangle()
                            .fill(Color.white.opacity(0.07))
                            .frame(width: 0.5, height: 80)
                    }
                    .frame(width: 24)

                    VStack(alignment: .trailing, spacing: 6) {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(wFirstWord(entry.herCity).uppercased())
                                .font(.system(size: 8, weight: .heavy, design: .rounded))
                                .foregroundColor(wHerAccent).tracking(2)
                            Text(entry.herCity)
                                .font(.system(size: 10, weight: .regular, design: .rounded))
                                .foregroundColor(.white.opacity(0.38)).lineLimit(1)
                        }
                        Image(systemName: entry.herIcon)
                            .font(.system(size: 28)).symbolRenderingMode(.multicolor)
                        Text("\(entry.herTemp)°")
                            .font(.system(size: 46, weight: .thin, design: .rounded))
                            .foregroundColor(.white)
                        Text("Feels \(entry.herFeelsLike)°")
                            .font(.system(size: 10, weight: .regular, design: .rounded))
                            .foregroundColor(.white.opacity(0.35))
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal, 20)

                Spacer()

                // Stats row
                Rectangle()
                    .fill(LinearGradient(colors:[.clear,.white.opacity(0.07),.clear],
                                         startPoint:.leading, endPoint:.trailing))
                    .frame(height: 0.5)
                    .padding(.horizontal, 20)

                HStack(spacing: 0) {
                    lgStat(icon: "drop.fill",
                           myVal: "\(entry.myPop)%",       herVal: "\(entry.herPop)%",
                           label: "RAIN", col: Color(red:0.45,green:0.78,blue:1.0))
                    Rectangle().fill(Color.white.opacity(0.07)).frame(width: 0.5, height: 38)
                    lgStat(icon: "wind",
                           myVal: "\(entry.myWind)",        herVal: "\(entry.herWind)",
                           label: "WIND", col: wGold)
                    Rectangle().fill(Color.white.opacity(0.07)).frame(width: 0.5, height: 38)
                    lgStat(icon: "aqi.low",
                           myVal: wAqiLabel(entry.myAQI),  herVal: wAqiLabel(entry.herAQI),
                           label: "AQI",  col: wAqiColor(max(entry.myAQI, entry.herAQI)))
                }
                .padding(.vertical, 10)

                // Connection message
                Rectangle()
                    .fill(LinearGradient(colors:[.clear,.white.opacity(0.07),.clear],
                                         startPoint:.leading, endPoint:.trailing))
                    .frame(height: 0.5)
                    .padding(.horizontal, 20)

                Text(connectionMessage)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.28))
                    .italic()
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
            }
        }
    }

    @ViewBuilder
    func lgStat(icon: String, myVal: String, herVal: String, label: String, col: Color) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundColor(col)
            Text(label)
                .font(.system(size: 7, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.25)).tracking(1)
            HStack(spacing: 4) {
                Text(myVal)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(wMyAccent)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text("·").font(.system(size: 8)).foregroundColor(.white.opacity(0.15))
                Text(herVal)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(wHerAccent)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - ENTRY VIEW
struct DistanceWidgetEntryView: View {
    var entry: WeatherProvider.Entry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .systemSmall:  SmallWidgetView(entry: entry)
        case .systemMedium: MediumWidgetView(entry: entry)
        case .systemLarge:  LargeWidgetView(entry: entry)
        default:            SmallWidgetView(entry: entry)
        }
    }
}

// MARK: - WIDGET CONFIGURATION
struct DistanceWidget: Widget {
    let kind: String = "DistanceWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeatherProvider()) { entry in
            let (bg1, bg2) = wBgColors(icon: entry.myIconCode)
            DistanceWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [bg1, bg2],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
        }
        .configurationDisplayName("OurSky")
        .description("Weather for you and your person.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
