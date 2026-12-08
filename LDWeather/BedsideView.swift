import SwiftUI
import UIKit

// MARK: - BEDSIDE MODE
// A full-screen, dimmed night clock for the bedside table: their time, their sky
// and the Moon, with your own time underneath. Keeps the screen awake while open.
// Tap anywhere for a deeper red night tint. Close with the button (it dims after a few
// seconds but stays tappable) or by swiping down.
struct BedsideView: View {
    let partnerName:   String
    let herCity:       String
    let myCity:        String
    let herTimeZone:   TimeZone
    let herWeather:    OneCallResponse?
    let nextEvent:     SkyEvent?
    let partnerAccent: Color
    let formatTemp:    (Double) -> String
    let onClose:       () -> Void
    @AppStorage("use24HourClock") private var use24h = false
    @AppStorage("bedsideRedTint") private var redTint = false
    @State private var showControls = true
    @State private var hideTask: Task<Void, Never>?

    private let ink = Color(red: 0.86, green: 0.84, blue: 0.95)

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // The clock face: full-bleed, tap anywhere to toggle the red night tint
            TimelineView(.everyMinute) { context in
                let now = context.date
                GeometryReader { geo in
                    let landscape = geo.size.width > geo.size.height
                    ZStack {
                        background
                        if landscape {
                            HStack(spacing: 40) {
                                moonColumn(now: now, size: 110)
                                clockColumn(now: now, clockSize: min(geo.size.height * 0.42, 150))
                            }
                            .padding(.horizontal, 32)
                        } else {
                            VStack(spacing: 36) {
                                moonColumn(now: now, size: 120)
                                clockColumn(now: now, clockSize: min(geo.size.width * 0.24, 96))
                            }
                            .padding(.horizontal, 24)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            // Red night tint: multiplies everything toward deep red so it doesn't light the room
            .overlay(Color(red: 1, green: 0.1, blue: 0.05).blendMode(.multiply).opacity(redTint ? 1 : 0).allowsHitTesting(false))
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.4)) { redTint.toggle() }
                revealControls()
            }
            // Swipe down anywhere to close
            .gesture(DragGesture(minimumDistance: 30).onEnded { v in
                if v.translation.height > 80 && abs(v.translation.width) < v.translation.height { onClose() }
            })

            // Close button: a sibling of the clock face (not under its tap gesture), inside the
            // safe area, and always tappable even while faded out
            closeButton
                .padding(.top, 12).padding(.trailing, 16)
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            revealControls()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            hideTask?.cancel()
        }
    }

    // MARK: Pieces

    private var background: some View {
        ZStack {
            Color.black
            RadialGradient(colors: [partnerAccent.opacity(0.10), .clear],
                           center: .center, startRadius: 10, endRadius: 420)
        }
    }

    private func moonColumn(now: Date, size: CGFloat) -> some View {
        let phase = MoonMath.phase(at: now)
        return VStack(spacing: 10) {
            Image(systemName: MoonMath.symbolName(phase: phase))
                .font(.system(size: size, weight: .ultraLight))
                .foregroundStyle(ink.opacity(0.85))
                .shadow(color: ink.opacity(0.25), radius: 18)
            Text("\(Int((MoonMath.illumination(at: now) * 100).rounded()))% lit")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(ink.opacity(0.4))
        }
        .accessibilityElement(children: .combine)
    }

    private func clockColumn(now: Date, clockSize: CGFloat) -> some View {
        VStack(spacing: 6) {
            Text("\(displayName.uppercased()) · \(herCity.uppercased())")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .tracking(1.5)
                .foregroundColor(partnerAccent.opacity(0.75))
                .lineLimit(1).minimumScaleFactor(0.7)

            Text(clock(now, tz: herTimeZone))
                .font(.system(size: clockSize, weight: .thin, design: .rounded))
                .monospacedDigit()
                .foregroundColor(ink)
                .lineLimit(1).minimumScaleFactor(0.5)

            HStack(spacing: 8) {
                if let w = herWeather {
                    Image(systemName: getWeatherIcon(for: w.current.weather.first?.icon ?? "01n"))
                        .symbolRenderingMode(.hierarchical)
                    Text(formatTemp(w.current.temp))
                    Text("·").foregroundColor(ink.opacity(0.3))
                }
                Text(dayPart(now))
            }
            .font(.system(size: 17, weight: .regular, design: .rounded))
            .foregroundColor(ink.opacity(0.7))

            if let e = nextEvent, Calendar.current.isDateInToday(e.myTime) || Calendar.current.isDateInTomorrow(e.myTime) {
                Label("\(e.title) at \(clock(e.myTime, tz: .current, ampm: true))", systemImage: e.icon)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(ink.opacity(0.55))
                    .padding(.top, 6)
            }

            Text("Your time \(clock(now, tz: .current, ampm: true)) · \(myCity)")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(ink.opacity(0.35))
                .padding(.top, 10)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }

    private var closeButton: some View {
        Button { onClose() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(ink.opacity(0.8))
                .frame(width: 40, height: 40)
                .background(Color.white.opacity(0.10))
                .clipShape(Circle())
                .frame(width: 56, height: 56)      // bigger tap target than the circle
                .contentShape(Rectangle())
                .opacity(showControls ? 1 : 0.25)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close bedside mode")
    }

    // MARK: Helpers

    private var displayName: String {
        partnerName.isEmpty || partnerName == "Them" ? "Their sky" : partnerName
    }

    private func clock(_ date: Date, tz: TimeZone, ampm: Bool = false) -> String {
        let f = DateFormatter()
        f.dateFormat = use24h ? "HH:mm" : (ampm ? "h:mm a" : "h:mm")
        f.timeZone = tz
        return f.string(from: date)
    }

    /// What it probably is for them right now.
    private func dayPart(_ now: Date) -> String {
        var cal = Calendar.current
        cal.timeZone = herTimeZone
        switch cal.component(.hour, from: now) {
        case 22...23, 0..<6: return "Night there"
        case 6..<9:          return "Morning there"
        case 9..<17:         return "Daytime there"
        default:             return "Evening there"
        }
    }

    private func revealControls() {
        withAnimation(.easeOut(duration: 0.2)) { showControls = true }
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.8)) { showControls = false }
        }
    }
}
