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

// MARK: - DAY CARD
struct DayCardView: View {
    let myDaily:       DailyWeather
    let herDaily:      DailyWeather
    let myHourly:      [HourlyWeather]
    let herHourly:     [HourlyWeather]
    let myOffset:      Int
    let herOffset:     Int
    let myName:        String
    let partnerName:   String
    let myCity:        String
    let herCity:       String
    let isToday:       Bool
    let activeMetric:  ComparisonMetric
    let useImperial:   Bool
    @AppStorage(Relation.storeKey) private var relationRaw = Relation.partner.rawValue
    private var relation: Relation { Relation(rawValue: relationRaw) ?? .partner }
    let myAccent:      Color
    let partnerAccent: Color
    let onTap: () -> Void

    private var match: Bool {
        getWeatherIcon(for: myDaily.weather.first?.icon ?? "") ==
        getWeatherIcon(for: herDaily.weather.first?.icon ?? "")
    }

    private func val(_ d: DailyWeather) -> String {
        switch activeMetric {
        case .temp:     return useImperial ? "\((Int(d.temp.day)*9/5)+32)°" : "\(Int(d.temp.day))°"
        case .rain:     return "\(Int((d.pop ?? 0)*100))%"
        case .wind:     return useImperial ? "\(Int(d.wind_speed*0.621371))mph" : "\(Int(d.wind_speed))km/h"
        case .uvi:      return String(format: "%.1f", d.uvi)
        case .humidity: return "\(d.humidity)%"
        }
    }

    // Shows an emoji when both cities share a meaningful condition — empty when they differ
    private var sharedMomentEmoji: String {
        switch activeMetric {
        case .temp:
            let my  = Int(myDaily.temp.day)
            let her = Int(herDaily.temp.day)
            let avg = (my + her) / 2
            guard abs(my - her) <= 3 else { return "" }
            if avg >= 32  { return "🥵" }
            if avg >= 22  { return "✌️" }
            if avg >= 10  { return "🧥" }
            if avg >= 0   { return "🧣" }
            return "🥶"
        case .rain:
            let my  = Int((myDaily.pop  ?? 0) * 100)
            let her = Int((herDaily.pop ?? 0) * 100)
            guard abs(my - her) <= 15 else { return "" }
            if my >= 80 { return "☔️" }
            if my >= 50 { return "💧" }
            if my >= 20 { return "🌂" }
            return "✨"
        case .wind:
            let my  = Int(myDaily.wind_speed)
            let her = Int(herDaily.wind_speed)
            guard abs(my - her) <= 5 else { return "" }
            if my >= 40 { return "🌪️" }
            if my >= 20 { return "💨" }
            return "🍃"
        case .uvi:
            let my  = myDaily.uvi
            let her = herDaily.uvi
            guard abs(my - her) <= 1 else { return "" }
            if my >= 8  { return "🕶️" }
            if my >= 5  { return "😎" }
            return "🌞"
        case .humidity:
            let my  = myDaily.humidity
            let her = herDaily.humidity
            guard abs(my - her) <= 10 else { return "" }
            if my >= 80 { return "💧" }
            if my >= 60 { return "🌫" }
            return "✨"
        }
    }

    var body: some View {
        VStack(spacing: 0) {

            // Day label
            Text(isToday ? "Today" : Fmt.shortDayWithDate(unix: myDaily.dt, tz: myOffset))
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundColor(isToday ? .roseLight : .white.opacity(0.45))
                .frame(height: 18)
                .padding(.top, 10)

            // Match heart — fixed height slot so layout never shifts
            Group {
                if match {
                    Image(systemName: relation.matchIcon)
                        .font(.system(size: 7))
                        .foregroundColor(.roseLight)
                } else {
                    Color.clear
                }
            }
            .frame(height: 10)
            .padding(.top, 3)

            if let phase = myDaily.moon_phase {
                Image(systemName: moonPhaseIconName(phase))
                    .font(.system(size: 8))
                    .foregroundColor(.white.opacity(0.55))
                    .frame(height: 10)
            } else {
                Color.clear.frame(height: 10)
            }

            // My side
            sideBlock(daily: myDaily, isMe: true)
                .padding(.top, 8)

            // Divider + shared moment emoji
            ZStack {
                Divider().background(Color.white.opacity(0.08)).padding(.horizontal, 8)
                if !sharedMomentEmoji.isEmpty {
                    Text(sharedMomentEmoji)
                        .font(.system(size: 11))
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Capsule())
                }
            }
            .frame(height: 16)
            .padding(.vertical, 5)

            // Partner side
            sideBlock(daily: herDaily, isMe: false)
                .padding(.bottom, 10)
        }
        .frame(width: isToday ? 90 : 76)
        .background(match ? Color.roseLight.opacity(0.08) : (isToday ? Color.white.opacity(0.07) : Color.clear))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    match ? Color.roseLight.opacity(0.35) :
                    isToday ? Color.white.opacity(0.25) : Color.white.opacity(0.07),
                    lineWidth: isToday ? 1.5 : 1
                )
        )
        .onTapGesture {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onTap()
        }
    }

    @ViewBuilder
    private func sideBlock(daily: DailyWeather, isMe: Bool) -> some View {
        let personAccent = isMe ? myAccent : partnerAccent
        VStack(spacing: 3) {
            // Icon tinted by person accent
            Group {
                switch activeMetric {
                case .temp, .rain:
                    Image(systemName: getWeatherIcon(for: daily.weather.first?.icon ?? "01d"))
                        .foregroundColor(personAccent)
                case .wind:
                    Image(systemName: "wind").foregroundColor(personAccent)
                case .uvi:
                    Image(systemName: "sun.max.fill").foregroundColor(personAccent)
                case .humidity:
                    Image(systemName: "humidity.fill").foregroundColor(personAccent)
                }
            }
            .font(.system(size: 16))
            .frame(width: 22, height: 22)

            // Value tinted by person accent
            Text(val(daily))
                .font(.system(size: isToday ? 15 : 13, weight: .heavy, design: .rounded))
                .foregroundColor(personAccent)
                .contentTransition(.numericText())
                .animation(.spring(response: 0.35, dampingFraction: 0.8), value: activeMetric)
                .frame(height: 18)

            // Precipitation total — rain metric only, when available
            if activeMetric == .rain, let mm = daily.precip_mm, mm > 0 {
                Text(mm < 1 ? "<1mm" : "\(Int(mm.rounded()))mm")
                    .font(.system(size: 8, weight: .semibold, design: .rounded))
                    .foregroundColor(personAccent.opacity(0.6))
                    .frame(height: 10)
            } else if activeMetric == .rain {
                Color.clear.frame(height: 10)
            }
            // Wind gusts — wind metric only, when available
            if activeMetric == .wind, let g = daily.wind_gust_max {
                let gStr = useImperial ? "↑\(Int(g * 0.621371))mph" : "↑\(Int(g))km/h"
                Text(gStr)
                    .font(.system(size: 8, weight: .semibold, design: .rounded))
                    .foregroundColor(personAccent.opacity(0.6))
                    .frame(height: 10)
            } else if activeMetric == .wind {
                Color.clear.frame(height: 10)
            }
            if activeMetric == .temp {
                let desc = shortDesc(daily.weather.first?.icon ?? "")
                if !desc.isEmpty {
                    Text(desc)
                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                        .foregroundColor(personAccent.opacity(0.6))
                        .frame(height: 10)
                }
            }
        }
    }

    private func shortDesc(_ icon: String) -> String {
        switch String(icon.prefix(2)) {
        case "01": return "Clear"
        case "02": return "Partly"
        case "03": return "Cloudy"
        case "04": return "Overcast"
        case "09": return "Drizzle"
        case "10": return "Rainy"
        case "11": return "Stormy"
        case "13": return "Snowy"
        case "50": return "Foggy"
        default:   return ""
        }
    }

}




