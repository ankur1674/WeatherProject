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

// MARK: - NEXT HOUR RAIN BANNER
struct NextHourBanner: View {
    let myMinutes:    [MinuteWeather]?
    let herMinutes:   [MinuteWeather]?
    let myHourly:     [HourlyWeather]
    let herHourly:    [HourlyWeather]
    let myCity:       String
    let herCity:      String
    let partnerName:  String
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var myAccent: Color = Color(hex: "7CB98A")
    @State private var partnerAccent: Color = Color(hex: "FF99BF")

    // Analyse a minute array → smart message
    // Returns nil if nothing notable in the next hour
    private func analyse(_ minutes: [MinuteWeather]?, city: String, isPartner: Bool) -> (message: String, icon: String, urgent: Bool)? {
        guard let mins = minutes, !mins.isEmpty else { return nil }

        let now = Date()
        let future = mins.filter { $0.date >= now }
        guard !future.isEmpty else { return nil }

        let chanceThreshold = 0.30  // 30% chance = worth mentioning

        func isWet(_ m: MinuteWeather) -> Bool {
            m.precipitationChance >= chanceThreshold
        }

        let isRainingNow = isWet(future.first!)

        if isRainingNow {
            // Find when it stops
            if let stopIdx = future.firstIndex(where: { !isWet($0) }) {
                let minsUntilStop = Calendar.current.dateComponents([.minute], from: now, to: future[stopIdx].date).minute ?? 0
                if minsUntilStop > 0 {
                    return ("Rain stopping in \(minsUntilStop) min in \(city)", "cloud.drizzle.fill", false)
                }
            }
            return ("It's raining now in \(city)", "cloud.rain.fill", false)
        } else {
            // Find when it starts
            if let startIdx = future.firstIndex(where: { isWet($0) }) {
                let minsUntilStart = Calendar.current.dateComponents([.minute], from: now, to: future[startIdx].date).minute ?? 0
                if minsUntilStart <= 60 && minsUntilStart > 0 {
                    let urgency = minsUntilStart <= 10
                    if isPartner {
                        return ("Rain in \(minsUntilStart) min in \(city) — heads up for \(partnerName)!", "cloud.rain.fill", urgency)
                    } else {
                        return ("Rain starting in \(minsUntilStart) min where you are", "cloud.rain.fill", urgency)
                    }
                }
            }
        }
        return nil
    }

    // Analyse hourly data — rain coming in next 3 hours
    private func analyseHourly(_ hourly: [HourlyWeather], city: String, isPartner: Bool) -> (message: String, icon: String, urgent: Bool)? {
        let now = Date().timeIntervalSince1970
        let next3hrs = hourly.filter { $0.dt >= now && $0.dt <= now + 10800 }
        guard !next3hrs.isEmpty else { return nil }

        guard let rainyHour = next3hrs.first(where: { ($0.pop ?? 0) >= 0.50 }) else { return nil }

        let minsAway  = Int((rainyHour.dt - now) / 60)
        let hoursAway = minsAway / 60
        let minsRem   = minsAway % 60
        let timeLabel: String
        if hoursAway >= 1 && minsRem > 0 {
            timeLabel = "~\(hoursAway)h \(minsRem)m"
        } else if hoursAway >= 1 {
            timeLabel = "~\(hoursAway)h"
        } else {
            timeLabel = "\(minsAway) min"
        }

        // Sum precip across the first rainy block (up to 3h) for an amount estimate
        let rainyHours = next3hrs.filter { ($0.pop ?? 0) >= 0.50 }
        let totalMm = rainyHours.compactMap { $0.precip_mm }.reduce(0, +)
        let amountSuffix = totalMm >= 0.5 ? " (~\(String(format: "%.1g", totalMm))mm)" : ""

        let urgent = minsAway <= 15
        if isPartner {
            return ("Rain in \(timeLabel) in \(city)\(amountSuffix) — heads up for \(partnerName)!", "cloud.rain.fill", urgent)
        } else {
            return ("Rain in \(timeLabel) where you are\(amountSuffix)", "cloud.rain.fill", urgent)
        }
    }

