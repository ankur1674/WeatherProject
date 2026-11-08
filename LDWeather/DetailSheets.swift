import SwiftUI
import Contacts
import ContactsUI
import WeatherKit
import SpriteKit
import MapKit
import Combine
import ActivityKit
import LinkPresentation
import Charts
import UIKit
import CoreLocation
import StoreKit
import UserNotifications

// MARK: - WEATHER ALERT BANNER
struct WeatherAlertBanner: View {
    let alert: AlertWeather
    let cityName: String
    let accentColor: Color
    let timezoneOffset: Int

    @State private var expanded = false

    // Derive severity color from event keywords
    private var severityColor: Color {
        let e = alert.event.lowercased()
        if e.contains("tornado") || e.contains("hurricane") || e.contains("extreme") ||
           e.contains("emergency") || e.contains("warning") {
            return Color(red: 1.0, green: 0.3, blue: 0.3)   // red — severe
        } else if e.contains("watch") || e.contains("advisory") || e.contains("wind") ||
                  e.contains("thunder") || e.contains("storm") || e.contains("flood") {
            return Color(red: 1.0, green: 0.70, blue: 0.15) // amber — moderate
        } else {
            return Color(red: 1.0, green: 0.92, blue: 0.35) // yellow — minor
        }
    }

    private var alertIcon: String {
        let e = alert.event.lowercased()
        if e.contains("tornado")                              { return "tornado" }
        if e.contains("hurricane") || e.contains("cyclone")  { return "hurricane" }
        if e.contains("flood")                                { return "drop.triangle.fill" }
        if e.contains("snow") || e.contains("blizzard") || e.contains("ice") { return "snowflake.circle.fill" }
        if e.contains("thunder") || e.contains("lightning")  { return "cloud.bolt.fill" }
        if e.contains("wind")                                 { return "wind" }
        if e.contains("fog")                                  { return "cloud.fog.fill" }
        if e.contains("heat")                                 { return "thermometer.sun.fill" }
        if e.contains("fire")                                 { return "flame.fill" }
        return "exclamationmark.triangle.fill"
    }

    private func fmtAlertTime(_ t: TimeInterval) -> String {
        Fmt.get(format: "MMM d, h:mm a", tz: timezoneOffset).string(from: Date(timeIntervalSince1970: t))
    }

