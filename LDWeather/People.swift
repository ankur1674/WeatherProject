import SwiftUI
import CoreLocation

// MARK: - PERSON
/// Someone you follow besides yourself. The people bar under the header shows everyone
/// you follow; tapping a chip puts them on screen or takes them off. One person on
/// screen is the classic two-sky dashboard; two or three is the group dashboard with
/// one sky band per person.
struct Person: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var city: String
    var lat: Double
    var lon: Double
    var accentHex: String
    var relation: Relation = .partner

    /// Other people on the free tier: you + one, the classic two-sky app
    static let freeOthers = 1
    /// Eight people including you
    static let maxOthers = 7
    /// Beyond this the sky bands get too thin to read as sky
    static let maxOnScreen = 3
    static let swatches = ["7CB98A", "5E8C6A", "E9C46A", "FF99BF", "E07A5F", "73C7FF"]

    private static let storeKey = "people"

    static func loadAll() -> [Person] {
        guard let data = UserDefaults.standard.data(forKey: storeKey),
              let people = try? JSONDecoder().decode([Person].self, from: data) else { return [] }
        return people
    }

    static func saveAll(_ people: [Person]) {
        if let data = try? JSONEncoder().encode(people) {
            UserDefaults.standard.set(data, forKey: storeKey)
        }
    }

    /// A fresh person whose colour isn't already taken, where possible. Once someone
    /// is your partner, new people start as family.
    static func blank(avoiding people: [Person]) -> Person {
        let used = Set(people.map { $0.accentHex.uppercased() })
        let hex = swatches.first { !used.contains($0) } ?? swatches[3]
        let relation: Relation = people.contains { $0.relation == .partner } ? .family : .partner
        return Person(id: UUID(), name: "", city: "", lat: 0, lon: 0, accentHex: hex, relation: relation)
    }

    var initials: String {
        name.trimmingCharacters(in: .whitespaces)
            .components(separatedBy: " ")
            .compactMap { $0.first.map { String($0) } }
            .prefix(2)
            .joined()
            .uppercased()
    }
}

extension Person {
    // People saved before relationships existed were all partners
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id        = try c.decode(UUID.self, forKey: .id)
        name      = try c.decode(String.self, forKey: .name)
        city      = try c.decode(String.self, forKey: .city)
        lat       = try c.decode(Double.self, forKey: .lat)
        lon       = try c.decode(Double.self, forKey: .lon)
        accentHex = try c.decode(String.self, forKey: .accentHex)
        relation  = try c.decodeIfPresent(Relation.self, forKey: .relation) ?? .partner
    }
}

// MARK: - RELATION
/// Who someone is to you. The love touches (hearts, romantic lines, love notes)
/// only appear for a partner; family and friends get warm, non-romantic versions.
enum Relation: String, Codable, CaseIterable, Identifiable {
    case partner, family, friend

    var id: String { rawValue }

    var label: String {
        switch self {
        case .partner: return "Partner"
        case .family:  return "Family"
        case .friend:  return "Friend"
        }
    }

    /// The symbol that stands for this bond (hearts are for partners)
    var icon: String {
        switch self {
        case .partner: return "heart.fill"
        case .family:  return "house.fill"
        case .friend:  return "person.2.fill"
        }
    }

    /// Marks a match between you, like the same sky or the same moon
    var matchIcon: String { self == .partner ? "heart.fill" : "sparkle" }

    /// Mirrors the selected person's relation, like partnerName and partnerAccentHex
    static let storeKey = "partnerRelation"
}

/// Where someone is in their day, from their local hour
enum PersonStatus {
    case asleep, justUp, reachable, evening

    init?(_ weather: OneCallResponse?) {
        guard let w = weather else { return nil }
        let hour = Int(Fmt.get(format: "H", tz: w.timezone_offset).string(from: Date())) ?? 12
        switch hour {
        case 6..<8:   self = .justUp
        case 8..<21:  self = .reachable
        case 21..<23: self = .evening
        default:      self = .asleep
        }
    }

    var label: String {
        switch self {
        case .asleep:    return "Asleep"
        case .justUp:    return "Just woke up"
        case .reachable: return "Good time to call"
        case .evening:   return "Evening"
        }
    }
}

/// Coarse sky family used to spot people under the same sky right now
func skyGroup(_ icon: String) -> String {
    let night = icon.hasSuffix("n")
    switch icon.prefix(2) {
    case "01", "02": return night ? "clear night" : "clear"
    case "03", "04": return "cloudy"
    case "09", "10": return "rain"
    case "11":       return "storm"
    case "13":       return "snow"
    case "50":       return "fog"
    default:         return ""
    }
}

private func skyPhrase(_ group: String) -> String {
    switch group {
    case "clear":       return "clear skies"
    case "clear night": return "a clear night sky"
    case "cloudy":      return "clouds"
    case "storm":       return "a storm"
    default:            return group
    }
}