    var body: some View {
        // Minute forecast — precise next 60 mins
        let myMinInfo  = analyse(myMinutes,  city: myCity,  isPartner: false)
        let herMinInfo = analyse(herMinutes, city: herCity, isPartner: true)
        // Hourly fallback — next 3 hours if minute says clear
        let myHrInfo  = myMinInfo  == nil ? analyseHourly(myHourly,  city: myCity,  isPartner: false) : nil
        let herHrInfo = herMinInfo == nil ? analyseHourly(herHourly, city: herCity, isPartner: true)  : nil

        let myInfo  = myMinInfo  ?? myHrInfo
        let herInfo = herMinInfo ?? herHrInfo

        VStack(spacing: 8) {
            if let info = herInfo {
                rainRow(message: info.message, icon: info.icon, urgent: info.urgent, accent: partnerAccent)
            }
            if let info = myInfo {
                rainRow(message: info.message, icon: info.icon, urgent: info.urgent, accent: myAccent)
            }
        }
        .frame(height: (myInfo == nil && herInfo == nil) ? 0 : nil)
        .clipped()
    }

    @ViewBuilder
    private func rainRow(message: String, icon: String, urgent: Bool, accent: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(accent)
                .frame(width: 24)
            Text(message)
                .font(.system(size: 13, weight: urgent ? .bold : .medium, design: .rounded))
                .foregroundColor(.white.opacity(urgent ? 1.0 : 0.85))
                .lineLimit(2)
            Spacer()
            if urgent {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(accent.opacity(0.8))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(accent.opacity(urgent ? 0.18 : 0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(accent.opacity(urgent ? 0.5 : 0.25), lineWidth: 1)
                )
        )
    }
}

// MARK: - DISTANCE PILL
struct DistancePill: View {
    let label: String
    let onTap: () -> Void
    @State private var pulse = false
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    private var heartColor: Color {
        Color(hex: partnerAccentHex)
    }

    var body: some View {
        HStack(spacing: 8) {
            // Pulsing heartbeat dot
            ZStack {
                Circle()
                    .fill(heartColor.opacity(0.35))
                    .frame(width: 16, height: 16)
                    .scaleEffect(pulse ? 1.8 : 1)
                    .opacity(pulse ? 0 : 0.5)
                Circle()
                    .fill(LinearGradient(
                        gradient: Gradient(colors: [heartColor, Color(hex: myAccentHex)]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(width: 8, height: 8)
            }
            .onAppear {
                withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) {
                    pulse = true
                }
            }

            Text(label)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
                .fixedSize()

            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.white.opacity(0.75))
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(hex: myAccentHex).opacity(0.2),
                    Color(hex: partnerAccentHex).opacity(0.2)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(
            Capsule()
                .stroke(
                    LinearGradient(
                        gradient: Gradient(colors: [
                            Color(hex: myAccentHex).opacity(0.6),
                            Color(hex: partnerAccentHex).opacity(0.6)
                        ]),
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.5
                )
        )
        .clipShape(Capsule())
        .onTapGesture { onTap() }
    }
}

// MARK: - SKELETON LOADING
struct LocatingCard: View {
    @State private var pulse = false
    @AppStorage("myAccentColorHex") private var myAccentHex = "7CB98A"
    @State private var myAccent: Color = Color(hex: "7CB98A")
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "location.fill")
                .font(.system(size: 36, weight: .thin))
                .foregroundColor(myAccent.opacity(pulse ? 1.0 : 0.4))
                .animation(.easeInOut(duration: 1.0).repeatForever(), value: pulse)
                .onAppear { pulse = true }
            VStack(spacing: 6) {
                Text("Finding your location…")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("Please allow location access when prompted.")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.45))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            // CLLocationButton — guaranteed to show system prompt on tap
            LocationPermissionButton()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(myAccent.opacity(0.15), lineWidth: 1))
        .onAppear { myAccent = Color(hex: myAccentHex) }
        .onChange(of: myAccentHex) { myAccent = Color(hex: $0) }
    }
}

