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

// MARK: - UTILS
// haversineKm(lat1:lon1:lat2:lon2:) -> Int  is defined in WeatherService.swift
// MARK: - ANIMATED WEATHER ICONS
struct AnimatedWeatherIcon: View {
    let code: String
    let size: CGFloat
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1/30, paused: scenePhase != .active)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            canvas(t: t)
        }
        .frame(width: size, height: size)
    }

    @ViewBuilder
    private func canvas(t: Double) -> some View {
        switch code {
        case "01d": SunCanvas(t: t, size: size)
        case "01n": MoonCanvas(t: t, size: size)
        case "02d": PartlyCloudyDayCanvas(t: t, size: size)
        case "02n": PartlyCloudyNightCanvas(t: t, size: size)
        case "03d","03n","04d","04n": CloudCanvas(t: t, size: size)
        case "09d","09n": RainCanvas(t: t, size: size, light: true)
        case "10d": RainCanvas(t: t, size: size, light: false)
        case "10n": RainCanvas(t: t, size: size, light: false)
        case "11d","11n": ThunderCanvas(t: t, size: size)
        case "13d","13n": SnowCanvas(t: t, size: size)
        case "50d","50n": FogCanvas(t: t, size: size)
        default: SunCanvas(t: t, size: size)
        }
    }
}

// ── SUN ──────────────────────────────────────────────────────────────────────
struct SunCanvas: View {
    let t: Double; let size: CGFloat
    var body: some View {
        let rot = t * 30  // degrees per second
        let glow = 0.15 + 0.10 * sin(t * 1.5)
        ZStack {
            Circle()
                .fill(Color(red:1,green:0.88,blue:0.3).opacity(glow * 2))
                .frame(width: size * 0.85, height: size * 0.85)
            ForEach(0..<8, id:\.self) { i in
                Capsule()
                    .fill(Color(red:1,green:0.88,blue:0.3))
                    .frame(width: size * 0.07, height: size * 0.20)
                    .offset(y: -(size * 0.38))
                    .rotationEffect(.degrees(Double(i) * 45 + rot))
                    .opacity(0.7 + 0.3 * sin(t * 1.5 + Double(i) * 0.4))
            }
            Circle()
                .fill(Color(red:1,green:0.92,blue:0.4))
                .frame(width: size * 0.45, height: size * 0.45)
        }
    }
}

// ── MOON ─────────────────────────────────────────────────────────────────────
struct MoonCanvas: View {
    let t: Double; let size: CGFloat
    private let starPos: [(CGFloat,CGFloat,Double)] = [(0.78,0.15,0.0),(0.85,0.45,0.7),(0.65,0.08,1.3)]
    var body: some View {
        let floatY = sin(t * 0.8) * size * 0.03
        ZStack {
            ForEach(starPos.indices, id:\.self) { i in
                let s = starPos[i]
                let opacity = 0.4 + 0.6 * abs(sin(t * 0.9 + s.2))
                Circle()
                    .fill(Color.white.opacity(opacity))
                    .frame(width: size * 0.07, height: size * 0.07)
                    .position(x: size * s.0, y: size * s.1)
            }
            ZStack {
                Circle()
                    .fill(Color(red:0.96,green:0.96,blue:0.78))
                    .frame(width: size * 0.54, height: size * 0.54)
                Circle()
                    .fill(Color(red:0.07,green:0.09,blue:0.20))
                    .frame(width: size * 0.42, height: size * 0.42)
                    .offset(x: size * 0.12, y: -(size * 0.08))
            }
            .offset(y: floatY)
        }
    }
}

// ── PARTLY CLOUDY DAY ────────────────────────────────────────────────────────
struct PartlyCloudyDayCanvas: View {
    let t: Double; let size: CGFloat
    var body: some View {
        let rot = t * 25
        let drift = sin(t * 0.6) * size * 0.025
        ZStack {
            ZStack {
                ForEach(0..<6, id:\.self) { i in
                    Capsule()
                        .fill(Color(red:1,green:0.88,blue:0.3))
                        .frame(width: size * 0.055, height: size * 0.16)
                        .offset(y: -(size * 0.29))
                        .rotationEffect(.degrees(Double(i) * 60 + rot))
                }
                Circle()
                    .fill(Color(red:1,green:0.92,blue:0.4))
                    .frame(width: size * 0.32, height: size * 0.32)
            }
            .offset(x: size * 0.22, y: -(size * 0.18))
            Group {
                CloudDrawing(size: size * 0.80)
                    .foregroundColor(Color.white.opacity(0.93))
            }
            .offset(x: drift, y: size * 0.10)
        }
    }
}

