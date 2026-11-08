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

// MARK: - US AQI (0–500) — same scale IQAir / AirNow use
let aqiColors: [Color] = [
    Color(red: 0.30, green: 0.78, blue: 0.47),  // Good
    Color(red: 0.98, green: 0.80, blue: 0.25),  // Moderate
    Color(red: 1.00, green: 0.60, blue: 0.20),  // Unhealthy for Sensitive Groups
    Color(red: 0.95, green: 0.30, blue: 0.28),  // Unhealthy
    Color(red: 0.65, green: 0.35, blue: 0.85),  // Very Unhealthy
    Color(red: 0.65, green: 0.15, blue: 0.25),  // Hazardous
]
func aqiCategory(_ v: Int) -> Int {
    switch v { case ..<51: return 0; case ..<101: return 1; case ..<151: return 2
    case ..<201: return 3; case ..<301: return 4; default: return 5 }
}
func getAQIColor(_ v: Int) -> Color { aqiColors[aqiCategory(v)] }
func getAQIText(_ v: Int) -> String {
    ["Good","Moderate","Unhealthy for Sensitive Groups","Unhealthy","Very Unhealthy","Hazardous"][aqiCategory(v)]
}
func getAQIShort(_ v: Int) -> String {
    ["Good","Moderate","USG","Unhealthy","V.Unhealthy","Hazard"][aqiCategory(v)]
}
// Gauge fill fraction — 300 is the top of the "meaningful" range; hazardous saturates.
func aqiFrac(_ v: Int) -> Double { min(1.0, max(0.0, Double(v) / 300.0)) }
func getShortDay(from unix:TimeInterval,offset:Int)->String { Fmt.shortDay(unix: unix, tz: offset) }
func moonPhaseIconName(_ phase: Double) -> String {
    switch phase {
    case 0..<0.03, 0.97...: return "moonphase.new.moon"
    case 0.03..<0.22:        return "moonphase.waxing.crescent"
    case 0.22..<0.28:        return "moonphase.first.quarter"
    case 0.28..<0.47:        return "moonphase.waxing.gibbous"
    case 0.47..<0.53:        return "moonphase.full.moon"
    case 0.53..<0.72:        return "moonphase.waning.gibbous"
    case 0.72..<0.78:        return "moonphase.last.quarter"
    default:                 return "moonphase.waning.crescent"
    }
}
// Reports the scroll container's top edge so the Living Sky can parallax on scroll.
struct SkyScrollKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
func sendText(message:String) { if let url=URL(string:"sms:&body=\(message.addingPercentEncoding(withAllowedCharacters:.urlQueryAllowed) ?? "")") { UIApplication.shared.open(url) } }
func shiftedDate(unix:TimeInterval,offset:Int)->Date { Date(timeIntervalSince1970:unix+Double(offset)-Double(TimeZone.current.secondsFromGMT())) }
func getChartTime(_ d:Date)->String { Fmt.chartTime(d) }
// Display P3 throughout: iPhone panels show more saturation than sRGB can express,
// so the same sky reads noticeably more vivid on device.
private func p3(_ r: Double, _ g: Double, _ b: Double) -> Color {
    Color(.displayP3, red: r, green: g, blue: b)
}

func getSkyColor(for icon:String,isTop:Bool)->Color {
    let n=icon.hasSuffix("n")

    // ── NIGHT: true night — near-black zenith, soft neutral haze at the horizon.
    // Depth comes from the gradient + stars/moon, not from a coloured tint.
    if n {
        if icon.contains("01") { return isTop ? p3(0.012,0.016,0.030) : p3(0.090,0.105,0.135) }
        if icon.contains("02") { return isTop ? p3(0.020,0.024,0.036) : p3(0.110,0.120,0.145) }
        // snow reflects light — the brightest night sky
        if icon.contains("13") { return isTop ? p3(0.060,0.065,0.075) : p3(0.200,0.210,0.230) }
        // clouds / rain / storm / fog at night: overcast charcoal
        return isTop ? p3(0.030,0.032,0.038) : p3(0.100,0.105,0.115)
    }

    // ── DAY: rich, sky-accurate colours ───────────────────────────────────────
    // 01d — clear sky: vivid cerulean → luminous azure
    if icon.contains("01") {
        return isTop ? p3(0.06,0.50,1.00) : p3(0.40,0.79,1.00)
    }
    // 02d — few clouds: bright sky blue with soft depth
    if icon.contains("02") {
        return isTop ? p3(0.14,0.50,0.96) : p3(0.48,0.78,1.00)
    }
    // 03d/04d — scattered/broken clouds: cool steel blue
    if icon.contains("03")||icon.contains("04") {
        return isTop ? Color(red:0.38,green:0.50,blue:0.68) : Color(red:0.60,green:0.70,blue:0.84)
    }
    // 09d/10d — rain: deep moody slate-blue
    if icon.contains("09")||icon.contains("10") {
        return isTop ? Color(red:0.22,green:0.30,blue:0.48) : Color(red:0.38,green:0.46,blue:0.62)
    }
    // 11d — thunderstorm: dark dramatic purple-grey
    if icon.contains("11") {
        return isTop ? Color(red:0.18,green:0.18,blue:0.32) : Color(red:0.32,green:0.28,blue:0.48)
    }
    // 13d — snow: pale icy lavender-white
    if icon.contains("13") {
        return isTop ? Color(red:0.68,green:0.80,blue:0.96) : Color(red:0.84,green:0.90,blue:1.00)
    }
    // 50d — mist/fog: moody blue-grey (more visible against dark bg)
    if icon.contains("50") {
        return isTop ? Color(red:0.42,green:0.52,blue:0.68) : Color(red:0.58,green:0.68,blue:0.80)
    }
    // fallback
    return isTop ? p3(0.16,0.48,0.94) : p3(0.46,0.74,1.00)
}
struct Line: Shape {
    func path(in rect:CGRect)->Path { var p=Path();p.move(to:.init(x:0,y:rect.midY));p.addLine(to:.init(x:rect.width,y:rect.midY));return p }
}
