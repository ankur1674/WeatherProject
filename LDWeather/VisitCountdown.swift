import Foundation
import SwiftUI
import UIKit
import WidgetKit

// MARK: - VISIT COUNTDOWN
// The next time the two of you are together. Stored as a calendar day ("yyyy-MM-dd")
// so it means the same date no matter which time zone it's read in.
enum Visit {
    static let dayKey       = "visitDay"        // "" = no visit planned
    static let toPartnerKey = "visitToPartner"  // true = I travel to them
    static let flightKey    = "visitFlight"     // e.g. "AC 856"; "" = none

    /// Tidies a typed flight number: "ac856" / "AC-856" → "AC 856". Returns "" if it doesn't look like one.
    static func normalizedFlight(_ raw: String) -> String {
        let s = raw.uppercased().filter { $0.isLetter || $0.isNumber }
        // 2–3 character airline code (letters, or letter+digit like "U2"), then 1–4 digits
        guard let split = s.indices.first(where: { s[$0].isNumber && s.distance(from: s.startIndex, to: $0) >= 2 }) else { return "" }
        let code = String(s[..<split]), number = String(s[split...])
        guard (2...3).contains(code.count), (1...4).contains(number.count), number.allSatisfy(\.isNumber) else { return "" }
        return "\(code) \(number)"
    }

