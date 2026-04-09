import WidgetKit
import SwiftUI

// MARK: - COLOUR HELPER
// Widgets can't use the main app's Color(hex:) extension directly,
// so we duplicate the minimal version here.
extension Color {
    init(widgetHex hex: String) {
        var h = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let val = UInt64(h, radix: 16) else { self = .white; return }
        self.init(
            red:   Double((val >> 16) & 0xFF) / 255,
            green: Double((val >>  8) & 0xFF) / 255,
            blue:  Double( val        & 0xFF) / 255
        )
    }
}

// MARK: - DATA MODEL
struct WeatherEntry: TimelineEntry {
    let date: Date
    let myCity:       String
    let herCity:      String
    let myName:       String
    let herName:      String
    let myTemp:       Int
    let herTemp:      Int
    let myIcon:       String
    let herIcon:      String
    let myFeelsLike:  Int
    let herFeelsLike: Int
    let myPop:        Int
    let herPop:       Int
    let myWind:       Int
    let herWind:      Int
    let myAQI:        Int
    let herAQI:       Int
    let myMoonPhase:  Double
    let herMoonPhase: Double
    let myAccentHex:  String
    let herAccentHex: String
    let connectionBadge: String
    let myIconCode:   String   // raw OWM code e.g. "01n" — for sky background
    let herIconCode:  String

    var myAccent:  Color { Color(widgetHex: myAccentHex)  }
    var herAccent: Color { Color(widgetHex: herAccentHex) }
}

// MARK: - PROVIDER
struct WeatherProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeatherEntry { sampleEntry() }
    func getSnapshot(in context: Context, completion: @escaping (WeatherEntry) -> ()) {
        completion(sampleEntry())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherEntry>) -> ()) {
        let d = UserDefaults(suiteName: "group.com.ankur.LDWeather")
        let entry = WeatherEntry(
            date:            Date(),
            myCity:          d?.string(forKey: "myCity")        ?? "My City",
            herCity:         d?.string(forKey: "herCity")        ?? "Their City",
            myName:          d?.string(forKey: "myName")         ?? "Me",
            herName:         d?.string(forKey: "herName")        ?? "Them",
            myTemp:          d?.integer(forKey: "myTemp")        ?? 0,
            herTemp:         d?.integer(forKey: "herTemp")       ?? 0,
            myIcon:          d?.string(forKey: "myIcon")         ?? "cloud.fill",
            herIcon:         d?.string(forKey: "herIcon")        ?? "cloud.fill",
            myFeelsLike:     d?.integer(forKey: "myFeelsLike")   ?? 0,
            herFeelsLike:    d?.integer(forKey: "herFeelsLike")  ?? 0,
            myPop:           d?.integer(forKey: "myPop")         ?? 0,
            herPop:          d?.integer(forKey: "herPop")        ?? 0,
            myWind:          d?.integer(forKey: "myWind")        ?? 0,
            herWind:         d?.integer(forKey: "herWind")       ?? 0,
            myAQI:           d?.integer(forKey: "myAQI")         ?? 1,
            herAQI:          d?.integer(forKey: "herAQI")        ?? 1,
            myMoonPhase:     d?.double(forKey: "myMoonPhase")    ?? 0,
            herMoonPhase:    d?.double(forKey: "herMoonPhase")   ?? 0,
            myAccentHex:     d?.string(forKey: "myAccentHex")    ?? "73C7FF",
            herAccentHex:    d?.string(forKey: "herAccentHex")   ?? "FF99BF",
            connectionBadge: d?.string(forKey: "connectionBadge") ?? "",
            myIconCode:      d?.string(forKey: "myIconCode")     ?? "01d",
            herIconCode:     d?.string(forKey: "herIconCode")    ?? "01d"
        )
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: Date())!
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func sampleEntry() -> WeatherEntry {
        WeatherEntry(
            date: Date(),
            myCity: "Toronto", herCity: "London",
            myName: "Me", herName: "Them",
            myTemp: 12, herTemp: 8,
            myIcon: "cloud.sun.fill", herIcon: "cloud.rain.fill",
            myFeelsLike: 9, herFeelsLike: 5,
            myPop: 20, herPop: 75,
            myWind: 18, herWind: 32,
            myAQI: 1, herAQI: 2,
            myMoonPhase: 0.48, herMoonPhase: 0.48,
            myAccentHex: "73C7FF", herAccentHex: "FF99BF",
            connectionBadge: "Sharing the Sky",
            myIconCode: "02d", herIconCode: "10d"
        )
    }
}

