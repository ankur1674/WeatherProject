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

// MARK: - CONNECTION BADGE
struct ConnectionBadgeView: View {
    let badge: (text: String, icon: String, color: Color)
    private var isPerfectMatch: Bool { badge.text == "Perfect Match" }
    @State private var shimmer: CGFloat = -1
    @State private var pulse = false

    var body: some View {
        ZStack {
            // Pulse rings — only on Perfect Match
            if isPerfectMatch {
                ForEach(0..<2, id: \.self) { i in
                    Capsule()
                        .stroke(badge.color.opacity(pulse ? 0 : 0.5), lineWidth: 1)
                        .scaleEffect(pulse ? 1.5 + CGFloat(i) * 0.2 : 1)
                        .opacity(pulse ? 0 : 1)
                        .animation(
                            .easeOut(duration: 1.8)
                            .repeatForever(autoreverses: false)
                            .delay(Double(i) * 0.6),
                            value: pulse
                        )
                }
            }

            // Badge pill
            HStack(spacing: 7) {
                Image(systemName: badge.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(badge.color)
                Text(badge.text)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.94))
            }
            .padding(.horizontal, 18).padding(.vertical, 9)
            .background(
                ZStack {
                    Capsule().fill(badge.color.opacity(0.15))
                    // Shimmer sweep — only on Perfect Match
                    if isPerfectMatch {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, .white.opacity(0.25), .clear],
                                    startPoint: .init(x: shimmer, y: 0.5),
                                    endPoint:   .init(x: shimmer + 0.4, y: 0.5)
                                )
                            )
                    }
                }
            )
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(
                        isPerfectMatch
                            ? LinearGradient(colors: [badge.color.opacity(0.7), badge.color.opacity(0.3), badge.color.opacity(0.7)],
                                             startPoint: .leading, endPoint: .trailing)
                            : LinearGradient(colors: [badge.color.opacity(0.3), badge.color.opacity(0.3)],
                                             startPoint: .leading, endPoint: .trailing),
                        lineWidth: 1
                    )
            )
        }
        .frame(maxWidth: .infinity)
        .transition(.scale.combined(with: .opacity))
        .onAppear {
            guard isPerfectMatch else { return }
            pulse = true
            withAnimation(.linear(duration: 2.2).repeatForever(autoreverses: false).delay(0.5)) {
                shimmer = 1.4
            }
        }
    }
}

// MARK: - HOURLY SECTION
struct HourlySectionView: View {
    let myName: String; let myCity: String
    let partnerName: String; let herCity: String
    let myHourly: [HourlyWeather]; let herHourly: [HourlyWeather]
    let myOffset: Int; let herOffset: Int
    let showFeelsLike: Bool; let useImperial: Bool
    let myAccent: Color; let partnerAccent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: "clock.fill").foregroundColor(.white.opacity(0.7)).font(.system(size: 11))
                Text("HOURLY FORECAST")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundColor(.white.opacity(0.76))
                    .tracking(1.5)
            }
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 14)

            VStack(spacing: 14) {
                personHourlyRow(name: myName, city: myCity, color: myAccent,
                                forecast: myHourly, tz: myOffset)
                Divider().background(Color.white.opacity(0.1)).padding(.horizontal, 20)
                personHourlyRow(name: partnerName, city: herCity, color: partnerAccent,
                                forecast: herHourly, tz: herOffset)
            }
            .padding(.bottom, 20)
        }
        .background(SkyGlass())
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    @ViewBuilder
    private func personHourlyRow(name: String, city: String, color: Color,
                                  forecast: [HourlyWeather], tz: Int) -> some View {
        HStack(spacing: 5) {
            Text(name.uppercased()).font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundColor(color)
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
            Text("·").foregroundColor(.white.opacity(0.55))
            Text(city.uppercased()).font(.system(size: 9, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.73))
                .lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 0)
        }.padding(.horizontal, 20)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 18) {
                ForEach(Array(forecast.prefix(24))) { item in
                    HourlyCell(item: item, tz: tz, showFeelsLike: showFeelsLike, useImperial: useImperial)
                }
            }.padding(.horizontal, 20)
        }
    }
}

private struct SelectedDayIndex: Identifiable { let index: Int; var id: Int { index } }