import CoreLocationUI
struct LocationPermissionButton: UIViewRepresentable {
    func makeUIView(context: Context) -> CLLocationButton {
        let button = CLLocationButton()
        button.label = .currentLocation
        button.icon = .arrowFilled
        button.cornerRadius = 12
        button.fontSize = 16
        button.addTarget(context.coordinator, action: #selector(Coordinator.tapped), for: .touchUpInside)
        return button
    }
    func updateUIView(_ uiView: CLLocationButton, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }
    class Coordinator: NSObject {
        @objc func tapped() {
            // CLLocationButton automatically requests permission when tapped
            // No additional code needed — iOS shows the prompt automatically
        }
    }
}

struct NoPartnerCityCard: View {
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"
    @State private var partnerAccent: Color = Color(hex: "FF99BF")
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "location.magnifyingglass")
                .font(.system(size: 36, weight: .thin))
                .foregroundColor(partnerAccent.opacity(0.7))
            VStack(spacing: 6) {
                Text("Where's your person?")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("Search for their city to see their weather alongside yours.")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.45))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(partnerAccent.opacity(0.15), lineWidth: 1))
        .onAppear { partnerAccent = Color(hex: partnerAccentHex) }
        .onChange(of: partnerAccentHex) { partnerAccent = Color(hex: $0) }
    }
}


// MARK: - ERROR RETRY CARD
struct ErrorRetryCard: View {
    let error:     String
    let isRetrying: Bool
    let onRetry:   () -> Void

    private let icons: [String: String] = [
        "No internet":    "wifi.slash",
        "timed out":      "clock.badge.xmark",
        "API key":        "key.slash",
        "not found":      "location.slash",
        "Too many":       "exclamationmark.arrow.circlepath",
    ]

    private var sfIcon: String {
        for (k, v) in icons { if error.lowercased().contains(k.lowercased()) { return v } }
        return "cloud.slash.fill"
    }

    var body: some View {
        VStack(spacing: 20) {
            // Icon
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.06))
                    .frame(width: 64, height: 64)
                Image(systemName: sfIcon)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
            }

            VStack(spacing: 6) {
                Text("Couldn\'t load weather")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.85))
                Text(error)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
                    .multilineTextAlignment(.center)
            }

            // Retry button
            Button(action: {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onRetry()
            }) {
                HStack(spacing: 8) {
                    if isRetrying {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.white)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .bold))
                    }
                    Text(isRetrying ? "Retrying…" : "Try Again")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(isRetrying ? 0.08 : 0.14))
                        .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
                )
            }
            .buttonStyle(.plain)
            .disabled(isRetrying)
            .animation(.easeInOut(duration: 0.2), value: isRetrying)
        }
        .padding(.vertical, 36)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
}

struct SkeletonHeroCard: View {
    @State private var shimmer = false

    var body: some View {
        VStack(spacing: 0) {
            skeletonRow()
            Divider().background(Color.white.opacity(0.06))
            skeletonRow()
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(Color.white.opacity(0.08), lineWidth: 1))
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                shimmer = true
            }
        }
    }

    @ViewBuilder func skeletonRow() -> some View {
        HStack(spacing: 16) {
            // Icon placeholder
            Circle()
                .fill(Color.white.opacity(shimmer ? 0.12 : 0.05))
                .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white.opacity(shimmer ? 0.12 : 0.05))
                    .frame(width: 90, height: 9)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white.opacity(shimmer ? 0.09 : 0.04))
                    .frame(width: 60, height: 9)
            }
            Spacer()
            // Temp placeholder
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(shimmer ? 0.15 : 0.06))
                .frame(width: 70, height: 50)
        }
        .padding(.horizontal, 20).padding(.vertical, 18)
    }
}