// MARK: - SHARED HELPERS
func wAqiColor(_ v: Int) -> Color {
    switch v {
    case 1:  return Color(red: 0.2, green: 0.85, blue: 0.5)
    case 2:  return Color(red: 0.9, green: 0.85, blue: 0.2)
    case 3:  return Color(red: 1.0, green: 0.6,  blue: 0.1)
    case 4:  return Color(red: 0.9, green: 0.2,  blue: 0.2)
    default: return Color(red: 0.6, green: 0.0,  blue: 0.4)
    }
}
func wAqiLabel(_ v: Int) -> String {
    switch v { case 1: return "Good"; case 2: return "Fair"; case 3: return "Mod"; case 4: return "Poor"; default: return "Bad" }
}
func wCity(_ s: String) -> String { s.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces) ?? s }
func wFirstWord(_ s: String) -> String { wCity(s).components(separatedBy: " ").first ?? s }

// Sky background colours matching the main app
func wSkyColor(icon: String, isTop: Bool) -> Color {
    let n = icon.hasSuffix("n")
    if n {
        if icon.contains("01") { return isTop ? Color(red:0.04,green:0.06,blue:0.18) : Color(red:0.08,green:0.10,blue:0.26) }
        return isTop ? Color(red:0.05,green:0.06,blue:0.16) : Color(red:0.08,green:0.09,blue:0.22)
    }
    if icon.contains("01") { return isTop ? Color(red:0.20,green:0.62,blue:0.95) : Color(red:0.55,green:0.82,blue:1.00) }
    if icon.contains("02") { return isTop ? Color(red:0.28,green:0.58,blue:0.88) : Color(red:0.60,green:0.80,blue:0.98) }
    if icon.contains("03") || icon.contains("04") { return isTop ? Color(red:0.38,green:0.50,blue:0.68) : Color(red:0.60,green:0.70,blue:0.84) }
    if icon.contains("09") || icon.contains("10") { return isTop ? Color(red:0.22,green:0.30,blue:0.48) : Color(red:0.38,green:0.46,blue:0.62) }
    if icon.contains("11") { return isTop ? Color(red:0.18,green:0.18,blue:0.32) : Color(red:0.32,green:0.28,blue:0.48) }
    if icon.contains("13") { return isTop ? Color(red:0.68,green:0.80,blue:0.96) : Color(red:0.84,green:0.90,blue:1.00) }
    if icon.contains("50") { return isTop ? Color(red:0.58,green:0.62,blue:0.70) : Color(red:0.74,green:0.76,blue:0.82) }
    return isTop ? Color(red:0.28,green:0.52,blue:0.80) : Color(red:0.52,green:0.72,blue:0.94)
}

private let wHeart = Color(red: 1.00, green: 0.55, blue: 0.75)
private let wGold  = Color(red: 1.00, green: 0.85, blue: 0.40)

// MARK: - SMALL WIDGET
struct SmallWidgetView: View {
    let entry: WeatherEntry