    private static func formatter(_ tz: TimeZone = .current) -> DateFormatter {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    static func dayString(from date: Date) -> String { formatter().string(from: date) }

    /// Local start-of-day for the stored visit day.
    static func date(from day: String) -> Date? {
        guard !day.isEmpty else { return nil }
        return formatter().date(from: day)
    }

    /// Whole days from today until the visit (0 = today). nil if unset; negative once it's passed.
    static func daysUntil(_ day: String, from now: Date = Date()) -> Int? {
        guard let d = date(from: day) else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: now), to: d).day
    }

    /// The forecast for the visit day in `weather`'s own time zone, once it's in range.
    static func forecast(for day: String, in weather: OneCallResponse?) -> DailyWeather? {
        guard let weather, !day.isEmpty else { return nil }
        let tz = TimeZone(identifier: weather.timezone) ?? TimeZone(secondsFromGMT: weather.timezone_offset) ?? .current
        let f = formatter(tz)
        return weather.daily.first { f.string(from: Date(timeIntervalSince1970: $0.dt)) == day }
    }

    /// Mirror into the app group so widgets / the Watch can show it later.
    static func syncShared() {
        let std = UserDefaults.standard
        guard let shared = UserDefaults(suiteName: "group.com.ankur.LDWeather") else { return }
        shared.set(std.string(forKey: dayKey) ?? "", forKey: dayKey)
        shared.set(std.object(forKey: toPartnerKey) as? Bool ?? true, forKey: toPartnerKey)
        shared.set(std.string(forKey: flightKey) ?? "", forKey: flightKey)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

// MARK: - Dashboard card
struct VisitCountdownCard: View {
    let day:           String
    let toPartner:     Bool
    let partnerName:   String
    let myCity:        String
    let herCity:       String
    let myWeather:     OneCallResponse?
    let herWeather:    OneCallResponse?
    let useImperial:   Bool
    let myAccent:      Color
    let partnerAccent: Color
    let onEdit:        () -> Void

    @AppStorage(Visit.flightKey) private var flight = ""
    @ObservedObject private var premium = PremiumManager.shared
    @State private var showPaywall = false

    private var days: Int { Visit.daysUntil(day) ?? 0 }
    private var destination: String { toPartner ? herCity : myCity }
    private var forecast: DailyWeather? { Visit.forecast(for: day, in: toPartner ? herWeather : myWeather) }

    private var headline: String {
        switch days {
        case 0:  return "Today's the day"
        case 1:  return "Tomorrow"
        default: return "\(days) days"
        }
    }

    private var subline: String {
        let anon = partnerName == "them"
        if days == 0 { return toPartner ? "You're seeing \(partnerName)" : (anon ? "They're on their way" : "\(partnerName) is coming") }
        return toPartner ? "until you see \(partnerName)" : (anon ? "until they visit" : "until \(partnerName) visits")
    }

    private func temp(_ c: Double) -> String { "\(Int((useImperial ? c * 9 / 5 + 32 : c).rounded()))°" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onEdit()
        }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: toPartner ? "airplane.departure" : "airplane.arrival")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(partnerAccent)
                    Text("NEXT VISIT")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.64))
                        .tracking(0.5)
                    Spacer()
                    if let d = Visit.date(from: day) {
                        Text(d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.67))
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(headline)
                        .font(.system(size: days > 1 ? 34 : 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [myAccent, partnerAccent],
                                                        startPoint: .leading, endPoint: .trailing))
                    Text(subline)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(1).minimumScaleFactor(0.75)
                }

                HStack(spacing: 10) {
                    if let f = forecast {
                        Image(systemName: getWeatherIcon(for: f.weather.first?.icon ?? "01d"))
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(destination) · \(f.weather.first?.description.capitalized ?? "")")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text("H \(temp(f.temp.max))  L \(temp(f.temp.min))\(f.pop.map { "  ·  \(Int(($0 * 100).rounded()))% rain" } ?? "")")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.73))
                        }
                    } else {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 15))
                            .foregroundColor(.white.opacity(0.64))
                        Text("\(destination.isEmpty ? "The" : destination + "'s") forecast shows up a week before")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.67))
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

            // Flight: outside the edit button so a tap reaches Apple's flight card
            if !flight.isEmpty {
                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5)
                    .padding(.horizontal, 16)
                Group {
                    if premium.isPremium && FlightConfig.isConfigured {
                        // Premium: live status from FlightAware + travel-day Live Activity
                        FlightStatusRow(ident: flight, day: day, accent: partnerAccent)
                    } else {
                        // Free: iOS's own flight card on tap
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Image(systemName: "airplane")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(partnerAccent)
                                FlightLinkText(text: flightLine, linkColor: UIColor(partnerAccent))
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                Text("Tap for status")
                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                                    .foregroundColor(.white.opacity(0.5))
                            }
                            if !premium.isPremium && FlightConfig.isConfigured {
                                Button { showPaywall = true } label: {
                                    Label("Live tracking on your Lock Screen with Premium", systemImage: "lock.fill")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundColor(.white.opacity(0.6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(colors: [myAccent.opacity(0.14), partnerAccent.opacity(0.14)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .background(SkyGlass())
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(LinearGradient(colors: [myAccent.opacity(0.45), partnerAccent.opacity(0.45)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1.2))
            .sheet(isPresented: $showPaywall) { PaywallView() }
    }

    /// "AC 856 · Fri, Dec 12": the date helps iOS find the right flight.
    private var flightLine: String {
        guard let d = Visit.date(from: day) else { return flight }
        return "\(flight) · \(d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))"
    }
}

// MARK: - Flight link
// A read-only text view with iOS's flight-number data detector. Tapping the flight
// opens Apple's own flight card (live status, gate, delays, map) over the app,
// the same one Messages shows. The app never sees the flight data.
struct FlightLinkText: UIViewRepresentable {
    let text: String
    let linkColor: UIColor

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.isScrollEnabled = false
        tv.backgroundColor = .clear
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.dataDetectorTypes = [.flightNumber]
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        let base = UIFont.systemFont(ofSize: 13, weight: .semibold)
        let font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 13) } ?? base
        tv.attributedText = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: UIColor.white,
        ])
        tv.linkTextAttributes = [
            .foregroundColor: linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 240
        let fit = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: min(width, fit.width), height: fit.height)
    }
}

// MARK: - Editor sheet (used from the dashboard card and Settings)
struct VisitEditorSheet: View {
    let partnerName: String
    let accent:      Color
    var onChange:    () -> Void = {}

    @AppStorage(Visit.dayKey)       private var visitDay  = ""
    @AppStorage(Visit.toPartnerKey) private var toPartner = true
    @AppStorage(Visit.flightKey)    private var flight    = ""
    @Environment(\.dismiss) private var dismiss
    @State private var flightText = ""
    @State private var date = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @State private var direction = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Picker("Who's travelling", selection: $direction) {
                        Text("I'm visiting \(partnerName)").tag(true)
                        Text("\(partnerName) is visiting me").tag(false)
                    }
                    .pickerStyle(.segmented)

                    DatePicker("Visit date", selection: $date,
                               in: Calendar.current.startOfDay(for: Date())...,
                               displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(accent)
                        .padding(8)
                        .background(Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            Image(systemName: "airplane")
                                .foregroundColor(accent)
                            TextField("Flight number (optional), e.g. AC 856", text: $flightText)
                                .textInputAutocapitalization(.characters)
                                .autocorrectionDisabled()
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        Text(flightHint)
                            .font(.system(size: 12, weight: .regular, design: .rounded))
                            .foregroundColor(flightInvalid ? .orange : .white.opacity(0.5))
                            .padding(.horizontal, 4)
                    }

                    Button {
                        visitDay  = Visit.dayString(from: date)
                        toPartner = direction
                        flight    = Visit.normalizedFlight(flightText)
                        finish()
                    } label: {
                        Text("Save Visit")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity).frame(height: 50)
                            .background(accent)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    if !visitDay.isEmpty {
                        Button(role: .destructive) {
                            visitDay = ""
                            flight   = ""
                            finish()
                        } label: {
                            Text("Remove Visit")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .frame(maxWidth: .infinity).frame(height: 44)
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Next Visit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }.foregroundColor(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if let d = Visit.date(from: visitDay), d >= Calendar.current.startOfDay(for: Date()) { date = d }
            direction = toPartner
            flightText = flight
        }
    }

    private var flightInvalid: Bool {
        !flightText.trimmingCharacters(in: .whitespaces).isEmpty && Visit.normalizedFlight(flightText).isEmpty
    }

    private var flightHint: String {
        flightInvalid ? "That doesn't look like a flight number. Use the airline code and number, like AC 856."
                      : "Tap it on the Visit card for live status, gate and delays."
    }

    private func finish() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        Visit.syncShared()
        onChange()
        dismiss()
    }
}
