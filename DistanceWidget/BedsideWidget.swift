import WidgetKit
import SwiftUI

// MARK: - BEDSIDE WIDGET (StandBy)
// Their time, their sky and the Moon, made for StandBy on the nightstand
// (iPhone charging on its side). Also works on the Home Screen.
// Reads only the app group the app writes after every fetch; no network.

struct BedsideEntry: TimelineEntry {
    let date: Date
    let herName: String
    let herCity: String
    let herTimeZone: TimeZone
    let herTemp: Int
    let herIconCode: String
    let myCity: String
    let herAccent: Color
}

struct BedsideProvider: TimelineProvider {
    private let groupID = "group.com.ankur.LDWeather"

    func placeholder(in context: Context) -> BedsideEntry {
        BedsideEntry(date: Date(), herName: "Sam", herCity: "London",
                     herTimeZone: TimeZone(identifier: "Europe/London") ?? .current,
                     herTemp: 7, herIconCode: "02n", myCity: "Toronto",
                     herAccent: Color(red: 1.0, green: 0.6, blue: 0.75))
    }

    func getSnapshot(in context: Context, completion: @escaping (BedsideEntry) -> ()) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: Date()))
    }

    // One entry a minute for the next hour, so the clock ticks without waking the app.
    func getTimeline(in context: Context, completion: @escaping (Timeline<BedsideEntry>) -> ()) {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .minute, for: Date())?.start ?? Date()
        let entries = (0..<60).compactMap { i -> BedsideEntry? in
            guard let t = cal.date(byAdding: .minute, value: i, to: start) else { return nil }
            return entry(at: t)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> BedsideEntry {
        let d = UserDefaults(suiteName: groupID)
        let name = (d?.string(forKey: "herName") ?? "").trimmingCharacters(in: .whitespaces)
        return BedsideEntry(
            date: date,
            herName: name.isEmpty || name == "Them" ? "" : name,
            herCity: d?.string(forKey: "herCity") ?? "",
            herTimeZone: (d?.string(forKey: "herTimezone")).flatMap(TimeZone.init(identifier:)) ?? .current,
            herTemp: d?.integer(forKey: "herTemp") ?? 0,
            herIconCode: d?.string(forKey: "herIconCode") ?? "01n",
            myCity: d?.string(forKey: "myCity") ?? "",
            herAccent: bedsideColor(hex: d?.string(forKey: "herAccentHex") ?? "FF99BF"))
    }
}

struct BedsideWidgetView: View {
    let entry: BedsideEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    private let ink = Color(red: 0.88, green: 0.86, blue: 0.96)

    var body: some View {
        switch family {
        case .systemMedium: medium
        default:            small
        }
    }

    private var title: String {
        let who = entry.herName.isEmpty ? "Their sky" : entry.herName
        return entry.herCity.isEmpty ? who.uppercased() : "\(who) · \(firstWord(entry.herCity))".uppercased()
    }

    // StandBy shows two small widgets side by side, without a background
    private var small: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(1)
                .foregroundColor(entry.herAccent)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(clock(entry.date, tz: entry.herTimeZone))
                .font(.system(size: showsBackground ? 40 : 50, weight: .thin, design: .rounded))
                .monospacedDigit()
                .foregroundColor(ink)
                .lineLimit(1).minimumScaleFactor(0.5)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                Image(systemName: MoonMath.symbolName(phase: MoonMath.phase(at: entry.date)))
                    .foregroundColor(ink.opacity(0.85))
                Image(systemName: weatherSymbol(entry.herIconCode))
                    .symbolRenderingMode(.hierarchical)
                Text("\(entry.herTemp)°")
            }
            .font(.system(size: 15, weight: .regular, design: .rounded))
            .foregroundColor(ink.opacity(0.75))
            Text(dayPart(entry.date, tz: entry.herTimeZone))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundColor(ink.opacity(0.45))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var medium: some View {
        HStack(spacing: 18) {
            VStack(spacing: 6) {
                Image(systemName: MoonMath.symbolName(phase: MoonMath.phase(at: entry.date)))
                    .font(.system(size: 54, weight: .ultraLight))
                    .foregroundColor(ink.opacity(0.85))
                Text("\(Int((MoonMath.illumination(at: entry.date) * 100).rounded()))% lit")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundColor(ink.opacity(0.4))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(1)
                    .foregroundColor(entry.herAccent)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(clock(entry.date, tz: entry.herTimeZone))
                    .font(.system(size: 48, weight: .thin, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(ink)
                    .lineLimit(1).minimumScaleFactor(0.5)
                HStack(spacing: 6) {
                    Image(systemName: weatherSymbol(entry.herIconCode))
                        .symbolRenderingMode(.hierarchical)
                    Text("\(entry.herTemp)° · \(dayPart(entry.date, tz: entry.herTimeZone))")
                }
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundColor(ink.opacity(0.7))
                Text("Your time \(clock(entry.date, tz: .current, ampm: true))")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(ink.opacity(0.4))
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Helpers

    private func clock(_ date: Date, tz: TimeZone, ampm: Bool = false) -> String {
        let f = DateFormatter()
        let use24h = UserDefaults(suiteName: "group.com.ankur.LDWeather")?.bool(forKey: "use24HourClock") ?? false
        f.dateFormat = use24h ? "HH:mm" : (ampm ? "h:mm a" : "h:mm")
        f.timeZone = tz
        return f.string(from: date)
    }

    private func dayPart(_ date: Date, tz: TimeZone) -> String {
        var cal = Calendar.current
        cal.timeZone = tz
        switch cal.component(.hour, from: date) {
        case 22...23, 0..<6: return "Night there"
        case 6..<9:          return "Morning there"
        case 9..<17:         return "Daytime there"
        default:             return "Evening there"
        }
    }

    private func firstWord(_ s: String) -> String {
        s.split(separator: ",").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? s
    }

    private func weatherSymbol(_ code: String) -> String {
        switch code {
        case "01d": return "sun.max.fill"
        case "01n": return "moon.stars.fill"
        case "02d": return "cloud.sun.fill"
        case "02n": return "cloud.moon.fill"
        case "03d", "03n", "04d", "04n": return "cloud.fill"
        case "09d", "09n": return "cloud.drizzle.fill"
        case "10d": return "cloud.sun.rain.fill"
        case "10n": return "cloud.moon.rain.fill"
        case "11d", "11n": return "cloud.bolt.rain.fill"
        case "13d", "13n": return "snowflake"
        case "50d", "50n": return "cloud.fog.fill"
        default: return "cloud.fill"
        }
    }
}

private func bedsideColor(hex: String) -> Color {
    let clean = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    guard clean.count == 6, let v = UInt32(clean, radix: 16) else { return Color(red: 1.0, green: 0.6, blue: 0.75) }
    return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

struct BedsideWidget: Widget {
    let kind: String = "BedsideWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BedsideProvider()) { entry in
            BedsideWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(red: 0.04, green: 0.04, blue: 0.10),
                                            Color(red: 0.10, green: 0.08, blue: 0.20)],
                                   startPoint: .top, endPoint: .bottom)
                }
        }
        .configurationDisplayName("Bedside")
        .description("Their time, their sky and the Moon. Made for StandBy at night.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