/// "You and Priya · both under clear skies" — one line per sky shared by 2+ people
func sharedSkyLines(_ members: [(name: String, icon: String)]) -> [String] {
    var order: [String] = []
    var names: [String: [String]] = [:]
    for m in members {
        let g = skyGroup(m.icon)
        guard !g.isEmpty else { continue }
        if names[g] == nil { order.append(g) }
        names[g, default: []].append(m.name)
    }
    return order.compactMap { g in
        guard let n = names[g], n.count >= 2 else { return nil }
        let joined = n.count == 2 ? "\(n[0]) and \(n[1])" : n.dropLast().joined(separator: ", ") + " and " + n.last!
        return "\(joined) · \(n.count == 2 ? "both" : "all") under \(skyPhrase(g))"
    }
}

// MARK: - People engine
extension WeatherService {
    /// Partner location sync only ever belongs to the first person
    var isFirstPersonSelected: Bool {
        people.count <= 1 || selectedPersonID == nil || people.first?.id == selectedPersonID
    }

    /// Everyone on screen, in order. Never empty while you follow anyone.
    var visiblePeople: [Person] {
        let v = visiblePeopleIDs.compactMap { id in people.first { $0.id == id } }
        if !v.isEmpty { return v }
        if let id = selectedPersonID, let p = people.first(where: { $0.id == id }) { return [p] }
        return Array(people.prefix(1))
    }

    /// Best weather we have for a person: the full fetch if they're selected, else the
    /// lightweight per-person fetch
    func weather(for p: Person) -> OneCallResponse? {
        if p.id == selectedPersonID, let her = herWeather { return her }
        return peopleWeather[p.id]
    }

    /// Puts someone on screen or takes them off. Returns false when the screen is full.
    @discardableResult
    func toggleVisible(_ id: UUID) -> Bool {
        var ids = visiblePeople.map(\.id)
        if let i = ids.firstIndex(of: id) {
            guard ids.count > 1 else { return true }   // someone always stays on screen
            ids.remove(at: i)
        } else {
            guard ids.count < Person.maxOnScreen else { return false }
            ids.append(id)
        }
        setVisible(ids)
        return true
    }

    /// Just this person, on the classic two-sky dashboard
    func showOnly(_ id: UUID) { setVisible([id]) }

    private func setVisible(_ ids: [UUID]) {
        visiblePeopleIDs = ids
        if let first = ids.first, first != selectedPersonID { selectPerson(first) }
    }

    /// Copies the partner fields (name, colour, city) into the selected person, creating
    /// that person the first time — this is how two-person installs migrate.
    func syncSelectedPerson() {
        guard !herCity.isEmpty, !(herLat == 0 && herLon == 0) else { return }
        let d = UserDefaults.standard
        let name = d.string(forKey: "partnerName") ?? "Them"
        let hex  = d.string(forKey: "partnerAccentHex") ?? "FF99BF"
        if let id = selectedPersonID, let i = people.firstIndex(where: { $0.id == id }) {
            var p = people[i]
            p.name = name; p.accentHex = hex
            p.city = herCity; p.lat = herLat; p.lon = herLon
            if p != people[i] { people[i] = p }
        } else {
            let relation = Relation(rawValue: d.string(forKey: Relation.storeKey) ?? "") ?? .partner
            let p = Person(id: UUID(), name: name, city: herCity, lat: herLat, lon: herLon,
                           accentHex: hex, relation: relation)
            people.insert(p, at: 0)
            selectedPersonID = p.id
            visiblePeopleIDs = [p.id]
            d.set(relation.rawValue, forKey: Relation.storeKey)
        }
    }

    /// Partner, family or friend — decides whether the love touches show
    func setRelation(_ relation: Relation, for id: UUID) {
        guard let i = people.firstIndex(where: { $0.id == id }) else { return }
        people[i].relation = relation
        if id == selectedPersonID { UserDefaults.standard.set(relation.rawValue, forKey: Relation.storeKey) }
    }

    /// Makes `id` the person the two-sky dashboard, widgets and notifications compare you with
    func selectPerson(_ id: UUID, force: Bool = false) {
        guard let p = people.first(where: { $0.id == id }), force || id != selectedPersonID else { return }
        selectedPersonID = id
        let d = UserDefaults.standard
        d.set(p.name, forKey: "partnerName")
        d.set(p.accentHex, forKey: "partnerAccentHex")
        d.set(p.relation.rawValue, forKey: Relation.storeKey)
        herLat = p.lat; herLon = p.lon; herCity = p.city
        d.set(p.lat, forKey: "lastHerLat")
        d.set(p.lon, forKey: "lastHerLon")
        d.set(p.city, forKey: "lastHerCity")
        // Show their cached weather straight away; the full fetch below refines it
        if let cached = peopleWeather[id] { herWeather = cached }
        herAQIForecast = []
        herMinuteForecast = nil
        activeTransitDistanceKm = 0
        locationState = .standard
        recomputeSkyMoments()
        Task { await fetchAllData(skipPartnerFetch: !isFirstPersonSelected) }
    }