struct DayDetailPageView: View {
    let allMyDaily:    [DailyWeather]
    let allHerDaily:   [DailyWeather]
    let myHourly:      [HourlyWeather]
    let herHourly:     [HourlyWeather]
    let myOffset:      Int
    let herOffset:     Int
    let myName:        String
    let partnerName:   String
    let myCity:        String
    let herCity:       String
    let useImperial:   Bool
    let myAccent:      Color
    let partnerAccent: Color
    let startIndex:    Int

    @State private var currentIndex: Int

    init(allMyDaily: [DailyWeather], allHerDaily: [DailyWeather],
         myHourly: [HourlyWeather], herHourly: [HourlyWeather],
         myOffset: Int, herOffset: Int,
         myName: String, partnerName: String,
         myCity: String, herCity: String,
         useImperial: Bool, myAccent: Color, partnerAccent: Color,
         startIndex: Int) {
        self.allMyDaily = allMyDaily; self.allHerDaily = allHerDaily
        self.myHourly = myHourly; self.herHourly = herHourly
        self.myOffset = myOffset; self.herOffset = herOffset
        self.myName = myName; self.partnerName = partnerName
        self.myCity = myCity; self.herCity = herCity
        self.useImperial = useImperial
        self.myAccent = myAccent; self.partnerAccent = partnerAccent
        self.startIndex = startIndex
        _currentIndex = State(initialValue: startIndex)
    }

    private var count: Int { min(allMyDaily.count, allHerDaily.count) }

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $currentIndex) {
                ForEach(0..<count, id: \.self) { i in
                    DayDetailSheet(
                        myDaily: allMyDaily[i], herDaily: allHerDaily[i],
                        myHourly: myHourly, herHourly: herHourly,
                        myOffset: myOffset, herOffset: herOffset,
                        myName: myName, partnerName: partnerName,
                        myCity: myCity, herCity: herCity,
                        isToday: i == 0,
                        useImperial: useImperial,
                        myAccent: myAccent, partnerAccent: partnerAccent
                    )
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { i in
                    Circle()
                        .fill(i == currentIndex ? Color.white.opacity(0.8) : Color.white.opacity(0.2))
                        .frame(width: i == currentIndex ? 6 : 4, height: i == currentIndex ? 6 : 4)
                        .animation(.spring(response: 0.3), value: currentIndex)
                }
            }
            .padding(.bottom, 12)
        }
    }
}

// MARK: - DAY DETAIL SHEET
struct DayDetailSheet: View {
    @AppStorage(Relation.storeKey) private var relationRaw = Relation.partner.rawValue
    private var relation: Relation { Relation(rawValue: relationRaw) ?? .partner }
    let myDaily:      DailyWeather
    let herDaily:     DailyWeather
    let myHourly:     [HourlyWeather]
    let herHourly:    [HourlyWeather]
    let myOffset:     Int
    let herOffset:    Int
    let myName:       String
    let partnerName:  String
    let myCity:       String
    let herCity:      String
    let isToday:      Bool
    let useImperial:  Bool
    let myAccent:     Color
    let partnerAccent: Color

    @Environment(\.dismiss) private var dismiss
    @State private var drillMetric: DrillMetric? = nil

    enum DrillMetric: Identifiable {
        case rain, wind, humidity, uv, temp
        var id: String { switch self {
            case .rain: return "rain"
            case .wind: return "wind"
            case .humidity: return "humidity"
            case .uv: return "uv"
            case .temp: return "temp"
        }}
    }