// MARK: - FIVE DAY SECTION
struct FiveDaySectionView: View {
    let myDaily: [DailyWeather]; let herDaily: [DailyWeather]
    let myName: String; let partnerName: String
    let myCity: String; let herCity: String
    let myHourly: [HourlyWeather]; let herHourly: [HourlyWeather]
    let myOffset: Int; let herOffset: Int
    @Binding var activeMetric: ComparisonMetric
    let useImperial: Bool
    let sharedWeatherMatch: String?
    var animation: Namespace.ID
    @AppStorage(Relation.storeKey) private var relationRaw = Relation.partner.rawValue
    private var relation: Relation { Relation(rawValue: relationRaw) ?? .partner }
    let myAccent: Color; let partnerAccent: Color

    @State private var selectedDayIndex: Int? = nil

    private var count: Int { min(myDaily.count, herDaily.count) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
                .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 12)
            HStack { Spacer(); metricToggleBar; Spacer() }
                .padding(.horizontal, 20).padding(.bottom, 10)
            nameRow
                .padding(.horizontal, 20).padding(.bottom, 10)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(0..<count, id: \.self) { i in
                        DayCardView(
                            myDaily: myDaily[i], herDaily: herDaily[i],
                            myHourly: myHourly, herHourly: herHourly,
                            myOffset: myOffset, herOffset: herOffset,
                            myName: myName, partnerName: partnerName,
                            myCity: myCity, herCity: herCity,
                            isToday: i == 0,
                            activeMetric: activeMetric, useImperial: useImperial,
                            myAccent: myAccent, partnerAccent: partnerAccent,
                            onTap: { selectedDayIndex = i }
                        )
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
        }
        .background(SkyGlass())
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.1), lineWidth: 1))
        .sheet(item: Binding(
            get: { selectedDayIndex.map { SelectedDayIndex(index: $0) } },
            set: { if $0 == nil { selectedDayIndex = nil } }
        )) { selected in
            DayDetailPageView(
                allMyDaily: myDaily, allHerDaily: herDaily,
                myHourly: myHourly, herHourly: herHourly,
                myOffset: myOffset, herOffset: herOffset,
                myName: myName, partnerName: partnerName,
                myCity: myCity, herCity: herCity,
                useImperial: useImperial,
                myAccent: myAccent, partnerAccent: partnerAccent,
                startIndex: selected.index
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var headerRow: some View {
        HStack {
            Image(systemName: "calendar").foregroundColor(.white.opacity(0.7)).font(.system(size: 11))
            Text("5-DAY FORECAST")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.76))
                .tracking(1.5)
            Spacer()
            if let match = sharedWeatherMatch {
                HStack(spacing: 4) {
                    Image(systemName: relation.matchIcon).foregroundColor(.roseLight).font(.system(size: 9))
                    Text(match).font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundColor(.white)
                }
            }
        }
    }

    private var nameRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(myName.uppercased()).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundColor(myAccent)
                    .lineLimit(1).truncationMode(.tail)
                Text(myCity.uppercased()).font(.system(size: 8, weight: .semibold)).foregroundColor(.white.opacity(0.7))
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 1) {
                Text(partnerName.uppercased()).font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundColor(partnerAccent)
                    .lineLimit(1).truncationMode(.tail)
                Text(herCity.uppercased()).font(.system(size: 8, weight: .semibold)).foregroundColor(.white.opacity(0.7))
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var metricToggleBar: some View {
        HStack(spacing: 4) {
            ForEach(ComparisonMetric.allCases, id: \.self) { metric in
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { activeMetric = metric }
                }) {
                    let isActive = activeMetric == metric
                    HStack(spacing: 5) {
                        Image(systemName: metric.icon).font(.system(size: 11, weight: .bold))
                        if isActive {
                            Text(metric.title).font(.system(size: 10, weight: .bold, design: .rounded))
                                .fixedSize().transition(.opacity.combined(with: .move(edge: .trailing)))
                        }
                    }
                    .foregroundColor(isActive ? .black : .white.opacity(0.55))
                    .padding(.horizontal, 10).frame(height: 30)
                    .background(Group {
                        if isActive {
                            Capsule().fill(Color.white).matchedGeometryEffect(id: "tab", in: animation)
                        } else {
                            Capsule().fill(Color.clear)
                        }
                    })
                }.buttonStyle(PlainButtonStyle())
            }
        }
        .padding(3).background(Color.white.opacity(0.08)).clipShape(Capsule())
    }
    }

// MARK: - HOURLY CELL (separate struct = no re-render on parent state change)
struct HourlyCell: View {
    let item: HourlyWeather
    let tz: Int
    let showFeelsLike: Bool
    let useImperial: Bool

