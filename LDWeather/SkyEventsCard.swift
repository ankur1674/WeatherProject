import SwiftUI

// MARK: - SKY EVENTS CARD
// Meteor showers, lunar eclipses and aurora chances you can both see (see SkyEvents).
struct SkyEventsCard: View {
    let events:        [SkyEvent]
    let partnerName:   String
    let herCity:       String
    let herTimeZone:   TimeZone
    let myAccent:      Color
    let partnerAccent: Color

    @AppStorage("use24HourClock") private var use24h = false

    private let violet = Color(red: 0.78, green: 0.70, blue: 1.0)
    private let green  = Color(red: 0.55, green: 0.9, blue: 0.65)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "star.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(violet)
                Text("SKY EVENTS")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.64))
                    .tracking(0.5)
                Spacer()
                Text("Visible from both cities")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.58))
            }

            if events.isEmpty {
                Text("Nothing you can both see in the next few months. Meteor showers, eclipses and auroras will show up here when they do.")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(events.prefix(3).enumerated()), id: \.element.id) { i, e in
                    if i > 0 { Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5) }
                    row(e)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [violet.opacity(0.12), partnerAccent.opacity(0.06)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .background(SkyGlass())
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private func row(_ e: SkyEvent) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(tint(e).opacity(0.16)).frame(width: 36, height: 36)
                Image(systemName: e.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(tint(e))
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(e.title)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if let badge = badge(e) {
                        Text(badge)
                            .font(.system(size: 9, weight: .heavy, design: .rounded))
                            .foregroundColor(.black)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(tint(e)).clipShape(Capsule())
                    }
                }
                Text(timeLine(e))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.76))
                    .fixedSize(horizontal: false, vertical: true)
                Text(e.detail)
                    .font(.system(size: 11, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
                if let sky = skyLine(e) {
                    Text(sky)
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundColor(e.clearForBoth ? green : .white.opacity(0.4))
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func tint(_ e: SkyEvent) -> Color {
        switch e.kind {
        case .meteor:  return violet
        case .eclipse: return Color(red: 1.0, green: 0.55, blue: 0.45)
        case .aurora:  return green
        }
    }

    private func badge(_ e: SkyEvent) -> String? {
        let cal = Calendar.current
        if cal.isDateInToday(e.myTime) { return "TONIGHT" }
        if cal.isDateInTomorrow(e.myTime) { return "TOMORROW" }
        return nil
    }

    private func timeLine(_ e: SkyEvent) -> String {
        let mine = DateFormatter()
        let time = use24h ? "HH:mm" : "h:mm a"
        let cal = Calendar.current
        let soon = cal.isDateInToday(e.myTime) || cal.isDateInTomorrow(e.myTime)
        mine.dateFormat = soon ? time : "EEE, MMM d · \(time)"
        let theirs = DateFormatter()
        theirs.dateFormat = time
        theirs.timeZone = herTimeZone
        let who = partnerName.isEmpty || partnerName == "Them" ? herCity : partnerName
        return "You: \(mine.string(from: e.myTime)) · \(who): \(theirs.string(from: e.herTime))"
    }

    private func skyLine(_ e: SkyEvent) -> String? {
        var parts: [String] = []
        if e.moonInTheWay { parts.append("Bright Moon (\(Int((e.moonLit * 100).rounded()))%) hides fainter ones") }
        switch (e.myClear, e.herClear) {
        case (true, true):   parts.append("Clear in both cities")
        case (false, true):  parts.append("Clouds may hide it for you")
        case (true, false):  parts.append("Clouds may hide it in \(herCity)")
        case (false, false): parts.append("Cloudy in both cities")
        default:             break
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
