import SwiftUI

// First-launch interaction guide. A single frosted card over the dimmed app —
// no arrow clutter — that teaches the gestures which reveal the hidden detail
// pages (tap a card, tap the distance to swap, tap the icon for AI, press & hold
// to customize). Shown once; re-openable from Settings.
struct WelcomeGuideView: View {
    let accent: Color
    let onDismiss: () -> Void

    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Hint: Identifiable {
        let id = UUID()
        let icon: String
        let tint: Color
        let title: String
        let subtitle: String
    }

    private var hints: [Hint] {
        [
            Hint(icon: "hand.tap.fill", tint: accent,
                 title: "Tap any card",
                 subtitle: "Opens the full view — sun & moon arcs, air quality, hourly and more."),
            Hint(icon: "arrow.left.arrow.right", tint: Color(red: 0.45, green: 0.78, blue: 1.0),
                 title: "Tap the distance",
                 subtitle: "Flips whose city sits on top."),
            Hint(icon: "sparkles", tint: Color(red: 0.65, green: 0.35, blue: 1.0),
                 title: "Tap the weather icon",
                 subtitle: "Get an AI vibe check on the day."),
            Hint(icon: "hand.point.up.left.fill", tint: Color(red: 0.95, green: 0.72, blue: 0.32),
                 title: "Press & hold the dashboard",
                 subtitle: "Rearrange or hide cards to make it yours."),
        ]
    }

    var body: some View {
        ZStack {
            // Dimmed, blurred backdrop over the live app
            Rectangle()
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .ignoresSafeArea()
            Color.black.opacity(0.35).ignoresSafeArea()

            card
                .padding(.horizontal, 22)
                .scaleEffect(appeared ? 1 : 0.92)
                .opacity(appeared ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) { appeared = true }
        }
    }

    private var card: some View {
        VStack(spacing: 20) {
            TapRippleHero(accent: accent, animate: !reduceMotion)
                .frame(height: 92)
                .padding(.top, 6)

            VStack(spacing: 7) {
                Text("The good stuff is inside")
                    .font(.system(size: 25, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                Text("A quick note on where things hide.")
                    .font(.system(size: 14, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
            }

            VStack(spacing: 12) {
                ForEach(Array(hints.enumerated()), id: \.element.id) { index, hint in
                    hintRow(hint)
                        .opacity(appeared ? 1 : 0)
                        .offset(y: appeared ? 0 : 14)
                        .animation(.spring(response: 0.5, dampingFraction: 0.85)
                                    .delay(0.12 + Double(index) * 0.07), value: appeared)
                }
            }

            Button(action: {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onDismiss()
            }) {
                Text("Got it")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        LinearGradient(colors: [accent, accent.opacity(0.7)],
                                       startPoint: .leading, endPoint: .trailing)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: accent.opacity(0.4), radius: 14, y: 6)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)

            Text("Reopen anytime from Settings")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.58))
        }
        .padding(24)
        .background(.ultraThinMaterial)
        .environment(\.colorScheme, .dark)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(
                    LinearGradient(colors: [accent.opacity(0.5), .white.opacity(0.08)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.4), radius: 30, y: 12)
    }

    private func hintRow(_ hint: Hint) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(hint.tint.opacity(0.16))
                    .frame(width: 44, height: 44)
                Image(systemName: hint.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(hint.tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(hint.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                Text(hint.subtitle)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundColor(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

// Looping tap-ripple over a small card silhouette — communicates "tap to explore"
// without a single arrow.
private struct TapRippleHero: View {
    let accent: Color
    let animate: Bool
    @State private var pulse = false

    var body: some View {
        ZStack {
            // Card silhouette
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.ultraThinMaterial)
                .environment(\.colorScheme, .dark)
                .frame(width: 150, height: 74)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(accent.opacity(0.25), lineWidth: 1)
                )
                .overlay(
                    VStack(alignment: .leading, spacing: 6) {
                        Capsule().fill(.white.opacity(0.18)).frame(width: 54, height: 6)
                        Capsule().fill(.white.opacity(0.10)).frame(width: 82, height: 6)
                        Capsule().fill(.white.opacity(0.08)).frame(width: 40, height: 6)
                    }
                    .padding(.leading, 18), alignment: .leading
                )

            // Expanding ripple rings
            ForEach(0..<2, id: \.self) { i in
                Circle()
                    .stroke(accent.opacity(0.5), lineWidth: 2)
                    .frame(width: 30, height: 30)
                    .scaleEffect(pulse ? 2.2 : 0.6)
                    .opacity(pulse ? 0 : 0.8)
                    .animation(animate ? .easeOut(duration: 1.6).repeatForever(autoreverses: false)
                                            .delay(Double(i) * 0.8) : .default,
                               value: pulse)
                    .offset(x: 34, y: 14)
            }

            // Finger tap glyph
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(.white)
                .shadow(color: accent.opacity(0.6), radius: 8)
                .scaleEffect(pulse ? 0.9 : 1.0)
                .animation(animate ? .easeInOut(duration: 0.8).repeatForever(autoreverses: true) : .default,
                           value: pulse)
                .offset(x: 34, y: 14)
        }
        .onAppear { if animate { pulse = true } }
    }
}
