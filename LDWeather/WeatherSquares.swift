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

// MARK: - GLASS SQUARE (unified Rain + Wind card)
struct GlassSquareView: View {
    let icon:         String
    let title:        String
    let myValue:      String
    let herValue:     String
    let myCity:       String
    let herCity:      String
    let myAccentColor:  Color
    let herAccentColor: Color
    let myDetail:     [(value: Double, label: String)]
    let herDetail:    [(value: Double, label: String)]
    var unit:         String = ""
    var mySubValue:   String = ""
    var herSubValue:  String = ""
    let showHerFirst: Bool

    @State private var showingHer: Bool = false

    private var activeValue:    String  { showingHer ? herValue    : myValue    }
    private var activeSubValue: String  { showingHer ? herSubValue : mySubValue }
    private var activeCity:     String  { showingHer ? herCity     : myCity     }
    private var activeDetail: [(value: Double, label: String)] { showingHer ? herDetail : myDetail }
    private var accentColor:  Color   { showingHer ? herAccentColor : myAccentColor }
    private var maxVal: Double { max(activeDetail.map(\.value).max() ?? 1, 1) }
    private var absMax: Double {
        let m = activeDetail.map(\.value).max() ?? 0
        return m <= 100 ? 100 : maxVal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11, weight: .bold))
                Text(title).font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(0.5)
                Spacer()
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(accentColor.opacity(0.5))
            }.foregroundColor(accentColor)

            Text(activeCity.isEmpty ? "—" : activeCity)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.45))
                .lineLimit(1)
                .padding(.top, 1)

            Text(activeValue)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
                .padding(.top, 2)
                .contentTransition(.numericText())

            if !activeSubValue.isEmpty {
                Text(activeSubValue)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundColor(accentColor.opacity(0.75))
                    .lineLimit(1)
                    .padding(.top, 1)
            }

            Spacer(minLength: 4)

            HStack(alignment: .bottom, spacing: 5) {
                ForEach(Array(activeDetail.enumerated()), id: \.offset) { idx, item in
                    let frac  = CGFloat(item.value / absMax)
                    let barH  = CGFloat(max(2, frac * 44))
                    let isNow = idx == 0
                    let barCol: Color = isNow ? accentColor : accentColor.opacity(0.5)
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(LinearGradient(colors: [barCol, barCol.opacity(0.25)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(height: barH)
                            .overlay(RoundedRectangle(cornerRadius: 3)
                                .stroke(accentColor, lineWidth: isNow ? 1 : 0))
                        Text(isNow ? "Now" : item.label)
                            .font(.system(size: 7, weight: isNow ? .heavy : .regular, design: .rounded))
                            .foregroundColor(isNow ? .white : .white.opacity(0.4))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 54)
            .animation(.easeInOut(duration: 0.3), value: showingHer)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 160, height: 165)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    accentColor.opacity(0.15),
                    accentColor.opacity(0.05)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(
                LinearGradient(
                    gradient: Gradient(colors: [
                        accentColor.opacity(0.5),
                        accentColor.opacity(0.2)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.5
            ))
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: showingHer)
        .onTapGesture {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                showingHer.toggle()
            }
        }
        .onAppear { showingHer = showHerFirst }
    }
}

struct MiniSparkline: View {
    let data: [(value: Double, label: String)]
    let accentColor: Color
    var unit: String = ""

    private var values: [Double] { data.map(\.value) }
    private var maxVal: Double   { max(values.max() ?? 1, 1) }
    private var minVal: Double   { min(values.min() ?? 0, 0) }
    private var range:  Double   { max(maxVal - minVal, 1) }
    private func norm(_ v: Double) -> Double { 1 - (v - minVal) / range }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let count = values.count
                let step  = count > 1 ? w / CGFloat(count - 1) : w
                let pts: [CGPoint] = values.enumerated().map { i, v in
                    CGPoint(x: CGFloat(i) * step, y: CGFloat(norm(v)) * h)
                }
                ZStack {
                    // Filled area
                    Path { p in
                        guard pts.count > 1 else { return }
                        p.move(to: CGPoint(x: pts[0].x, y: h))
                        p.addLine(to: pts[0])
                        for i in 1..<pts.count {
                            let prev = pts[i-1]; let curr = pts[i]
                            p.addCurve(to: curr,
                                       control1: CGPoint(x: prev.x + step*0.4, y: prev.y),
                                       control2: CGPoint(x: curr.x - step*0.4, y: curr.y))
                        }
                        p.addLine(to: CGPoint(x: pts.last!.x, y: h))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(
                        colors: [accentColor.opacity(0.40), accentColor.opacity(0.0)],
                        startPoint: .top, endPoint: .bottom))

                    // Line
                    Path { p in
                        guard pts.count > 1 else { return }
                        p.move(to: pts[0])
                        for i in 1..<pts.count {
                            let prev = pts[i-1]; let curr = pts[i]
                            p.addCurve(to: curr,
                                       control1: CGPoint(x: prev.x + step*0.4, y: prev.y),
                                       control2: CGPoint(x: curr.x - step*0.4, y: curr.y))
                        }
                    }
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                    // Dots on every point
                    ForEach(Array(pts.enumerated()), id: \.offset) { idx, pt in
                        let isNow = idx == 0
                        Circle()
                            .fill(accentColor)
                            .frame(width: isNow ? 8 : 5, height: isNow ? 8 : 5)
                            .position(pt)
                        Circle()
                            .fill(Color.white)
                            .frame(width: isNow ? 3.5 : 2, height: isNow ? 3.5 : 2)
                            .position(pt)
                    }
                }
            }

            // Time + value labels
            HStack(spacing: 0) {
                ForEach(Array(data.enumerated()), id: \.offset) { idx, item in
                    let isNow = idx == 0
                    let valStr = item.value < 0.5 ? "—" : "\(Int(item.value))\(unit)"
                    VStack(spacing: 1) {
                        Text(valStr)
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .foregroundColor(isNow ? accentColor : accentColor.opacity(0.55))
                        Text(isNow ? "Now" : item.label)
                            .font(.system(size: 8, weight: isNow ? .heavy : .regular, design: .rounded))
                            .foregroundColor(isNow ? .white : .white.opacity(0.4))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

// MARK: - AQI SQUARE
struct AQISquareView: View {
    let myAQI: Int
    let herAQI: Int
    let myCity: String
    let herCity: String
    let myAccent: Color
    let herAccent: Color

    private func aqiLabel(_ v: Int) -> String { getAQIShort(v) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "aqi.low").font(.system(size: 11, weight: .bold))
                Text("AIR").font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(0.5)
                Spacer()
                Text("US AQI").font(.system(size: 7, weight: .heavy, design: .rounded))
                    .foregroundColor(.white.opacity(0.3)).tracking(0.5)
            }.foregroundColor(getAQIColor(myAQI))
            .padding(.bottom, 10)

            // My AQI row
            aqiRow(value: myAQI, city: myCity, accent: myAccent)
            
            MeetingThread(amplitude: 1.6).padding(.vertical, 3)

            // Partner AQI row
            aqiRow(value: herAQI, city: herCity, accent: herAccent)

            Spacer(minLength: 4)

            // Gradient quality bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(colors: aqiColors,
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(height: 5)
                    // My marker
                    Circle().fill(myAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * CGFloat(aqiFrac(myAQI)))
                    // Partner marker
                    Circle().fill(herAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * CGFloat(aqiFrac(herAQI)))
                }
            }.frame(height: 10)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 160, height: 165)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    getAQIColor(max(myAQI, herAQI)).opacity(0.15),
                    getAQIColor(max(myAQI, herAQI)).opacity(0.05)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(
                LinearGradient(
                    gradient: Gradient(colors: [
                        getAQIColor(max(myAQI, herAQI)).opacity(0.5),
                        getAQIColor(max(myAQI, herAQI)).opacity(0.2)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.5
            ))
    }

    @ViewBuilder
    private func aqiRow(value: Int, city: String, accent: Color) -> some View {
        HStack(spacing: 8) {
            Text("\(value)")
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundColor(.white)
            VStack(alignment: .leading, spacing: 1) {
                Text(city)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundColor(accent)
                    .lineLimit(1)
                Text(aqiLabel(value))
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(getAQIColor(value))
            }
            Spacer()
        }
    }
}

// MARK: - DEW POINT SQUARE
struct DewSquareView: View {
    let myDew:    Double?
    let herDew:   Double?
    let myCity:   String
    let herCity:  String
    let myAccent:  Color
    let herAccent: Color
    let useImperial: Bool

    private func fmt(_ c: Double?) -> String {
        guard let c else { return "—" }
        return useImperial ? "\(Int(c * 9/5 + 32))°" : "\(Int(c.rounded()))°"
    }

    private func comfort(_ c: Double?) -> String {
        guard let c else { return "—" }
        if c < 5  { return "Very Dry" }
        if c < 12 { return "Dry" }
        if c < 16 { return "Comfortable" }
        if c < 19 { return "Sticky" }
        if c < 22 { return "Muggy" }
        return "Oppressive"
    }

    private func comfortColor(_ c: Double?) -> Color {
        guard let c else { return .white.opacity(0.4) }
        if c < 12 { return Color(red: 0.45, green: 0.78, blue: 1.0) }
        if c < 16 { return Color(red: 0.35, green: 0.85, blue: 0.6) }
        if c < 19 { return Color(red: 1.0, green: 0.85, blue: 0.35) }
        if c < 22 { return Color(red: 1.0, green: 0.55, blue: 0.2) }
        return Color(red: 1.0, green: 0.3, blue: 0.3)
    }

    private func scaleFraction(_ c: Double?) -> CGFloat {
        guard let c else { return 0 }
        return CGFloat(max(0, min(1, (c + 5) / 35.0)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "humidity.fill").font(.system(size: 11, weight: .bold))
                Text("DEW PT").font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(0.5)
                Spacer()
            }
            .foregroundColor(comfortColor(myDew))
            .padding(.bottom, 10)

            dewRow(dew: myDew, city: myCity, accent: myAccent)
            MeetingThread(amplitude: 1.6).padding(.vertical, 3)
            dewRow(dew: herDew, city: herCity, accent: herAccent)

            Spacer(minLength: 4)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(
                            colors: [Color(red: 0.45, green: 0.78, blue: 1.0),
                                     Color(red: 0.35, green: 0.85, blue: 0.6),
                                     .yellow, .orange,
                                     Color(red: 1.0, green: 0.3, blue: 0.3)],
                            startPoint: .leading, endPoint: .trailing))
                        .frame(height: 5)
                    Circle().fill(myAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * scaleFraction(myDew))
                    Circle().fill(herAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * scaleFraction(herDew))
                }
            }.frame(height: 10)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 160, height: 165)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    comfortColor(myDew).opacity(0.15),
                    comfortColor(myDew).opacity(0.05)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(
                LinearGradient(
                    gradient: Gradient(colors: [
                        comfortColor(myDew).opacity(0.5),
                        comfortColor(myDew).opacity(0.2)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.5
            ))
    }

    @ViewBuilder
    private func dewRow(dew: Double?, city: String, accent: Color) -> some View {
        HStack(spacing: 8) {
            Text(fmt(dew))
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundColor(.white)
            VStack(alignment: .leading, spacing: 1) {
                Text(city)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundColor(accent)
                    .lineLimit(1)
                Text(comfort(dew))
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(comfortColor(dew))
            }
            Spacer()
        }
    }
}