    func addPerson(_ p: Person) {
        people.append(p)
        if people.count == 1 {
            visiblePeopleIDs = [p.id]
            selectPerson(p.id, force: true)
        } else {
            if visiblePeople.count < Person.maxOnScreen { visiblePeopleIDs = visiblePeople.map(\.id) + [p.id] }
            Task { await fetchPeopleWeather() }
        }
    }

    func updatePerson(_ p: Person) {
        guard let i = people.firstIndex(where: { $0.id == p.id }) else { return }
        let moved = people[i].lat != p.lat || people[i].lon != p.lon
        people[i] = p
        if p.id == selectedPersonID {
            selectPerson(p.id, force: true)
        } else if moved {
            peopleWeather[p.id] = nil
            Task { await fetchPeopleWeather() }
        }
    }

    func removePerson(_ id: UUID) {
        let remaining = visiblePeople.map(\.id).filter { $0 != id }
        people.removeAll { $0.id == id }
        peopleWeather[id] = nil
        visiblePeopleIDs = remaining.isEmpty ? Array(people.prefix(1).map(\.id)) : remaining
        guard id == selectedPersonID else { return }
        if let next = visiblePeopleIDs.first {
            selectPerson(next, force: true)
        } else {
            selectedPersonID = nil
            clearPartnerData()
        }
    }

    /// Current weather for everyone you follow. Always Open-Meteo: free, and the full
    /// fetch for the selected person still uses your chosen source.
    func fetchPeopleWeather() async {
        let targets = people.filter { !($0.lat == 0 && $0.lon == 0) }.map { ($0.id, $0.lat, $0.lon) }
        let fetched = await withTaskGroup(of: (UUID, OneCallResponse?, Int?).self) { group in
            for (id, lat, lon) in targets {
                group.addTask {
                    async let aqi = try? await WeatherService.staticFetchAQIOpenMeteo(lat: lat, lon: lon)
                    guard let base = try? await WeatherService.staticFetchOpenMeteo(lat: lat, lon: lon, shortRangeModel: nil)
                    else { return (id, nil, await aqi?.list.first?.main.aqi) }
                    return (id, await WeatherService.injectLocalMoon(into: base, lat: lat, lon: lon), await aqi?.list.first?.main.aqi)
                }
            }
            var weather: [UUID: OneCallResponse] = [:]
            var aqi: [UUID: Int] = [:]
            for await (id, w, a) in group {
                if let w { weather[id] = w }
                if let a { aqi[id] = a }
            }
            return (weather, aqi)
        }
        peopleWeather.merge(fetched.0) { _, new in new }
        peopleAQI.merge(fetched.1) { _, new in new }
        if let id = selectedPersonID, let her = herWeather { peopleWeather[id] = her }
    }
}

// MARK: - HOME
/// Tab one: the classic two-sky dashboard with one person on screen, the group
/// dashboard with two or three. Both carry the people bar, so switching is one tap.
struct HomeView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery: String
    @Binding var herSearchQuery: String

    var body: some View {
        let group = weatherService.visiblePeople.count >= 2
        ZStack {
            if group {
                GroupDashboardView(weatherService: weatherService)
                    .transition(.opacity)
            } else {
                DashboardView(weatherService: weatherService,
                              mySearchQuery: $mySearchQuery,
                              herSearchQuery: $herSearchQuery)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: group)
    }
}

// MARK: - People bar
/// Everyone you follow, as chips. Filled = on screen. Tap to show or hide, hold for
/// "Show only" and "Edit", + to add someone.
struct PeopleBar: View {
    @ObservedObject var weatherService: WeatherService
    @StateObject private var premium = PremiumManager.shared
    @AppStorage("useFahrenheit") private var useImperial = false
    @State private var fullHint = false
    @State private var editing: Person?
    @State private var showPaywall = false