    private var pop: Double { item.pop ?? 0 }

    var body: some View {
        VStack(spacing: 5) {
            Text(timeStr)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.91))
            Image(systemName: getWeatherIcon(for: item.weather.first?.icon ?? "01d"))
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 22))
                .frame(width: 32, height: 32)
            Text(tempStr)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundColor(showFeelsLike ? .sunGold : .white)
            if pop > 0.05 {
                HStack(spacing: 2) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 7))
                        .foregroundColor(.skyBlue.opacity(0.8))
                    Text("\(Int(pop * 100))%")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(.skyBlue.opacity(0.8))
                }
            } else {
                Text(windStr)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.73))
            }
        }
    }

    private var timeStr: String { Fmt.haLabel(unix: item.dt, tz: tz) }
    private var tempStr: String {
        let t = showFeelsLike ? item.feels_like : item.temp
        return useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°"
    }
    private var windStr: String {
        useImperial ? "\(Int(item.wind_speed * 0.621371))mph" : "\(Int(item.wind_speed))km/h"
    }
}

// MARK: - HERO LOCATION ROW
struct HeroLocationRow: View {
    let isMe:        Bool
    let query:       String
    let weather:     OneCallResponse?
    @Binding var showVibe: Bool
    let myName:      String
    let partnerName: String
    let useImperial: Bool
    let showFeelsLike: Bool
    let myAccent:      Color
    let partnerAccent: Color
    @ObservedObject var aiService:     AIService

    @State private var vibeVisible      = false
    @StateObject private var premium    = PremiumManager.shared
    @State private var showPaywall      = false

    private var temp:      Double  { weather?.current.temp ?? 0 }
    private var feelsLike: Double  { weather?.current.feels_like ?? temp }
    private var wind:      Double  { weather?.current.wind_speed ?? 0 }
    private var iconCode:  String  { weather?.current.weather.first?.icon ?? "01d" }
    private var desc:      String  { weather?.current.weather.first?.description ?? "" }
    private var high: Double { Array((weather?.hourly ?? []).prefix(24)).map(\.temp).max() ?? temp }
    private var low:  Double { Array((weather?.hourly ?? []).prefix(24)).map(\.temp).min() ?? temp }
    private var localTime: String  { Fmt.localTime(tz: weather?.timezone_offset ?? 0) }
    private var displayName: String { isMe ? myName : partnerName }
    private var nameColor: Color    { isMe ? myAccent : partnerAccent }
    private var hAlign: HorizontalAlignment { isMe ? .leading : .trailing }
    private var textAlign: TextAlignment    { isMe ? .leading : .trailing }

