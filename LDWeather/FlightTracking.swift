import Foundation
import SwiftUI
import UIKit
import ActivityKit
import Combine

// MARK: - LIVE FLIGHT TRACKING (premium)
// The Visit card's flight, looked up through the OurSky flight worker
// (flight-worker/, FlightAware AeroAPI), plus a travel-day Live Activity
// that the worker keeps updated with APNs pushes while the app is closed.

enum FlightConfig {
    /// Set after deploying flight-worker (`npx wrangler deploy` prints it).
    static let workerURL = "https://oursky-flights.ankurdeshpande10-df5.workers.dev"
    /// Must equal the worker's APP_TOKEN secret.
    static let appToken = "PASTE_APP_TOKEN"

    static var isConfigured: Bool { !workerURL.contains("PASTE") && !appToken.contains("PASTE") }

    /// Debug builds from Xcode get sandbox push tokens; TestFlight and App Store use production.
    static var sandboxPush: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
}

// MARK: Model (matches normalizeFA() in the worker)
struct FlightAirport: Codable, Hashable {
    let code: String
    let city: String
    let name: String
    let tz: String
}

struct FlightInfo: Codable, Hashable {
    let ident: String
    let faFlightId: String
    let airline: String
    let origin: FlightAirport
    let destination: FlightAirport
    let depSched: Double?
    let depEst: Double?
    let depActual: Double?
    let arrSched: Double?
    let arrEst: Double?
    let arrActual: Double?
    let gateDep: String?
    let gateArr: String?
    let termDep: String?
    let termArr: String?
    let baggage: String?
    let status: String
    let phase: String
    let progress: Int
    let delayMin: Int

    var depTime: Double { depActual ?? depEst ?? depSched ?? 0 }
    var arrTime: Double { arrActual ?? arrEst ?? arrSched ?? 0 }

    var state: FlightActivityAttributes.ContentState {
        .init(phase: phase, status: status, depTime: depTime, arrTime: arrTime,
              gateDep: gateDep, gateArr: gateArr, termDep: termDep,
              progress: progress, delayMin: delayMin, updatedAt: Date().timeIntervalSince1970)
    }

    var attributes: FlightActivityAttributes {
        .init(faFlightId: faFlightId, ident: ident,
              originCode: origin.code, originCity: origin.city, originTZ: origin.tz,
              destCode: destination.code, destCity: destination.city, destTZ: destination.tz)
    }
}

struct FlightLookup: Decodable {
    let state: String            // found, not_found, too_early
    let flight: FlightInfo?
    let availableFrom: Double?
}

// MARK: Service
@MainActor
final class FlightService: ObservableObject {
    static let shared = FlightService()

    enum Status: Equatable {
        case idle, loading
        case found(FlightInfo)
        case tooEarly(Date)
        case notFound
        case failed
    }

    @Published private(set) var status: Status = .idle
    private var loadedKey = ""
    private var loadedAt = Date.distantPast

    /// Looks the flight up (the worker caches for 10 minutes too). `force` skips the 5-minute app cache.
    func load(ident: String, day: String, force: Bool = false) async {
        guard FlightConfig.isConfigured, !ident.isEmpty, !day.isEmpty else { status = .idle; return }
        let key = "\(ident)|\(day)"
        if !force, key == loadedKey, Date().timeIntervalSince(loadedAt) < 300, status != .failed { return }
        if key != loadedKey { status = .loading }
        loadedKey = key

        var comps = URLComponents(string: FlightConfig.workerURL + "/v1/flight")
        comps?.queryItems = [URLQueryItem(name: "ident", value: ident.replacingOccurrences(of: " ", with: "")),
                             URLQueryItem(name: "date", value: day)]
        guard let url = comps?.url else { status = .failed; return }
        var req = URLRequest(url: url)
        req.setValue(FlightConfig.appToken, forHTTPHeaderField: "X-OurSky-Token")
        req.timeoutInterval = 15
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { status = .failed; return }
            let r = try JSONDecoder().decode(FlightLookup.self, from: data)
            switch r.state {
            case "found":
                if let f = r.flight {
                    status = .found(f)
                    FlightLiveActivity.update(with: f)
                } else { status = .notFound }
            case "too_early": status = .tooEarly(Date(timeIntervalSince1970: r.availableFrom ?? 0))
            default:          status = .notFound
            }
            loadedAt = Date()
        } catch {
            #if DEBUG
            print("[FlightService] lookup failed: \(error)")
            #endif
            status = .failed
        }
    }
}

// MARK: Live Activity
@MainActor
enum FlightLiveActivity {
    private static var observing: Set<String> = []

    static func activity(for faFlightId: String) -> Activity<FlightActivityAttributes>? {
        Activity<FlightActivityAttributes>.activities.first { $0.attributes.faFlightId == faFlightId && $0.activityState == .active }
    }

    /// Live tracking is offered from 12 hours before departure until the flight is over.
    static func canTrack(_ f: FlightInfo) -> Bool {
        let t = Date().timeIntervalSince1970
        return !f.state.isOver && f.depTime - t < 12 * 3600 && ActivityAuthorizationInfo().areActivitiesEnabled
    }