    var body: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { expanded.toggle() }
        }) {
            VStack(alignment: .leading, spacing: 0) {
                // ── Collapsed row ──
                HStack(spacing: 10) {
                    // Severity stripe
                    RoundedRectangle(cornerRadius: 2)
                        .fill(severityColor)
                        .frame(width: 3)
                        .padding(.vertical, 2)

                    Image(systemName: alertIcon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(severityColor)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(alert.event.uppercased())
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundColor(severityColor)
                        Text(cityName)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.73))
                    }

                    Spacer()

                    Text(fmtAlertTime(alert.end))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.67))
                        .multilineTextAlignment(.trailing)

                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.64))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                // ── Expanded detail ──
                if expanded {
                    VStack(alignment: .leading, spacing: 6) {
                        Divider().background(Color.white.opacity(0.1))
                            .padding(.horizontal, 14)

                        Text(alert.description)
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(.white.opacity(0.85))
                            .lineSpacing(3)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 6)

                        HStack(spacing: 4) {
                            Image(systemName: "clock")
                                .font(.system(size: 10))
                            Text("\(fmtAlertTime(alert.start)) – \(fmtAlertTime(alert.end))")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                        }
                        .foregroundColor(.white.opacity(0.64))
                        .padding(.horizontal, 14)
                        .padding(.bottom, 12)

                        if !alert.sender_name.isEmpty {
                            Text("Source: \(alert.sender_name)")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundColor(.white.opacity(0.58))
                                .padding(.horizontal, 14)
                                .padding(.bottom, 10)
                        }
                    }
                    .transition(.opacity)
                }
            }
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(severityColor.opacity(0.08)))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(severityColor.opacity(0.35), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - DETAIL SHEETS
struct AQIDetailSheet: View {
    let myCity: String; let herCity: String
    let myAQIForecast: [AQIData]; let herAQIForecast: [AQIData]
    let myOffset: Int; let herOffset: Int
    @AppStorage("myName")           private var myName        = "Me"
    @AppStorage("partnerName")      private var partnerName   = "Them"
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var myAccent:      Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")

    private var dominantAQI: Int {
        max(myAQIForecast.first?.main.aqi ?? 1, herAQIForecast.first?.main.aqi ?? 1)
    }

    private var bgGradient: [Color] {
        let c = getAQIColor(dominantAQI)
        return [c.opacity(0.15), Color(red: 0.04, green: 0.05, blue: 0.12)]
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: bgGradient, startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            // Subtle radial glow at the top
            RadialGradient(
                colors: [getAQIColor(dominantAQI).opacity(0.12), .clear],
                center: .top, startRadius: 0, endRadius: 400
            ).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    // Header
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(getAQIColor(dominantAQI).opacity(0.15))
                                .frame(width: 40, height: 40)
                            Image(systemName: "aqi.low")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(getAQIColor(dominantAQI))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Air Quality")
                                .font(.system(size: 22, weight: .heavy, design: .rounded))
                                .foregroundColor(.white)
                            Text(getAQIText(dominantAQI).uppercased())
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundColor(getAQIColor(dominantAQI))
                                .tracking(0.5)
                        }
                        Spacer()
                    }
                    .padding(.top, 8)

                    aqiBlock(name: myName, city: myCity, data: myAQIForecast, offset: myOffset, color: myAccent)
                    aqiBlock(name: partnerName, city: herCity, data: herAQIForecast, offset: herOffset, color: partnerAccent)
                }
                .padding(20)
                .padding(.bottom, 20)
            }
        }

        .onAppear {
            myAccent      = Color(hex: myAccentHex)
            partnerAccent = Color(hex: partnerAccentHex)
        }
        .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
    }

    func aqiBlock(name: String, city: String, data: [AQIData], offset: Int, color: Color) -> some View {
        let aqi = data.first?.main.aqi ?? 0
        let aqiColor = getAQIColor(aqi)
        let aqiText  = getAQIText(aqi)
        return VStack(alignment: .leading, spacing: 16) {

            // City header
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(name.uppercased())
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundColor(color)
                    .tracking(0.5)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                Text("·").foregroundColor(.white.opacity(0.58))
                Text(city.uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
                    .lineLimit(1).truncationMode(.tail)
            }

            // Main score row
            HStack(spacing: 20) {
                // Circular gauge
                ZStack {
                    Circle()
                        .trim(from: 0.0, to: 0.75)
                        .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(135))
                    Circle()
                        .trim(from: 0.0, to: aqiFrac(aqi) * 0.75)
                        .stroke(
                            AngularGradient(colors: [aqiColor.opacity(0.45), aqiColor], center: .center),
                            style: StrokeStyle(lineWidth: 8, lineCap: .round)
                        )
                        .rotationEffect(.degrees(135))
                        .shadow(color: aqiColor.opacity(0.5), radius: 6)
                        .animation(.easeOut(duration: 0.8), value: aqi)
                    VStack(spacing: -1) {
                        Text("\(aqi)")
                            .font(.system(size: 30, weight: .black, design: .rounded))
                            .foregroundColor(.white)
                            .contentTransition(.numericText())
                        Text("US AQI")
                            .font(.system(size: 8, weight: .heavy, design: .rounded))
                            .foregroundColor(.white.opacity(0.64))
                            .tracking(0.5)
                    }
                }
                .frame(width: 96, height: 96)

                VStack(alignment: .leading, spacing: 8) {
                    // Quality badge
                    Text(aqiText.uppercased())
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundColor(aqiColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(aqiColor.opacity(0.15))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(aqiColor.opacity(0.3), lineWidth: 1))

                    Text(aqiAdvice(aqi))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.7))
                        .lineSpacing(2)
                }
                Spacer()
            }

            // 5-segment quality bar
            AQIQualityBar(aqi: aqi)

            // Forecast chart
            AQIChart(data: Array(data.prefix(12)), offset: offset)

            // Pollutant grid
            if let c = data.first?.components {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    pollutantCard(name: "PM2.5", value: c["pm2_5"] ?? 0, color: aqiColor)
                    pollutantCard(name: "PM10",  value: c["pm10"]  ?? 0, color: aqiColor)
                    pollutantCard(name: "O₃",    value: c["o3"]    ?? 0, color: aqiColor)
                    pollutantCard(name: "NO₂",   value: c["no2"]   ?? 0, color: aqiColor)
                    pollutantCard(name: "SO₂",   value: c["so2"]   ?? 0, color: aqiColor)
                    pollutantCard(name: "CO",     value: c["co"]    ?? 0, color: aqiColor)
                }
            }
        }
        .padding(18)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(aqiColor.opacity(0.2), lineWidth: 1))
    }

    private func pollutantCard(name: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.7))
            Text(String(format: "%.1f", value))
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
            Text("μg/m³")
                .font(.system(size: 8, weight: .medium))
                .foregroundColor(.white.opacity(0.58))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(color.opacity(0.1), lineWidth: 1))
    }

    private func aqiAdvice(_ aqi: Int) -> String {
        switch aqiCategory(aqi) {
        case 0: return "Air quality is great.\nEnjoy the outdoors."
        case 1: return "Acceptable air quality.\nUnusually sensitive people take care."
        case 2: return "Sensitive groups may feel effects.\nEase up on long outdoor exertion."
        case 3: return "Everyone may feel effects.\nLimit prolonged time outdoors."
        case 4: return "Health alert.\nAvoid outdoor exertion."
        default: return "Hazardous conditions.\nStay indoors if possible."
        }
    }

    func comp(n: String, v: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(n).font(.system(size: 8)).bold().foregroundColor(.white.opacity(0.64))
            Text(String(format: "%.1f", v)).font(.system(size: 12, weight: .bold)).foregroundColor(.white)
            Text("μg/m³").font(.system(size: 6)).foregroundColor(.white.opacity(0.58))
        }.padding(8).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.04)).cornerRadius(8)
    }
}

