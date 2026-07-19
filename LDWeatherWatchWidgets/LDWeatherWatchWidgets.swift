import WidgetKit
import SwiftUI

// MARK: - Timeline
struct PairEntry: TimelineEntry {
    let date: Date
    let myName: String; let herName: String
    let myTemp: Int?;   let herTemp: Int?
    let mySymbol: String; let herSymbol: String

    static let sample = PairEntry(date: .now, myName: "Ankur", herName: "Ammu",
                                  myTemp: 21, herTemp: 26,
                                  mySymbol: "cloud.sun.fill", herSymbol: "sun.max.fill")
}

struct PairProvider: TimelineProvider {
    func placeholder(in context: Context) -> PairEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (PairEntry) -> Void) {
        if context.isPreview { completion(.sample); return }
        completion(entryFromCache())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PairEntry>) -> Void) {
        Task {
            let snap = await WatchWeatherStore.fetch() ?? WatchWeatherStore.lastSnapshot()
            let pair = WatchWeatherStore.loadPair()
            let entry = PairEntry(date: .now,
                                  myName: pair.myName, herName: pair.herName,
                                  myTemp: snap?.myTemp, herTemp: snap?.herTemp,
                                  mySymbol: snap?.mySymbol ?? "cloud.fill",
                                  herSymbol: snap?.herSymbol ?? "cloud.fill")
            // Complication budget is limited — every 30 min is sustainable.
            let next = Calendar.current.date(byAdding: .minute, value: 30, to: .now)!
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }

    private func entryFromCache() -> PairEntry {
        let pair = WatchWeatherStore.loadPair()
        let snap = WatchWeatherStore.lastSnapshot()
        return PairEntry(date: .now, myName: pair.myName, herName: pair.herName,
                         myTemp: snap?.myTemp, herTemp: snap?.herTemp,
                         mySymbol: snap?.mySymbol ?? "cloud.fill",
                         herSymbol: snap?.herSymbol ?? "cloud.fill")
    }
}

// MARK: - Views
struct PairComplicationView: View {
    let entry: PairEntry
    @Environment(\.widgetFamily) private var family

    private func t(_ v: Int?) -> String { v.map { "\($0)°" } ?? "—" }
    private func initial(_ s: String) -> String { String(s.prefix(1)).uppercased() }

    var body: some View {
        switch family {
        case .accessoryCircular:
            VStack(spacing: 0) {
                row(initial(entry.myName), entry.mySymbol, t(entry.myTemp), size: 10)
                Divider().frame(width: 26)
                row(initial(entry.herName), entry.herSymbol, t(entry.herTemp), size: 10)
            }
            .containerBackground(for: .widget) { Color.clear }

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: entry.mySymbol).font(.system(size: 12))
                    Text(entry.myName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(t(entry.myTemp)).font(.system(size: 14, weight: .bold, design: .rounded))
                }
                .widgetAccentable()
                HStack(spacing: 4) {
                    Image(systemName: entry.herSymbol).font(.system(size: 12))
                    Text(entry.herName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(t(entry.herTemp)).font(.system(size: 14, weight: .bold, design: .rounded))
                }
            }
            .containerBackground(for: .widget) { Color.clear }

        case .accessoryInline:
            // Single line; keep it terse
            Text("\(initial(entry.myName)) \(t(entry.myTemp)) · \(initial(entry.herName)) \(t(entry.herTemp))")
                .containerBackground(for: .widget) { Color.clear }

        case .accessoryCorner:
            Text(t(entry.myTemp))
                .font(.system(.title3, design: .rounded, weight: .bold))
                .widgetLabel {
                    Text("\(entry.herName) \(t(entry.herTemp))")
                }
                .containerBackground(for: .widget) { Color.clear }

        default:
            Text(t(entry.myTemp))
                .containerBackground(for: .widget) { Color.clear }
        }
    }

    @ViewBuilder
    private func row(_ name: String, _ symbol: String, _ temp: String, size: CGFloat) -> some View {
        HStack(spacing: 2) {
            Text(name).font(.system(size: size, weight: .heavy, design: .rounded))
                .foregroundStyle(.secondary)
            Image(systemName: symbol).font(.system(size: size))
            Text(temp).font(.system(size: size + 2, weight: .bold, design: .rounded))
        }
        .widgetAccentable()
    }
}

// MARK: - Widget
struct OurSkyComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "OurSkyComplication", provider: PairProvider()) { entry in
            PairComplicationView(entry: entry)
        }
        .configurationDisplayName("Both Skies")
        .description("Your weather and theirs, together.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular,
                            .accessoryInline, .accessoryCorner])
    }
}

@main
struct LDWeatherWatchWidgetsBundle: WidgetBundle {
    var body: some Widget {
        OurSkyComplication()
    }
}
