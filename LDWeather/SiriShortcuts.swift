import AppIntents
import Foundation

// MARK: - ASK SIRI / SHORTCUTS
// "What's the weather for my person in OurSky?", "How far is my person in OurSky?",
// "What time is it for my person in OurSky?"
//
// App Shortcuts are available as soon as the app is installed: Siri, Spotlight, the
// Shortcuts app and the Action button. Siri requires every phrase to include the app
// name, so these never replace Apple Weather's own answers.
//
// Answers come from what the app last saved to the app group after a fetch (the same
// data the widgets use), so they are instant and work without opening the app.

private enum SiriData {
    static let group = UserDefaults(suiteName: "group.com.ankur.LDWeather")
    static let std = UserDefaults.standard

    static var partner: String {
        let n = (group?.string(forKey: "herName") ?? std.string(forKey: "partnerName") ?? "")
            .trimmingCharacters(in: .whitespaces)
        return n.isEmpty || n == "Them" ? "your person" : n
    }
    static var herCity: String { firstPart(group?.string(forKey: "herCity") ?? "") }
    static var myCity: String { firstPart(group?.string(forKey: "myCity") ?? "") }
    static var hasPartner: Bool {
        guard let g = group else { return false }
        return !(g.double(forKey: "herLat") == 0 && g.double(forKey: "herLon") == 0) && !herCity.isEmpty
    }
    static var imperial: Bool { std.bool(forKey: "useFahrenheit") }
    static var herTimeZone: TimeZone? { (group?.string(forKey: "herTimezone")).flatMap(TimeZone.init(identifier:)) }

    static func temp(_ c: Int) -> String {
        imperial ? "\(Int((Double(c) * 9 / 5 + 32).rounded()))°F" : "\(c)°C"
    }

    static func firstPart(_ s: String) -> String {
        s.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? s
    }

    /// "updated 2 hours ago" when the saved data is more than an hour old, else nil.
    static var staleNote: String? {
        let t = group?.double(forKey: "weatherUpdatedAt") ?? 0
        guard t > 0 else { return nil }
        let age = Date().timeIntervalSince1970 - t
        guard age > 3600 else { return nil }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return "That's from \(f.localizedString(fromTimeInterval: -age))."
    }

    static let noPartner = "Add your person's city in OurSky first, and I'll be able to tell you."
}

// MARK: Their weather
struct PartnerWeatherIntent: AppIntent {
    static var title: LocalizedStringResource = "Their Weather"
    static var description = IntentDescription("Hear the weather where your person is right now.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SiriData.hasPartner, let g = SiriData.group else {
            return .result(dialog: IntentDialog(stringLiteral: SiriData.noPartner))
        }
        let desc = (g.string(forKey: "herDesc") ?? "").lowercased()
        let temp = SiriData.temp(g.integer(forKey: "herTemp"))
        let feels = SiriData.temp(g.integer(forKey: "herFeelsLike"))
        var line = "It's \(temp)"
        if !desc.isEmpty { line += " and \(desc)" }
        line += " in \(SiriData.herCity) for \(SiriData.partner)"
        line += feels != temp ? ", feeling like \(feels)." : "."
        let pop = g.integer(forKey: "herPop")
        if pop >= 40 { line += " There's a \(pop)% chance of rain." }
        if let stale = SiriData.staleNote { line += " \(stale)" }
        return .result(dialog: IntentDialog(stringLiteral: line))
    }
}

// MARK: How far
struct PartnerDistanceIntent: AppIntent {
    static var title: LocalizedStringResource = "How Far Apart"
    static var description = IntentDescription("Hear how far away your person is.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SiriData.hasPartner, let g = SiriData.group else {
            return .result(dialog: IntentDialog(stringLiteral: SiriData.noPartner))
        }
        let myLat = g.double(forKey: "myLat"), myLon = g.double(forKey: "myLon")
        guard !(myLat == 0 && myLon == 0) else {
            return .result(dialog: "Open OurSky once so it knows where you are, then ask me again.")
        }
        let km = haversineKm(lat1: myLat, lon1: myLon, lat2: g.double(forKey: "herLat"), lon2: g.double(forKey: "herLon"))
        if km < 2 {
            return .result(dialog: IntentDialog(stringLiteral: "You're right next to \(SiriData.partner). Same sky today."))
        }
        let dist = SiriData.imperial
            ? "\(Int((Double(km) * 0.621371).rounded()).formatted()) miles"
            : "\(km.formatted()) kilometres"
        return .result(dialog: IntentDialog(stringLiteral:
            "\(SiriData.partner.prefix(1).uppercased() + SiriData.partner.dropFirst()) is \(dist) away, in \(SiriData.herCity)."))
    }
}

// MARK: Their time
struct PartnerTimeIntent: AppIntent {
    static var title: LocalizedStringResource = "Their Time"
    static var description = IntentDescription("Hear what time it is where your person is.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard SiriData.hasPartner, let tz = SiriData.herTimeZone else {
            return .result(dialog: IntentDialog(stringLiteral: SiriData.noPartner))
        }
        let now = Date()
        let f = DateFormatter()
        f.timeZone = tz
        f.dateFormat = SiriData.group?.bool(forKey: "use24HourClock") == true ? "HH:mm" : "h:mm a"
        let time = f.string(from: now)

        // Hours ahead or behind me
        let diff = (tz.secondsFromGMT(for: now) - TimeZone.current.secondsFromGMT(for: now)) / 60
        var line = "It's \(time) for \(SiriData.partner) in \(SiriData.herCity)"
        if diff != 0 {
            let h = abs(diff) / 60, m = abs(diff) % 60
            let amount = m == 0 ? "\(h) hour\(h == 1 ? "" : "s")" : "\(h) hours \(m) minutes"
            line += ", \(amount) \(diff > 0 ? "ahead of" : "behind") you."
        } else {
            line += ", the same time as you."
        }
        return .result(dialog: IntentDialog(stringLiteral: line))
    }
}

// MARK: Phrases
struct OurSkyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PartnerWeatherIntent(),
            phrases: [
                "What's the weather for my person in \(.applicationName)",
                "What's the weather where my person is in \(.applicationName)",
                "\(.applicationName) weather for my person",
                "Check their sky in \(.applicationName)",
            ],
            shortTitle: "Their Weather",
            systemImageName: "cloud.sun.fill"
        )
        AppShortcut(
            intent: PartnerDistanceIntent(),
            phrases: [
                "How far is my person in \(.applicationName)",
                "How far apart are we in \(.applicationName)",
                "\(.applicationName) distance",
            ],
            shortTitle: "How Far Apart",
            systemImageName: "heart.circle.fill"
        )
        AppShortcut(
            intent: PartnerTimeIntent(),
            phrases: [
                "What time is it for my person in \(.applicationName)",
                "What's their time in \(.applicationName)",
                "\(.applicationName) their time",
            ],
            shortTitle: "Their Time",
            systemImageName: "clock.fill"
        )
    }
}