    // Filter hourly to correct calendar day per person
    private func hoursForDay(_ hourly: [HourlyWeather], dailyDt: TimeInterval, offset: Int) -> [HourlyWeather] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: offset) ?? .current
        let dayDate = Date(timeIntervalSince1970: dailyDt)
        guard let dayStart = cal.dateInterval(of: .day, for: dayDate)?.start,
              let dayEnd   = cal.dateInterval(of: .day, for: dayDate)?.end else { return [] }
        return hourly.filter {
            let d = Date(timeIntervalSince1970: $0.dt)
            return d >= dayStart && d < dayEnd
        }
    }

    private var myHours:  [HourlyWeather] { hoursForDay(myHourly,  dailyDt: myDaily.dt,  offset: myOffset) }
    private var herHours: [HourlyWeather] { hoursForDay(herHourly, dailyDt: herDaily.dt, offset: herOffset) }

    private func fmtTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }
    private func fmtWind(_ s: Double) -> String { useImperial ? "\(Int(s * 0.621371))mph" : "\(Int(s))km/h" }
    private func fmtWindGust(_ d: DailyWeather) -> String {
        guard let g = d.wind_gust_max else { return fmtWind(d.wind_speed) }
        return "\(fmtWind(d.wind_speed)) ↑\(fmtWind(g))"
    }
    private func shortDesc(_ icon: String) -> String {
        switch String(icon.prefix(2)) {
        case "01": return "Clear"
        case "02": return "Partly"
        case "03": return "Cloudy"
        case "04": return "Overcast"
        case "09": return "Drizzle"
        case "10": return "Rainy"
        case "11": return "Stormy"
        case "13": return "Snowy"
        case "50": return "Foggy"
        default:   return ""
        }
    }
    private func moonPhaseName(_ phase: Double) -> String {
        switch phase {
        case 0..<0.03, 0.97...: return "New Moon"
        case 0.03..<0.22:        return "Waxing Crescent"
        case 0.22..<0.28:        return "First Quarter"
        case 0.28..<0.47:        return "Waxing Gibbous"
        case 0.47..<0.53:        return "Full Moon"
        case 0.53..<0.72:        return "Waning Gibbous"
        case 0.72..<0.78:        return "Last Quarter"
        default:                 return "Waning Crescent"
        }
    }

    private var dayTitle: String {
        if isToday { return "Today" }
        let f = DateFormatter()
        f.dateFormat = "EEEE, MMM d"
        f.timeZone = TimeZone(secondsFromGMT: myOffset)
        return f.string(from: Date(timeIntervalSince1970: myDaily.dt))
    }

    private var storyLine: String {
        let myPop  = Int((myDaily.pop  ?? 0) * 100)
        let herPop = Int((herDaily.pop ?? 0) * 100)
        let myHi   = Int(myDaily.temp.max)
        let herHi  = Int(herDaily.temp.max)
        let diff   = abs(myHi - herHi)
        let myDesc  = myDaily.weather.first?.description.lowercased()  ?? ""
        let herDesc = herDaily.weather.first?.description.lowercased() ?? ""
        if myPop > 50 && herPop > 50  { return "You\'re both getting rained on today. Perfect excuse for a long call. ☔️" }
        if myPop > 50 && herPop < 20  { return "\(myName) has rain while \(partnerName) gets the sunshine. Send them a photo. ☀️" }
        if herPop > 50 && myPop < 20  { return "\(partnerName) is stuck in the rain while \(myName) enjoys clear skies. Check in. 🌧" }
        if diff >= 10 {
            let warmer = myHi > herHi ? myName : partnerName
            return "\(warmer) has it \(diff)° warmer today. Hard to imagine the same weather. 🌡"
        }
        if myDesc.contains("clear") && herDesc.contains("clear") { return "Clear skies for both of you. Wish you could share it. ✨" }
        if diff <= 3 { return "Almost the same weather today — you\'re closer than you think. 💕" }
        return "Different skies, same thought. 💭"
    }

    // Sky gradient colors from actual weather icons
    private var myTopColor:    Color { getSkyColor(for: myDaily.weather.first?.icon  ?? "01d", isTop: true) }
    private var herTopColor:   Color { getSkyColor(for: herDaily.weather.first?.icon ?? "01d", isTop: true) }

    var body: some View {
        ZStack {
            // ── Main day detail ────────────────────────────────────────────
            ZStack {
            Color.appBG.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {

                    // ── HERO: real sky gradient + glowing temps ───────────
                    ZStack(alignment: .top) {
                        // Left bleed — my weather sky color
                        LinearGradient(
                            colors: [myTopColor, myTopColor.opacity(0)],
                            startPoint: .leading,
                            endPoint: .init(x: 0.55, y: 0)
                        )
                        // Right bleed — partner weather sky color
                        LinearGradient(
                            colors: [herTopColor.opacity(0), herTopColor],
                            startPoint: .init(x: 0.45, y: 0),
                            endPoint: .trailing
                        )
                        // Fade to dark at bottom
                        LinearGradient(
                            colors: [Color.clear, Color.appBG],
                            startPoint: .init(x: 0.5, y: 0.4), endPoint: .bottom
                        )
                        VStack(spacing: 0) {
                            // Top bar
                            HStack {
                                Text(isToday ? "TODAY" : dayTitle.uppercased())
                                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                                    .foregroundColor(.white.opacity(0.67))
                                    .tracking(1.5)
                                Spacer()
                                Button(action: { dismiss() }) {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(.white.opacity(0.64))
                                        .padding(9)
                                        .background(Color.white.opacity(0.08))
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 24)
                            .padding(.top, 36)

                            // Two-city comparison
                            HStack(alignment: .center, spacing: 0) {
                                // My side
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(myName.uppercased())
                                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                                        .foregroundColor(myAccent)
                                    Image(systemName: getWeatherIcon(for: myDaily.weather.first?.icon ?? "01d"))
                                        .font(.system(size: 42, weight: .thin))
                                        .foregroundColor(myAccent)
                                        .symbolRenderingMode(.hierarchical)
                                        .frame(height: 52)
                                    Text(fmtTemp(myDaily.temp.max))
                                        .font(.system(size: 40, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                        .shadow(color: myAccent.opacity(0.6), radius: 20, x: 0, y: 0)
                                    Text("Low \(fmtTemp(myDaily.temp.min))")
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.61))
                                    Text(myDaily.weather.first?.description.capitalized ?? "")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundColor(myAccent)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                // Heart divider
                                VStack(spacing: 5) {
                                    Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1, height: 28)
                                    Image(systemName: relation.matchIcon)
                                        .font(.system(size: 8))
                                        .foregroundColor(.white.opacity(0.12))
                                    Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1, height: 28)
                                }
                                .frame(width: 24)

                                // Her side
                                VStack(alignment: .trailing, spacing: 5) {
                                    Text(partnerName.uppercased())
                                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                                        .foregroundColor(partnerAccent)
                                    Image(systemName: getWeatherIcon(for: herDaily.weather.first?.icon ?? "01d"))
                                        .font(.system(size: 42, weight: .thin))
                                        .foregroundColor(partnerAccent)
                                        .symbolRenderingMode(.hierarchical)
                                        .frame(height: 52)
                                    Text(fmtTemp(herDaily.temp.max))
                                        .font(.system(size: 40, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                        .shadow(color: partnerAccent.opacity(0.6), radius: 20, x: 0, y: 0)
                                    Text("Low \(fmtTemp(herDaily.temp.min))")
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.61))
                                    Text(herDaily.weather.first?.description.capitalized ?? "")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundColor(partnerAccent)
                                }
                                .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 16)
                            .padding(.bottom, 24)
                        }
                    }

                    // ── STORY LINE ────────────────────────────────────────
                    Text(storyLine)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.73))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(4)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                        .background(Color.white.opacity(0.02))
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .top)
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .bottom)

                    // ── METRIC ROWS ───────────────────────────────────────
                    VStack(spacing: 0) {
                        comparisonRow(icon: "thermometer.medium", label: "HIGH",
                            myStr: fmtTemp(myDaily.temp.max), herStr: fmtTemp(herDaily.temp.max), drill: .temp)
                        metricDivider
                        comparisonRow(icon: "drop.fill", label: "RAIN",
                            myStr: "\(Int((myDaily.pop ?? 0) * 100))%", herStr: "\(Int((herDaily.pop ?? 0) * 100))%", drill: .rain)
                        metricDivider
                        comparisonRow(icon: "humidity.fill", label: "HUMIDITY",
                            myStr: "\(myDaily.humidity)%", herStr: "\(herDaily.humidity)%", drill: .humidity)
                        metricDivider
                        comparisonRow(icon: "wind", label: "WIND",
                            myStr: fmtWindGust(myDaily), herStr: fmtWindGust(herDaily), drill: .wind)
                        metricDivider
                        comparisonRow(icon: "sun.max.fill", label: "UV INDEX",
                            myStr: String(format: "%.0f", myDaily.uvi), herStr: String(format: "%.0f", herDaily.uvi), drill: .uv)
                    }
                    .background(Color.white.opacity(0.03))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.07), lineWidth: 1))
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    .padding(.bottom, 14)

                    // ── SUN & MOON ──────────────────────────────────────────────
                    VStack(spacing: 0) {
                        HStack {
                            Image(systemName: "sun.horizon.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.sunGold.opacity(0.6))
                            Text("SUN & MOON")
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundColor(.white.opacity(0.55))
                                .tracking(1.5)
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 14)
                        .padding(.bottom, 8)

                        HStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(myName.uppercased())
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .foregroundColor(myAccent)
                                if let sr = myDaily.sunrise {
                                    HStack(spacing: 5) {
                                        Image(systemName: "sunrise.fill").foregroundColor(.sunGold).font(.system(size: 12))
                                        Text(Fmt.get(format: "h:mm a", tz: myOffset).string(from: Date(timeIntervalSince1970: sr)))
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white.opacity(0.85))
                                    }
                                }
                                if let ss = myDaily.sunset {
                                    HStack(spacing: 5) {
                                        Image(systemName: "sunset.fill").foregroundColor(.roseLight).font(.system(size: 12))
                                        Text(Fmt.get(format: "h:mm a", tz: myOffset).string(from: Date(timeIntervalSince1970: ss)))
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white.opacity(0.85))
                                    }
                                }
                                if let phase = myDaily.moon_phase {
                                    HStack(spacing: 5) {
                                        Image(systemName: moonPhaseIconName(phase)).foregroundColor(.white.opacity(0.73)).font(.system(size: 12))
                                        Text(moonPhaseName(phase))
                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                            .foregroundColor(.white.opacity(0.67))
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1, height: 60)

                            VStack(alignment: .trailing, spacing: 6) {
                                Text(partnerName.uppercased())
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .foregroundColor(partnerAccent)
                                if let sr = herDaily.sunrise {
                                    HStack(spacing: 5) {
                                        Text(Fmt.get(format: "h:mm a", tz: herOffset).string(from: Date(timeIntervalSince1970: sr)))
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white.opacity(0.85))
                                        Image(systemName: "sunrise.fill").foregroundColor(.sunGold).font(.system(size: 12))
                                    }
                                }
                                if let ss = herDaily.sunset {
                                    HStack(spacing: 5) {
                                        Text(Fmt.get(format: "h:mm a", tz: herOffset).string(from: Date(timeIntervalSince1970: ss)))
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white.opacity(0.85))
                                        Image(systemName: "sunset.fill").foregroundColor(.roseLight).font(.system(size: 12))
                                    }
                                }
                                if let phase = herDaily.moon_phase {
                                    HStack(spacing: 5) {
                                        Text(moonPhaseName(phase))
                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                            .foregroundColor(.white.opacity(0.67))
                                        Image(systemName: moonPhaseIconName(phase)).foregroundColor(.white.opacity(0.73)).font(.system(size: 12))
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 14)
                    }
                    .background(Color.white.opacity(0.02))
                    .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .top)
                    .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .bottom)

                    // ── HOURLY ────────────────────────────────────────────
                    if !myHours.isEmpty || !herHours.isEmpty {
                        VStack(spacing: 14) {
                            hourlyStrip(name: myName, accent: myAccent,
                                        hours: myHours, tz: myOffset)
                            if !herHours.isEmpty {
                                Divider().background(Color.white.opacity(0.06))
                                    .padding(.horizontal, 16)
                                hourlyStrip(name: partnerName, accent: partnerAccent,
                                            hours: herHours, tz: herOffset)
                            }
                        }
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    }

                    Spacer().frame(height: 40)
                }
            }
            } // inner ZStack (main content)

            // ── Metric drill overlay — slides in over the main content ─────
            if let metric = drillMetric {
                MetricDrillSheet(
                    metric: metric,
                    myHours: myHourly, herHours: herHourly,
                    myDaily: myDaily, herDaily: herDaily,
                    myOffset: myOffset, herOffset: herOffset,
                    myName: myName, partnerName: partnerName,
                    myAccent: myAccent, partnerAccent: partnerAccent,
                    useImperial: useImperial,
                    onDismiss: { withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { drillMetric = nil } }
                )
                .transition(.move(edge: .trailing))
                .zIndex(1)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: drillMetric != nil)
    }

    private func hourlyStrip(name: String, accent: Color,
                              hours: [HourlyWeather], tz: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(name.uppercased())
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundColor(accent)
                .tracking(1)
                .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(hours) { hour in
                        HourlyCell(item: hour, tz: tz,
                                   showFeelsLike: false,
                                   useImperial: useImperial)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var metricDivider: some View {
        Divider()
            .background(Color.white.opacity(0.06))
            .padding(.horizontal, 18)
    }

    @ViewBuilder
    private func comparisonRow(icon: String, label: String,
                                myStr: String, herStr: String,
                                myVal: Double = 0, herVal: Double = 0,
                                drill: DrillMetric? = nil) -> some View {
        Button(action: {
            guard let d = drill else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { drillMetric = d }
        }) {
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    // My value
                    Text(myStr)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(myAccent)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    // Center label
                    VStack(spacing: 3) {
                        Image(systemName: icon)
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                        Text(label)
                            .font(.system(size: 8, weight: .heavy, design: .rounded))
                            .foregroundColor(.white.opacity(0.53))
                            .tracking(0.8)
                        if drill != nil {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 7, weight: .semibold))
                                .foregroundColor(.white.opacity(0.12))
                        }
                    }
                    .frame(width: 64)

                    // Her value
                    Text(herStr)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(partnerAccent)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
        .disabled(drill == nil)
    }
}