    var body: some View {
        ZStack {
            // Accent colour orbs — tinted by sky condition
            Circle()
                .fill(entry.myAccent.opacity(entry.myIconCode.hasSuffix("n") ? 0.18 : 0.28))
                .frame(width: 120, height: 120).blur(radius: 45)
                .offset(x: -50, y: -50)
            Circle()
                .fill(entry.herAccent.opacity(entry.herIconCode.hasSuffix("n") ? 0.16 : 0.25))
                .frame(width: 110, height: 110).blur(radius: 40)
                .offset(x: 50, y: 50)

            VStack(spacing: 0) {
                // My city — top
                HStack(spacing: 8) {
                    Image(systemName: entry.myIcon)
                        .font(.system(size: 22))
                        .symbolRenderingMode(.multicolor)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(wFirstWord(entry.myCity))
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundColor(entry.myAccent).lineLimit(1)
                        Text("\(entry.myTemp)°")
                            .font(.system(size: 32, weight: .thin, design: .rounded))
                            .foregroundColor(.white)
                    }
                    Spacer()
                }

                Spacer()

                // Heart divider
                HStack(spacing: 5) {
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5)
                    Image(systemName: "heart.fill").font(.system(size: 7)).foregroundColor(wHeart)
                    Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5)
                }

                Spacer()

                // Her city — bottom
                HStack(spacing: 8) {
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(wFirstWord(entry.herCity))
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundColor(entry.herAccent).lineLimit(1)
                        Text("\(entry.herTemp)°")
                            .font(.system(size: 32, weight: .thin, design: .rounded))
                            .foregroundColor(.white)
                    }
                    Image(systemName: entry.herIcon)
                        .font(.system(size: 22))
                        .symbolRenderingMode(.multicolor)
                }

                Spacer()

                // Rain stat row
                HStack {
                    HStack(spacing: 3) {
                        Image(systemName: "drop.fill").font(.system(size: 7)).foregroundColor(entry.myAccent)
                        Text("\(entry.myPop)%").font(.system(size: 9, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.5))
                    }
                    Spacer()
                    HStack(spacing: 3) {
                        Text("\(entry.herPop)%").font(.system(size: 9, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.5))
                        Image(systemName: "drop.fill").font(.system(size: 7)).foregroundColor(entry.herAccent)
                    }
                }
            }
            .padding(14)
        }
    }
}

// MARK: - MEDIUM WIDGET
struct MediumWidgetView: View {
    let entry: WeatherEntry

    var body: some View {
        ZStack {
            Circle()
                .fill(entry.myAccent.opacity(entry.myIconCode.hasSuffix("n") ? 0.16 : 0.26))
                .frame(width: 180, height: 180).blur(radius: 60)
                .offset(x: -120, y: -20)
            Circle()
                .fill(entry.herAccent.opacity(entry.herIconCode.hasSuffix("n") ? 0.14 : 0.23))
                .frame(width: 160, height: 160).blur(radius: 55)
                .offset(x: 120, y: 20)

            HStack(spacing: 0) {
                // My panel
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Image(systemName: entry.myIcon)
                            .font(.system(size: 22)).symbolRenderingMode(.multicolor)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.myName.uppercased())
                                .font(.system(size: 8, weight: .heavy, design: .rounded))
                                .foregroundColor(entry.myAccent).tracking(0.5)
                            Text(wCity(entry.myCity))
                                .font(.system(size: 8, weight: .regular, design: .rounded))
                                .foregroundColor(.white.opacity(0.35)).lineLimit(1)
                        }
                    }
                    Text("\(entry.myTemp)°")
                        .font(.system(size: 44, weight: .thin, design: .rounded))
                        .foregroundColor(.white)
                    Text("Feels \(entry.myFeelsLike)°")
                        .font(.system(size: 9, weight: .regular, design: .rounded))
                        .foregroundColor(.white.opacity(0.38))
                    Spacer()
                    HStack(spacing: 4) {
                        medStat(icon: "drop.fill", val: "\(entry.myPop)%",       col: entry.myAccent)
                        medStat(icon: "wind",      val: "\(entry.myWind)km",     col: wGold)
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
                        .frame(width: 0.5, height: 65)
                    Spacer()
                }
                .frame(width: 18)