// MARK: - UV SQUARE
struct UVSquareView: View {
    let myUV:     Double?
    let herUV:    Double?
    let myPeak:   Double?
    let herPeak:  Double?
    let myCity:   String
    let herCity:  String
    let myAccent:  Color
    let herAccent: Color

    // WHO UV index bands
    static func band(_ uv: Double) -> (label: String, color: Color) {
        switch uv {
        case ..<3:  return ("Low",       Color(red: 0.35, green: 0.85, blue: 0.6))
        case ..<6:  return ("Moderate",  Color(red: 1.0, green: 0.85, blue: 0.35))
        case ..<8:  return ("High",      Color(red: 1.0, green: 0.6, blue: 0.2))
        case ..<11: return ("Very High", Color(red: 1.0, green: 0.3, blue: 0.3))
        default:    return ("Extreme",   Color(red: 0.75, green: 0.4, blue: 1.0))
        }
    }

    private var headerColor: Color { Self.band(max(myUV ?? 0, herUV ?? 0)).color }

    private func scaleFraction(_ uv: Double?) -> CGFloat {
        CGFloat(max(0, min(1, (uv ?? 0) / 11)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "sun.max.fill").font(.system(size: 11, weight: .bold))
                Text("UV INDEX").font(.system(size: 11, weight: .heavy, design: .rounded)).tracking(0.5)
                Spacer()
            }
            .foregroundColor(headerColor)
            .padding(.bottom, 10)

            uvRow(uv: myUV, peak: myPeak, city: myCity, accent: myAccent)
            MeetingThread(amplitude: 1.6).padding(.vertical, 3)
            uvRow(uv: herUV, peak: herPeak, city: herCity, accent: herAccent)

            Spacer(minLength: 4)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(
                            colors: [Self.band(0).color, Self.band(4).color, Self.band(7).color,
                                     Self.band(9).color, Self.band(11).color],
                            startPoint: .leading, endPoint: .trailing))
                        .frame(height: 5)
                    Circle().fill(myAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * scaleFraction(myUV))
                    Circle().fill(herAccent).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 8) * scaleFraction(herUV))
                }
            }.frame(height: 10)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 160, height: 165)
        .background(
            LinearGradient(colors: [headerColor.opacity(0.15), headerColor.opacity(0.05)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(LinearGradient(colors: [headerColor.opacity(0.5), headerColor.opacity(0.2)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1.5))
    }

    @ViewBuilder
    private func uvRow(uv: Double?, peak: Double?, city: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(city.uppercased())
                .font(.system(size: 8, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.35))
                .lineLimit(1)
            if let uv {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(Int(uv.rounded()))")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(accent)
                    Text(Self.band(uv).label)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.5))
                        .lineLimit(1)
                }
                if let peak, peak > uv + 0.5 {
                    Text("Peak \(Int(peak.rounded())) today")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.35))
                }
            } else {
                Text("—")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.3))
            }
        }
    }
}