    var body: some View {
        let visible = Set(weatherService.visiblePeople.map(\.id))
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(weatherService.people) { p in
                        chip(p, on: visible.contains(p.id))
                    }
                    addChip
                }
                .padding(.vertical, 2)
            }
            Text(fullHint ? "Up to \(Person.maxOnScreen) people on screen at once. Tap someone to take them off."
                          : weatherService.people.count > 1 ? "Tap to show or hide · hold for more" : "Add family or friends to see their skies too")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.85))
                .padding(.leading, 4)
                .animation(.easeInOut(duration: 0.2), value: fullHint)
        }
        .sheet(item: $editing) { p in PersonEditorSheet(weatherService: weatherService, person: p) }
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }

    private func chip(_ p: Person, on: Bool) -> some View {
        let accent = Color(hex: p.accentHex)
        let w = weatherService.weather(for: p)
        let icon = w?.current.weather.first?.icon ?? "01d"
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                if weatherService.toggleVisible(p.id) {
                    fullHint = false
                } else {
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                    fullHint = true
                }
            }
        } label: {
            HStack(spacing: 7) {
                // A tiny swatch of their sky, with their initial
                Text(p.initials.isEmpty ? "?" : String(p.initials.prefix(1)))
                    .font(.system(size: 11, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .frame(width: 24, height: 24)
                    .background(LinearGradient(colors: [getSkyColor(for: icon, isTop: true), getSkyColor(for: icon, isTop: false)],
                                               startPoint: .top, endPoint: .bottom))
                    .clipShape(Circle())
                    .overlay(Circle().stroke(accent, lineWidth: 2))
                Text(p.name)
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                if let w {
                    Text(fmtTemp(w.current.temp))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .opacity(0.9)
                }
            }
            .foregroundColor(.white)
            .padding(.leading, 5).padding(.trailing, 12).padding(.vertical, 5)
            .background {
                if on {
                    Capsule().fill(accent.opacity(0.45))
                } else {
                    Capsule().fill(Color.black.opacity(0.18))
                }
            }
            .overlay(Capsule().stroke(on ? accent : Color.white.opacity(0.22), lineWidth: on ? 1.5 : 1))
            .opacity(on ? 1 : 0.8)
        }
        .buttonStyle(PressableCard())
        .accessibilityLabel("\(p.name), \(on ? "on screen" : "hidden")")
        .accessibilityHint("Double tap to \(on ? "hide" : "show")")
        .contextMenu {
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { weatherService.showOnly(p.id) }
                fullHint = false
            } label: { Label("Show only \(p.name)", systemImage: "person.fill") }
            Button { editing = p } label: { Label("Edit \(p.name)", systemImage: "pencil") }
        }
    }

    private var addChip: some View {
        let count = weatherService.people.count
        let locked = !premium.isPremium && count >= Person.freeOthers
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if locked { showPaywall = true } else { editing = Person.blank(avoiding: weatherService.people) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .heavy))
                Text("Add")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.sunGold)
                }
            }
            .foregroundColor(.white)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(Capsule().fill(Color.black.opacity(0.18)))
            .overlay(Capsule().stroke(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        }
        .buttonStyle(PressableCard())
        .disabled(count >= Person.maxOthers)
        .opacity(count >= Person.maxOthers ? 0.4 : 1)
        .accessibilityLabel("Add person")
    }

    private func fmtTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }
}

// MARK: - GROUP DASHBOARD
/// You plus two or three others, all at once: a sky band each, a row each, and one
/// bar each for rain and wind, so the group can be compared at a glance.
struct GroupDashboardView: View {
    @ObservedObject var weatherService: WeatherService
    @AppStorage("useFahrenheit")    private var useImperial = false
    @AppStorage("myName")           private var myName      = "Me"
    @AppStorage("myAccentColorHex") private var myAccentHex = "7CB98A"
    struct Member: Identifiable {
        let id: UUID
        let name: String
        let city: String
        let accent: Color
        let weather: OneCallResponse?
        let isMe: Bool
        let lat: Double
        let lon: Double
        var icon: String { weather?.current.weather.first?.icon ?? "01d" }
    }

    private static let meID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    private var members: [Member] {
        let ws = weatherService
        let me = Member(id: Self.meID, name: "You", city: ws.myCity, accent: Color(hex: myAccentHex),
                        weather: ws.myWeather, isMe: true, lat: ws.myLat, lon: ws.myLon)
        return [me] + ws.visiblePeople.map {
            Member(id: $0.id, name: $0.name, city: $0.city, accent: Color(hex: $0.accentHex),
                   weather: ws.weather(for: $0), isMe: false, lat: $0.lat, lon: $0.lon)
        }
    }

    var body: some View {
        let members = members
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                header
                PeopleBar(weatherService: weatherService)
                groupCard(members)
                hourlyCard(members)
                barsCard(members)
                fiveDayCard(members)
                daylightCard(members)
                moonCard(members)
                let shared = sharedSkyLines(members.map { (name: $0.name, icon: $0.icon) })
                if !shared.isEmpty { sharedCard(shared) }
            }
            .padding(16)
            .padding(.bottom, 130)
            .animation(.spring(response: 0.45, dampingFraction: 0.82), value: members.map(\.id))
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .refreshable {
            await weatherService.fetchAllData()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        .environment(\.skyTint, SkyTint(top: getSkyColor(for: myIcon, isTop: true),
                                        bottom: getSkyColor(for: myIcon, isTop: true)))
        .background(mySky.ignoresSafeArea())
    }

    private var myIcon: String { weatherService.myWeather?.current.weather.first?.icon ?? "01d" }