// ── PARTLY CLOUDY NIGHT ──────────────────────────────────────────────────────
struct PartlyCloudyNightCanvas: View {
    let t: Double; let size: CGFloat
    var body: some View {
        let drift = sin(t * 0.6) * size * 0.025
        ZStack {
            // Moon crescent — clipped so shadow stays inside disc
            ZStack {
                Circle()
                    .fill(Color(red:0.92,green:0.92,blue:0.75))
                    .frame(width: size * 0.38, height: size * 0.38)
                // Shadow circle clipped to moon bounds
                Circle()
                    .fill(Color(red:0.13,green:0.15,blue:0.28))
                    .frame(width: size * 0.30, height: size * 0.30)
                    .offset(x: size * 0.10, y: -(size * 0.07))
            }
            .compositingGroup()
            .offset(x: size * 0.24, y: -(size * 0.20))
            Group {
                CloudDrawing(size: size * 0.80)
                    .foregroundColor(Color(red:0.72,green:0.75,blue:0.90).opacity(0.92))
            }
            .offset(x: drift, y: size * 0.10)
        }
    }
}

// ── CLOUD ─────────────────────────────────────────────────────────────────────
struct CloudCanvas: View {
    let t: Double; let size: CGFloat
    var body: some View {
        let drift = sin(t * 0.5) * size * 0.03
        ZStack {
            Group {
                CloudDrawing(size: size * 0.68)
                    .foregroundColor(Color(red:0.62,green:0.65,blue:0.78).opacity(0.7))
            }
            .offset(x: size * 0.10, y: -(size * 0.06))
            Group {
                CloudDrawing(size: size * 0.82)
                    .foregroundColor(Color(red:0.80,green:0.83,blue:0.93))
            }
            .offset(x: drift, y: size * 0.06)
        }
    }
}

// ── RAIN ──────────────────────────────────────────────────────────────────────
struct RainCanvas: View {
    let t: Double; let size: CGFloat; let light: Bool
    private let dropX: [CGFloat] = [0.25, 0.42, 0.58, 0.74]
    private let delays: [Double] = [0.0, 0.22, 0.11, 0.33]
    var body: some View {
        let cloudColor = light
            ? Color(red:0.68,green:0.72,blue:0.88)
            : Color(red:0.48,green:0.52,blue:0.72)
        ZStack {
            Group {
                CloudDrawing(size: size * 0.78)
                    .foregroundColor(cloudColor)
            }
            .offset(y: -(size * 0.08))
            ForEach(0..<(light ? 3 : 4), id:\.self) { i in
                let phase = fmod(t * 1.4 + delays[i], 1.0)
                let yPos  = size * (0.52 + phase * 0.46)
                let opacity = phase < 0.85 ? 1.0 : (1.0 - phase) / 0.15
                Capsule()
                    .fill(Color(red:0.45,green:0.68,blue:1.0).opacity(opacity))
                    .frame(width: size * 0.05, height: size * 0.17)
                    .position(x: size * dropX[i], y: yPos)
            }
        }
    }
}

// ── THUNDER ───────────────────────────────────────────────────────────────────
struct ThunderCanvas: View {
    let t: Double; let size: CGFloat
    private let dropX: [CGFloat] = [0.28, 0.72]
    private let delays: [Double] = [0.0, 0.18]
    var body: some View {
        let flash = 0.45 + 0.55 * abs(sin(t * 1.8))
        ZStack {
            Group {
                CloudDrawing(size: size * 0.78)
                    .foregroundColor(Color(red:0.28,green:0.30,blue:0.46))
            }
            .offset(y: -(size * 0.08))
            // Lightning bolt
            Path { p in
                let cx = size * 0.50; let ty = size * 0.46
                p.move(to:    CGPoint(x: cx + size*0.05, y: ty))
                p.addLine(to: CGPoint(x: cx - size*0.07, y: ty + size*0.19))
                p.addLine(to: CGPoint(x: cx + size*0.02, y: ty + size*0.19))
                p.addLine(to: CGPoint(x: cx - size*0.09, y: ty + size*0.38))
                p.addLine(to: CGPoint(x: cx + size*0.11, y: ty + size*0.15))
                p.addLine(to: CGPoint(x: cx + size*0.02, y: ty + size*0.15))
                p.closeSubpath()
            }
            .fill(Color(red:1,green:0.95,blue:0.2).opacity(flash))
            ForEach(0..<2, id:\.self) { i in
                let phase   = fmod(t * 1.2 + delays[i], 1.0)
                let yPos    = size * (0.52 + phase * 0.44)
                let opacity = phase < 0.82 ? 0.85 : (1.0 - phase) / 0.18
                Capsule()
                    .fill(Color(red:0.5,green:0.70,blue:1.0).opacity(opacity))
                    .frame(width: size * 0.05, height: size * 0.16)
                    .position(x: size * dropX[i], y: yPos)
            }
        }
    }
}

