import Foundation

// Shared between the watch app and the complication extension (via App Group).
// The iPhone app syncs locations/names/units over WatchConnectivity; the watch
// fetches its own weather from Open-Meteo so complications keep updating even
// when the phone isn't around.
enum WatchWeatherStore {
    static let group = "group.com.ankur.LDWeather"

    struct Pair {
        var myName = "Me";    var herName = "Them"
        var myCity = "";      var herCity = ""
        var myLat = 0.0, myLon = 0.0, herLat = 0.0, herLon = 0.0
        var useImperial = false
        var valid: Bool { (myLat != 0 || myLon != 0) && (herLat != 0 || herLon != 0) }
    }

    struct Snapshot {
        var myTemp: Int; var herTemp: Int
        var mySymbol: String; var herSymbol: String
        var fetched: Date
    }

    static func loadPair() -> Pair {
        let d = UserDefaults(suiteName: group)
        var p = Pair()
        guard let d else { return p }
        p.myName  = d.string(forKey: "w_myName")  ?? "Me"
        p.herName = d.string(forKey: "w_herName") ?? "Them"
        p.myCity  = d.string(forKey: "w_myCity")  ?? ""
        p.herCity = d.string(forKey: "w_herCity") ?? ""
        p.myLat  = d.double(forKey: "w_myLat");  p.myLon  = d.double(forKey: "w_myLon")
        p.herLat = d.double(forKey: "w_herLat"); p.herLon = d.double(forKey: "w_herLon")
        p.useImperial = d.bool(forKey: "w_useImperial")
        return p
    }

    static func save(context: [String: Any]) {
        guard let d = UserDefaults(suiteName: group) else { return }
        for key in ["myName", "herName", "myCity", "herCity"] {
            if let v = context[key] as? String { d.set(v, forKey: "w_\(key)") }
        }
        for key in ["myLat", "myLon", "herLat", "herLon"] {
            if let v = context[key] as? Double { d.set(v, forKey: "w_\(key)") }
        }
        if let v = context["useImperial"] as? Bool { d.set(v, forKey: "w_useImperial") }
    }

    // Cache the last snapshot so views/complications have something during
    // network gaps.
    static func saveSnapshot(_ s: Snapshot) {
        guard let d = UserDefaults(suiteName: group) else { return }
        d.set(s.myTemp, forKey: "w_lastMyTemp");   d.set(s.herTemp, forKey: "w_lastHerTemp")
        d.set(s.mySymbol, forKey: "w_lastMySym");  d.set(s.herSymbol, forKey: "w_lastHerSym")
        d.set(s.fetched.timeIntervalSince1970, forKey: "w_lastFetch")
    }

    static func lastSnapshot() -> Snapshot? {
        guard let d = UserDefaults(suiteName: group),
              d.object(forKey: "w_lastFetch") != nil else { return nil }
        return Snapshot(myTemp: d.integer(forKey: "w_lastMyTemp"),
                        herTemp: d.integer(forKey: "w_lastHerTemp"),
                        mySymbol: d.string(forKey: "w_lastMySym") ?? "cloud.fill",
                        herSymbol: d.string(forKey: "w_lastHerSym") ?? "cloud.fill",
                        fetched: Date(timeIntervalSince1970: d.double(forKey: "w_lastFetch")))
    }

    // MARK: Fetch (Open-Meteo, no key needed)
    private struct OMResp: Decodable {
        struct Cur: Decodable { let temperature_2m: Double; let weather_code: Int; let is_day: Int }
        let current: Cur
    }

    static func fetch() async -> Snapshot? {
        let p = loadPair()
        guard p.valid else { return nil }
        async let a = fetchOne(lat: p.myLat,  lon: p.myLon,  imperial: p.useImperial)
        async let b = fetchOne(lat: p.herLat, lon: p.herLon, imperial: p.useImperial)
        guard let mine = await a, let hers = await b else { return lastSnapshot() }
        let snap = Snapshot(myTemp: mine.0, herTemp: hers.0,
                            mySymbol: mine.1, herSymbol: hers.1, fetched: Date())
        saveSnapshot(snap)
        return snap
    }

    private static func fetchOne(lat: Double, lon: Double, imperial: Bool) async -> (Int, String)? {
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        comps.queryItems = [
            .init(name: "latitude", value: "\(lat)"), .init(name: "longitude", value: "\(lon)"),
            .init(name: "current", value: "temperature_2m,weather_code,is_day"),
        ]
        if imperial { comps.queryItems?.append(.init(name: "temperature_unit", value: "fahrenheit")) }
        guard let url = comps.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let r = try? JSONDecoder().decode(OMResp.self, from: data) else { return nil }
        return (Int(r.current.temperature_2m.rounded()),
                symbol(code: r.current.weather_code, day: r.current.is_day == 1))
    }

    // WMO weather code → SF Symbol
    static func symbol(code: Int, day: Bool) -> String {
        switch code {
        case 0:          return day ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2:       return day ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3:          return "cloud.fill"
        case 45, 48:     return "cloud.fog.fill"
        case 51...57:    return "cloud.drizzle.fill"
        case 61...67:    return "cloud.rain.fill"
        case 71...77:    return "cloud.snow.fill"
        case 80...82:    return "cloud.heavyrain.fill"
        case 85, 86:     return "cloud.snow.fill"
        case 95...99:    return "cloud.bolt.rain.fill"
        default:         return day ? "cloud.sun.fill" : "cloud.moon.fill"
        }
    }
}
