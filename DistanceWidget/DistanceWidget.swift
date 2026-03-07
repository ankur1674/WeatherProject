import WidgetKit
import SwiftUI

// MARK: - 1. THE EXPANDED DATA MODEL
struct WeatherEntry: TimelineEntry {
    let date: Date
    let myCity: String
    let herCity: String
    let myTemp: Int
    let herTemp: Int
    let myIcon: String
    let herIcon: String
    let myFeelsLike: Int
    let herFeelsLike: Int
    let myPop: Int
    let herPop: Int
    let myWind: Int
    let herWind: Int
}

// MARK: - 2. THE ENGINE (Reading from the App Group)
struct WeatherProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeatherEntry {
        WeatherEntry(date: Date(), myCity: "MISSISSAUGA", herCity: "CHICAGO", myTemp: 18, herTemp: 24, myIcon: "sun.max.fill", herIcon: "cloud.sun.fill", myFeelsLike: 20, herFeelsLike: 26, myPop: 10, herPop: 0, myWind: 15, herWind: 8)
    }

    func getSnapshot(in context: Context, completion: @escaping (WeatherEntry) -> ()) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeatherEntry>) -> ()) {
        // Looking inside the secure tunnel for live data!
        let sharedDefaults = UserDefaults(suiteName: "group.com.ankur.LDWeather")
        
        let entry = WeatherEntry(
            date: Date(),
            myCity: sharedDefaults?.string(forKey: "myCity") ?? "MISSISSAUGA",
            herCity: sharedDefaults?.string(forKey: "herCity") ?? "CHICAGO",
            myTemp: sharedDefaults?.integer(forKey: "myTemp") ?? 0,
            herTemp: sharedDefaults?.integer(forKey: "herTemp") ?? 0,
            myIcon: sharedDefaults?.string(forKey: "myIcon") ?? "cloud.sun.fill",
            herIcon: sharedDefaults?.string(forKey: "herIcon") ?? "cloud.sun.fill",
            
            myFeelsLike: sharedDefaults?.integer(forKey: "myFeelsLike") ?? 0,
            herFeelsLike: sharedDefaults?.integer(forKey: "herFeelsLike") ?? 0,
            myPop: sharedDefaults?.integer(forKey: "myPop") ?? 0,
            herPop: sharedDefaults?.integer(forKey: "herPop") ?? 0,
            myWind: sharedDefaults?.integer(forKey: "myWind") ?? 0,
            herWind: sharedDefaults?.integer(forKey: "herWind") ?? 0
        )
        
        let nextUpdate = Calendar.current.date(byAdding: .hour, value: 1, to: Date())!
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }
}

// MARK: - 3. THE UI DESIGN
struct DistanceWidgetEntryView : View {
    var entry: WeatherProvider.Entry

    var body: some View {
        VStack(spacing: 8) {
            // TOP (You)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.myCity.prefix(4).uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                
                HStack(spacing: 4) {
                    Image(systemName: entry.myIcon).foregroundColor(.cyan).font(.system(size: 14))
                    Text("\(entry.myTemp)°").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundColor(.white)
                }
                miniStatsRow(feels: entry.myFeelsLike, pop: entry.myPop, wind: entry.myWind)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            
            // CENTER (Connection Divider)
            HStack(spacing: 6) {
                Image(systemName: "heart.fill").font(.system(size: 8)).foregroundColor(.pink)
                Rectangle().frame(height: 1).foregroundColor(.white.opacity(0.15))
            }
            .padding(.vertical, 2)
            
            // BOTTOM (Her)
            VStack(alignment: .trailing, spacing: 2) {
                Text(entry.herCity.prefix(4).uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                
                HStack(spacing: 4) {
                    Text("\(entry.herTemp)°").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundColor(.white)
                    Image(systemName: entry.herIcon).foregroundColor(.pink).font(.system(size: 14))
                }
                miniStatsRow(feels: entry.herFeelsLike, pop: entry.herPop, wind: entry.herWind)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(12)
    }
    
    // A helper to draw the tiny data row perfectly
    @ViewBuilder
    func miniStatsRow(feels: Int, pop: Int, wind: Int) -> some View {
        HStack(spacing: 6) {
            Text("Feels \(feels)°")
            Text("💧 \(pop)%")
            Text("💨 \(wind)")
        }
        .font(.system(size: 8, weight: .medium, design: .rounded))
        .foregroundColor(.white.opacity(0.7))
    }
}

// MARK: - 4. THE WIDGET CONFIGURATION
struct DistanceWidget: Widget {
    let kind: String = "DistanceWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeatherProvider()) { entry in
            DistanceWidgetEntryView(entry: entry)
                .containerBackground(Color(red: 0.08, green: 0.09, blue: 0.15), for: .widget)
        }
        .configurationDisplayName("OurSky Complete")
        .description("Full shared weather details at a glance.")
        .supportedFamilies([.systemSmall])
    }
}