// ── SNOW ──────────────────────────────────────────────────────────────────────
struct SnowCanvas: View {
    let t: Double; let size: CGFloat
    private let flakeX: [CGFloat] = [0.25, 0.45, 0.65, 0.80]
    private let delays: [Double]  = [0.0, 0.28, 0.55, 0.13]
    var body: some View {
        ZStack {
            Group {
                CloudDrawing(size: size * 0.78)
                    .foregroundColor(Color(red:0.75,green:0.79,blue:0.95))
            }
            .offset(y: -(size * 0.08))
            ForEach(0..<4, id:\.self) { i in
                let phase   = fmod(t * 0.75 + delays[i], 1.0)
                let yPos    = size * (0.50 + phase * 0.44)
                let xWobble = sin(t * 1.1 + delays[i] * 6) * size * 0.03
                let opacity = phase < 0.82 ? 1.0 : (1.0 - phase) / 0.18
                ZStack {
                    Circle().fill(Color.white.opacity(0.9))
                        .frame(width: size * 0.045, height: size * 0.045)
                    ForEach(0..<6, id:\.self) { j in
                        Circle().fill(Color.white.opacity(0.7))
                            .frame(width: size * 0.028, height: size * 0.028)
                            .offset(x: cos(Double(j) * .pi / 3) * size * 0.055,
                                    y: sin(Double(j) * .pi / 3) * size * 0.055)
                    }
                }
                .position(x: size * flakeX[i] + xWobble, y: yPos)
                .opacity(opacity)
            }
        }
    }
}

// ── FOG ───────────────────────────────────────────────────────────────────────
struct FogCanvas: View {
    let t: Double; let size: CGFloat
    // Three haze lines drifting slowly left/right
    private let lineY:   [CGFloat] = [0.55, 0.68, 0.80]
    private let phases:  [Double]  = [0.0, 0.9, 1.7]
    private let widths:  [CGFloat] = [0.70, 0.55, 0.65]
    var body: some View {
        let fog = Color(red: 0.78, green: 0.82, blue: 0.95)
        ZStack {
            // Cloud base
            CloudDrawing(size: size * 0.72)
                .fill(fog.opacity(0.55))
                .frame(width: size * 0.72, height: size * 0.72 * 0.54)
                .position(x: size * 0.50, y: size * 0.36)
            // Drifting fog lines below cloud
            ForEach(0..<3, id: \.self) { i in
                let drift = sin(t * 0.55 + phases[i]) * size * 0.07
                let w     = size * (widths[i] + 0.08 * sin(t * 0.4 + phases[i]))
                Capsule()
                    .fill(fog.opacity(0.65))
                    .frame(width: w, height: size * 0.075)
                    .position(x: size * 0.50 + drift, y: size * lineY[i])
            }
        }
    }
}

// ── SHARED CLOUD SHAPE ────────────────────────────────────────────────────────
struct CloudDrawing: Shape {
    let size: CGFloat
    func path(in rect: CGRect) -> Path {
        let w = size, h = size * 0.54
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 0, y: h*0.38, width: w, height: h*0.62),
                         cornerSize: CGSize(width: h*0.31, height: h*0.31))
        p.addEllipse(in: CGRect(x: w*0.06, y: h*0.08, width: h*0.54, height: h*0.54))
        p.addEllipse(in: CGRect(x: w*0.26, y: 0,      width: h*0.66, height: h*0.66))
        p.addEllipse(in: CGRect(x: w*0.52, y: h*0.14, width: h*0.48, height: h*0.48))
        return p
    }
}