                // Her panel
                VStack(alignment: .trailing, spacing: 5) {
                    HStack(spacing: 6) {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(entry.herName.uppercased())
                                .font(.system(size: 8, weight: .heavy, design: .rounded))
                                .foregroundColor(entry.herAccent).tracking(0.5)
                            Text(wCity(entry.herCity))
                                .font(.system(size: 8, weight: .regular, design: .rounded))
                                .foregroundColor(.white.opacity(0.35)).lineLimit(1)
                        }
                        Image(systemName: entry.herIcon)
                            .font(.system(size: 22)).symbolRenderingMode(.multicolor)
                    }
                    Text("\(entry.herTemp)°")
                        .font(.system(size: 44, weight: .thin, design: .rounded))
                        .foregroundColor(.white)
                    Text("Feels \(entry.herFeelsLike)°")
                        .font(.system(size: 9, weight: .regular, design: .rounded))
                        .foregroundColor(.white.opacity(0.38))
                    Spacer()
                    HStack(spacing: 4) {
                        medStat(icon: "aqi.low",   val: wAqiLabel(entry.herAQI), col: wAqiColor(entry.herAQI))
                        medStat(icon: "wind",      val: "\(entry.herWind)km",    col: wGold)
                        medStat(icon: "drop.fill", val: "\(entry.herPop)%",      col: entry.herAccent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
        }
    }

    @ViewBuilder
    func medStat(icon: String, val: String, col: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 7, weight: .bold)).foregroundColor(col)
            Text(val).font(.system(size: 8, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.65))
        }
        .padding(.horizontal, 5).padding(.vertical, 2)
        .background(col.opacity(0.14))
        .clipShape(Capsule())
    }
}

// MARK: - LARGE WIDGET
struct LargeWidgetView: View {
    let entry: WeatherEntry