    var body: some View {
        HStack(spacing: 0) {
            if !isMe { iconButton; Spacer(minLength: 12) }

            ZStack(alignment: isMe ? .leading : .trailing) {
                // Weather info — always in layout to hold the space
                weatherInfo
                    .opacity(vibeVisible ? 0 : 1)
                    .blur(radius: vibeVisible ? 6 : 0)
                    .scaleEffect(vibeVisible ? 0.95 : 1, anchor: isMe ? .leading : .trailing)

                // Vibe — same frame as weatherInfo so it fills the column correctly
                if vibeVisible {
                    VibeCheckView(isMe: isMe, temp: temp, desc: desc,
                                  city: query.uppercased(), weather: weather,
                                  myName: myName, partnerName: partnerName,
                                  nameColor: nameColor,
                                  aiService: aiService)
                        .frame(maxWidth: .infinity, alignment: isMe ? .leading : .trailing)
                        .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: isMe ? .leading : .trailing)))
                }
            }
            .frame(maxWidth: .infinity)

            if isMe { Spacer(minLength: 12); iconButton }
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .onChange(of: showVibe) { newVal in
            withAnimation(.easeOut(duration: 0.18)) { vibeVisible = newVal }
        }
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }

    private var iconButton: some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            if premium.isPremium {
                showVibe.toggle()
            } else {
                showPaywall = true
            }
        }) {
            AnimatedWeatherIcon(code: iconCode, size: 72)
                .shadow(color: nameColor.opacity(0.25), radius: 8, x: 0, y: 2)
        }.buttonStyle(PlainButtonStyle())
    }

    /// Name · city · local time as a single Text run so it can wrap mid-line.
    private var headerLine: Text {
        let sep = Text(" · ").foregroundColor(.white.opacity(0.52))
        var line = Text(displayName.uppercased())
            .font(.system(size: 9, weight: .heavy, design: .rounded))
            .foregroundColor(nameColor)
            + sep
        if isMe {
            line = line + Text(Image(systemName: "location.fill"))
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(nameColor.opacity(0.7))
                + Text(" ")
        }
        line = line
            + Text(query.uppercased())
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.7))
                .tracking(0.5)
            + sep
            + Text(localTime)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.7))
                .tracking(0.5)
        return line
    }

    private var weatherInfo: some View {
        VStack(alignment: hAlign, spacing: 5) {
            // Name + city + time — one concatenated Text so a long city name wraps
            // onto a second line instead of being truncated. Separate Text views in
            // an HStack can't wrap as a unit, which is what cut off "Kolymvari
            // Municipality" before.
            headerLine
                .lineLimit(2)
                .multilineTextAlignment(textAlign)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: isMe ? .leading : .trailing)

            // Temp + detail row — mirrored per side
            // My card (icon right): [temp] [detail]
            // Partner card (icon left): [detail] [temp]
            HStack(alignment: .center, spacing: 12) {
                if !isMe {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(desc.capitalized)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                        Text("Feels \(fmtTemp(feelsLike))")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.82))
                        Text("H:\(fmtTemp(high))  L:\(fmtTemp(low))")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.7))
                    }
                }
                Text(fmtTemp(showFeelsLike ? feelsLike : temp))
                    .font(.system(size: 52, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                    .contentTransition(.numericText())
                if isMe {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(desc.capitalized)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                        Text("Feels \(fmtTemp(feelsLike))")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.white.opacity(0.82))
                        Text("H:\(fmtTemp(high))  L:\(fmtTemp(low))")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.7))
                    }
                }
            }

            // Wind + direction arrow + UV pill
            HStack(spacing: 6) {
                // Wind with direction arrow
                HStack(spacing: 3) {
                    Image(systemName: "wind").font(.system(size: 9))
                    Text(fmtWind(wind)).font(.system(size: 10, weight: .medium, design: .rounded))
                    if let deg = windDeg {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 9, weight: .bold))
                            .rotationEffect(.degrees(deg))
                            .animation(.easeInOut(duration: 0.4), value: deg)
                    }
                }
                .foregroundColor(.white.opacity(0.67))

                // UV pill
                if uvi > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 8, weight: .bold))
                        Text("UV \(uviLabel)")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                    }
                    .foregroundColor(uviColor)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(uviColor.opacity(0.12))
                    .clipShape(Capsule())
                }
            }
            .frame(maxWidth: .infinity, alignment: isMe ? .leading : .trailing)
        }
    }

    private var windDeg:  Double? { weather?.current.weather.first != nil ? weather?.hourly.first?.wind_deg : nil }
    private var uvi:      Double  { weather?.daily.first?.uvi ?? 0 }
    private var uviColor: Color {
        if uvi < 3 { return .auroMint }
        if uvi < 6 { return .sunGold }
        if uvi < 8 { return .orange }
        return .red
    }
    private var uviLabel: String {
        if uvi < 3 { return "Low" }
        if uvi < 6 { return "Mod" }
        if uvi < 8 { return "High" }
        return "V.High"
    }
    private func fmtTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }
    private func fmtWind(_ s: Double) -> String { useImperial ? "\(Int(s * 0.621371)) mph" : "\(Int(s)) km/h" }
}

// MARK: - VIBE CHECK
struct VibeCheckView: View {
    let isMe:        Bool
    let temp:        Double
    let desc:        String
    let city:        String
    let weather:     OneCallResponse?
    let myName:      String
    let partnerName: String
    let nameColor:   Color
    @ObservedObject var aiService:   AIService
    @AppStorage(Relation.storeKey) private var relationRaw = Relation.partner.rawValue
    private var relation: Relation { Relation(rawValue: relationRaw) ?? .partner }