// MARK: - AQI GAUGE VIEW
struct AQIGaugeView: View {
    let aqi: Int
    @State private var progress: CGFloat = 0

    private var aqiColor: Color { getAQIColor(aqi) }
    private var sweep: CGFloat { CGFloat(aqiFrac(aqi)) }

    var body: some View {
        ZStack {
            // Track arc
            Circle()
                .trim(from: 0.15, to: 0.85)
                .stroke(Color.white.opacity(0.08), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(90))
                .frame(width: 90, height: 90)

            // Coloured fill arc
            Circle()
                .trim(from: 0.15, to: 0.15 + (0.70 * progress))
                .stroke(
                    AngularGradient(
                        colors: [.green, .yellow, .orange, .red, .purple],
                        center: .center,
                        startAngle: .degrees(90 + 0.15 * 360),
                        endAngle:   .degrees(90 + 0.85 * 360)
                    ),
                    style: StrokeStyle(lineWidth: 9, lineCap: .round)
                )
                .rotationEffect(.degrees(90))
                .frame(width: 90, height: 90)

            // Tick marks for each level
            ForEach(1...5, id: \.self) { level in
                let angle = 0.15 + (0.70 * CGFloat(level) / 5.0)
                Circle()
                    .fill(Color.white.opacity(0.25))
                    .frame(width: 4, height: 4)
                    .offset(y: -38)
                    .rotationEffect(.degrees(angle * 360.0 + 90.0))
            }

            // Center label
            VStack(spacing: 0) {
                Image(systemName: aqiIcon(aqi))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(aqiColor)
                Text("AQI")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(.white.opacity(0.61))
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.0)) { progress = sweep }
        }
        .onChange(of: aqi) { _ in
            progress = 0
            withAnimation(.easeOut(duration: 1.0)) { progress = sweep }
        }
    }

    private func aqiIcon(_ aqi: Int) -> String {
        switch aqiCategory(aqi) {
        case 0: return "leaf.fill"
        case 1: return "aqi.low"
        case 2: return "aqi.medium"
        case 3: return "aqi.high"
        default: return "exclamationmark.triangle.fill"
        }
    }
}