    var body: some View {
        ZStack {
            Circle()
                .fill(entry.myAccent.opacity(entry.myIconCode.hasSuffix("n") ? 0.16 : 0.26))
                .frame(width: 260, height: 260).blur(radius: 80)
                .offset(x: -100, y: -140)
            Circle()
                .fill(entry.herAccent.opacity(entry.herIconCode.hasSuffix("n") ? 0.14 : 0.22))
                .frame(width: 240, height: 240).blur(radius: 75)
                .offset(x: 100, y: 140)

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
                .padding(.horizontal, 16).padding(.top, 14)

                // Connection badge — only if non-empty
                if !entry.connectionBadge.isEmpty {
                    Text(entry.connectionBadge)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(wHeart.opacity(0.9))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(wHeart.opacity(0.12))
                        .clipShape(Capsule())
                        .padding(.top, 6)
                }

                Spacer()

                // City panels
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 5) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.myName.uppercased())
                                .font(.system(size: 8, weight: .heavy, design: .rounded))
                                .foregroundColor(entry.myAccent).tracking(1.5)
                            Text(wCity(entry.myCity))
                                .font(.system(size: 9, weight: .regular, design: .rounded))
                                .foregroundColor(.white.opacity(0.35)).lineLimit(1)
                        }
                        Image(systemName: entry.myIcon)
                            .font(.system(size: 30)).symbolRenderingMode(.multicolor)
                        Text("\(entry.myTemp)°")
                            .font(.system(size: 52, weight: .thin, design: .rounded))
                            .foregroundColor(.white)
                        Text("Feels \(entry.myFeelsLike)°")
                            .font(.system(size: 10, weight: .regular, design: .rounded))
                            .foregroundColor(.white.opacity(0.35))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 12)).foregroundColor(wHeart)
                        Rectangle()
                            .fill(Color.white.opacity(0.07))
                            .frame(width: 0.5, height: 95)
                    }
                    .frame(width: 22)

                    VStack(alignment: .trailing, spacing: 5) {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(entry.herName.uppercased())
                                .font(.system(size: 8, weight: .heavy, design: .rounded))
                                .foregroundColor(entry.herAccent).tracking(1.5)
                            Text(wCity(entry.herCity))
                                .font(.system(size: 9, weight: .regular, design: .rounded))
                                .foregroundColor(.white.opacity(0.35)).lineLimit(1)
                        }
                        Image(systemName: entry.herIcon)
                            .font(.system(size: 30)).symbolRenderingMode(.multicolor)
                        Text("\(entry.herTemp)°")
                            .font(.system(size: 52, weight: .thin, design: .rounded))
                            .foregroundColor(.white)
                        Text("Feels \(entry.herFeelsLike)°")
                            .font(.system(size: 10, weight: .regular, design: .rounded))
                            .foregroundColor(.white.opacity(0.35))
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal, 16)

                Spacer()

                // Stats bar
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, .white.opacity(0.07), .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 0.5).padding(.horizontal, 20)

                HStack(spacing: 0) {
                    lgStat(icon: "drop.fill",
                           myVal: "\(entry.myPop)%",       herVal: "\(entry.herPop)%",
                           label: "RAIN",
                           myCol: entry.myAccent,          herCol: entry.herAccent,
                           iconCol: Color(red:0.45,green:0.78,blue:1.0))
                    Rectangle().fill(Color.white.opacity(0.07)).frame(width: 0.5, height: 38)
                    lgStat(icon: "wind",
                           myVal: "\(entry.myWind)",        herVal: "\(entry.herWind)",
                           label: "WIND",
                           myCol: entry.myAccent,           herCol: entry.herAccent,
                           iconCol: wGold)
                    Rectangle().fill(Color.white.opacity(0.07)).frame(width: 0.5, height: 38)
                    lgStat(icon: "aqi.low",
                           myVal: wAqiLabel(entry.myAQI),  herVal: wAqiLabel(entry.herAQI),
                           label: "AQI",
                           myCol: wAqiColor(entry.myAQI),  herCol: wAqiColor(entry.herAQI),
                           iconCol: wAqiColor(max(entry.myAQI, entry.herAQI)))
                }
                .padding(.vertical, 10).padding(.horizontal, 16)

                // Moon phase bar
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, .white.opacity(0.07), .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 0.5).padding(.horizontal, 20)

                HStack(spacing: 12) {
                    moonPill(phase: entry.myMoonPhase, accent: entry.myAccent, city: wFirstWord(entry.myCity))
                    Spacer()
                    moonPill(phase: entry.herMoonPhase, accent: entry.herAccent, city: wFirstWord(entry.herCity))
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
        }
    }

    @ViewBuilder
    func lgStat(icon: String, myVal: String, herVal: String, label: String, myCol: Color, herCol: Color, iconCol: Color) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundColor(iconCol)
            Text(label)
                .font(.system(size: 7, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.25)).tracking(1)
            HStack(spacing: 4) {
                Text(myVal).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(myCol)
                Text("·").font(.system(size: 8)).foregroundColor(.white.opacity(0.15))
                Text(herVal).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundColor(herCol)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    func moonPill(phase: Double, accent: Color, city: String) -> some View {
        let lit = Int((phase <= 0.5 ? phase * 2 : (1 - phase) * 2) * 100)
        let icon: String = {
            switch phase {
            case 0..<0.03, 0.97...1: return "moonphase.new.moon"
            case 0.03..<0.22:        return "moonphase.waxing.crescent"
            case 0.22..<0.28:        return "moonphase.first.quarter"
            case 0.28..<0.47:        return "moonphase.waxing.gibbous"
            case 0.47..<0.53:        return "moonphase.full.moon"
            case 0.53..<0.72:        return "moonphase.waning.gibbous"
            case 0.72..<0.78:        return "moonphase.last.quarter"
            default:                 return "moonphase.waning.crescent"
            }
        }()
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 12)).foregroundColor(accent)
            Text("\(lit)%").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.55))
            Text(city).font(.system(size: 9, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.30)).lineLimit(1)
        }
    }
}

