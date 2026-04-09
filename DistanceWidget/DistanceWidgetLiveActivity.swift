import ActivityKit
import WidgetKit
import SwiftUI

// MARK: - COLOUR HELPER (same as widget)
private extension Color {
    init(laHex hex: String) {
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

// MARK: - SKY COLOUR (matching main app + widget)
private func laSkyColor(code: String, isTop: Bool) -> Color {
    let n = code.hasSuffix("n")
    if n {
        if code.contains("01") { return isTop ? Color(red:0.04,green:0.06,blue:0.18) : Color(red:0.08,green:0.10,blue:0.26) }
        return isTop ? Color(red:0.05,green:0.06,blue:0.16) : Color(red:0.08,green:0.09,blue:0.22)
    }
    if code.contains("01") { return isTop ? Color(red:0.20,green:0.62,blue:0.95) : Color(red:0.55,green:0.82,blue:1.00) }
    if code.contains("02") { return isTop ? Color(red:0.28,green:0.58,blue:0.88) : Color(red:0.60,green:0.80,blue:0.98) }
    if code.contains("03") || code.contains("04") { return isTop ? Color(red:0.38,green:0.50,blue:0.68) : Color(red:0.60,green:0.70,blue:0.84) }
    if code.contains("09") || code.contains("10") { return isTop ? Color(red:0.22,green:0.30,blue:0.48) : Color(red:0.38,green:0.46,blue:0.62) }
    if code.contains("11") { return isTop ? Color(red:0.18,green:0.18,blue:0.32) : Color(red:0.32,green:0.28,blue:0.48) }
    if code.contains("13") { return isTop ? Color(red:0.68,green:0.80,blue:0.96) : Color(red:0.84,green:0.90,blue:1.00) }
    if code.contains("50") { return isTop ? Color(red:0.58,green:0.62,blue:0.70) : Color(red:0.74,green:0.76,blue:0.82) }
    return isTop ? Color(red:0.28,green:0.52,blue:0.80) : Color(red:0.52,green:0.72,blue:0.94)
}

// MARK: - LIVE ACTIVITY WIDGET
struct DistanceWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SharedWeatherAttributes.self) { context in
            LockScreenLiveActivityView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded — shown when user long-presses
                DynamicIslandExpandedRegion(.leading) {
                    let myAccent = Color(laHex: context.state.myAccentHex)
                    ZStack(alignment: .leading) {
                        // Icon watermark behind content
                        Image(systemName: context.state.myIcon)
                            .font(.system(size: 44, weight: .thin))
                            .symbolRenderingMode(.multicolor)
                            .opacity(0.08)
                            .offset(x: 4, y: 2)
                        // Content
                        VStack(alignment: .leading, spacing: 2) {
                            Text(context.attributes.myCity.components(separatedBy: " ").first?.uppercased() ?? "")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundColor(myAccent.opacity(0.8))
                            HStack(spacing: 4) {
                                Image(systemName: context.state.myIcon)
                                    .font(.system(size: 18))
                                    .symbolRenderingMode(.multicolor)
                                Text("\(context.state.myTemp)°")
                                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white)
                            }
                            if context.state.myPop > 10 {
                                HStack(spacing: 2) {
                                    Image(systemName: "drop.fill")
                                        .font(.system(size: 7))
                                        .foregroundColor(myAccent)
                                    Text("\(context.state.myPop)%")
                                        .font(.system(size: 9, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.6))
                                }
                            }
                        }
                    }
                    .padding(.leading, 8)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    let herAccent = Color(laHex: context.state.herAccentHex)
                    ZStack(alignment: .trailing) {
                        // Icon watermark behind content
                        Image(systemName: context.state.herIcon)
                            .font(.system(size: 44, weight: .thin))
                            .symbolRenderingMode(.multicolor)
                            .opacity(0.08)
                            .offset(x: -4, y: 2)
                        // Content
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(context.attributes.herCity.components(separatedBy: " ").first?.uppercased() ?? "")
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundColor(herAccent.opacity(0.8))
                            HStack(spacing: 4) {
                                Text("\(context.state.herTemp)°")
                                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white)
                                Image(systemName: context.state.herIcon)
                                    .font(.system(size: 18))
                                    .symbolRenderingMode(.multicolor)
                            }
                            if context.state.herPop > 10 {
                                HStack(spacing: 2) {
                                    Text("\(context.state.herPop)%")
                                        .font(.system(size: 9, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.6))
                                    Image(systemName: "drop.fill")
                                        .font(.system(size: 7))
                                        .foregroundColor(herAccent)
                                }
                            }
                        }
                    }
                    .padding(.trailing, 8)
                }

                DynamicIslandExpandedRegion(.center) {
                    // Condition tint colour for centre region
                    let centreColor: Color = {
                        let code = context.state.myIconCode
                        if code.contains("11") { return Color(red: 0.7, green: 0.5, blue: 1.0) }
                        if code.contains("09") || code.contains("10") { return Color(red: 0.4, green: 0.7, blue: 1.0) }
                        if code.contains("13") { return Color(red: 0.8, green: 0.9, blue: 1.0) }
                        if code.contains("01") && code.hasSuffix("d") { return Color(red: 1.0, green: 0.85, blue: 0.3) }
                        if code.hasSuffix("n") { return Color(red: 0.6, green: 0.75, blue: 1.0) }
                        return Color(laHex: context.state.myAccentHex)
                    }()

                    ZStack {
                        // Subtle condition tint wash
                        Circle()
                            .fill(centreColor.opacity(0.12))
                            .frame(width: 44, height: 44)
                            .blur(radius: 8)

                        VStack(spacing: 2) {
                            Image(systemName: context.state.badgeIcon)
                                .font(.system(size: 11))
                                .foregroundColor(centreColor.opacity(0.9))
                            Text(context.state.connectionBadge)
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                                .foregroundColor(.white.opacity(0.5))
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(.top, 8)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 6) {
                        Text("\(context.state.myName)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(Color(laHex: context.state.myAccentHex))
                        Text("·")
                            .foregroundColor(.white.opacity(0.2))
                        Text("\(context.state.distanceKm) km apart")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.4))
                        Text("·")
                            .foregroundColor(.white.opacity(0.2))
                        Text("\(context.state.herName)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(Color(laHex: context.state.herAccentHex))
                    }
                    .padding(.bottom, 4)
                }

            } compactLeading: {
                HStack(spacing: 3) {
                    Image(systemName: context.state.myIcon)
                        .font(.system(size: 11))
                        .symbolRenderingMode(.multicolor)
                    Text("\(context.state.myTemp)°")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(Color(laHex: context.state.myAccentHex))
                }
                .padding(.leading, 4)

            } compactTrailing: {
                HStack(spacing: 3) {
                    Text("\(context.state.herTemp)°")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(Color(laHex: context.state.herAccentHex))
                    Image(systemName: context.state.herIcon)
                        .font(.system(size: 11))
                        .symbolRenderingMode(.multicolor)
                }
                .padding(.trailing, 4)

            } minimal: {
                Image(systemName: context.state.badgeIcon)
                    .font(.system(size: 11))
                    .foregroundColor(Color(laHex: context.state.myAccentHex))
            }
        }
    }
}