    private var humidity:   Int    { weather?.daily.first?.humidity ?? 0 }
    private var uvi:        Double { weather?.daily.first?.uvi ?? 0 }
    private var rainChance: Int    { Int((weather?.hourly.first?.pop ?? 0) * 100) }
    private var wind:       Double { weather?.current.wind_speed ?? 0 }
    private var uviColor: Color {
        if uvi < 3 { return .auroMint }
        if uvi < 6 { return .sunGold }
        if uvi < 8 { return .orange }
        return .red
    }
    private var uviLabel: String {
        if uvi < 3 { return "Low" }
        if uvi < 6 { return "Mod" }
        if uvi < 8 { return "High" }
        return "V.High"
    }
    private var outfit: String {
        let d = desc.lowercased(); let rainy = d.contains("rain") || rainChance > 50; let windy = wind > 20
        if temp < 5  && rainy { return "Heavy coat + waterproof boots 🥾" }
        if temp < 5           { return "Puffer coat & warm layers 🧣" }
        if temp < 15 && rainy { return "Jacket + umbrella ☂️" }
        if temp < 15 && windy { return "Windbreaker 🌬" }
        if temp < 15          { return "Light jacket 🧥" }
        if temp < 25 && rainy { return "Raincoat ☔️" }
        if temp < 25          { return "T-shirt weather ✌️" }
        return "Light & breezy + sunscreen 🧴"
    }

    @State private var showContactPicker = false

    var body: some View {
        let vibe   = advice
        let hAlign = isMe ? HorizontalAlignment.leading : HorizontalAlignment.trailing
        let tAlign = isMe ? TextAlignment.leading       : TextAlignment.trailing

        VStack(alignment: hAlign, spacing: 8) {
            HStack(spacing: 6) {
                Text("VIBE CHECK")
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundColor(nameColor).tracking(1)
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    aiService.refreshVibes()
                }) {
                    Image(systemName: aiService.isLoading ? "circle" : "arrow.clockwise")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(nameColor.opacity(0.5))
                }
                .buttonStyle(.plain)
                .disabled(aiService.isLoading)
            }
            Text(vibe.text)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(.white).lineSpacing(2)
                .multilineTextAlignment(tAlign).fixedSize(horizontal: false, vertical: true)
            // Cozy score pill
            if let w = weather {
                let score = computeCozyScore(w)
                HStack(spacing: 5) {
                    pill(icon: "humidity",    val: "\(humidity)%",   color: .auroMint)
                    pill(icon: "drop.fill",   val: "\(rainChance)%", color: nameColor)
                    HStack(spacing: 3) {
                        Text(cozyScoreEmoji(score))
                            .font(.system(size: 8))
                        Text("\(score) · \(cozyScoreLabel(score))")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(nameColor.opacity(0.15))
                    .clipShape(Capsule())
                }
            } else {
                HStack(spacing: 5) {
                    pill(icon: "humidity",    val: "\(humidity)%",   color: .auroMint)
                    pill(icon: "drop.fill",   val: "\(rainChance)%", color: nameColor)
                }
            }
            HStack(spacing: 4) {
                Image(systemName: "tshirt.fill").font(.system(size: 9))
                Text(outfit).font(.system(size: 10, weight: .semibold, design: .rounded))
            }
            .foregroundColor(.white.opacity(0.88))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Color.white.opacity(0.1)).clipShape(Capsule())

            if let action = vibe.action {
                Button(action: {
                    if vibe.isFaceTime {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        showContactPicker = true
                    } else {
                        sendText(message: loveNoteText)
                    }
                }) {
                    HStack(spacing: 5) {
                        Text(action)
                        Image(systemName: vibe.isFaceTime ? "video.fill" : "paperplane.fill")
                    }
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.roseLight.opacity(0.25)).foregroundColor(.white).clipShape(Capsule())
                }
            }
        }
        .sheet(isPresented: $showContactPicker) {
            FaceTimeContactPicker()
                .ignoresSafeArea()
        }
    }