    static func start(_ f: FlightInfo) {
        guard activity(for: f.faFlightId) == nil else { return }
        do {
            let content = ActivityContent(state: f.state, staleDate: Date().addingTimeInterval(45 * 60))
            let activity = try Activity.request(attributes: f.attributes, content: content, pushType: .token)
            observe(activity)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            #if DEBUG
            print("[FlightLiveActivity] start failed: \(error)")
            #endif
        }
    }

    static func stop(_ faFlightId: String) {
        guard let activity = activity(for: faFlightId) else { return }
        Task {
            if let token = activity.pushToken { await unregister(token: token.hexString) }
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Fresh data from the app (e.g. the card reloaded) refreshes the Live Activity directly too.
    static func update(with f: FlightInfo) {
        guard let activity = activity(for: f.faFlightId) else { return }
        Task { await activity.update(ActivityContent(state: f.state, staleDate: Date().addingTimeInterval(45 * 60))) }
    }

    /// Re-attach token observers after a relaunch (tokens can change).
    static func resumeObserving() {
        for activity in Activity<FlightActivityAttributes>.activities where activity.activityState == .active {
            observe(activity)
        }
    }

    private static func observe(_ activity: Activity<FlightActivityAttributes>) {
        guard !observing.contains(activity.id) else { return }
        observing.insert(activity.id)
        let flightId = activity.attributes.faFlightId
        Task {
            for await data in activity.pushTokenUpdates {
                await register(token: data.hexString, faFlightId: flightId)
            }
        }
    }

    private static func register(token: String, faFlightId: String) async {
        await send(method: "POST", body: ["faFlightId": faFlightId, "pushToken": token, "sandbox": FlightConfig.sandboxPush])
    }

    private static func unregister(token: String) async {
        await send(method: "DELETE", body: ["pushToken": token])
    }

    private static func send(method: String, body: [String: Any]) async {
        guard FlightConfig.isConfigured, let url = URL(string: FlightConfig.workerURL + "/v1/track") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(FlightConfig.appToken, forHTTPHeaderField: "X-OurSky-Token")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        _ = try? await URLSession.shared.data(for: req)
    }
}

private extension Data {
    var hexString: String { map { String(format: "%02x", $0) }.joined() }
}

// MARK: - Visit card row (premium)
struct FlightStatusRow: View {
    let ident: String
    let day: String
    let accent: Color

    @ObservedObject private var service = FlightService.shared
    @AppStorage("use24HourClock") private var use24h = false
    @State private var tracking = false

    var body: some View {
        Group {
            switch service.status {
            case .found(let f):
                found(f)
            case .tooEarly(let from):
                line(icon: "airplane", "\(ident) · live status from \(from.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))")
            case .notFound:
                line(icon: "airplane", "Couldn't find \(ident) on that day. Check the number and the visit date.")
            case .failed:
                line(icon: "wifi.exclamationmark", "\(ident) · couldn't load flight status right now. It'll retry next time you open the app.")
            case .loading, .idle:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(.white)
                    Text("Looking up \(ident)…")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.6))
                }
            }
        }
        .task(id: "\(ident)|\(day)") {
            FlightLiveActivity.resumeObserving()
            await service.load(ident: ident, day: day)
            refreshTracking()
        }
    }

    private func found(_ f: FlightInfo) -> some View {
        let s = f.state
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "airplane")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(accent)
                Text(f.ident)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text(s.label)
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundColor(.black)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(toneColor(s.tone))
                    .clipShape(Capsule())
                Spacer(minLength: 0)
                if let gate = f.gateDep, !s.isOver {
                    Text("Gate \(gate)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.75))
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                endpoint(f.origin.code, flightClock(f.depTime, tz: f.origin.tz, use24h: use24h), lead: true)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12)).frame(height: 3)
                    GeometryReader { g in
                        Capsule().fill(accent).frame(width: g.size.width * CGFloat(f.progress) / 100, height: 3)
                    }
                    .frame(height: 3)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 4)
                endpoint(f.destination.code, flightClock(f.arrTime, tz: f.destination.tz, use24h: use24h), lead: false)
            }

            if FlightLiveActivity.canTrack(f) || tracking {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    if tracking { FlightLiveActivity.stop(f.faFlightId) } else { FlightLiveActivity.start(f) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { refreshTracking() }
                } label: {
                    Label(tracking ? "Tracking on your Lock Screen · Stop" : "Track live on Lock Screen",
                          systemImage: tracking ? "checkmark.circle.fill" : "dot.radiowaves.left.and.right")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundColor(tracking ? .white.opacity(0.8) : .black)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(tracking ? Color.white.opacity(0.12) : accent)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func endpoint(_ code: String, _ time: String, lead: Bool) -> some View {
        VStack(alignment: lead ? .leading : .trailing, spacing: 1) {
            Text(code)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            Text(time)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.7))
        }
    }

    private func line(icon: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(accent)
            Text(text)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func refreshTracking() {
        if case .found(let f) = service.status { tracking = FlightLiveActivity.activity(for: f.faFlightId) != nil }
    }

    private func toneColor(_ tone: Int) -> Color {
        switch tone {
        case 1:  return .orange
        case 2:  return Color(red: 1, green: 0.4, blue: 0.4)
        case 3:  return Color(red: 0.45, green: 0.78, blue: 1.0)
        default: return Color(red: 0.55, green: 0.9, blue: 0.65)
        }
    }
}