// MARK: - METRIC DRILL SHEET
struct MetricDrillSheet: View {
    let metric:       DayDetailSheet.DrillMetric
    let myHours:      [HourlyWeather]
    let herHours:     [HourlyWeather]
    let myDaily:      DailyWeather
    let herDaily:     DailyWeather
    let myOffset:     Int
    let herOffset:    Int
    let myName:       String
    let partnerName:  String
    let myAccent:     Color
    let partnerAccent: Color
    let useImperial:  Bool
    var onDismiss: (() -> Void)? = nil

    @State private var selectedHour: Int? = nil

    private func fmtTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }
    private func fmtWind(_ s: Double) -> String { useImperial ? "\(Int(s * 0.621371))mph" : "\(Int(s))km/h" }

    // Filter full hourly array to this calendar day and pair by local hour
    private func hoursForDay(_ hourly: [HourlyWeather], dailyDt: TimeInterval, offset: Int) -> [HourlyWeather] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: offset) ?? .current
        let dayDate = Date(timeIntervalSince1970: dailyDt)
        guard let start = cal.dateInterval(of: .day, for: dayDate)?.start,
              let end   = cal.dateInterval(of: .day, for: dayDate)?.end else { return [] }
        return hourly.filter { h in
            let d = Date(timeIntervalSince1970: h.dt)
            return d >= start && d < end
        }
    }

    private var slots: [(my: HourlyWeather?, her: HourlyWeather?, hour: Int, label: String)] {
        let myDay  = hoursForDay(myHours,  dailyDt: myDaily.dt,  offset: myOffset)
        let herDay = hoursForDay(herHours, dailyDt: herDaily.dt, offset: herOffset)

        var herCal = Calendar(identifier: .gregorian)
        herCal.timeZone = TimeZone(secondsFromGMT: herOffset) ?? .current
        var herByH: [Int: HourlyWeather] = [:]
        for h in herDay {
            herByH[herCal.component(.hour, from: Date(timeIntervalSince1970: h.dt))] = h
        }
        var myCal = Calendar(identifier: .gregorian)
        myCal.timeZone = TimeZone(secondsFromGMT: myOffset) ?? .current
        var seen = Set<Int>()
        var result: [(my: HourlyWeather?, her: HourlyWeather?, hour: Int, label: String)] = []
        for myH in myDay {
            let h = myCal.component(.hour, from: Date(timeIntervalSince1970: myH.dt))
            guard !seen.contains(h) else { continue }
            seen.insert(h)
            result.append((my: myH, her: herByH[h], hour: h, label: Fmt.haLabel(unix: myH.dt, tz: myOffset)))
        }
        return result
    }

    // ── Metric config ────────────────────────────────────────────────────────
    private var title: String {
        switch metric {
        case .rain:     return "Rain"
        case .wind:     return "Wind"
        case .humidity: return "Humidity"
        case .uv:       return "UV Index"
        case .temp:     return "Temperature"
        }
    }
    private var icon: String {
        switch metric {
        case .rain:     return "drop.fill"
        case .wind:     return "wind"
        case .humidity: return "humidity.fill"
        case .uv:       return "sun.max.fill"
        case .temp:     return "thermometer.medium"
        }
    }

    private func myValue(_ h: HourlyWeather) -> Double {
        switch metric {
        case .rain:     return (h.pop ?? 0) * 100
        case .wind:     return useImperial ? h.wind_speed * 0.621371 : h.wind_speed
        case .temp:     return useImperial ? h.temp * 9/5 + 32 : h.temp
        case .humidity, .uv: return 0  // no hourly data; these metrics use daily-only views
        }
    }

    private func fmtVal(_ v: Double) -> String {
        switch metric {
        case .rain:     return "\(Int(v))%"
        case .wind:     return useImperial ? "\(Int(v))mph" : "\(Int(v))km/h"
        case .humidity: return "\(Int(v))%"
        case .uv:       return String(format: "%.0f", v)
        case .temp:     return "\(Int(v))°"
        }
    }

    // ── Insight text ──────────────────────────────────────────────────────────
    private var insight: String {
        switch metric {
        case .rain:
            let myPop  = Int((myDaily.pop  ?? 0) * 100)
            let herPop = Int((herDaily.pop ?? 0) * 100)
            if myPop > 70 && herPop < 20  { return "\(myName) is in for a wet day. \(partnerName) stays dry. ☔️" }
            if herPop > 70 && myPop < 20  { return "\(partnerName) is in for a wet day. \(myName) stays dry. ☔️" }
            if myPop > 50 && herPop > 50  { return "Both of you are dealing with rain today. A good day to stay in and call. 🌧" }
            if myPop < 20 && herPop < 20  { return "Dry skies for both today. Get outside. ✨" }
            return "Mixed rain chances — \(myName) at \(myPop)%, \(partnerName) at \(herPop)%."
        case .wind:
            let myMax = myHours.map { $0.wind_speed }.max() ?? 0
            let herMax = herHours.map { $0.wind_speed }.max() ?? 0
            let myLabel = myMax < 20 ? "calm" : myMax < 40 ? "breezy" : "windy"
            let herLabel = herMax < 20 ? "calm" : herMax < 40 ? "breezy" : "windy"
            if myLabel == herLabel { return "Both cities are \(myLabel) today." }
            return "\(myName) has \(myLabel) conditions. \(partnerName) has \(herLabel) conditions."
        case .humidity:
            let myH = myDaily.humidity
            let herH = herDaily.humidity
            let myFeel = myH > 70 ? "muggy" : myH < 30 ? "dry" : "comfortable"
            let herFeel = herH > 70 ? "muggy" : herH < 30 ? "dry" : "comfortable"
            return "\(myName) — \(myFeel) at \(myH)%. \(partnerName) — \(herFeel) at \(herH)%."
        case .uv:
            let myUV = myDaily.uvi
            let herUV = herDaily.uvi
            func uvLabel(_ v: Double) -> String {
                if v < 3 { return "Low" }; if v < 6 { return "Moderate" }
                if v < 8 { return "High" }; return "Very High"
            }
            return "UV \(uvLabel(myUV)) for \(myName), \(uvLabel(herUV)) for \(partnerName). Peak around solar noon."
        case .temp:
            let myHi = fmtTemp(myDaily.temp.max); let myLo = fmtTemp(myDaily.temp.min)
            let herHi = fmtTemp(herDaily.temp.max); let herLo = fmtTemp(herDaily.temp.min)
            let diff = abs(myDaily.temp.max - herDaily.temp.max)
            if diff < 3 { return "Almost identical highs today — you\'re living in the same temperature. 💕" }
            let warmer = myDaily.temp.max > herDaily.temp.max ? myName : partnerName
            return "\(warmer) has the warmer day today — \(Int(diff.rounded()))° difference at peak."
        }
    }

    // ── Daily summary values ──────────────────────────────────────────────────
    private func fmtWindGust(_ d: DailyWeather) -> String {
        guard let g = d.wind_gust_max else { return fmtWind(d.wind_speed) }
        return "\(fmtWind(d.wind_speed)) ↑\(fmtWind(g))"
    }

    private var mySummary: String {
        switch metric {
        case .rain:     return "\(Int((myDaily.pop ?? 0) * 100))%"
        case .wind:     return fmtWindGust(myDaily)
        case .humidity: return "\(myDaily.humidity)%"
        case .uv:       return String(format: "%.0f", myDaily.uvi)
        case .temp:     return "\(fmtTemp(myDaily.temp.max)) / \(fmtTemp(myDaily.temp.min))"
        }
    }
    private var herSummary: String {
        switch metric {
        case .rain:     return "\(Int((herDaily.pop ?? 0) * 100))%"
        case .wind:     return fmtWindGust(herDaily)
        case .humidity: return "\(herDaily.humidity)%"
        case .uv:       return String(format: "%.0f", herDaily.uvi)
        case .temp:     return "\(fmtTemp(herDaily.temp.max)) / \(fmtTemp(herDaily.temp.min))"
        }
    }

    // UV color
    private func uvColor(_ v: Double) -> Color {
        if v < 3 { return .auroMint }
        if v < 6 { return .sunGold }
        if v < 8 { return .orange }
        return .red
    }

    var body: some View {
        ZStack {
            // Dark base
            Color.appBG.ignoresSafeArea()
            // Left accent bleed
            LinearGradient(colors: [myAccent.opacity(0.12), .clear],
                           startPoint: .topLeading, endPoint: .init(x: 0.6, y: 0.4))
                .ignoresSafeArea()
            // Right accent bleed
            LinearGradient(colors: [partnerAccent.opacity(0.12), .clear],
                           startPoint: .topTrailing, endPoint: .init(x: 0.4, y: 0.4))
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {

                    // ── Header ────────────────────────────────────────────
                    VStack(spacing: 16) {
                        HStack {
                            Button(action: { onDismiss?() }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text("Back")
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                }
                                .foregroundColor(.white.opacity(0.79))
                            }
                            Spacer()
                            HStack(spacing: 8) {
                                Image(systemName: icon)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(myAccent.opacity(0.8))
                                Text(title.uppercased())
                                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                                    .foregroundColor(.white.opacity(0.76))
                                    .tracking(1.5)
                            }
                            Spacer()
                        }

                        // Big vs comparison
                        HStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(myName.uppercased())
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .foregroundColor(myAccent)
                                Text(mySummary)
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .shadow(color: myAccent.opacity(0.4), radius: 12)
                                    .minimumScaleFactor(0.6)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            VStack(spacing: 4) {
                                Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1, height: 20)
                                Text("vs").font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundColor(.white.opacity(0.15))
                                Rectangle().fill(Color.white.opacity(0.07)).frame(width: 1, height: 20)
                            }
                            .frame(width: 32)

                            VStack(alignment: .trailing, spacing: 4) {
                                Text(partnerName.uppercased())
                                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                                    .foregroundColor(partnerAccent)
                                Text(herSummary)
                                    .font(.system(size: 36, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .shadow(color: partnerAccent.opacity(0.4), radius: 12)
                                    .minimumScaleFactor(0.6)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 24)
                    .padding(.bottom, 20)

                    // ── Chart ─────────────────────────────────────────────
                    if metric != .humidity && metric != .uv {
                        DrillChart(
                            slots: slots,
                            metric: metric,
                            myAccent: myAccent,
                            partnerAccent: partnerAccent,
                            useImperial: useImperial,
                            myName: myName,
                            partnerName: partnerName,
                            selectedHour: selectedHour
                        )
                        .frame(height: 180)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                        .background(Color.white.opacity(0.03))
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .top)
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .bottom)
                        .padding(.bottom, 4)
                    } else if metric == .uv {
                        UVScaleView(myUV: myDaily.uvi, herUV: herDaily.uvi,
                                    myAccent: myAccent, partnerAccent: partnerAccent,
                                    myName: myName, partnerName: partnerName)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 4)
                        Text("Daily value · no hourly breakdown available")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.61))
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 8)
                    } else {
                        HumidityBars(myH: myDaily.humidity, herH: herDaily.humidity,
                                     myAccent: myAccent, partnerAccent: partnerAccent,
                                     myName: myName, partnerName: partnerName)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 4)
                        Text("Daily value · no hourly breakdown available")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.61))
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 8)
                    }

                    // ── Insight ────────────────────────────────────────────
                    Text(insight)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.73))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(4)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity)
                        .background(Color.white.opacity(0.02))
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .top)
                        .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .bottom)

                    // ── Hourly breakdown table ─────────────────────────────
                    if metric == .temp || metric == .rain || metric == .wind {
                        DrillHourScroll(
                            slots: slots,
                            metric: metric,
                            myName: myName,
                            partnerName: partnerName,
                            myAccent: myAccent,
                            partnerAccent: partnerAccent,
                            useImperial: useImperial,
                            fmtVal: fmtVal,
                            myValue: myValue,
                            selectedHour: $selectedHour
                        )
                        .padding(.top, 12)
                        .onAppear {
                            if selectedHour == nil {
                                selectedHour = slots.first?.hour
                            }
                        }
                    }

                    Spacer().frame(height: 40)
                }
            }
        }
    }
}