    /// Your own live sky, full screen — everyone else's sky lives on their card
    private var mySky: some View {
        let cur = weatherService.myWeather?.current
        let sun = SkySun(sunrise: cur?.sunrise ?? 0, sunset: cur?.sunset ?? 0, now: Date().timeIntervalSince1970)
        let phase = weatherService.myWeather?.daily.first?.moon_phase ?? 0.25
        return LivingSkyView(topIcon: myIcon, botIcon: myIcon,
                             topWind: cur?.wind_speed ?? 0, botWind: cur?.wind_speed ?? 0,
                             topSun: sun, botSun: sun,
                             topMoonPhase: phase, botMoonPhase: phase,
                             showsMeetingLine: false)
    }

    private func fmtTemp(_ t: Double) -> String { useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t))°" }

    private var header: some View {
        HStack {
            Text("OurSky")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
            Spacer()
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.easeInOut(duration: 0.2)) { useImperial.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Text("°C").foregroundColor(useImperial ? .white.opacity(0.4) : .white)
                    Text("|").foregroundColor(.white.opacity(0.3))
                    Text("°F").foregroundColor(useImperial ? .white : .white.opacity(0.4))
                }
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .padding(.horizontal, 8).padding(.vertical, 7)
                .background(SkyGlass()).clipShape(Capsule())
            }
        }
        .padding(.top, 10)
    }

    private func glassCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(SkyGlass())
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .tracking(1)
            .foregroundColor(.white.opacity(0.9))
    }

    // MARK: Everyone, one row each
    private func groupCard(_ members: [Member]) -> some View {
        VStack(spacing: 10) {
            ForEach(members) { m in
                memberRow(m)
                    .padding(16)
                    .background(PersonSkyCard(icon: m.icon))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(m.isMe ? Color.white.opacity(0.22) : m.accent.opacity(0.7), lineWidth: m.isMe ? 1 : 1.5))
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 5)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
    }

    private func memberRow(_ m: Member) -> some View {
        let w = m.weather
        let time = w.map { Fmt.localTime(tz: $0.timezone_offset) } ?? ""
        let status = m.isMe ? nil : PersonStatus(w)
        let km = m.isMe ? 0 : haversineKm(lat1: weatherService.myLat, lon1: weatherService.myLon, lat2: m.lat, lon2: m.lon)
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(m.name.uppercased()) · \(m.city.uppercased())\(time.isEmpty ? "" : " · " + time)")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .tracking(0.8)
                    .foregroundColor(m.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(w?.current.weather.first?.description.capitalized ?? "Loading…")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(subline(m, status: status, km: km))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.8))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Image(systemName: getWeatherIcon(for: m.icon))
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 26))
            Text(w.map { fmtTemp($0.current.temp) } ?? "--")
                .font(.system(size: 40, weight: .black, design: .rounded))
                .foregroundColor(.white)
                .contentTransition(.numericText())
                .frame(minWidth: 70, alignment: .trailing)
        }
    }

    private func subline(_ m: Member, status: PersonStatus?, km: Int) -> String {
        var parts: [String] = []
        if let today = m.weather?.daily.first {
            parts.append("H \(fmtTemp(today.temp.max)) L \(fmtTemp(today.temp.min))")
        }
        if let status { parts.append(status.label) }
        if !m.isMe && km > 0 { parts.append("\(km.formatted()) km") }
        return parts.joined(separator: " · ")
    }

    // MARK: Rain and wind, one bar each
    private func barsCard(_ members: [Member]) -> some View {
        let rain = members.map { m -> Double in
            let next = m.weather?.hourly.prefix(3).compactMap(\.pop) ?? []
            return (next.max() ?? 0) * 100
        }
        let wind = members.map { $0.weather?.current.wind_speed ?? 0 }
        let aqi = members.map { Double(aqiValue($0) ?? 0) }
        return glassCard {
            VStack(alignment: .leading, spacing: 16) {
                metric("RAIN · NEXT 3 HOURS", members, values: rain, scale: 100) { "\(Int($0))%" }
                metric("WIND", members, values: wind, scale: max(30, wind.max() ?? 0)) {
                    useImperial ? "\(Int($0 * 0.621371)) mph" : "\(Int($0)) km/h"
                }
                // Air quality bars take the AQI colour, not the person's, so a bad reading stands out
                metric("AIR QUALITY", members, values: aqi, scale: 300,
                       colors: aqi.map { getAQIColor(Int($0)) },
                       missing: members.map { aqiValue($0) == nil }) {
                    "\(Int($0)) \(getAQIShort(Int($0)))"
                }
            }
        }
    }

    private func aqiValue(_ m: Member) -> Int? {
        if m.isMe { return weatherService.myAQIForecast.first?.main.aqi }
        if m.id == weatherService.selectedPersonID, let a = weatherService.herAQIForecast.first?.main.aqi { return a }
        return weatherService.peopleAQI[m.id]
    }

    private func metric(_ title: String, _ members: [Member], values: [Double], scale: Double,
                        colors: [Color]? = nil, missing: [Bool]? = nil,
                        format: @escaping (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            label(title)
            ForEach(Array(members.enumerated()), id: \.element.id) { i, m in
                HStack(spacing: 10) {
                    Text(m.name)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .frame(width: 64, alignment: .leading)
                        .lineLimit(1)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.14))
                            Capsule().fill(colors?[i] ?? m.accent)
                                .frame(width: max(6, g.size.width * CGFloat(min(1, values[i] / max(scale, 1)))))
                        }
                    }
                    .frame(height: 10)
                    Text(m.weather == nil || missing?[i] == true ? "--" : format(values[i]))
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: 78, alignment: .trailing)
                        .contentTransition(.numericText())
                }
            }
        }
    }

    // MARK: Next hours, lined up by real time
    private func hourlyCard(_ members: [Member]) -> some View {
        let myOffset = weatherService.myWeather?.timezone_offset ?? TimeZone.current.secondsFromGMT()
        let slots = Array((weatherService.myWeather?.hourly ?? []).prefix(5).map(\.dt))
        // Each person's forecast hour closest to the same moment as your column
        func hour(_ m: Member, at t: TimeInterval) -> HourlyWeather? {
            guard let h = m.weather?.hourly.min(by: { abs($0.dt - t) < abs($1.dt - t) }),
                  abs(h.dt - t) <= 3600 else { return nil }
            return h
        }
        return glassCard {
            VStack(alignment: .leading, spacing: 10) {
                label("NEXT HOURS · YOUR TIME")
                HStack(spacing: 0) {
                    Spacer().frame(width: 64)
                    ForEach(Array(slots.enumerated()), id: \.offset) { i, t in
                        Text(i == 0 ? "Now" : Fmt.hourLabel(unix: t, tz: myOffset))
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(maxWidth: .infinity)
                    }
                }
                ForEach(members) { m in
                    HStack(spacing: 0) {
                        Text(m.name)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundColor(m.accent)
                            .frame(width: 64, alignment: .leading)
                            .lineLimit(1)
                        ForEach(Array(slots.enumerated()), id: \.offset) { _, t in
                            let h = hour(m, at: t)
                            VStack(spacing: 3) {
                                Image(systemName: getWeatherIcon(for: h?.weather.first?.icon ?? m.icon))
                                    .symbolRenderingMode(.multicolor)
                                    .font(.system(size: 15))
                                Text(h.map { fmtTemp($0.temp) } ?? "--")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }

    // MARK: 5 days, person by day
    private func fiveDayCard(_ members: [Member]) -> some View {
        let myOffset = weatherService.myWeather?.timezone_offset ?? TimeZone.current.secondsFromGMT()
        let days = Array((weatherService.myWeather?.daily ?? []).prefix(5))
        return glassCard {
            VStack(alignment: .leading, spacing: 10) {
                label("5-DAY FORECAST")
                HStack(spacing: 0) {
                    Spacer().frame(width: 64)
                    ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                        Text(i == 0 ? "Today" : getShortDay(from: d.dt, offset: myOffset))
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(maxWidth: .infinity)
                    }
                }
                ForEach(members) { m in
                    HStack(spacing: 0) {
                        Text(m.name)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundColor(m.accent)
                            .frame(width: 64, alignment: .leading)
                            .lineLimit(1)
                        ForEach(0..<days.count, id: \.self) { i in
                            let d = m.weather?.daily.indices.contains(i) == true ? m.weather?.daily[i] : nil
                            VStack(spacing: 3) {
                                Image(systemName: getWeatherIcon(for: d?.weather.first?.icon ?? "01d"))
                                    .symbolRenderingMode(.multicolor)
                                    .font(.system(size: 15))
                                    .opacity(d == nil ? 0.3 : 1)
                                Text(d.map { "\(fmtTemp($0.temp.max))" } ?? "--")
                                    .font(.system(size: 13, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                Text(d.map { "\(fmtTemp($0.temp.min))" } ?? "")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.7))
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }

    // MARK: Tonight's moon, and who can see it
    private func moonCard(_ members: [Member]) -> some View {
        let phase = weatherService.myWeather?.daily.first?.moon_phase ?? 0.25
        let lit = Int((phase <= 0.5 ? phase * 2 : (1 - phase) * 2) * 100)
        return glassCard {
            VStack(alignment: .leading, spacing: 12) {
                label("TONIGHT'S MOON")
                HStack(spacing: 14) {
                    MoonIllustration(phase: phase, size: 54, color: Color(red: 0.68, green: 0.72, blue: 1.0))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(moonPhaseName(phase))
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                        Text("\(lit)% lit · the same moon for all of you")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.8))
                    }
                }
                ForEach(members) { m in
                    HStack {
                        Text(m.name)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundColor(m.accent)
                        Spacer()
                        Text(moonView(m.icon))
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }
                }
            }
        }
    }

    private func moonPhaseName(_ p: Double) -> String {
        switch p {
        case 0..<0.03, 0.97...1.0: return "New Moon"
        case 0.03..<0.22:          return "Waxing Crescent"
        case 0.22..<0.28:          return "First Quarter"
        case 0.28..<0.47:          return "Waxing Gibbous"
        case 0.47..<0.53:          return "Full Moon"
        case 0.53..<0.72:          return "Waning Gibbous"
        case 0.72..<0.78:          return "Last Quarter"
        default:                   return "Waning Crescent"
        }
    }

    /// Whether someone can look up and see it right now
    private func moonView(_ icon: String) -> String {
        guard icon.hasSuffix("n") else { return "Daytime" }
        return skyGroup(icon) == "clear night" ? "Visible now" : "Hidden by clouds"
    }

    // MARK: Daylight, in your local time
    private func daylightCard(_ members: [Member]) -> some View {
        let myOffset = Double(weatherService.myWeather?.timezone_offset ?? TimeZone.current.secondsFromGMT())
        let now = Date().timeIntervalSince1970
        func frac(_ unix: TimeInterval) -> CGFloat {
            let s = (unix + myOffset).truncatingRemainder(dividingBy: 86_400)
            return CGFloat((s < 0 ? s + 86_400 : s) / 86_400)
        }
        let inDaylight = members.filter { m in
            guard let rise = m.weather?.current.sunrise, let set = m.weather?.current.sunset else { return false }
            return now >= rise && now <= set
        }.count
        return glassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    label("DAYLIGHT · YOUR TIME")
                    Spacer()
                    Text("\(inDaylight) of \(members.count) in daylight")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundColor(.sunGold)
                }
                ForEach(members) { m in
                    HStack(spacing: 10) {
                        Text(m.name)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                            .frame(width: 64, alignment: .leading)
                            .lineLimit(1)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.14))
                                if let rise = m.weather?.current.sunrise, let set = m.weather?.current.sunset {
                                    let a = frac(rise), b = frac(set)
                                    // Daylight that crosses your midnight wraps around the strip
                                    let segments: [(CGFloat, CGFloat)] = a < b ? [(a, b - a)] : [(a, 1 - a), (0, b)]
                                    ForEach(segments.indices, id: \.self) { s in
                                        Capsule()
                                            .fill(Color.sunGold.opacity(0.9))
                                            .frame(width: max(4, g.size.width * segments[s].1))
                                            .offset(x: g.size.width * segments[s].0)
                                    }
                                }
                                Rectangle()
                                    .fill(Color.white)
                                    .frame(width: 2, height: 16)
                                    .offset(x: g.size.width * frac(now) - 1)
                            }
                        }
                        .frame(height: 10)
                    }
                }
                HStack {
                    Text("12a"); Spacer(); Text("6a"); Spacer(); Text("12p"); Spacer(); Text("6p"); Spacer(); Text("12a")
                }
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.white.opacity(0.75))
                .padding(.leading, 74)
            }
        }
    }

    private func sharedCard(_ lines: [String]) -> some View {
        glassCard {
            VStack(alignment: .leading, spacing: 8) {
                label("SHARING A SKY RIGHT NOW")
                ForEach(lines, id: \.self) { line in
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.sunGold)
                        Text(line)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                    }
                }
            }
        }
    }
}