// MARK: - LOCK SCREEN WIDGETS (accessoryRectangular + accessoryCircular + accessoryInline)

struct LockScreenRectangularView: View {
    let entry: WeatherEntry

    var body: some View {
        HStack(spacing: 8) {
            // My side
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 3) {
                    Image(systemName: entry.myIcon).font(.system(size: 10)).symbolRenderingMode(.multicolor)
                    Text("\(entry.myTemp)°").font(.system(size: 16, weight: .semibold, design: .rounded))
                }
                Text(wFirstWord(entry.myCity))
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary).lineLimit(1)
                HStack(spacing: 2) {
                    Image(systemName: "drop.fill").font(.system(size: 7))
                    Text("\(entry.myPop)%").font(.system(size: 8, design: .rounded))
                }
                .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Heart
            Image(systemName: "heart.fill")
                .font(.system(size: 8))
                .foregroundColor(.pink.opacity(0.7))

            // Her side
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 3) {
                    Text("\(entry.herTemp)°").font(.system(size: 16, weight: .semibold, design: .rounded))
                    Image(systemName: entry.herIcon).font(.system(size: 10)).symbolRenderingMode(.multicolor)
                }
                Text(wFirstWord(entry.herCity))
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary).lineLimit(1)
                HStack(spacing: 2) {
                    Text("\(entry.herPop)%").font(.system(size: 8, design: .rounded))
                    Image(systemName: "drop.fill").font(.system(size: 7))
                }
                .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

struct LockScreenCircularView: View {
    let entry: WeatherEntry

    var body: some View {
        ZStack {
            // Temp diff arc
            let diff = min(Double(abs(entry.myTemp - entry.herTemp)) / 20.0, 1.0)
            Circle()
                .trim(from: 0, to: CGFloat(diff))
                .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .foregroundColor(.pink.opacity(0.6))
                .rotationEffect(.degrees(-90))

            VStack(spacing: 0) {
                Text("\(entry.myTemp)°")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                Image(systemName: "heart.fill")
                    .font(.system(size: 6))
                    .foregroundColor(.pink.opacity(0.8))
                Text("\(entry.herTemp)°")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
            }
        }
    }
}

struct LockScreenInlineView: View {
    let entry: WeatherEntry

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: entry.myIcon).symbolRenderingMode(.multicolor)
            Text("\(entry.myTemp)°")
            Image(systemName: "heart.fill").foregroundColor(.pink)
            Text("\(entry.herTemp)°")
            Image(systemName: entry.herIcon).symbolRenderingMode(.multicolor)
        }
        .font(.system(size: 12, weight: .medium, design: .rounded))
    }
}

// MARK: - ENTRY VIEW ROUTER
struct DistanceWidgetEntryView: View {
    var entry: WeatherProvider.Entry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .systemSmall:              SmallWidgetView(entry: entry)
        case .systemMedium:             MediumWidgetView(entry: entry)
        case .systemLarge:              LargeWidgetView(entry: entry)
        case .accessoryRectangular:     LockScreenRectangularView(entry: entry)
        case .accessoryCircular:        LockScreenCircularView(entry: entry)
        case .accessoryInline:          LockScreenInlineView(entry: entry)
        default:                        SmallWidgetView(entry: entry)
        }
    }
}

// MARK: - BACKGROUND helper
@ViewBuilder
func widgetBackground(entry: WeatherEntry) -> some View {
    let top    = wSkyColor(icon: entry.myIconCode,  isTop: true)
    let bottom = wSkyColor(icon: entry.herIconCode, isTop: false)
    LinearGradient(
        colors: [top, bottom],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - WIDGET CONFIGURATION
struct DistanceWidget: Widget {
    let kind: String = "DistanceWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeatherProvider()) { entry in
            DistanceWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    widgetBackground(entry: entry)
                }
        }
        .configurationDisplayName("OurSky")
        .description("Weather for you and your person.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
    }
}