// MARK: - ATMOSPHERIC GRAPHICS
// Static condition-specific shapes — no animation (Live Activities don't support it)
// Sits between the sky gradient and the accent orbs
private struct LAWeatherGraphics: View {
    let myCode:  String
    let herCode: String

    // Dominant condition — use my weather as primary
    private var isNight:   Bool { myCode.hasSuffix("n") }
    private var isRain:    Bool { myCode.contains("09") || myCode.contains("10") }
    private var isStorm:   Bool { myCode.contains("11") }
    private var isSnow:    Bool { myCode.contains("13") }
    private var isFog:     Bool { myCode.contains("50") }
    private var isCloudy:  Bool { myCode.contains("03") || myCode.contains("04") }
    private var isClear:   Bool { myCode.contains("01") }

    var body: some View {
        ZStack {
            if isStorm {
                // Lightning bolt faded centre-left
                Path { p in
                    p.move(to:    CGPoint(x: 90,  y: 10))
                    p.addLine(to: CGPoint(x: 68,  y: 55))
                    p.addLine(to: CGPoint(x: 84,  y: 55))
                    p.addLine(to: CGPoint(x: 58,  y: 105))
                    p.addLine(to: CGPoint(x: 88,  y: 52))
                    p.addLine(to: CGPoint(x: 72,  y: 52))
                    p.closeSubpath()
                }
                .fill(Color(red: 1.0, green: 0.95, blue: 0.4).opacity(0.12))
                .blur(radius: 2)

                // Rain streaks — diagonal capsules right side
                ForEach(0..<8, id: \.self) { i in
                    let x = CGFloat(220 + (i * 18))
                    let y = CGFloat(15 + (i % 3) * 28)
                    Capsule()
                        .fill(Color(red: 0.5, green: 0.7, blue: 1.0)
                            .opacity(0.08 + Double(i % 3) * 0.04))
                        .frame(width: 1.5, height: 22)
                        .rotationEffect(.degrees(15))
                        .position(x: x, y: y)
                }

            } else if isRain {
                // Diagonal rain streaks across the banner
                ForEach(0..<12, id: \.self) { i in
                    let x = CGFloat(30 + (i * 32))
                    let y = CGFloat(20 + (i % 4) * 22)
                    Capsule()
                        .fill(Color(red: 0.5, green: 0.72, blue: 1.0)
                            .opacity(0.07 + Double(i % 3) * 0.04))
                        .frame(width: 1.2, height: CGFloat(18 + (i % 3) * 8))
                        .rotationEffect(.degrees(12))
                        .position(x: x, y: y)
                }

            } else if isSnow {
                // Soft snow dot clusters
                ForEach(0..<14, id: \.self) { i in
                    let x = CGFloat(25 + (i * 28))
                    let y = CGFloat(15 + (i % 5) * 18)
                    Circle()
                        .fill(Color.white.opacity(0.08 + Double(i % 3) * 0.05))
                        .frame(width: CGFloat(3 + (i % 3) * 2))
                        .position(x: x, y: y)
                        .blur(radius: 1)
                }

            } else if isFog {
                // Horizontal fog bands
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .fill(Color.white.opacity(0.06 + Double(i) * 0.02))
                        .frame(width: CGFloat(200 + i * 60), height: CGFloat(10 + i * 4))
                        .blur(radius: 6)
                        .offset(x: CGFloat(i * 20 - 20), y: CGFloat(-20 + i * 28))
                }

            } else if isCloudy {
                // Large soft cloud silhouettes
                Ellipse()
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 180, height: 70)
                    .blur(radius: 18)
                    .offset(x: -60, y: -20)
                Ellipse()
                    .fill(Color.white.opacity(0.04))
                    .frame(width: 140, height: 55)
                    .blur(radius: 14)
                    .offset(x: 80, y: 15)

            } else if isClear && isNight {
                // Star dots scattered across the banner
                let positions: [(CGFloat, CGFloat, CGFloat)] = [
                    (40, 12, 1.5), (110, 8, 1.0), (180, 18, 2.0), (250, 6, 1.2),
                    (310, 22, 1.5), (70, 35, 1.0), (160, 40, 1.8), (290, 38, 1.2),
                    (350, 14, 1.0), (220, 28, 1.5), (130, 50, 1.0), (380, 44, 1.8)
                ]
                ForEach(positions.indices, id: \.self) { i in
                    let pos = positions[i]
                    Circle()
                        .fill(Color.white.opacity(0.30 + Double(i % 3) * 0.15))
                        .frame(width: pos.2, height: pos.2)
                        .position(x: pos.0, y: pos.1)
                }

            } else if isClear {
                // Sun rays fanning from top-left corner
                ForEach(0..<5, id: \.self) { i in
                    let angle = Double(i) * 12.0 - 10.0
                    Rectangle()
                        .fill(LinearGradient(
                            colors: [Color(red: 1.0, green: 0.92, blue: 0.5).opacity(0.10), .clear],
                            startPoint: .leading, endPoint: .trailing))
                        .frame(width: 200, height: CGFloat(14 + i * 6))
                        .rotationEffect(.degrees(angle), anchor: .leading)
                        .offset(x: -20, y: CGFloat(5 + i * 8))
                }
            }
        }
        .clipped()
    }
}