// MARK: - Person sky card
/// A card painted with someone's own sky: their colours, stars at night and a soft
/// sun or moon glow, shaded just enough for white text.
struct PersonSkyCard: View {
    let icon: String

    // (x, y, size, brightness) as fractions of the card — fixed so stars don't jump
    private static let stars: [(CGFloat, CGFloat, CGFloat, Double)] = [
        (0.08, 0.2, 2, 0.9), (0.18, 0.7, 1.5, 0.6), (0.3, 0.35, 1.5, 0.7), (0.44, 0.15, 2, 0.85),
        (0.52, 0.8, 1.5, 0.55), (0.6, 0.42, 2.5, 1.0), (0.7, 0.2, 1.5, 0.6), (0.92, 0.75, 2, 0.8)
    ]

    var body: some View {
        let night = icon.hasSuffix("n")
        let overcast = !["01", "02"].contains(String(icon.prefix(2)))
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [getSkyColor(for: icon, isTop: true), getSkyColor(for: icon, isTop: false)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if night {
                    ForEach(Self.stars.indices, id: \.self) { i in
                        let st = Self.stars[i]
                        Circle()
                            .fill(Color.white.opacity(st.3 * (overcast ? 0.35 : 1)))
                            .frame(width: st.2, height: st.2)
                            .position(x: st.0 * g.size.width, y: st.1 * g.size.height)
                    }
                }
                // Their sun or moon, glowing behind the weather symbol
                Circle()
                    .fill(RadialGradient(colors: night
                                            ? [Color(red: 0.93, green: 0.94, blue: 0.98).opacity(0.3), .clear]
                                            : [Color(red: 1, green: 0.9, blue: 0.6).opacity(overcast ? 0.3 : 0.6), .clear],
                                         center: .center, startRadius: 0, endRadius: 70))
                    .frame(width: 140, height: 140)
                    .position(x: g.size.width - 110, y: g.size.height * 0.45)
                Color.black.opacity(0.12)
            }
        }
    }
}

