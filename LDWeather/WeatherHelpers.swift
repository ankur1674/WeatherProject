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
func getSkyColor(for icon:String,isTop:Bool)->Color {
    let n=icon.hasSuffix("n")

    // ── NIGHT: deep navy / indigo ──────────────────────────────────────────────
    if n {
        if icon.contains("01") { return isTop ? Color(red:0.04,green:0.06,blue:0.18) : Color(red:0.08,green:0.10,blue:0.26) }
        if icon.contains("02") { return isTop ? Color(red:0.07,green:0.08,blue:0.20) : Color(red:0.10,green:0.12,blue:0.28) }
        if icon.contains("13") { return isTop ? Color(red:0.12,green:0.14,blue:0.26) : Color(red:0.18,green:0.20,blue:0.35) }
        return isTop ? Color(red:0.05,green:0.06,blue:0.16) : Color(red:0.08,green:0.09,blue:0.20)
    }

    // ── DAY: rich, sky-accurate colours ───────────────────────────────────────
    // 01d — clear sky: vivid cerulean → warm azure
    if icon.contains("01") {
        return isTop ? Color(red:0.20,green:0.62,blue:0.95) : Color(red:0.55,green:0.82,blue:1.00)
    }
    // 02d — few clouds: bright sky blue with soft depth
    if icon.contains("02") {
        return isTop ? Color(red:0.28,green:0.58,blue:0.88) : Color(red:0.60,green:0.80,blue:0.98)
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
    return isTop ? Color(red:0.28,green:0.52,blue:0.80) : Color(red:0.52,green:0.72,blue:0.94)
}
struct Line: Shape {
    func path(in rect:CGRect)->Path { var p=Path();p.move(to:.init(x:0,y:rect.midY));p.addLine(to:.init(x:rect.width,y:rect.midY));return p }
}
