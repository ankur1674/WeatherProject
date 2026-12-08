import Foundation
import UIKit
@preconcurrency import UserNotifications

// MARK: - SKY NOTIFICATIONS
// All local notifications, re-evaluated after every weather fetch (foreground,
// background refresh, and partner silent pushes):
//   • Morning report       — both cities' forecast at the chosen hour
//   • Partner's sky        — rain / snow / a storm just started where they are
//   • Same weather         — you're both under the same notable weather
//   • Partner alerts       — official weather alerts in their city (premium only)
//   • Same sky moments     — shared moon / golden hour / sunset↔sunrise, scheduled ahead
//   • Sky events           — meteor showers, lunar eclipses, auroras you can both see,
//                            a heads-up in the early evening before
//   • Visit countdown      — first forecast look, the evening before, the morning of
// "Instant" ones are skipped while the app is open (you can already see it) and
// during quiet hours (10 PM–7 AM). Weather alerts ignore quiet hours.
@MainActor
enum SkyNotifier {
    private static let ud = UserDefaults.standard
    private static let center = UNUserNotificationCenter.current()

    static func refresh(_ service: WeatherService) {
        Task { @MainActor in await run(service) }
    }

    private static func run(_ s: WeatherService) async {
        let auth = await center.notificationSettings().authorizationStatus
        guard auth == .authorized || auth == .provisional || auth == .ephemeral else { return }

        let now        = Date()
        let foreground = UIApplication.shared.applicationState == .active
        let canInstant = !foreground && !isQuiet(now)
        let herReady   = !(s.herLat == 0 && s.herLon == 0) && !s.herCity.isEmpty && s.herWeather != nil

        scheduleMorningReports(s, herReady: herReady, now: now)

        if herReady, let my = s.myWeather, let her = s.herWeather {
            let sentSkyChange = partnerSkyChanged(her: her, city: s.herCity, now: now, send: canInstant)
            if !sentSkyChange { sameWeather(my: my, her: her, myCity: s.myCity, herCity: s.herCity, now: now, send: canInstant) }
            partnerAlerts(her: her, city: s.herCity, now: now, send: !foreground)
        }
        let herTZ = s.herWeather.flatMap { TimeZone(identifier: $0.timezone) } ?? .current
        await scheduleSkyMoments(herReady ? s.skyMoments : [], herCity: s.herCity, herTZ: herTZ, now: now)
        await scheduleSkyEvents(herReady ? s.skyEvents : [], herCity: s.herCity, herTZ: herTZ, now: now)
        visit(s, now: now, canInstant: canInstant)
    }

    // MARK: Preferences
    private static func enabled(_ key: String) -> Bool { ud.object(forKey: key) as? Bool ?? true }
    private static var partner: String {
        let n = (ud.string(forKey: "partnerName") ?? "").trimmingCharacters(in: .whitespaces)
        return n.isEmpty || n == "Them" ? "them" : n
    }
    private static var partnerPossessive: String { partner == "them" ? "their" : "\(partner)'s" }
    private static func temp(_ c: Double) -> String {
        let imperial = ud.bool(forKey: "useFahrenheit")
        return "\(Int((imperial ? c * 9 / 5 + 32 : c).rounded()))°"
    }
    private static func isQuiet(_ d: Date) -> Bool {
        let h = Calendar.current.component(.hour, from: d)
        return h >= 22 || h < 7
    }
    private static func time(_ d: Date, in tz: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.dateFormat = ud.bool(forKey: "use24HourClock") ? "HH:mm" : "h:mm a"
        f.timeZone = tz
        return f.string(from: d)
    }

    // MARK: Delivery
    private static func post(_ id: String, title: String, body: String, at date: Date? = nil) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body  = body
        content.sound = .default
        let trigger: UNNotificationTrigger
        if let date {
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        } else {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        }
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// Condition bucket from an OpenWeather-style icon code ("10d" → rain).
    static func category(_ icon: String) -> String {
        switch icon.prefix(2) {
        case "11":       return "storm"
        case "09", "10": return "rain"
        case "13":       return "snow"
        case "50":       return "fog"
        case "01":       return "clear"
        default:         return "clouds"
        }
    }