// MARK: - Add / edit a person
struct PersonEditorSheet: View {
    @ObservedObject var weatherService: WeatherService
    @State var person: Person
    @Environment(\.dismiss) private var dismiss
    @State private var cityQuery = ""
    @State private var isSearching = false
    @State private var searchFailed = false
    @State private var confirmDelete = false

    private var isNew: Bool { !weatherService.people.contains { $0.id == person.id } }
    private var canSave: Bool {
        !person.name.trimmingCharacters(in: .whitespaces).isEmpty && !(person.lat == 0 && person.lon == 0)
    }

    var body: some View {
        let accent = Color(hex: person.accentHex)
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: [accent, accent.opacity(0.6)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 72, height: 72)
                            .shadow(color: accent.opacity(0.4), radius: 10, y: 4)
                        if person.initials.isEmpty {
                            Image(systemName: "person.fill")
                                .font(.system(size: 28, weight: .semibold))
                                .foregroundColor(.white)
                        } else {
                            Text(person.initials)
                                .font(.system(size: 26, weight: .black, design: .rounded))
                                .foregroundColor(.white)
                        }
                    }
                    .animation(.spring(response: 0.3), value: person.accentHex)
                    .padding(.top, 8)

                    field("NAME") {
                        TextField("Their name", text: $person.name)
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                    }