// MARK: - LOCK SCREEN LIVE ACTIVITY BANNER
struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<SharedWeatherAttributes>

    private var myAccent:  Color { Color(laHex: context.state.myAccentHex)  }
    private var herAccent: Color { Color(laHex: context.state.herAccentHex) }
    private var bgTop:    Color { laSkyColor(code: context.state.myIconCode,  isTop: true)  }
    private var bgBottom: Color { laSkyColor(code: context.state.herIconCode, isTop: false) }
    private var isNight: Bool { context.state.myIconCode.hasSuffix("n") }

    var body: some View {
        ZStack {
            // Weather-tinted background
            LinearGradient(
                colors: [bgTop, bgBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Atmospheric shapes — condition specific
            LAWeatherGraphics(myCode: context.state.myIconCode, herCode: context.state.herIconCode)

            // Large faded icon watermark — my weather left, her weather right
            HStack {
                Image(systemName: context.state.myIcon)
                    .font(.system(size: 72, weight: .thin))
                    .symbolRenderingMode(.multicolor)
                    .opacity(0.10)
                    .offset(x: -8, y: 0)
                Spacer()
                Image(systemName: context.state.herIcon)
                    .font(.system(size: 72, weight: .thin))
                    .symbolRenderingMode(.multicolor)
                    .opacity(0.10)
                    .offset(x: 8, y: 0)
            }
            .padding(.horizontal, 16)

            // Soft accent orbs
            Circle()
                .fill(myAccent.opacity(isNight ? 0.14 : 0.22))
                .frame(width: 160, height: 160).blur(radius: 50)
                .offset(x: -100, y: -30)
            Circle()
                .fill(herAccent.opacity(isNight ? 0.12 : 0.18))
                .frame(width: 140, height: 140).blur(radius: 45)
                .offset(x: 100, y: 30)

            VStack(spacing: 10) {
                // Main row — two cities
                HStack(alignment: .center) {
                    // My side
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(context.state.myName.uppercased())
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundColor(myAccent)
                                .tracking(0.5)
                            Text("·")
                                .foregroundColor(.white.opacity(0.2))
                            Text(context.attributes.myCity.components(separatedBy: " ").first ?? "")
                                .font(.system(size: 9, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.45))
                                .lineLimit(1)
                        }
                        HStack(spacing: 6) {
                            Image(systemName: context.state.myIcon)
                                .font(.system(size: 24))
                                .symbolRenderingMode(.multicolor)
                            Text("\(context.state.myTemp)°")
                                .font(.system(size: 30, weight: .thin, design: .rounded))
                                .foregroundColor(.white)
                        }
                        HStack(spacing: 8) {
                            HStack(spacing: 2) {
                                Image(systemName: "thermometer.medium")
                                    .font(.system(size: 8))
                                    .foregroundColor(myAccent.opacity(0.7))
                                Text("\(context.state.myFeelsLike)°")
                                    .font(.system(size: 9, weight: .medium, design: .rounded))
                                    .foregroundColor(.white.opacity(0.45))
                            }
                            if context.state.myPop > 0 {
                                HStack(spacing: 2) {
                                    Image(systemName: "drop.fill")
                                        .font(.system(size: 7))
                                        .foregroundColor(myAccent.opacity(0.8))
                                    Text("\(context.state.myPop)%")
                                        .font(.system(size: 9, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.45))
                                }
                            }
                        }
                    }

                    Spacer()

                    // Centre badge
                    VStack(spacing: 6) {
                        Image(systemName: context.state.badgeIcon)
                            .font(.system(size: 13))
                            .foregroundColor(.white.opacity(0.6))
                        tensionBar(
                            myTemp: context.state.myTemp,
                            herTemp: context.state.herTemp,
                            myAccent: myAccent,
                            herAccent: herAccent
                        )
                        Text("\(context.state.distanceKm) km")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.35))
                    }

                    Spacer()

                    // Her side
                    VStack(alignment: .trailing, spacing: 3) {
                        HStack(spacing: 4) {
                            Text(context.attributes.herCity.components(separatedBy: " ").first ?? "")
                                .font(.system(size: 9, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.45))
                                .lineLimit(1)
                            Text("·")
                                .foregroundColor(.white.opacity(0.2))
                            Text(context.state.herName.uppercased())
                                .font(.system(size: 9, weight: .heavy, design: .rounded))
                                .foregroundColor(herAccent)
                                .tracking(0.5)
                        }
                        HStack(spacing: 6) {
                            Text("\(context.state.herTemp)°")
                                .font(.system(size: 30, weight: .thin, design: .rounded))
                                .foregroundColor(.white)
                            Image(systemName: context.state.herIcon)
                                .font(.system(size: 24))
                                .symbolRenderingMode(.multicolor)
                        }
                        HStack(spacing: 8) {
                            if context.state.herPop > 0 {
                                HStack(spacing: 2) {
                                    Text("\(context.state.herPop)%")
                                        .font(.system(size: 9, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.45))
                                    Image(systemName: "drop.fill")
                                        .font(.system(size: 7))
                                        .foregroundColor(herAccent.opacity(0.8))
                                }
                            }
                            HStack(spacing: 2) {
                                Text("\(context.state.herFeelsLike)°")
                                    .font(.system(size: 9, weight: .medium, design: .rounded))
                                    .foregroundColor(.white.opacity(0.45))
                                Image(systemName: "thermometer.medium")
                                    .font(.system(size: 8))
                                    .foregroundColor(herAccent.opacity(0.7))
                            }
                        }
                    }
                }

                // Connection badge strip
                if !context.state.connectionBadge.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: context.state.badgeIcon)
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(myAccent)
                        Text(context.state.connectionBadge)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.65))
                    }
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
        }
    }

    @ViewBuilder
    func tensionBar(myTemp: Int, herTemp: Int, myAccent: Color, herAccent: Color) -> some View {
        let diff       = Double(herTemp - myTemp)
        let absDiff    = abs(diff)
        let normalised = min(1.0, absDiff / 15.0)
        let barWidth   = max(8, 44 * normalised)

        HStack(spacing: 0) {
            if absDiff <= 1 {
                Circle().fill(Color.white.opacity(0.4)).frame(width: 6, height: 6)
            } else if diff > 0 {
                Circle().fill(myAccent.opacity(0.5)).frame(width: 6, height: 6)
                Spacer()
                Capsule().fill(herAccent).frame(width: barWidth, height: 4)
            } else {
                Capsule().fill(myAccent).frame(width: barWidth, height: 4)
                Spacer()
                Circle().fill(herAccent.opacity(0.5)).frame(width: 6, height: 6)
            }
        }
        .frame(width: 60)
    }
}