// ── Chart for temp/rain/wind — Canvas-based to avoid Swift Charts series issues
private struct DrillChart: View {
    let slots:         [(my: HourlyWeather?, her: HourlyWeather?, hour: Int, label: String)]
    let metric:        DayDetailSheet.DrillMetric
    let myAccent:      Color
    let partnerAccent: Color
    let useImperial:   Bool
    let myName:        String
    let partnerName:   String
    let selectedHour:  Int?

    private func val(_ h: HourlyWeather) -> Double {
        switch metric {
        case .temp:  return useImperial ? h.temp * 9/5 + 32 : h.temp
        case .rain:  return (h.pop ?? 0) * 100
        case .wind:  return useImperial ? h.wind_speed * 0.621371 : h.wind_speed
        default:     return 0
        }
    }

    private var myPts:  [(Int, Double)] { slots.compactMap { s in s.my.map  { (s.hour, val($0)) } } }
    private var herPts: [(Int, Double)] { slots.compactMap { s in s.her.map { (s.hour, val($0)) } } }

    private var allVals: [Double] { myPts.map(\.1) + herPts.map(\.1) }
    private var minV: Double { (allVals.min() ?? 0) - (metric == .temp ? 1 : 0) }
    private var maxV: Double { max((allVals.max() ?? 10) + (metric == .temp ? 1 : 5), 1) }
    private var minH: Int { (myPts.map(\.0) + herPts.map(\.0)).min() ?? 0 }
    private var maxH: Int { (myPts.map(\.0) + herPts.map(\.0)).max() ?? 23 }

