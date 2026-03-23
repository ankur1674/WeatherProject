import ActivityKit
import WidgetKit
import SwiftUI

// MARK: - HELPERS (Live Activity scope)
private let laMyAccent  = Color(red: 0.55, green: 0.82, blue: 1.00)
private let laHerAccent = Color(red: 1.00, green: 0.65, blue: 0.80)
private let laHeart     = Color(red: 1.00, green: 0.55, blue: 0.75)

private func laBgColors(myIcon: String, herIcon: String) -> (Color, Color) {
    // Blend both cities' weather into the background
    let night = myIcon.contains("moon") || myIcon.contains("star") || herIcon.contains("moon")
    if night {
        return (Color(red: 0.04, green: 0.04, blue: 0.16), Color(red: 0.06, green: 0.06, blue: 0.22))
    }
    if myIcon.contains("bolt") || herIcon.contains("bolt") {
        return (Color(red: 0.06, green: 0.04, blue: 0.20), Color(red: 0.12, green: 0.06, blue: 0.26))
    }
    if myIcon.contains("rain") || herIcon.contains("rain") || myIcon.contains("drizzle") || herIcon.contains("drizzle") {
        return (Color(red: 0.06, green: 0.08, blue: 0.22), Color(red: 0.08, green: 0.12, blue: 0.30))
    }
    if myIcon.contains("snow") || herIcon.contains("snow") {
        return (Color(red: 0.10, green: 0.14, blue: 0.28), Color(red: 0.16, green: 0.20, blue: 0.36))
    }
    return (Color(red: 0.06, green: 0.08, blue: 0.20), Color(red: 0.08, green: 0.14, blue: 0.32))
}

// MARK: - WIDGET
struct DistanceWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SharedWeatherAttributes.self) { context in
            LockScreenLiveActivityView(context: context)

        } dynamicIsland: { context in
            DynamicIsland {
                // EXPANDED — Leading: My weather
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.myCity.components(separatedBy: " ").first?.uppercased() ?? "")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(.gray)
                        HStack(spacing: 4) {
                            Image(systemName: context.state.myIcon)
                                .foregroundColor(laMyAccent)
                                .font(.system(size: 14))
                            Text("\(context.state.myTemp)°")
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                        }
                        Text("Feels \(context.state.myFeelsLike)°")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.4))
                    }
                    .padding(.leading, 6)
                }

                // EXPANDED — Trailing: Partner weather
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.attributes.herCity.components(separatedBy: " ").first?.uppercased() ?? "")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(.gray)
                        HStack(spacing: 4) {
                            Text("\(context.state.herTemp)°")
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                            Image(systemName: context.state.herIcon)
                                .foregroundColor(laHerAccent)
                                .font(.system(size: 14))
                        }
                        Text("Feels \(context.state.herFeelsLike)°")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.4))
                    }
                    .padding(.trailing, 6)
                }

                // EXPANDED — Center: Heart + distance
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 10))
                            .foregroundColor(laHeart)
                        Text("\(context.state.distanceKm) km")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.35))
                    }
                    .padding(.top, 10)
                }

                // EXPANDED — Bottom: Connection badge
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 5) {
                        Image(systemName: context.state.badgeIcon)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(laHeart)
                        Text(context.state.connectionBadge)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.5))
                    }
                }

            } compactLeading: {
                // COMPACT — Leading: My icon + temp
                HStack(spacing: 3) {
                    Image(systemName: context.state.myIcon)
                        .foregroundColor(laMyAccent)
                        .font(.system(size: 11))
                    Text("\(context.state.myTemp)°")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                .padding(.leading, 4)

            } compactTrailing: {
                // COMPACT — Trailing: Partner icon + temp
                HStack(spacing: 3) {
                    Text("\(context.state.herTemp)°")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Image(systemName: context.state.herIcon)
                        .foregroundColor(laHerAccent)
                        .font(.system(size: 11))
                }
                .padding(.trailing, 4)

            } minimal: {
                // MINIMAL — just a weather icon
                Image(systemName: context.state.myIcon)
                    .foregroundColor(laMyAccent)
                    .font(.system(size: 12))
            }
        }
    }
}