// MARK: - Update inside VibeCheckView in ContentView.swift
private var advice: (text: String, action: String?, isFaceTime: Bool) {
    let d    = desc.lowercased()
    let name = partnerName

    // Pull down the active live generated message from our service
    let aiText = isMe ? aiService.myVibeMessage : aiService.herVibeMessage
    
    // Evaluate atmospheric mood conditions dynamically to choose action type
    let isCozyOrGloomy = d.contains("rain") || d.contains("drizzle") || d.contains("snow") || 
                         d.contains("cloud") || d.contains("overcast") || d.contains("fog") || 
                         d.contains("mist") || temp < 10

    if isMe {
        if d.contains("rain") || d.contains("drizzle") {
            return (aiText ?? "Lo-fi & hot tea weather. ☕️ Stay cozy.", "Tell \(name) it's raining", false)
        }
        if d.contains("snow") {
            return (aiText ?? "Winter wonderland! ❄️ Warmest knits time.", "Share the snow with \(name)", false)
        }
        if d.contains("cloud") || d.contains("overcast") {
            return (aiText ?? "Moody skies over here. ☁️ Thinking of you.", "Message \(name)", false)
        }
        if temp < 0 {
            return (aiText ?? "Frosty out there! 🧣 Layer up.", "Tell \(name) it's freezing", false)
        }
        if temp > 30 {
            return (aiText ?? "Scorching! 🥵 Stay hydrated.", "Tell \(name) it's hot", false)
        }
        
        // If it's gloomy or cold, default to a message action, otherwise default to FaceTime call
        if isCozyOrGloomy {
            return (aiText ?? "Cozying up inside. ✨ Wish you were here.", "Message \(name)", false)
        } else {
            return (aiText ?? "Nice day here ✨ Wish \(name) was here.", "FaceTime \(name)", true)
        }
    } else {
        if d.contains("rain") || d.contains("drizzle") {
            return (aiText ?? "Raining for \(name). ☔️ A text would brighten their day.", "Send \(name) a rainy note", false)
        }
        if d.contains("snow") {
            return (aiText ?? "Snow day for \(name)! ❄️ Check if they're warm.", "Check in on \(name)", false)
        }
        if d.contains("cloud") || d.contains("overcast") {
            return (aiText ?? "Cloudy skies for \(name) today. 🌫️ Send a warm note.", "Message \(name)", false)
        }
        if temp < 0 {
            return (aiText ?? "Freezing for \(name)! 🧤 Send some warmth.", "Send \(name) a warm hug", false)
        }
        if temp > 25 {
            return (aiText ?? "Hot day for \(name)! 🍦 Suggest an iced coffee.", "Suggest a cold drink", false)
        }
        
        // Match partner catch-all moods cleanly
        if isCozyOrGloomy {
            return (aiText ?? "Lovely weather for \(name). ✨ Perfect time to say hi.", "Message \(name)", false)
        } else {
            return (aiText ?? "Lovely weather for \(name). ✨ A good time to connect.", "FaceTime \(name)", true)
        }
    }
}

    private var loveNoteText: String {
        let d = desc.lowercased()
        let name = partnerName
        if relation != .partner {
            // Same moments, without the romance, for family and friends
            if isMe {
                if d.contains("rain") { return "Hey! It's raining here in \(city) ☔️" }
                if d.contains("snow") { return "It's snowing here in \(city)! ❄️" }
                if temp < 0           { return "Freezing here in \(city) 🥶 Hope you're warmer!" }
                if temp > 30          { return "So hot in \(city)! 🥵 Sending you cool vibes 🍦" }
                return "Beautiful day in \(city) ✨ Hope yours is going well, \(name)!"
            }
            if d.contains("bolt") { return "Stay safe in the storm, \(name)! ⚡️" }
            if d.contains("rain") { return "Hope you're staying dry, \(name)! ☔️" }
            if d.contains("snow") { return "Stay warm out there, \(name)! ❄️☕️" }
            if temp < 0           { return "It's freezing where you are! Stay warm, \(name) 🧣" }
            if temp > 25          { return "Stay cool out there, \(name)! 🍦☀️" }
            return "Thinking of you, \(name)! 😊"
        }
        if isMe {
            if d.contains("rain") { return "Hey! It's raining here in \(city) ☔️ Thinking of you 💕" }
            if d.contains("snow") { return "It's snowing here in \(city)! ❄️ Wish you could see it 🤍" }
            if temp < 0           { return "Freezing here in \(city) 🥶 Wish I had a hug from you 🧣❤️" }
            if temp > 30          { return "So hot in \(city)! 🥵 Sending you cool vibes 🍦" }
            return "Beautiful day in \(city) ✨ Missing you, \(name) 💕"
        } else {
            if d.contains("bolt") { return "Stay safe in the storm, \(name)! ⚡️❤️" }
            if d.contains("rain") { return "Thinking of you in the rain, \(name). ☔️💕" }
            if d.contains("snow") { return "Stay warm out there, \(name)! ❄️☕️" }
            if temp < 0           { return "It's freezing where you are! Sending a big hug, \(name) 🧣❤️" }
            if temp > 25          { return "Stay cool out there, \(name)! 🍦☀️" }
            return "Thinking of you, \(name) ❤️"
        }
    }

    @ViewBuilder
    private func pill(icon: String, val: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 8, weight: .bold)).foregroundColor(color)
            Text(val).font(.system(size: 9, weight: .bold, design: .rounded)).foregroundColor(.white)
        }
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(color.opacity(0.15)).clipShape(Capsule())
    }
}