    private func pt(_ hour: Int, _ v: Double, size: CGSize) -> CGPoint {
        let hRange = Double(max(maxH - minH, 1))
        let vRange = maxV - minV
        let x = size.width  * CGFloat((Double(hour) - Double(minH)) / hRange)
        let y = size.height * CGFloat(1 - (v - minV) / vRange)
        return CGPoint(x: x, y: y)
    }

    private func smooth(_ points: [(Int, Double)], size: CGSize) -> Path {
        guard points.count > 1 else { return Path() }
        var path = Path()
        let cgPts = points.map { pt($0.0, $0.1, size: size) }
        path.move(to: cgPts[0])
        for i in 1..<cgPts.count {
            let prev = cgPts[i-1], curr = cgPts[i]
            let cp1 = CGPoint(x: prev.x + (curr.x - prev.x) * 0.5, y: prev.y)
            let cp2 = CGPoint(x: curr.x - (curr.x - prev.x) * 0.5, y: curr.y)
            path.addCurve(to: curr, control1: cp1, control2: cp2)
        }
        return path
    }

    private func hourLabel(_ h: Int) -> String {
        h == 0 ? "12AM" : h < 12 ? "\(h)AM" : h == 12 ? "12PM" : "\(h-12)PM"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // ── Canvas chart ───────────────────────────────────────────────
            GeometryReader { geo in
                let size = geo.size
                ZStack(alignment: .bottomLeading) {
                    // Grid lines
                    Canvas { ctx, cSize in
                        let steps = 4
                        for i in 0...steps {
                            let y = cSize.height * CGFloat(i) / CGFloat(steps)
                            var grid = Path()
                            grid.move(to: CGPoint(x: 0, y: y))
                            grid.addLine(to: CGPoint(x: cSize.width, y: y))
                            ctx.stroke(grid, with: .color(.white.opacity(0.06)),
                                       lineWidth: 0.5)
                        }
                    }

                    if metric == .rain {
                        // Bar chart for rain
                        Canvas { ctx, cSize in
                            let barW = max(4, cSize.width / CGFloat(max(slots.count * 2, 1)) - 2)
                            for (hour, v) in myPts {
                                let p   = pt(hour, 0, size: cSize)
                                let top = pt(hour, v, size: cSize)
                                let h   = p.y - top.y
                                let x   = top.x - barW - 1
                                var bar = Path()
                                bar.addRoundedRect(in: CGRect(x: x, y: top.y, width: barW, height: max(h, 1)),
                                                   cornerSize: CGSize(width: 2, height: 2))
                                ctx.fill(bar, with: .color(myAccent.opacity(0.75)))
                            }
                            for (hour, v) in herPts {
                                let p   = pt(hour, 0, size: cSize)
                                let top = pt(hour, v, size: cSize)
                                let h   = p.y - top.y
                                let x   = top.x + 1
                                var bar = Path()
                                bar.addRoundedRect(in: CGRect(x: x, y: top.y, width: barW, height: max(h, 1)),
                                                   cornerSize: CGSize(width: 2, height: 2))
                                ctx.fill(bar, with: .color(partnerAccent.opacity(0.75)))
                            }
                        }
                    } else {
                        // Line chart for temp/wind
                        Canvas { ctx, cSize in
                            // Selected hour vertical rule
                            if let selH = selectedHour {
                                let x = pt(selH, minV, size: cSize).x
                                var rule = Path()
                                rule.move(to: CGPoint(x: x, y: 0))
                                rule.addLine(to: CGPoint(x: x, y: cSize.height))
                                ctx.stroke(rule, with: .color(.white.opacity(0.2)),
                                           style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            }
                            // Her line (dashed, drawn first so mine is on top)
                            if herPts.count > 1 {
                                let herPath = smooth(herPts, size: cSize)
                                ctx.stroke(herPath,
                                           with: .color(partnerAccent.opacity(0.85)),
                                           style: StrokeStyle(lineWidth: 2, lineCap: .round,
                                                              lineJoin: .round, dash: [5, 3]))
                                // Dots
                                for (h, v) in herPts {
                                    let p = pt(h, v, size: cSize)
                                    var dot = Path()
                                    dot.addEllipse(in: CGRect(x: p.x-3, y: p.y-3, width: 6, height: 6))
                                    ctx.fill(dot, with: .color(partnerAccent.opacity(0.9)))
                                }
                            }
                            // My line (solid, on top)
                            if myPts.count > 1 {
                                let myPath = smooth(myPts, size: cSize)
                                ctx.stroke(myPath,
                                           with: .color(myAccent.opacity(1)),
                                           style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                                // Dots
                                for (h, v) in myPts {
                                    let p = pt(h, v, size: cSize)
                                    var dot = Path()
                                    dot.addEllipse(in: CGRect(x: p.x-3.5, y: p.y-3.5, width: 7, height: 7))
                                    ctx.fill(dot, with: .color(myAccent.opacity(1)))
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: 160)

            // ── X-axis labels ──────────────────────────────────────────────
            let allHours = (myPts.map(\.0) + herPts.map(\.0)).sorted().uniqued()
            let step = max(1, allHours.count / 4)
            HStack(spacing: 0) {
                ForEach(Array(allHours.enumerated()), id: \.offset) { i, h in
                    if i % step == 0 || i == allHours.count - 1 {
                        Text(hourLabel(h))
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.58))
                            .frame(maxWidth: .infinity)
                    } else {
                        Spacer().frame(maxWidth: .infinity)
                    }
                }
            }

            // ── Legend ──────────────────────────────────────────────────────
            HStack(spacing: 16) {
                HStack(spacing: 5) {
                    Capsule().fill(myAccent).frame(width: 14, height: 2.5)
                    Text(myName).font(.system(size: 10, design: .rounded)).foregroundColor(.white.opacity(0.7))
                }
                HStack(spacing: 5) {
                    // Dashed line indicator for partner
                    HStack(spacing: 2) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(partnerAccent.opacity(0.85)).frame(width: 4, height: 2)
                        }
                    }
                    Text(partnerName).font(.system(size: 10, design: .rounded)).foregroundColor(.white.opacity(0.7))
                }
            }
        }
    }
}

// Helper — deduplicate sorted array
private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

// ── UV scale bar ──────────────────────────────────────────────────────────────
private struct UVScaleView: View {
    let myUV: Double; let herUV: Double
    let myAccent: Color; let partnerAccent: Color
    let myName: String; let partnerName: String

    private let uvLabels = ["Low", "Low", "Low", "Mod", "Mod", "Mod", "High", "High", "V.High", "V.High", "Extreme"]
    private func uvColor(_ v: Double) -> Color {
        if v < 3 { return .auroMint }
        if v < 6 { return .sunGold }
        if v < 8 { return .orange }
        return .red
    }

    var body: some View {
        VStack(spacing: 16) {
            // Scale bar 0-10
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    LinearGradient(colors: [.auroMint, .sunGold, .orange, .red],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(height: 8)
                        .clipShape(Capsule())
                        .opacity(0.4)

                    // My marker
                    let myX = geo.size.width * CGFloat(min(myUV, 10)) / 10
                    VStack(spacing: 2) {
                        Text(myName)
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundColor(myAccent)
                        Image(systemName: "triangle.fill")
                            .font(.system(size: 7))
                            .foregroundColor(myAccent)
                            .rotationEffect(.degrees(180))
                    }
                    .position(x: myX, y: -10)

                    // Her marker
                    let herX = geo.size.width * CGFloat(min(herUV, 10)) / 10
                    VStack(spacing: 2) {
                        Text(partnerName)
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundColor(partnerAccent)
                        Image(systemName: "triangle.fill")
                            .font(.system(size: 7))
                            .foregroundColor(partnerAccent)
                            .rotationEffect(.degrees(180))
                    }
                    .position(x: herX, y: -10)
                }
            }
            .frame(height: 40)

            // Labels
            HStack {
                Text("0 Low").font(.system(size: 9, design: .rounded)).foregroundColor(.white.opacity(0.58))
                Spacer()
                Text("6 High").font(.system(size: 9, design: .rounded)).foregroundColor(.white.opacity(0.58))
                Spacer()
                Text("10+ Extreme").font(.system(size: 9, design: .rounded)).foregroundColor(.white.opacity(0.58))
            }
        }
        .padding(.vertical, 20)
    }
}

// ── Humidity bars ─────────────────────────────────────────────────────────────
private struct HumidityBars: View {
    let myH: Int; let herH: Int
    let myAccent: Color; let partnerAccent: Color
    let myName: String; let partnerName: String