// MARK: - LOCK SCREEN VIEW
struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<SharedWeatherAttributes>

    private var myCity: String {
        context.attributes.myCity.components(separatedBy: " ").first?.uppercased() ?? ""
    }
    private var herCity: String {
        context.attributes.herCity.components(separatedBy: " ").first?.uppercased() ?? ""
    }

    var body: some View {
        VStack(spacing: 0) {
            // Main weather row
            HStack(alignment: .center) {
                // My side
                VStack(alignment: .leading, spacing: 3) {
                    Text(myCity)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundColor(laMyAccent.opacity(0.8))
                        .tracking(0.5)
                    HStack(spacing: 6) {
                        Image(systemName: context.state.myIcon)
                            .font(.system(size: 20))
                            .symbolRenderingMode(.multicolor)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("\(context.state.myTemp)°")
                                .font(.system(size: 28, weight: .heavy, design: .rounded))
                                .foregroundColor(.white)
                            Text("Feels \(context.state.myFeelsLike)°")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.4))
                        }
                    }
                }

                Spacer()

                // Center — distance + badge
                VStack(spacing: 6) {
                    // Distance pill
                    HStack(spacing: 4) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 7))
                            .foregroundColor(laHeart)
                        Text("\(context.state.distanceKm) km")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.45))
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())

                    // Tension bar
                    tensionBar(
                        myTemp: context.state.myTemp,
                        herTemp: context.state.herTemp
                    )
                }

                Spacer()

                // Partner side
                VStack(alignment: .trailing, spacing: 3) {
                    Text(herCity)
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundColor(laHerAccent.opacity(0.8))
                        .tracking(0.5)
                    HStack(spacing: 6) {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("\(context.state.herTemp)°")
                                .font(.system(size: 28, weight: .heavy, design: .rounded))
                                .foregroundColor(.white)
                            Text("Feels \(context.state.herFeelsLike)°")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.4))
                        }
                        Image(systemName: context.state.herIcon)
                            .font(.system(size: 20))
                            .symbolRenderingMode(.multicolor)
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 8)

            // Connection badge bar
            HStack(spacing: 5) {
                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5)
                Image(systemName: context.state.badgeIcon)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(laHeart)
                Text(context.state.connectionBadge)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.35))
                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5)
            }
            .padding(.horizontal, 20).padding(.bottom, 12)
        }
        .background {
            let (c1, c2) = laBgColors(myIcon: context.state.myIcon, herIcon: context.state.herIcon)
            LinearGradient(colors: [c1, c2], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(
                    // Subtle accent orbs
                    ZStack {
                        Circle()
                            .fill(laMyAccent.opacity(0.08))
                            .frame(width: 120, height: 120)
                            .blur(radius: 40)
                            .offset(x: -80, y: -20)
                        Circle()
                            .fill(laHerAccent.opacity(0.08))
                            .frame(width: 120, height: 120)
                            .blur(radius: 40)
                            .offset(x: 80, y: 20)
                    }
                )
        }
    }

    @ViewBuilder
    func tensionBar(myTemp: Int, herTemp: Int) -> some View {
        let diff = Double(herTemp - myTemp)
        let absDiff = abs(diff)
        let maxDiff: Double = 15.0
        let normalized = min(1.0, absDiff / maxDiff)
        let barWidth = max(8, 45 * normalized)

        HStack(spacing: 0) {
            if absDiff <= 1.0 {
                Circle().fill(Color.white.opacity(0.5)).frame(width: 5, height: 5)
            } else if diff > 0 {
                Circle().fill(laMyAccent.opacity(0.6)).frame(width: 5, height: 5)
                Spacer()
                Capsule().fill(laHerAccent).frame(width: barWidth, height: 3)
            } else {
                Capsule().fill(laMyAccent).frame(width: barWidth, height: 3)
                Spacer()
                Circle().fill(laHerAccent.opacity(0.6)).frame(width: 5, height: 5)
            }
        }
        .frame(width: 50)
    }
}