    private static func cooledDown(_ key: String, hours: Double, now: Date) -> Bool {
        now.timeIntervalSince1970 - ud.double(forKey: key) >= hours * 3600
    }

    private static func summary(_ d: DailyWeather?) -> String? {
        guard let d else { return nil }
        let desc = d.weather.first?.description.capitalized ?? ""
        return "\(desc), \(temp(d.temp.max))/\(temp(d.temp.min))"
    }

    // MARK: Morning report
    private static func scheduleMorningReports(_ s: WeatherService, herReady: Bool, now: Date) {
        let ids = ["morning.0", "morning.1"]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard enabled("morningReportEnabled"), let my = s.myWeather else { return }
        let hour = ud.object(forKey: "morningReportHour") as? Int ?? 8
        let cal = Calendar.current
        guard var fire = cal.date(bySettingHour: hour, minute: 0, second: 0, of: now) else { return }
        if fire <= now { fire = cal.date(byAdding: .day, value: 1, to: fire) ?? fire }

        // Two mornings ahead, so one is still queued if no fetch runs overnight
        for (i, id) in ids.enumerated() {
            guard let date = cal.date(byAdding: .day, value: i, to: fire) else { continue }
            let day = Visit.dayString(from: date)
            guard let mine = summary(Visit.forecast(for: day, in: my)) else { continue }
            var body = "\(s.myCity): \(mine)"
            if herReady, let hers = summary(Visit.forecast(for: day, in: s.herWeather)) {
                body += "\n\(s.herCity): \(hers)"
            }
            post(id, title: "Good morning ☀️", body: body, at: date)
        }
    }

    // MARK: Partner's sky changed
    @discardableResult
    private static func partnerSkyChanged(her: OneCallResponse, city: String, now: Date, send: Bool) -> Bool {
        let cat = category(her.current.weather.first?.icon ?? "")
        defer {
            ud.set(cat,  forKey: "notif.herLastCategory")
            ud.set(city, forKey: "notif.herLastCity")
        }
        // A new partner city isn't a weather change
        guard ud.string(forKey: "notif.herLastCity") == city,
              let prev = ud.string(forKey: "notif.herLastCategory"), prev != cat,
              ["rain", "snow", "storm"].contains(cat),
              !(cat == "rain" && prev == "storm"),          // storm easing to rain isn't news
              enabled("partnerSkyEnabled"), send,
              cooledDown("notif.herSky.\(cat)", hours: 6, now: now) else { return false }

        let temp = temp(her.current.temp)
        let (title, body): (String, String) = {
            switch cat {
            case "snow":  return ("❄️ Snow in \(city)", "It just started snowing where \(partner) is. \(temp) there right now.")
            case "storm": return ("⚡️ Storm in \(city)", "A thunderstorm just rolled in over \(partner). Maybe check in?")
            default:      return ("🌧 Rain in \(city)", "It's started raining in \(partnerPossessive) sky. \(temp) there right now.")
            }
        }()
        post("herSky.\(Int(now.timeIntervalSince1970))", title: title, body: body)
        ud.set(now.timeIntervalSince1970, forKey: "notif.herSky.\(cat)")
        return true
    }

    // MARK: Same weather in both cities
    private static func sameWeather(my: OneCallResponse, her: OneCallResponse, myCity: String, herCity: String,
                                    now: Date, send: Bool) {
        let myCat  = category(my.current.weather.first?.icon ?? "")
        let herCat = category(her.current.weather.first?.icon ?? "")
        let cooldown: Double = myCat == "clear" ? 24 : 8
        guard send, enabled("sameWeatherEnabled"), myCat == herCat, myCat != "clouds",
              cooledDown("notif.same.\(myCat)", hours: cooldown, now: now) else { return }

        let (title, body): (String, String) = {
            switch myCat {
            case "storm": return ("⚡️ Same storm", "Thunderstorms in both \(myCity) and \(herCity). Stay safe, both of you.")
            case "rain":  return ("🌧 Raining on you both", "It's raining in \(myCity) and \(herCity) right now.")
            case "snow":  return ("❄️ A shared snow day", "Snow is falling in both \(myCity) and \(herCity).")
            case "fog":   return ("🌫 Foggy for both", "\(myCity) and \(herCity) are both under fog.")
            default:      return ("☀️ Same clear sky", "Clear skies over \(myCity) and \(herCity) right now.")
            }
        }()
        post("same.\(Int(now.timeIntervalSince1970))", title: title, body: body)
        ud.set(now.timeIntervalSince1970, forKey: "notif.same.\(myCat)")
    }