    var body: some View {
        VStack(spacing: 16) {
            humidBar(name: myName, value: myH, accent: myAccent)
            humidBar(name: partnerName, value: herH, accent: partnerAccent)
        }
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func humidBar(name: String, value: Int, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name.uppercased())
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .foregroundColor(accent)
                Spacer()
                Text("\(value)%")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.82))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.06)).frame(height: 8)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(accent.opacity(0.7))
                        .frame(width: geo.size.width * CGFloat(value) / 100, height: 8)
                        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: value)
                }
            }
            .frame(height: 8)
            Text(value > 70 ? "Feels muggy" : value < 30 ? "Very dry air" : "Comfortable")
                .font(.system(size: 9, design: .rounded))
                .foregroundColor(.white.opacity(0.58))
        }
    }
}


// MARK: - DRILL HOUR SCROLL
// Horizontal scrollable hour cards — tap to see comparison detail
private struct DrillHourScroll: View {
    let slots:        [(my: HourlyWeather?, her: HourlyWeather?, hour: Int, label: String)]
    let metric:       DayDetailSheet.DrillMetric
    let myName:       String
    let partnerName:  String
    let myAccent:     Color
    let partnerAccent: Color
    let useImperial:  Bool
    let fmtVal:       (Double) -> String
    let myValue:      (HourlyWeather) -> Double
    @Binding var selectedHour: Int?

    @State private var selectedIndex: Int = 0

    // Min/max across all slots for relative bar sizing
    private var allVals: [Double] {
        slots.flatMap { s -> [Double] in
            var v: [Double] = []
            if let my = s.my   { v.append(myValue(my)) }
            if let her = s.her { v.append(myValue(her)) }
            return v
        }
    }
    private var maxVal: Double { allVals.max() ?? 1 }
    private var minVal: Double { allVals.min() ?? 0 }

    private func barHeight(_ val: Double, maxH: CGFloat) -> CGFloat {
        let range = maxVal - minVal
        guard range > 0 else { return maxH * 0.5 }
        return maxH * CGFloat((val - minVal) / range) * 0.85 + maxH * 0.1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {

            // ── Horizontal card strip ──────────────────────────────────────
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(slots.enumerated()), id: \.offset) { i, slot in
                        let isSelected = i == selectedIndex
                        let myVal  = slot.my.map  { myValue($0) }
                        let herVal = slot.her.map { myValue($0) }

                        Button(action: {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                selectedIndex = i
                                selectedHour = slot.hour
                            }
                        }) {
                            VStack(spacing: 6) {
                                // Hour label
                                Text(slot.label)
                                    .font(.system(size: 10, weight: isSelected ? .bold : .medium, design: .rounded))
                                    .foregroundColor(isSelected ? .white : .white.opacity(0.3))
                                    .monospacedDigit()

                                // Mini bar chart — two bars side by side
                                GeometryReader { geo in
                                    let h = geo.size.height
                                    HStack(alignment: .bottom, spacing: 2) {
                                        // My bar
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(myVal != nil ? myAccent.opacity(isSelected ? 0.9 : 0.4) : Color.white.opacity(0.08))
                                            .frame(width: 10, height: myVal.map { barHeight($0, maxH: h) } ?? h * 0.15)

                                        // Her bar
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(herVal != nil ? partnerAccent.opacity(isSelected ? 0.9 : 0.4) : Color.white.opacity(0.08))
                                            .frame(width: 10, height: herVal.map { barHeight($0, maxH: h) } ?? h * 0.15)
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                                }
                                .frame(height: 36)

                                // Diff indicator
                                if let mv = myVal, let hv = herVal {
                                    let diff = Int((mv - hv).rounded())
                                    if diff != 0 {
                                        Text(diff > 0 ? "+\(diff)" : "\(diff)")
                                            .font(.system(size: 8, weight: .bold, design: .rounded))
                                            .foregroundColor(diff > 0 ? myAccent.opacity(0.7) : partnerAccent.opacity(0.7))
                                    } else {
                                        Text("=")
                                            .font(.system(size: 8, weight: .bold, design: .rounded))
                                            .foregroundColor(.white.opacity(0.52))
                                    }
                                } else {
                                    Text("").font(.system(size: 8))
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? Color.white.opacity(0.08) : Color.white.opacity(0.03))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(isSelected ? Color.white.opacity(0.2) : Color.clear, lineWidth: 1)
                                    )
                            )
                            .frame(width: 52)
                        }
                        .buttonStyle(.plain)
                        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isSelected)
                    }
                }
                .padding(.horizontal, 20)
            }

            // ── Selected hour detail ───────────────────────────────────────
            if selectedIndex < slots.count {
                let slot = slots[selectedIndex]
                HStack(spacing: 0) {
                    // My side
                    VStack(alignment: .leading, spacing: 4) {
                        Text(myName.uppercased())
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(myAccent)
                        if let my = slot.my {
                            Text(fmtVal(myValue(my)))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .shadow(color: myAccent.opacity(0.4), radius: 10)
                        } else {
                            Text("No data")
                                .font(.system(size: 14, design: .rounded))
                                .foregroundColor(.white.opacity(0.52))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // Center: hour + comparison
                    VStack(spacing: 4) {
                        Text(slot.label)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.7))
                        if let mv = slot.my.map({ myValue($0) }),
                           let hv = slot.her.map({ myValue($0) }) {
                            let diff = mv - hv
                            let absDiff = abs(diff)
                            if absDiff < 1 {
                                Text("Same")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.58))
                            } else {
                                let leader = diff > 0 ? myName : partnerName
                                Text("\(leader) +\(Int(absDiff.rounded()))")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .foregroundColor(diff > 0 ? myAccent : partnerAccent)
                            }
                        }
                    }
                    .frame(width: 80)

                    // Her side
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(partnerName.uppercased())
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(partnerAccent)
                        if let her = slot.her {
                            Text(fmtVal(myValue(her)))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundColor(.white)
                                .shadow(color: partnerAccent.opacity(0.4), radius: 10)
                        } else {
                            Text("No data")
                                .font(.system(size: 14, design: .rounded))
                                .foregroundColor(.white.opacity(0.52))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .background(Color.white.opacity(0.03))
                .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .top)
                .overlay(Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5), alignment: .bottom)
                .transition(.opacity)
            }

            // Legend
            HStack(spacing: 16) {
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2).fill(myAccent).frame(width: 10, height: 10)
                    Text(myName).font(.system(size: 10, design: .rounded)).foregroundColor(.white.opacity(0.64))
                }
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2).fill(partnerAccent).frame(width: 10, height: 10)
                    Text(partnerName).font(.system(size: 10, design: .rounded)).foregroundColor(.white.opacity(0.64))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }
}

