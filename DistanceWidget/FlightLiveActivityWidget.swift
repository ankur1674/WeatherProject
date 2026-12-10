import ActivityKit
import WidgetKit
import SwiftUI

// MARK: - FLIGHT LIVE ACTIVITY
// Travel-day flight on the Lock Screen and in the Dynamic Island. Started from the
// Visit card; kept current by the flight worker's APNs pushes (FlightActivityAttributes).

private let flightInk    = Color(red: 0.92, green: 0.92, blue: 0.98)
private let flightAccent = Color(red: 1.00, green: 0.60, blue: 0.75)

private func toneColor(_ tone: Int) -> Color {
    switch tone {
    case 1:  return .orange
    case 2:  return Color(red: 1, green: 0.4, blue: 0.4)
    case 3:  return Color(red: 0.45, green: 0.78, blue: 1.0)
    default: return Color(red: 0.55, green: 0.9, blue: 0.65)
    }
}

private func use24h() -> Bool {
    UserDefaults(suiteName: "group.com.ankur.LDWeather")?.bool(forKey: "use24HourClock") ?? false
}

struct FlightLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FlightActivityAttributes.self) { context in
            FlightLockScreenView(attrs: context.attributes, state: context.state)
                .activityBackgroundTint(Color(red: 0.05, green: 0.06, blue: 0.14).opacity(0.92))
                .activitySystemActionForegroundColor(flightInk)
        } dynamicIsland: { context in
            let a = context.attributes, s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a.originCode).font(.system(size: 20, weight: .bold, design: .rounded))
                        Text(flightClock(s.depTime, tz: a.originTZ, use24h: use24h()))
                            .font(.system(size: 12, weight: .medium, design: .rounded)).opacity(0.75)
                    }
                    .foregroundColor(flightInk)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(a.destCode).font(.system(size: 20, weight: .bold, design: .rounded))
                        Text(flightClock(s.arrTime, tz: a.destTZ, use24h: use24h()))
                            .font(.system(size: 12, weight: .medium, design: .rounded)).opacity(0.75)
                    }
                    .foregroundColor(flightInk)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        Text(a.ident).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(flightInk)
                        Text(s.label).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(toneColor(s.tone))
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        FlightProgressBar(progress: s.progress, tone: s.tone)
                        if let gate = s.gateDep, !s.inAir, !s.isOver {
                            Text("Gate \(gate)\(s.termDep.map { " · Terminal \($0)" } ?? "")")
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundColor(flightInk.opacity(0.7))
                        }
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                Image(systemName: s.inAir ? "airplane" : "airplane.departure")
                    .foregroundColor(flightAccent)
            } compactTrailing: {
                Text(s.shortLabel)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(toneColor(s.tone))
            } minimal: {
                Image(systemName: "airplane").foregroundColor(toneColor(s.tone))
            }
            .keylineTint(flightAccent)
        }
    }
}

struct FlightLockScreenView: View {
    let attrs: FlightActivityAttributes
    let state: FlightActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "airplane")
                    .foregroundColor(flightAccent)
                Text(attrs.ident)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(flightInk)
                Text(state.label)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundColor(.black)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(toneColor(state.tone))
                    .clipShape(Capsule())
                Spacer(minLength: 0)
                Text("OURSKY")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.5)
                    .foregroundColor(flightInk.opacity(0.45))
            }

            HStack(alignment: .center, spacing: 10) {
                endpoint(attrs.originCode, attrs.originCity, flightClock(state.depTime, tz: attrs.originTZ, use24h: use24h()), lead: true)
                FlightProgressBar(progress: state.progress, tone: state.tone)
                endpoint(attrs.destCode, attrs.destCity, flightClock(state.arrTime, tz: attrs.destTZ, use24h: use24h()), lead: false)
            }

            HStack {
                if let gate = state.gateDep, !state.inAir, !state.isOver {
                    Text("Gate \(gate)\(state.termDep.map { " · Terminal \($0)" } ?? "")")
                } else if state.isOver, let gate = state.gateArr {
                    Text("Arrival gate \(gate)")
                }
                Spacer(minLength: 0)
                Text("Updated \(Date(timeIntervalSince1970: state.updatedAt), style: .time)")
            }
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundColor(flightInk.opacity(0.6))
        }
        .padding(16)
    }

    private func endpoint(_ code: String, _ city: String, _ time: String, lead: Bool) -> some View {
        VStack(alignment: lead ? .leading : .trailing, spacing: 1) {
            Text(code)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundColor(flightInk)
            Text(time)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(flightInk.opacity(0.85))
            if !city.isEmpty {
                Text(city)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundColor(flightInk.opacity(0.5))
                    .lineLimit(1)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct FlightProgressBar: View {
    let progress: Int
    let tone: Int

    var body: some View {
        GeometryReader { g in
            let x = g.size.width * CGFloat(max(0, min(100, progress))) / 100
            ZStack(alignment: .leading) {
                Capsule().fill(flightInk.opacity(0.15)).frame(height: 3)
                Capsule().fill(toneColor(tone)).frame(width: x, height: 3)
                Image(systemName: "airplane")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(flightInk)
                    .offset(x: max(0, min(g.size.width - 14, x - 7)))
            }
            .frame(height: g.size.height)
        }
        .frame(height: 16)
    }
}