    // MARK: Official alerts in the partner's city
    /// Premium-only: instant push the moment an alert posts for their city, not just
    /// folded into the next morning report.
    private static func partnerAlerts(her: OneCallResponse, city: String, now: Date, send: Bool) {
        guard enabled("partnerAlertsEnabled"), PremiumManager.shared.isPremium else { return }
        let active = (her.alerts ?? []).filter { $0.end > now.timeIntervalSince1970 }
        var seen = ud.stringArray(forKey: "notif.alertKeys") ?? []
        for a in active {
            let key = "\(city)|\(a.event)|\(Int(a.start))"
            guard !seen.contains(key) else { continue }
            seen.append(key)
            // Still mark it seen in the foreground — the alert pill already shows it
            if send {
                post("alert.\(abs(key.hashValue))", title: "⚠️ \(a.event) in \(city)",
                     body: "There's a weather alert where \(partner) is. Tap to see details.")
            }
        }
        ud.set(Array(seen.suffix(50)), forKey: "notif.alertKeys")
    }

    // MARK: Same sky moments (scheduled for when they begin)
    private static func scheduleSkyMoments(_ moments: [SkyMoment], herCity: String, herTZ: TimeZone, now: Date) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("moment.") }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard enabled("skyMomentsEnabled") else { return }

        var scheduled = 0
        var kindsUsed: Set<SkyMoment.Kind> = []
        for m in moments where scheduled < 2 {
            guard m.start > now.addingTimeInterval(60), m.clearForBoth, !isQuiet(m.start),
                  !kindsUsed.contains(m.kind),
                  m.kind != .moon || m.moonLit >= 0.5 else { continue }
            // At most one per kind every 3 days. The stored date is when the last one
            // was due; if it's still ahead, it's the pending one we just cleared.
            let lastKey = "notif.moment.\(m.kind.rawValue)"
            let last = ud.double(forKey: lastKey)
            if last < now.timeIntervalSince1970 && now.timeIntervalSince1970 - last < 3 * 86_400 { continue }

            let minutes = Int(m.end.timeIntervalSince(m.start) / 60)
            let (title, body): (String, String) = {
                switch m.kind {
                case .moon:
                    return ("🌙 You're both under the moon",
                            "Clear skies in both cities and the moon is \(Int((m.moonLit * 100).rounded()))% lit. Look up — \(partner) can see it too for the next \(minutes) min.")
                case .golden:
                    return (m.mySunSetting ? "🌅 Sunset together" : "🌄 Sunrise together",
                            "Golden hour in your city and \(herCity) at the same time. Clear in both.")
                case .opposite:
                    return m.mySunSetting
                        ? ("🌅 Your sunset, \(partnerPossessive) sunrise", "As the sun sets for you, it's rising over \(herCity) (\(time(m.start, in: herTZ)) there).")
                        : ("🌄 Your sunrise, \(partnerPossessive) sunset", "As the sun comes up for you, it's setting over \(herCity) (\(time(m.start, in: herTZ)) there).")
                }
            }()
            post("moment.\(m.id)", title: title, body: body, at: m.start)
            ud.set(m.start.timeIntervalSince1970, forKey: lastKey)
            kindsUsed.insert(m.kind)
            scheduled += 1
        }
    }

    // MARK: Sky events (a heads-up at 7 PM before the best viewing time)
    private static func scheduleSkyEvents(_ events: [SkyEvent], herCity: String, herTZ: TimeZone, now: Date) async {
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("skyevent.") }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard enabled("skyEventsEnabled") else { return }

        let cal = Calendar.current
        var sent = Set(ud.stringArray(forKey: "notif.skyEventKeys") ?? [])
        var scheduled = 0
        for e in events where scheduled < 3 && !sent.contains(e.key) {
            // 7 PM on the evening before the best time (same evening when that's after 7 PM),
            // and never less than an hour ahead of it.
            let eveningOf = e.myTime.addingTimeInterval(-12 * 3600)
            guard var fire = cal.date(bySettingHour: 19, minute: 0, second: 0, of: eveningOf) else { continue }
            fire = min(fire, e.myTime.addingTimeInterval(-3600))
            // Aurora forecasts arrive at short notice: if the evening heads-up time has passed, send now
            let immediate = e.kind == .aurora && fire <= now && e.myTime > now
            if immediate { fire = now }
            guard immediate || fire > now, fire.timeIntervalSince(now) < 14 * 86_400, !isQuiet(fire) else { continue }
            // Clouds forecast in both cities: only stay quiet if the forecast is sure
            if e.myClear == false && e.herClear == false { continue }

            let herTime = time(e.herTime, in: herTZ)
            let myTime  = time(e.myTime)
            let (title, body): (String, String) = {
                switch e.kind {
                case .meteor:
                    return ("☄️ \(e.title) tonight",
                            "Best around \(myTime) for you and \(herTime) in \(herCity). Find a dark spot and look up together.")
                case .eclipse:
                    return ("🌕 \(e.title) tonight",
                            "Watch around \(myTime). It's visible in \(herCity) too, at \(herTime) there.")
                case .aurora:
                    return ("🌌 Aurora chance for you both",
                            "The aurora could reach your city and \(herCity) tonight. Look around \(myTime) (\(herTime) there).")
                }
            }()
            if immediate {
                post("skyevent.\(e.key)", title: title, body: body)
                sent.insert(e.key)
            } else {
                post("skyevent.\(e.key)", title: title, body: body, at: fire)
            }
            scheduled += 1
        }
        // Remember events whose heads-up has already gone out, so each fires once
        let fired = events.filter { e in
            let eve = cal.date(bySettingHour: 19, minute: 0, second: 0, of: e.myTime.addingTimeInterval(-12 * 3600)) ?? e.myTime
            return min(eve, e.myTime.addingTimeInterval(-3600)) <= now
        }.map(\.key)
        ud.set(Array(sent.union(fired).suffix(40)), forKey: "notif.skyEventKeys")
    }

    // MARK: Visit countdown
    private static func visit(_ s: WeatherService, now: Date, canInstant: Bool) {
        center.removePendingNotificationRequests(withIdentifiers: ["visit.eve", "visit.morning"])
        let day = ud.string(forKey: Visit.dayKey) ?? ""
        guard enabled("visitNotifEnabled"), let visitDate = Visit.date(from: day),
              let days = Visit.daysUntil(day, from: now), days >= 0 else { return }

        let toPartner = ud.object(forKey: Visit.toPartnerKey) as? Bool ?? true
        let city      = toPartner ? s.herCity : s.myCity
        let forecast  = summary(Visit.forecast(for: day, in: toPartner ? s.herWeather : s.myWeather))
        let who       = toPartner ? "You're seeing \(partner)" : (partner == "them" ? "They're coming" : "\(partner) is coming")
        let weatherLine = forecast.map { " \(city): \($0)." } ?? ""
        let cal = Calendar.current

        // First look — once, the first time the visit day lands in the forecast
        if days >= 2, let forecast, canInstant, ud.string(forKey: "notif.visitFirstLook") != day {
            post("visit.first", title: "✈️ First look at \(city) for your visit",
                 body: "\(days) days to go. Forecast so far: \(forecast).")
            ud.set(day, forKey: "notif.visitFirstLook")
        }
        if let eve = cal.date(bySettingHour: 19, minute: 0, second: 0,
                              of: cal.date(byAdding: .day, value: -1, to: visitDate) ?? visitDate), eve > now {
            post("visit.eve", title: "Tomorrow 💕", body: "\(who) tomorrow.\(weatherLine)", at: eve)
        }
        if let morning = cal.date(bySettingHour: 8, minute: 0, second: 0, of: visitDate), morning > now {
            post("visit.morning", title: "Today's the day 💕", body: "\(who) today.\(weatherLine)", at: morning)
        }
    }
}