// MARK: - AQI QUALITY BAR
struct AQIQualityBar: View {
    let aqi: Int
    private let levels = ["Good","Mod","USG","Unhlth","V.Unh","Haz"]

    var body: some View {
        let active = aqiCategory(aqi)
        VStack(spacing: 4) {
            HStack(spacing: 3) {
                ForEach(0..<6, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(i == active ? aqiColors[i] : aqiColors[i].opacity(0.18))
                        .frame(height: i == active ? 10 : 6)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(i == active ? aqiColors[i] : Color.clear, lineWidth: 1)
                        )
                        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: aqi)
                }
            }
            HStack(spacing: 0) {
                ForEach(0..<6, id: \.self) { i in
                    Text(levels[i])
                        .font(.system(size: 7, weight: i == active ? .heavy : .regular, design: .rounded))
                        .foregroundColor(i == active ? aqiColors[i] : .white.opacity(0.25))
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

struct AQIChart: View {
    let data: [AQIData]; let offset: Int
    var chartData: [AQIData] { Array(data.prefix(12)) }
    var xVals: [Date] { chartData.enumerated().compactMap { i, item in i % 3 == 0 ? shiftedDate(unix: item.dt, offset: offset) : nil } }

    // Chart tops out at 300 (Very Unhealthy); higher saturates so the line stays readable.
    private var chartMax: Double {
        min(300, max(100, (chartData.map { Double($0.main.aqi) }.max() ?? 100) * 1.15))
    }

    var body: some View {
        if chartData.isEmpty {
            Text("No forecast data").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.58))
                .frame(maxWidth: .infinity).frame(height: 100)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("12-HOUR FORECAST")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundColor(.white.opacity(0.64))
                    .tracking(1)

                Chart(chartData, id: \.dt) { item in
                    let d = shiftedDate(unix: item.dt, offset: offset)
                    let a = min(300, item.main.aqi)
                    let c = getAQIColor(item.main.aqi)
                    AreaMark(x: .value("T", d), y: .value("AQI", Double(a)))
                        .foregroundStyle(LinearGradient(colors: [c.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("T", d), y: .value("AQI", Double(a)))
                        .foregroundStyle(c)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("T", d), y: .value("AQI", Double(a)))
                        .foregroundStyle(c)
                        .symbolSize(24)
                }
                .frame(height: 100)
                .chartYScale(domain: 0...chartMax)
                .chartPlotStyle { $0.background(Color.white.opacity(0.02)).cornerRadius(8) }
                .chartYAxis {
                    AxisMarks(values: [50, 100, 150, 200, 300]) { v in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3])).foregroundStyle(Color.white.opacity(0.06))
                        AxisValueLabel {
                            if let n = v.as(Int.self) {
                                Text("\(n)")
                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.61))
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: xVals) { v in
                        if let d = v.as(Date.self) {
                            AxisValueLabel(anchor: .top) {
                                Text(getChartTime(d))
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white.opacity(0.67))
                                    .fixedSize()
                            }
                        }
                    }
                }
            }
        }
    }
}

struct RainDetailSheet: View {
    let myCity: String; let herCity: String
    let myForecast: [HourlyWeather]; let herForecast: [HourlyWeather]
    let myOffset: Int; let herOffset: Int
    let startWithHer: Bool
    @AppStorage("myName")           private var myName        = "Me"
    @AppStorage("partnerName")      private var partnerName   = "Them"
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var myAccent:      Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")

    var body: some View {
        ZStack {
            Color.appBG.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    HStack(spacing: 8) {
                        Image(systemName: "drop.fill")
                            .foregroundColor(myAccent)
                            .font(.system(size: 16, weight: .bold))
                        Text("Rain Forecast")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                        Spacer()
                    }
                    .padding(.top, 4)

                    if startWithHer {
                        RainDetailBlock(name: partnerName, city: herCity,
                                        forecast: herForecast, offset: herOffset, color: partnerAccent)
                        RainDetailBlock(name: myName, city: myCity,
                                        forecast: myForecast, offset: myOffset, color: myAccent)
                    } else {
                        RainDetailBlock(name: myName, city: myCity,
                                        forecast: myForecast, offset: myOffset, color: myAccent)
                        RainDetailBlock(name: partnerName, city: herCity,
                                        forecast: herForecast, offset: herOffset, color: partnerAccent)
                    }
                }
                .padding(24)
            }
        }
        .onAppear {
            myAccent      = Color(hex: myAccentHex)
            partnerAccent = Color(hex: partnerAccentHex)
        }
        .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
    }
}