                    field("CITY") {
                        HStack(spacing: 8) {
                            TextField("Search a city", text: $cityQuery)
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .autocorrectionDisabled()
                                .submitLabel(.search)
                                .onSubmit { search() }
                            if isSearching {
                                ProgressView().tint(.white)
                            } else {
                                Button("Find", action: search)
                                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                                    .foregroundColor(accent)
                                    .disabled(cityQuery.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                        }
                    }
                    if searchFailed {
                        Text("Couldn't find that city. Try adding the country.")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.8))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if !person.city.isEmpty {
                        Label(person.city, systemImage: "mappin.and.ellipse")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    field("WHO THEY ARE TO YOU") {
                        Picker("Relationship", selection: $person.relation) {
                            ForEach(Relation.allCases) { r in
                                Label(r.label, systemImage: r.icon).tag(r)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    Text(person.relation == .partner
                         ? "Hearts, love notes and romantic touches are on for \(person.name.isEmpty ? "them" : person.name)."
                         : "Messages and touches stay warm, without the romance.")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.75))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, -12)

                    field("COLOUR") {
                        HStack(spacing: 12) {
                            ForEach(Person.swatches, id: \.self) { hex in
                                let selected = person.accentHex.uppercased() == hex
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    person.accentHex = hex
                                } label: {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 30, height: 30)
                                        .overlay(Circle().stroke(Color.white, lineWidth: selected ? 2.5 : 0).padding(1))
                                        .scaleEffect(selected ? 1.12 : 1)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Colour \(hex)")
                            }
                        }
                        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: person.accentHex)
                    }

                    if !isNew {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Text("Remove \(person.name.isEmpty ? "Person" : person.name)")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Color.red.opacity(0.18))
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .padding(.top, 6)
                    }
                }
                .padding(20)
            }
            .navigationTitle(isNew ? "Add Person" : "Edit Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .fontWeight(.bold)
                        .disabled(!canSave)
                }
            }
            .confirmationDialog("Remove \(person.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    weatherService.removePerson(person.id)
                    dismiss()
                }
            }
        }
        .presentationBackground(.ultraThinMaterial)
        .environment(\.colorScheme, .dark)
        .onAppear { cityQuery = person.city }
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .tracking(1)
                .foregroundColor(.white.opacity(0.7))
            content()
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func search() {
        let q = cityQuery.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        isSearching = true
        searchFailed = false
        Task {
            // CLGeocoder handles city/country names more reliably than MKLocalSearch
            let placemarks = try? await CLGeocoder().geocodeAddressString(q)
            isSearching = false
            guard let p = placemarks?.first, let loc = p.location else { searchFailed = true; return }
            person.lat = loc.coordinate.latitude
            person.lon = loc.coordinate.longitude
            person.city = p.locality ?? p.administrativeArea ?? p.country ?? q
            cityQuery = person.city
        }
    }

    private func save() {
        person.name = person.name.trimmingCharacters(in: .whitespaces)
        if isNew { weatherService.addPerson(person) } else { weatherService.updatePerson(person) }
        dismiss()
    }
}