// MARK: - DAY HOUR BANDS
fileprivate struct DayHourBands: View {
    let myHours:       [HourlyWeather]
    let herHours:      [HourlyWeather]
    let myOffset:      Int
    let herOffset:     Int
    let myAccent:      Color
    let partnerAccent: Color
    let useImperial:   Bool

    private let groups: [(name: String, range: ClosedRange<Int>)] = [
        ("LATE NIGHT", 0...5),
        ("MORNING",    6...11),
        ("AFTERNOON",  12...17),
        ("EVENING",    18...21),
        ("NIGHT",      22...23),
    ]

    private func fmtTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }
    private func fmtWind(_ s: Double) -> String { useImperial ? "\(Int(s * 0.621371))mph" : "\(Int(s))km/h" }
    private func popStr(_ p: Double?) -> String? {
        let v = Int((p ?? 0) * 100); return v >= 5 ? "\(v)%" : nil
    }

    // Build slots by iterating MY hours (anchored to my local time),
    // then finding the matching partner hour by local hour equivalence.
    // This correctly handles different UTC offsets between cities.
    private var slots: [(my: HourlyWeather?, her: HourlyWeather?, dt: TimeInterval)] {
        // Build her lookup: local hour (0-23 in HER timezone) → HourlyWeather
        var herCal = Calendar(identifier: .gregorian)
        herCal.timeZone = TimeZone(secondsFromGMT: herOffset) ?? .current
        var herByLocalHour: [Int: HourlyWeather] = [:]
        for h in herHours {
            let localH = herCal.component(.hour, from: Date(timeIntervalSince1970: h.dt))
            herByLocalHour[localH] = h
        }
        // Anchor on my hours — each row = one of my local hours
        var myCal = Calendar(identifier: .gregorian)
        myCal.timeZone = TimeZone(secondsFromGMT: myOffset) ?? .current
        var result: [(my: HourlyWeather?, her: HourlyWeather?, dt: TimeInterval)] = []
        var seenHours = Set<Int>()
        for myH in myHours {
            let myLocalH = myCal.component(.hour, from: Date(timeIntervalSince1970: myH.dt))
            guard !seenHours.contains(myLocalH) else { continue }
            seenHours.insert(myLocalH)
            let herH = herByLocalHour[myLocalH]
            result.append((my: myH, her: herH, dt: myH.dt))
        }
        return result
    }

    private func localHour(_ dt: TimeInterval) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: myOffset) ?? .current
        return cal.component(.hour, from: Date(timeIntervalSince1970: dt))
    }

    // Day temp range for relative feel bar
    private var tempRange: (min: Double, max: Double) {
        let all = (myHours + herHours).map { $0.temp }
        return (all.min() ?? 0, all.max() ?? 30)
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(groups, id: \.0) { group in
                let groupSlots = slots.filter { group.1.contains(localHour($0.dt)) }
                if !groupSlots.isEmpty {
                    // Group header — suppress for single-row groups
                    if groupSlots.count > 1 {
                        HStack(spacing: 8) {
                            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 0.5)
                            Text(group.0)
                                .font(.system(size: 8, weight: .heavy, design: .rounded))
                                .foregroundColor(.white.opacity(0.52))
                                .tracking(1)
                                .fixedSize()
                            Rectangle().fill(Color.white.opacity(0.07)).frame(height: 0.5)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 4)
                    }

                    ForEach(Array(groupSlots.enumerated()), id: \.offset) { i, slot in
                        HourBandRow(
                            slot: slot,
                            myAccent: myAccent,
                            partnerAccent: partnerAccent,
                            myOffset: myOffset,
                            tempRange: tempRange,
                            fmtTemp: fmtTemp,
                            fmtWind: fmtWind,
                            popStr: popStr
                        )
                        if i < groupSlots.count - 1 {
                            Rectangle()
                                .fill(Color.white.opacity(0.04))
                                .frame(height: 0.5)
                                .padding(.leading, 52)
                                .padding(.trailing, 16)
                        }
                    }
                }
            }
            Spacer().frame(height: 20)
        }
    }
}

// Single row: time | [icon · temp · feel · wind/rain] | [wind/rain · feel · temp · icon]
fileprivate struct HourBandRow: View {
    let slot:          (my: HourlyWeather?, her: HourlyWeather?, dt: TimeInterval)
    let myAccent:      Color
    let partnerAccent: Color
    let myOffset:      Int
    let tempRange:     (min: Double, max: Double)
    let fmtTemp:       (Double) -> String
    let fmtWind:       (Double) -> String
    let popStr:        (Double?) -> String?

    private var timeLabel: String { Fmt.haLabel(unix: slot.dt, tz: myOffset) }

    // Width of temp-warmth bar (0–1)
    private func warmth(_ temp: Double) -> CGFloat {
        let range = tempRange.max - tempRange.min
        guard range > 0 else { return 0.5 }
        return CGFloat((temp - tempRange.min) / range)
    }

    var body: some View {
        HStack(spacing: 0) {
            // ── Time ──────────────────────────────────────────────────────
            Text(timeLabel)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.57))
                .monospacedDigit()
                .frame(width: 38, alignment: .leading)
                .padding(.leading, 16)

            // ── My band ───────────────────────────────────────────────────
            HStack(spacing: 0) {
                // Icon — fixed width outer edge
                Image(systemName: getWeatherIcon(for: slot.my?.weather.first?.icon ?? "01d"))
                    .font(.system(size: 14))
                    .foregroundColor(myAccent.opacity(0.85))
                    .frame(width: 22, alignment: .leading)

                // Temp — large, dominant
                Text(fmtTemp(slot.my?.temp ?? 0))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(slot.my != nil ? 0.95 : 0.2))
                    .frame(width: 38, alignment: .leading)

                Spacer(minLength: 0)

                // Feels like — only when meaningfully different from actual
                if let feels = slot.my?.feels_like, let temp = slot.my?.temp, abs(feels - temp) >= 2 {
                    Text("feels \(fmtTemp(feels))")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(myAccent.opacity(0.4))
                }

                Spacer(minLength: 4)

                // Wind + rain — inner edge
                VStack(alignment: .trailing, spacing: 1) {
                    Text(fmtWind(slot.my?.wind_speed ?? 0))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(myAccent.opacity(0.55))
                    if let pop = popStr(slot.my?.pop) {
                        Text(pop)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(.skyBlue.opacity(0.8))
                    }
                }
                .frame(minWidth: 36, alignment: .trailing)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(myAccent.opacity(0.07))
            // Only left border — thin bar, not a box
            .overlay(
                Rectangle().fill(myAccent.opacity(0.35)).frame(width: 1.5),
                alignment: .leading
            )

            // ── Hairline ──────────────────────────────────────────────────
            Rectangle()
                .fill(Color.appBG)
                .frame(width: 2)

            // ── Her band ──────────────────────────────────────────────────
            HStack(spacing: 0) {
                // Wind + rain — inner edge
                VStack(alignment: .leading, spacing: 1) {
                    Text(fmtWind(slot.her?.wind_speed ?? 0))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(partnerAccent.opacity(0.55))
                    if let pop = popStr(slot.her?.pop) {
                        Text(pop)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(.skyBlue.opacity(0.8))
                    }
                }
                .frame(minWidth: 36, alignment: .leading)

                Spacer(minLength: 4)

                // Feels like — only when meaningfully different
                if let feels = slot.her?.feels_like, let temp = slot.her?.temp, abs(feels - temp) >= 2 {
                    Text("feels \(fmtTemp(feels))")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(partnerAccent.opacity(0.4))
                }

                Spacer(minLength: 0)

                // Temp
                Text(fmtTemp(slot.her?.temp ?? 0))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(slot.her != nil ? 0.95 : 0.2))
                    .frame(width: 38, alignment: .trailing)

                // Icon — fixed width outer edge
                Image(systemName: getWeatherIcon(for: slot.her?.weather.first?.icon ?? "01d"))
                    .font(.system(size: 14))
                    .foregroundColor(partnerAccent.opacity(0.85))
                    .frame(width: 22, alignment: .trailing)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(partnerAccent.opacity(0.07))
            // Only right border
            .overlay(
                Rectangle().fill(partnerAccent.opacity(0.35)).frame(width: 1.5),
                alignment: .trailing
            )
            .padding(.trailing, 16)
        }
    }
}