struct RainDetailBlock: View {
    let name: String; let city: String
    let forecast: [HourlyWeather]; let offset: Int; let color: Color

    private var hours: [HourlyWeather] { Array(forecast.prefix(12)) }
    private var maxPop: Double { hours.compactMap { $0.pop }.max() ?? 0.01 }
    private var badge: String  { maxPop > 0.2 ? "Rain expected" : "Mostly clear" }
    private var badgeIcon: String { maxPop > 0.2 ? "drop.fill" : "sun.max.fill" }
    private var badgeColor: Color { maxPop > 0.2 ? color : .white.opacity(0.35) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(spacing: 6) {
                Text(name.uppercased())
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundColor(color)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                Text("·").foregroundColor(.white.opacity(0.58))
                Text(city)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
                    .lineLimit(1).truncationMode(.tail)
                    .layoutPriority(-1)
                Spacer(minLength: 6)
                HStack(spacing: 4) {
                    Image(systemName: badgeIcon).font(.system(size: 10))
                    Text(badge).font(.system(size: 11, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundColor(badgeColor)
                .fixedSize(horizontal: true, vertical: false)
            }

            // Raindrop gauge row — one filled drop per hour
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(hours.enumerated()), id: \.offset) { idx, item in
                        let pop    = item.pop ?? 0
                        let isNow  = idx == 0
                        let label  = isNow ? "Now" : Fmt.hourLabel(unix: item.dt, tz: offset)
                        RainDropCell(pop: pop, label: label, isNow: isNow, color: color)
                    }
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(color.opacity(0.15), lineWidth: 1))
    }
}

struct RainDropCell: View {
    let pop: Double      // 0…1
    let label: String
    let isNow: Bool
    let color: Color

    // Raindrop path — teardrop pointing down
    private func dropPath(in rect: CGRect) -> Path {
        var p = Path()
        let cx = rect.midX
        let top = rect.minY
        let bot = rect.maxY
        let w   = rect.width * 0.52
        // top pointed tip, round bottom
        p.move(to: CGPoint(x: cx, y: top))
        p.addCurve(to: CGPoint(x: cx + w, y: bot * 0.62),
                   control1: CGPoint(x: cx + w * 0.9, y: top + (bot - top) * 0.25),
                   control2: CGPoint(x: cx + w,        y: bot * 0.42))
        p.addArc(center: CGPoint(x: cx, y: bot * 0.62),
                 radius: w,
                 startAngle: .degrees(0),
                 endAngle:   .degrees(180),
                 clockwise:  false)
        p.addCurve(to: CGPoint(x: cx, y: top),
                   control1: CGPoint(x: cx - w,        y: bot * 0.42),
                   control2: CGPoint(x: cx - w * 0.9,  y: top + (bot - top) * 0.25))
        p.closeSubpath()
        return p
    }