// MARK: - PRESSURE SQUARE
struct PressureSquareView: View {
    let myPressure:  Double?
    let herPressure: Double?
    let myCity:      String
    let herCity:     String
    let myAccent:    Color
    let herAccent:   Color
    var useImperial: Bool = false
    // "hPa" / "inHg"; empty = follow the °C/°F setting
    @AppStorage("pressureUnit") private var pressureUnit = ""

    private var inHg: Bool { pressureUnit.isEmpty ? useImperial : pressureUnit == "inHg" }

    private func label(_ hpa: Double) -> String {
        switch hpa {
        case ..<1000:  return "Very Low"
        case ..<1009:  return "Low"
        case ..<1020:  return "Normal"
        case ..<1030:  return "High"
        default:       return "Very High"
        }
    }

    private func fmt(_ hpa: Double) -> String {
        inHg ? String(format: "%.2f inHg", hpa * 0.0295300) : "\(Int(hpa.rounded())) hPa"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "gauge.with.dots.needle.33percent")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.5))
                Text("PRESSURE")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
                    .tracking(0.5)
            }

            VStack(alignment: .leading, spacing: 8) {
                pressureRow(city: myCity, hpa: myPressure, accent: myAccent)
                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5)
                pressureRow(city: herCity, hpa: herPressure, accent: herAccent)
            }

            Spacer()
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(width: 160, height: 165)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    myAccent.opacity(0.15),
                    herAccent.opacity(0.1)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(
                LinearGradient(
                    gradient: Gradient(colors: [
                        myAccent.opacity(0.5),
                        herAccent.opacity(0.3)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.5
            ))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onTapGesture {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeInOut(duration: 0.2)) { pressureUnit = inHg ? "hPa" : "inHg" }
        }
    }

    @ViewBuilder
    private func pressureRow(city: String, hpa: Double?, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(city.uppercased())
                .font(.system(size: 8, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.35))
                .lineLimit(1)
            if let p = hpa {
                Text(fmt(p))
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(accent)
                Text(label(p))
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
            } else {
                Text("—")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.3))
            }
        }
    }
}