    var body: some View {
        VStack(spacing: 6) {
            // Drop gauge: outline + filled portion from bottom
            ZStack {
                GeometryReader { geo in
                    let rect = CGRect(x: 0, y: 0, width: geo.size.width, height: geo.size.height)
                    let fillH = geo.size.height * CGFloat(pop)
                    let fillY = geo.size.height - fillH

                    // Outline shell
                    dropPath(in: rect)
                        .stroke(color.opacity(0.35), lineWidth: 1.5)

                    // Filled water level (clip to drop shape)
                    Rectangle()
                        .fill(LinearGradient(colors: [color, color.opacity(0.55)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(height: max(0, fillH))
                        .offset(y: fillY)
                        .clipShape(dropPath(in: rect).offsetBy(dx: 0, dy: 0) as Path)
                        // clip the fill rectangle to the drop shape
                        .mask(dropPath(in: rect))
                }
            }
            .frame(width: 30, height: 40)
            .opacity(pop < 0.02 ? 0.25 : 1)

            // Percentage
            Text(pop < 0.01 ? "—" : "\(Int(pop * 100))%")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundColor(pop > 0.2 ? color : .white.opacity(0.35))

            // Time
            Text(label)
                .font(.system(size: 9, weight: isNow ? .heavy : .regular, design: .rounded))
                .foregroundColor(isNow ? .white : .white.opacity(0.45))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(isNow ? color.opacity(0.12) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct WindDetailSheet: View {
    let myCity: String; let herCity: String
    let myForecast: [HourlyWeather]; let herForecast: [HourlyWeather]
    let myOffset: Int; let herOffset: Int
    let startWithHer: Bool
    @AppStorage("myName")           private var myName        = "Me"
    @AppStorage("partnerName")      private var partnerName   = "Them"
    @AppStorage("useFahrenheit")    private var useImperial   = false
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var myAccent:      Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")

    var body: some View {
        ZStack {
            Color.appBG.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    HStack(spacing: 8) {
                        Image(systemName: "wind")
                            .foregroundColor(.sunGold)
                            .font(.system(size: 16, weight: .bold))
                        Text("Wind Forecast")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                        Spacer()
                        Text(useImperial ? "mph" : "km/h")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.61))
                    }
                    .padding(.top, 4)

                    if startWithHer {
                        WindDetailBlock(name: partnerName, city: herCity,
                                        forecast: herForecast, offset: herOffset,
                                        color: partnerAccent, useImperial: useImperial)
                        WindDetailBlock(name: myName, city: myCity,
                                        forecast: myForecast, offset: myOffset,
                                        color: myAccent, useImperial: useImperial)
                    } else {
                        WindDetailBlock(name: myName, city: myCity,
                                        forecast: myForecast, offset: myOffset,
                                        color: myAccent, useImperial: useImperial)
                        WindDetailBlock(name: partnerName, city: herCity,
                                        forecast: herForecast, offset: herOffset,
                                        color: partnerAccent, useImperial: useImperial)
                    }
                }
                .padding(24)
            }
        }
        .onAppear {
            myAccent      = Color(hex: myAccentHex)
            partnerAccent = Color(hex: partnerAccentHex)
        }
        .onChange(of: myAccentHex)      { myAccent      = Color(hex: $0) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
    }
}

struct WindDetailBlock: View {
    let name: String; let city: String
    let forecast: [HourlyWeather]; let offset: Int
    let color: Color; let useImperial: Bool

    private var hours: [HourlyWeather] { Array(forecast.prefix(12)) }
    private func speed(_ s: Double) -> Double { useImperial ? s * 0.621371 : s }
    private var maxSpeed: Double { max(hours.map { speed($0.wind_speed) }.max() ?? 1, 1) }
    private var peakText: String {
        guard let peak = hours.max(by: { $0.wind_speed < $1.wind_speed }) else { return "" }
        return "Peak \(Int(speed(peak.wind_speed))) \(useImperial ? "mph" : "km/h")"
    }
    private func windLabel(_ s: Double) -> String {
        let k = s * 3.6
        if k < 12  { return "Calm" }
        if k < 29  { return "Light" }
        if k < 50  { return "Moderate" }
        if k < 75  { return "Fresh" }
        return "Strong"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header
            HStack(spacing: 6) {
                Text(name.uppercased())
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundColor(color)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                Text("·").foregroundColor(.white.opacity(0.58))
                Text(city)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
                    .lineLimit(1).truncationMode(.tail)
                    .layoutPriority(-1)
                Spacer(minLength: 6)
                Text(peakText)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(color.opacity(0.8))
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            }

            // Wind arc dial row
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(hours.enumerated()), id: \.offset) { idx, item in
                        let w     = speed(item.wind_speed)
                        let isNow = idx == 0
                        let label = isNow ? "Now" : Fmt.hourLabel(unix: item.dt, tz: offset)
                        let unit  = useImperial ? "mph" : "km/h"
                        WindCompassCell(speedVal: Int(w), unit: unit,
                                        deg: item.wind_deg ?? 0,
                                        windLabel: windLabel(item.wind_speed),
                                        label: label, isNow: isNow, color: color)
                    }
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(18)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(color.opacity(0.15), lineWidth: 1))
    }
}

struct WindCompassCell: View {
    let speedVal: Int
    let unit: String
    let deg: Double
    let windLabel: String
    let label: String
    let isNow: Bool
    let color: Color

    private var cardinal: String {
        let dirs = ["N","NE","E","SE","S","SW","W","NW"]
        return dirs[Int((deg + 22.5) / 45) % 8]
    }

    // Arrow rotation: wind FROM deg means arrow points TO deg+180
    private var arrowRotation: Double { deg + 180.0 }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                // Background circle
                Circle()
                    .fill(isNow ? color.opacity(0.10) : Color.white.opacity(0.04))
                    .frame(width: 52, height: 52)
                Circle()
                    .stroke(isNow ? color.opacity(0.30) : Color.white.opacity(0.08), lineWidth: 1)
                    .frame(width: 52, height: 52)

                // Direction arrow using SF Symbol rotated
                Image(systemName: "arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(isNow ? color : .white.opacity(0.5))
                    .rotationEffect(.degrees(arrowRotation))

                // Speed overlay — bottom of circle
                Text("\(speedVal)")
                    .font(.system(size: 9, weight: .black, design: .rounded))
                    .foregroundColor(isNow ? color : .white.opacity(0.6))
                    .offset(y: 16)
            }
            .frame(width: 52, height: 52)

            // Cardinal direction
            Text(cardinal)
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundColor(isNow ? color : .white.opacity(0.5))

            // Wind strength label
            Text(windLabel)
                .font(.system(size: 8, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.61))

            // Time label
            Text(label)
                .font(.system(size: 9, weight: isNow ? .heavy : .regular, design: .rounded))
                .foregroundColor(isNow ? .white : .white.opacity(0.4))
        }
        .padding(.horizontal, 5)
    }
}

// MARK: - SOURCE PICKER (shown when a non-HRRR city is selected with Open-Meteo)
struct SourcePickerItem: Identifiable {
    let id = UUID()
    let isMe: Bool
    let cityName: String
    let lat: Double
    let lon: Double
}

struct SourcePickerSheet: View {
    let item: SourcePickerItem
    let myAccent: Color
    let partnerAccent: Color
    let myName: String
    let partnerName: String
    let onPick: (String) -> Void

    private var accent: Color { item.isMe ? myAccent : partnerAccent }
    private var personName: String { item.isMe ? myName : partnerName }

    private let sources: [(id: String, name: String, icon: String, desc: String)] = [
        ("weather_kit",  "Apple WeatherKit",  "apple.logo",                       "Most accurate, native Apple data"),
        ("open_meteo",   "Open-Meteo (GFS)",  "antenna.radiowaves.left.and.right", "Free, global, updates every 6h"),
        ("open_weather", "OpenWeather",        "cloud.sun.fill",                   "Good global coverage"),
    ]

    var body: some View {
        ZStack {
            Color.appBG.ignoresSafeArea()

            VStack(spacing: 0) {
                // Handle
                Capsule()
                    .fill(Color.white.opacity(0.2))
                    .frame(width: 36, height: 4)
                    .padding(.top, 14)
                    .padding(.bottom, 20)

                // Header
                VStack(spacing: 6) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundColor(accent)
                    Text("Choose a source for \(item.cityName)")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                    Text("HRRR radar isn't available here — \(personName) needs a different source.")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.67))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
                .padding(.bottom, 24)

                // Source cards
                VStack(spacing: 10) {
                    ForEach(sources, id: \.id) { source in
                        Button(action: { onPick(source.id) }) {
                            HStack(spacing: 16) {
                                ZStack {
                                    Circle()
                                        .fill(accent.opacity(0.15))
                                        .frame(width: 44, height: 44)
                                    Image(systemName: source.icon)
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundColor(accent)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(source.name)
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                        .foregroundColor(.white)
                                    Text(source.desc)
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.67))
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.white.opacity(0.55))
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                            .background(Color.white.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(accent.opacity(0.2), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)

                Spacer()
            }
        }
    }
}
