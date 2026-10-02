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

// MARK: - ONBOARDING
// MARK: - ONBOARDING
// MARK: - ONBOARDING  (7 steps)
struct OnboardingView: View {
    @ObservedObject var weatherService: WeatherService
    @Binding var mySearchQuery:  String
    @Binding var herSearchQuery: String
    let onDone: () -> Void

    @AppStorage("myName")           private var myName           = "Me"
    @AppStorage("partnerName")      private var partnerName      = "Them"
    @AppStorage("myAccentColorHex") private var myAccentHex      = "7CB98A"
    @AppStorage("partnerAccentHex") private var partnerAccentHex = "FF99BF"

    @State private var step      = 0
    @State private var direction = 1

    // Onboarding step 4 is the pair-code screen; skip it while partner-location
    // sharing is hidden (the screen's code stays, it's just never navigated to).
    private var visibleSteps: [Int] {
        FeatureFlags.partnerLocationSharing ? [0, 1, 2, 3, 4, 5, 6] : [0, 1, 2, 3, 5, 6]
    }
    private func advance() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        var next = step + 1
        if next == 4 && !FeatureFlags.partnerLocationSharing { next = 5 }
        withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) { direction = 1; step = next }
    }
    private func back() {
        guard step > 0 else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        var prev = step - 1
        if prev == 4 && !FeatureFlags.partnerLocationSharing { prev = 3 }
        withAnimation(.spring(response: 0.48, dampingFraction: 0.82)) { direction = -1; step = prev }
    }

    var body: some View {
        ZStack {
            OBBackground(step: step, myHex: myAccentHex, herHex: partnerAccentHex)

            ZStack {
                switch step {
                case 0:
                    OBWelcomeScreen(myHex: myAccentHex, herHex: partnerAccentHex, onNext: advance)
                        .obSlide(direction).id("s0")
                case 1:
                    OBFeatureCarousel(myHex: myAccentHex, herHex: partnerAccentHex, onBack: back, onNext: advance)
                        .obSlide(direction).id("s1")
                case 2:
                    OBYourStep(myAccentHex: $myAccentHex, partnerAccentHex: $partnerAccentHex,
                               weatherService: weatherService, searchQuery: $mySearchQuery,
                               onBack: back, onNext: { name in myName = name; advance() })
                        .obSlide(direction).id("s2")
                case 3:
                    OBTheirStep(myAccentHex: $myAccentHex, partnerAccentHex: $partnerAccentHex,
                                weatherService: weatherService, searchQuery: $herSearchQuery,
                                onBack: back, onNext: { name in partnerName = name; advance() })
                        .obSlide(direction).id("s3")
                case 4:
                    OBPairCodeStep(myHex: myAccentHex, herHex: partnerAccentHex, onBack: back, onNext: advance)
                        .obSlide(direction).id("s4")
                case 5:
                    OBPermissionsStep(myHex: myAccentHex, herHex: partnerAccentHex, onBack: back, onNext: advance)
                        .obSlide(direction).id("s5")
                default:
                    OBReadyScreen(myName: myName, partnerName: partnerName,
                                  myHex: myAccentHex, herHex: partnerAccentHex,
                                  onDone: { withAnimation(.easeOut(duration: 0.6)) { onDone() } })
                        .obSlide(direction).id("s6")
                }
            }

            // Progress capsules
            VStack {
                Spacer()
                HStack(spacing: 5) {
                    let activeIndex = visibleSteps.firstIndex(of: step) ?? 0
                    ForEach(visibleSteps.indices, id: \.self) { i in
                        Capsule()
                            .fill(i <= activeIndex ? Color.white : Color.white.opacity(0.18))
                            .frame(width: i == activeIndex ? 24 : 5, height: 5)
                            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: step)
                    }
                }
                .padding(.bottom, 50)
            }
        }
        .ignoresSafeArea(.keyboard)
        .preferredColorScheme(.dark)
    }
}

private extension View {
    func obSlide(_ dir: Int) -> some View {
        transition(.asymmetric(
            insertion: .move(edge: dir > 0 ? .trailing : .leading).combined(with: .opacity),
            removal:   .move(edge: dir > 0 ? .leading  : .trailing).combined(with: .opacity)
        ))
    }
}

// MARK: - ONBOARDING BACKGROUND
struct OBBackground: View {
    let step: Int
    let myHex: String
    let herHex: String
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            // Vibrant sky gradient instead of dark navy
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.15, green: 0.55, blue: 0.95),  // Bright sky blue
                    Color(red: 0.90, green: 0.45, blue: 0.75)   // Sunset pink
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ).ignoresSafeArea()

            TimelineView(.animation(minimumInterval: 1/30, paused: scenePhase != .active)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                Canvas { ctx, size in
                    guard scenePhase == .active else { return }
                    let x1 = size.width  * (0.25 + 0.10 * sin(t * 0.22))
                    let y1 = size.height * (0.20 + 0.08 * cos(t * 0.18))
                    ctx.fill(Path(ellipseIn: CGRect(x: x1-200, y: y1-160, width: 400, height: 320)),
                             with: .radialGradient(
                                Gradient(colors: [Color(hex: myHex).opacity(0.32), .clear]),
                                center: .init(x: x1, y: y1), startRadius: 0, endRadius: 220))
                    let x2 = size.width  * (0.72 + 0.08 * cos(t * 0.25))
                    let y2 = size.height * (0.68 + 0.07 * sin(t * 0.28))
                    ctx.fill(Path(ellipseIn: CGRect(x: x2-180, y: y2-180, width: 360, height: 360)),
                             with: .radialGradient(
                                Gradient(colors: [Color(hex: herHex).opacity(0.26), .clear]),
                                center: .init(x: x2, y: y2), startRadius: 0, endRadius: 210))
                    let x3 = size.width  * (0.50 + 0.05 * sin(t * 0.15 + 1))
                    let y3 = size.height * (0.45 + 0.04 * cos(t * 0.20 + 2))
                    ctx.fill(Path(ellipseIn: CGRect(x: x3-110, y: y3-110, width: 220, height: 220)),
                             with: .radialGradient(
                                Gradient(colors: [Color(hex: myHex).opacity(0.10), Color(hex: herHex).opacity(0.07), .clear]),
                                center: .init(x: x3, y: y3), startRadius: 0, endRadius: 130))
                }
            }
            .ignoresSafeArea()

            Canvas { ctx, size in
                let stars: [(CGFloat,CGFloat,CGFloat,Double)] = [
                    (0.07,0.05,1.3,0.8),(0.91,0.08,1.0,0.5),(0.19,0.17,1.6,0.9),
                    (0.74,0.13,1.2,0.6),(0.43,0.03,1.4,0.85),(0.62,0.21,0.9,0.4),
                    (0.87,0.34,1.1,0.7),(0.11,0.41,1.5,0.5),(0.54,0.07,1.7,0.95),
                    (0.33,0.27,1.0,0.6),(0.79,0.47,1.3,0.8),(0.04,0.57,1.2,0.4),
                    (0.93,0.61,0.9,0.7),(0.47,0.71,1.4,0.55),(0.23,0.81,1.1,0.9),
                    (0.69,0.77,1.6,0.65),(0.37,0.89,1.0,0.8),(0.84,0.87,1.3,0.45),
                    (0.15,0.93,0.8,0.6),(0.58,0.95,1.1,0.75),(0.28,0.52,0.9,0.5),
                ]
                for (fx,fy,r,op) in stars {
                    ctx.fill(Path(ellipseIn: CGRect(x:fx*size.width-r, y:fy*size.height-r, width:r*2, height:r*2)),
                             with: .color(.white.opacity(op)))
                }
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - STEP 0: WELCOME
struct OBWelcomeScreen: View {
    let myHex: String
    let herHex: String
    let onNext: () -> Void

    @State private var appeared  = false
    @State private var float     = false
    @State private var pulse1    = false
    @State private var pulse2    = false

    private var myColor:  Color { Color(hex: myHex) }
    private var herColor: Color { Color(hex: herHex) }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            // Globe illustration
            ZStack {
                Circle().stroke(Color.white.opacity(0.05), lineWidth: 1).frame(width: 230, height: 230)
                Circle().stroke(Color.white.opacity(0.03), lineWidth: 1).frame(width: 165, height: 165)
                ForEach([0.28, 0.52, 0.76], id: \.self) { f in
                    Ellipse().stroke(Color.white.opacity(0.04), lineWidth: 0.7)
                        .frame(width: 230, height: 230 * f)
                }
                ForEach([0, 55, 110], id: \.self) { deg in
                    Ellipse().stroke(Color.white.opacity(0.04), lineWidth: 0.7)
                        .frame(width: 46, height: 230).rotationEffect(.degrees(Double(deg)))
                }

                // Glowing arc
                GeometryReader { geo in
                    let c = CGPoint(x: geo.size.width/2, y: geo.size.height/2)
                    Path { p in
                        p.move(to: CGPoint(x: c.x - 58, y: c.y - 36))
                        p.addCurve(to: CGPoint(x: c.x + 54, y: c.y + 38),
                                   control1: CGPoint(x: c.x - 12, y: c.y - 72),
                                   control2: CGPoint(x: c.x + 12, y: c.y + 74))
                    }
                    .stroke(LinearGradient(colors: [myColor.opacity(0.8), herColor.opacity(0.8)],
                                           startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: 1.8, dash: [5, 3]))
                    .opacity(appeared ? 1 : 0)
                    .animation(.easeIn(duration: 1.2).delay(0.8), value: appeared)
                }

                // My dot
                ZStack {
                    Circle().fill(myColor.opacity(0.22)).frame(width: 36, height: 36)
                        .scaleEffect(pulse1 ? 1.8 : 1).opacity(pulse1 ? 0 : 0.6)
                    Circle().fill(myColor).frame(width: 13, height: 13)
                        .shadow(color: myColor.opacity(0.9), radius: 9)
                }
                .offset(x: -58, y: -36)

                // Partner dot
                ZStack {
                    Circle().fill(herColor.opacity(0.22)).frame(width: 36, height: 36)
                        .scaleEffect(pulse2 ? 1.8 : 1).opacity(pulse2 ? 0 : 0.6)
                    Circle().fill(herColor).frame(width: 13, height: 13)
                        .shadow(color: herColor.opacity(0.9), radius: 9)
                }
                .offset(x: 54, y: 38)

                // Floating weather icons
                Image(systemName: "cloud.sun.fill")
                    .font(.system(size: 30)).symbolRenderingMode(.multicolor)
                    .offset(x: 82, y: -72).offset(y: float ? -7 : 7)
                    .opacity(appeared ? 0.75 : 0)
                    .animation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true), value: float)
                    .animation(.easeIn(duration: 0.8).delay(1.0), value: appeared)

                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 24)).symbolRenderingMode(.multicolor)
                    .offset(x: -86, y: 70).offset(y: float ? 6 : -6)
                    .opacity(appeared ? 0.65 : 0)
                    .animation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true).delay(0.5), value: float)
                    .animation(.easeIn(duration: 0.8).delay(1.2), value: appeared)
            }
            .frame(width: 230, height: 230)
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared ? 1 : 0.80)
            .animation(.spring(response: 0.80, dampingFraction: 0.72).delay(0.1), value: appeared)

            Spacer().frame(height: 60)

            VStack(spacing: 18) {
                Text("OurSky")
                    .font(.system(size: 54, weight: .heavy, design: .rounded))
                    .foregroundStyle(LinearGradient(
                        colors: [.white, Color.white.opacity(0.80)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 22)
                    .animation(.spring(response: 0.65, dampingFraction: 0.78).delay(0.35), value: appeared)

                Text("Two cities.\nOne heart.\nOne sky.")
                    .font(.system(size: 20, weight: .light, design: .rounded))
                    .foregroundColor(.white.opacity(0.48))
                    .multilineTextAlignment(.center).lineSpacing(8)
                    .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 14)
                    .animation(.spring(response: 0.65, dampingFraction: 0.8).delay(0.52), value: appeared)
            }

            Spacer().frame(height: 76)

            Button(action: onNext) {
                HStack(spacing: 12) {
                    Text("Get Started")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white.opacity(0.95))
                .frame(maxWidth: .infinity).frame(height: 58)
                .background(
                    LinearGradient(colors: [myColor.opacity(0.85), herColor.opacity(0.75)],
                                   startPoint: .leading, endPoint: .trailing)
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: myColor.opacity(0.45), radius: 26, y: 8)
            }
            .padding(.horizontal, 32)
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 24)
            .animation(.spring(response: 0.65, dampingFraction: 0.8).delay(0.70), value: appeared)

            Spacer()
        }
        .onAppear {
            appeared = true; float = true
            withAnimation(.easeOut(duration: 1.5).repeatForever(autoreverses: false).delay(1.0)) { pulse1 = true }
            withAnimation(.easeOut(duration: 1.5).repeatForever(autoreverses: false).delay(1.7)) { pulse2 = true }
        }
    }
}

// MARK: - STEP 1: FEATURE CAROUSEL
struct OBFeatureData {
    let icon: String
    let bg: [Color]
    let title: String
    let subtitle: String
}

struct OBFeatureCarousel: View {
    let myHex: String
    let herHex: String
    let onBack: () -> Void
    let onNext: () -> Void

    @State private var page     = 0
    @State private var appeared = false

    private var myColor: Color { Color(hex: myHex) }
    private var herColor: Color { Color(hex: herHex) }

    private var features: [OBFeatureData] {[
        .init(icon: "cloud.sun.fill",
              bg: [myColor.opacity(0.35), herColor.opacity(0.25)],
              title: "Both skies, one screen",
              subtitle: "Real-time weather side-by-side so you always know what each other is feeling."),
        .init(icon: "moon.stars.fill",
              bg: [Color(hex: "C9A0FF").opacity(0.35), Color(hex: "FFD966").opacity(0.25)],
              title: "Moon phases & AI vibes",
              subtitle: "Lunar cycles synced across cities, plus AI-written weather messages that capture the mood."),
        .init(icon: "airplane",
              bg: [myColor.opacity(0.3), herColor.opacity(0.3)],
              title: "Transit when it matters",
              subtitle: "A live progress bar appears when one of you is traveling to the other."),
    ]}

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white.opacity(0.45))
                        .padding(10)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                Spacer()
            }
            .padding(.top, 20).padding(.horizontal, 24)

            Spacer().frame(height: 24)

            VStack(spacing: 6) {
                Text("What's inside")
                    .font(.system(size: 30, weight: .bold, design: .rounded)).foregroundColor(.white)
                Text("Three things you'll love.")
                    .font(.system(size: 15, weight: .light, design: .rounded)).foregroundColor(.white.opacity(0.4))
            }
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 10)
            .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.1), value: appeared)
            .padding(.horizontal, 28)

            Spacer().frame(height: 28)

            TabView(selection: $page) {
                ForEach(Array(features.enumerated()), id: \.offset) { i, f in
                    OBFeatureCard(data: f).padding(.horizontal, 24).tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 310)
            .opacity(appeared ? 1 : 0)
            .animation(.easeIn(duration: 0.4).delay(0.2), value: appeared)

            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(i == page ? myColor : Color.white.opacity(0.2))
                        .frame(width: 7, height: 7)
                        .animation(.spring(response: 0.35), value: page)
                }
            }
            .padding(.top, 18)

            Spacer()

            Button(action: onNext) {
                HStack(spacing: 10) {
                    Text(page == 2 ? "Let's set up" : "Next")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white.opacity(0.95))
                .frame(maxWidth: .infinity).frame(height: 58)
                .background(LinearGradient(colors: [myColor, herColor], startPoint: .leading, endPoint: .trailing))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: myColor.opacity(0.38), radius: 22, y: 7)
            }
            .padding(.horizontal, 28).padding(.bottom, 100)
            .opacity(appeared ? 1 : 0).animation(.easeIn(duration: 0.4).delay(0.35), value: appeared)
        }
        .onAppear { appeared = true }
    }
}

struct OBFeatureCard: View {
    let data: OBFeatureData
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 26) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [data.bg[0], data.bg[1], .clear],
                                         center: .center, startRadius: 0, endRadius: 72))
                    .frame(width: 144, height: 144)
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 96, height: 96)
                    .overlay(Circle().stroke(data.bg[0].opacity(0.5), lineWidth: 1.5))
                Image(systemName: data.icon)
                    .font(.system(size: 44)).symbolRenderingMode(.multicolor)
                    .scaleEffect(appeared ? 1 : 0.65)
                    .animation(.spring(response: 0.5, dampingFraction: 0.68).delay(0.1), value: appeared)
            }
            .frame(height: 144)

            VStack(spacing: 10) {
                Text(data.title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.white).multilineTextAlignment(.center)
                Text(data.subtitle)
                    .font(.system(size: 14, weight: .light, design: .rounded))
                    .foregroundColor(.white.opacity(0.45)).multilineTextAlignment(.center)
                    .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(28).frame(maxWidth: .infinity)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
            .stroke(Color.white.opacity(0.09), lineWidth: 1))
        .shadow(color: .black.opacity(0.28), radius: 24, y: 10)
        .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 18)
        .animation(.spring(response: 0.58, dampingFraction: 0.78), value: appeared)
        .onAppear { appeared = true }.onDisappear { appeared = false }
    }
}

// MARK: - STEP 2 & 3: PROFILE STEPS
struct OBYourStep: View {
    @Binding var myAccentHex: String
    @Binding var partnerAccentHex: String
    @ObservedObject var weatherService: WeatherService
    @Binding var searchQuery: String
    let onBack: () -> Void
    let onNext: (String) -> Void
    var body: some View {
        OBInfoStep(isMe: true, myAccentHex: $myAccentHex, partnerAccentHex: $partnerAccentHex,
                   weatherService: weatherService, searchQuery: $searchQuery, onBack: onBack, onNext: onNext)
    }
}

struct OBTheirStep: View {
    @Binding var myAccentHex: String
    @Binding var partnerAccentHex: String
    @ObservedObject var weatherService: WeatherService
    @Binding var searchQuery: String
    let onBack: () -> Void
    let onNext: (String) -> Void
    var body: some View {
        OBInfoStep(isMe: false, myAccentHex: $myAccentHex, partnerAccentHex: $partnerAccentHex,
                   weatherService: weatherService, searchQuery: $searchQuery, onBack: onBack, onNext: onNext)
    }
}

struct OBInfoStep: View {
    let isMe: Bool
    @Binding var myAccentHex: String
    @Binding var partnerAccentHex: String
    @ObservedObject var weatherService: WeatherService
    @Binding var searchQuery: String
    let onBack: () -> Void
    let onNext: (String) -> Void

    @State private var nameDraft        = ""
    @State private var cityDraft        = ""
    @State private var selectedFullCity = ""
    @State private var selectedPlace:   PlaceResult? = nil
    @State private var isLoading        = false
    @State private var appeared         = false
    @State private var avatarBreath     = false
    @State private var validationHint   = ""

    private var accentHex: String { isMe ? myAccentHex : partnerAccentHex }
    private var accent:    Color  { Color(hex: accentHex) }
    private let swatches = [
        ("7CB98A","Sage"),("5E8C6A","Moss"),("E9C46A","Gold"),
        ("FF99BF","Rose"),("E07A5F","Terra"),("73C7FF","Sky"),
    ]
    private var initials: String {
        nameDraft.trimmingCharacters(in: .whitespaces)
            .components(separatedBy: " ").compactMap { $0.first.map(String.init) }
            .prefix(2).joined().uppercased()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                // Nav
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white.opacity(0.45))
                            .padding(10)
                            .background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    Spacer()
                }
                .padding(.top, 20).padding(.horizontal, 24)

                Spacer().frame(height: 32)

                // Avatar
                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [accent.opacity(avatarBreath ? 0.42 : 0.24), .clear],
                            center: .center, startRadius: 0, endRadius: 80))
                        .frame(width: 160, height: 160)
                        .animation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true), value: avatarBreath)
                    Circle()
                        .stroke(LinearGradient(
                            colors: [accent.opacity(0.65), accent.opacity(0.10)],
                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
                        .frame(width: 100, height: 100)
                    Circle()
                        .fill(LinearGradient(colors: [accent, accent.opacity(0.55)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 88, height: 88)
                        .shadow(color: accent.opacity(0.55), radius: 20, y: 7)
                    if initials.isEmpty {
                        Image(systemName: isMe ? "person.fill" : "heart.fill")
                            .font(.system(size: 30, weight: .semibold)).foregroundColor(.white)
                    } else {
                        Text(initials)
                            .font(.system(size: initials.count > 1 ? 28 : 36, weight: .black, design: .rounded))
                            .foregroundColor(.white)
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.7), value: initials)
                .opacity(appeared ? 1 : 0).scaleEffect(appeared ? 1 : 0.72)
                .animation(.spring(response: 0.62, dampingFraction: 0.72).delay(0.1), value: appeared)

                Spacer().frame(height: 20)

                VStack(spacing: 6) {
                    Text(isMe ? "Your side of the sky" : "Their side of the sky")
                        .font(.system(size: 28, weight: .bold, design: .rounded)).foregroundColor(.white)
                    Text(isMe ? "Tell us who you are and where you live."
                              : "Add your person — name, city, and colour.")
                        .font(.system(size: 14, weight: .light, design: .rounded))
                        .foregroundColor(.white.opacity(0.4)).multilineTextAlignment(.center)
                }
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 10)
                .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.2), value: appeared)
                .padding(.horizontal, 28)

                Spacer().frame(height: 30)

                VStack(spacing: 14) {
                    // Name field
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().fill(accent.opacity(0.15)).frame(width: 38, height: 38)
                            Image(systemName: isMe ? "person" : "heart")
                                .font(.system(size: 16, weight: .medium)).foregroundColor(accent)
                        }
                        TextField(isMe ? "Your first name" : "Their first name", text: $nameDraft)
                            .font(.system(size: 17, weight: .medium, design: .rounded)).foregroundColor(.white)
                            .autocorrectionDisabled().textInputAutocapitalization(.words)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 15)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(nameDraft.isEmpty ? Color.white.opacity(0.08) : accent.opacity(0.6), lineWidth: 1.5))
                    .animation(.easeInOut(duration: 0.22), value: nameDraft.isEmpty)

                    OnboardingCitySearch(accent: accent,
                                         placeholder: isMe ? "Search your city…" : "Search their city…",
                                         cityDraft: $cityDraft,
                                         selectedFullCity: $selectedFullCity, selectedPlace: $selectedPlace)

                    // Color picker card
                    VStack(spacing: 12) {
                        HStack {
                            Text("COLOUR")
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundColor(.white.opacity(0.28)).tracking(1.5)
                            Spacer()
                        }
                        HStack(spacing: 14) {
                            ForEach(swatches, id: \.0) { hex, _ in
                                Button(action: {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
                                        if isMe { myAccentHex = hex } else { partnerAccentHex = hex }
                                    }
                                }) {
                                    ZStack {
                                        Circle().fill(Color(hex: hex)).frame(width: 36, height: 36)
                                            .shadow(color: Color(hex: hex).opacity(accentHex.uppercased() == hex ? 0.7 : 0), radius: 12)
                                        if accentHex.uppercased() == hex {
                                            Circle().stroke(Color.white, lineWidth: 2.5).frame(width: 36, height: 36)
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 11, weight: .heavy)).foregroundColor(.white)
                                        }
                                    }
                                    .scaleEffect(accentHex.uppercased() == hex ? 1.2 : 1.0)
                                    .animation(.spring(response: 0.28, dampingFraction: 0.65), value: accentHex)
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                            ColorPicker("", selection: Binding(
                                get: { Color(hex: accentHex) },
                                set: { c in if isMe { myAccentHex = c.toHex() } else { partnerAccentHex = c.toHex() } }
                            ), supportsOpacity: false).labelsHidden().frame(width: 36, height: 36)
                        }
                    }
                    .padding(18).background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.07), lineWidth: 1))

                    Spacer().frame(height: 6)

                    // Continue
                    Button(action: {
                        let trimmedName = nameDraft.trimmingCharacters(in: .whitespaces)
                        if trimmedName.isEmpty {
                            UINotificationFeedbackGenerator().notificationOccurred(.error)
                            withAnimation { validationHint = isMe ? "Add your first name to continue."
                                                                  : "Add their first name to continue." }
                            return
                        }
                        if cityDraft.isEmpty {
                            UINotificationFeedbackGenerator().notificationOccurred(.error)
                            withAnimation { validationHint = "Pick a city from the suggestions list." }
                            return
                        }
                        withAnimation { validationHint = "" }
                        isLoading = true
                        let name = nameDraft.trimmingCharacters(in: .whitespaces)
                        let full = selectedFullCity.isEmpty ? cityDraft : selectedFullCity
                        searchQuery = cityDraft
                        Task {
                            if let p = selectedPlace {
                                await weatherService.updateCityDirect(cityName: p.title, lat: p.lat, lon: p.lon,
                                                                       isMe: isMe, suppressPicker: true)
                            } else {
                                await weatherService.updateCity(cityName: full, isMe: isMe, suppressPicker: true)
                            }
                            await MainActor.run { isLoading = false; onNext(name) }
                        }
                    }) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(LinearGradient(colors: [accent, accent.opacity(0.72)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                                .shadow(color: accent.opacity(0.48), radius: 20, y: 7)
                            if isLoading { ProgressView().tint(.white) }
                            else {
                                HStack(spacing: 10) {
                                    Text(isMe ? "Continue" : "Almost there")
                                        .font(.system(size: 17, weight: .bold, design: .rounded))
                                    Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                                }
                                .foregroundColor(.white.opacity(0.95))
                            }
                        }
                        .frame(maxWidth: .infinity).frame(height: 58)
                    }
                    .disabled(isLoading)

                    if !validationHint.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 12))
                            Text(validationHint)
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                        }
                        .foregroundColor(Color(hex: "FF8066"))
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.horizontal, 28)
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 22)
                .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.3), value: appeared)

                Spacer().frame(height: 110)
            }
        }
        .onAppear { appeared = true; avatarBreath = true }
        .scrollDismissesKeyboard(.immediately)
    }
}

// MARK: - STEP 4: PAIR CODE
struct OBPairCodeStep: View {
    let myHex: String
    let herHex: String
    let onBack: () -> Void
    let onNext: () -> Void

    @ObservedObject private var pls = PartnerLocationService.shared
    @StateObject private var premium  = PremiumManager.shared
    @State private var enteredCode    = ""
    @State private var isConnecting   = false
    @State private var showCopied     = false
    @State private var appeared       = false
    @State private var showPaywall    = false

    private var myColor: Color { Color(hex: myHex) }
    private var herColor: Color { Color(hex: herHex) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white.opacity(0.45))
                            .padding(10).background(Circle().fill(Color.white.opacity(0.08)))
                    }
                    Spacer()
                    if pls.isLinked {
                        Label("Linked", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundColor(.green).padding(.trailing, 24)
                    }
                }
                .padding(.top, 20).padding(.horizontal, 24)

                Spacer().frame(height: 30)

                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [myColor.opacity(0.38), .clear],
                                             center: .center, startRadius: 0, endRadius: 60))
                        .frame(width: 120, height: 120)
                    Circle().fill(.ultraThinMaterial).frame(width: 82, height: 82)
                        .overlay(Circle().stroke(
                            LinearGradient(colors: [myColor.opacity(0.6), herColor.opacity(0.3)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
                    Image(systemName: pls.isLinked ? "link.circle.fill" : "link")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(LinearGradient(colors: [myColor, herColor],
                                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                }
                .opacity(appeared ? 1 : 0).scaleEffect(appeared ? 1 : 0.72)
                .animation(.spring(response: 0.62, dampingFraction: 0.72).delay(0.1), value: appeared)
                .animation(.spring(response: 0.35), value: pls.isLinked)

                Spacer().frame(height: 18)

                VStack(spacing: 6) {
                    Text("Connect with\nyour partner")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundColor(.white).multilineTextAlignment(.center)
                    Text("Share your code so your locations sync in real time.")
                        .font(.system(size: 14, weight: .light, design: .rounded))
                        .foregroundColor(.white.opacity(0.4)).multilineTextAlignment(.center)
                }
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 10)
                .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.2), value: appeared)
                .padding(.horizontal, 28)

                Spacer().frame(height: 26)

                VStack(spacing: 14) {
                    // Code display card
                    VStack(spacing: 16) {
                        Text("YOUR CODE")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .foregroundColor(myColor.opacity(0.7)).tracking(2.5)

                        Text(pls.myCode)
                            .font(.system(size: 44, weight: .heavy, design: .monospaced))
                            .foregroundStyle(LinearGradient(colors: [.white, myColor.opacity(0.85)],
                                                            startPoint: .topLeading, endPoint: .bottomTrailing))
                            .shadow(color: myColor.opacity(0.5), radius: 14).tracking(8)

                        HStack(spacing: 12) {
                            Button(action: {
                                UIPasteboard.general.string = pls.myCode
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                showCopied = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { showCopied = false }
                            }) {
                                Label(showCopied ? "Copied!" : "Copy",
                                      systemImage: showCopied ? "checkmark" : "doc.on.doc")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(myColor)
                                    .padding(.horizontal, 16).padding(.vertical, 9)
                                    .background(myColor.opacity(0.12))
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(myColor.opacity(0.3), lineWidth: 1))
                            }
                            .buttonStyle(.plain)

                            Button(action: {
                                let av = UIActivityViewController(
                                    activityItems: ["Join me on OurSky! Code: \(pls.myCode)"],
                                    applicationActivities: nil)
                                UIApplication.shared.connectedScenes
                                    .compactMap { $0 as? UIWindowScene }.first?
                                    .windows.first?.rootViewController?.present(av, animated: true)
                            }) {
                                Label("Share", systemImage: "square.and.arrow.up")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white.opacity(0.65))
                                    .padding(.horizontal, 16).padding(.vertical, 9)
                                    .background(Color.white.opacity(0.08))
                                    .clipShape(Capsule())
                                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity).padding(24)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(LinearGradient(
                            colors: [myColor.opacity(0.55), herColor.opacity(0.2)],
                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
                    .shadow(color: myColor.opacity(0.22), radius: 22, y: 8)

                    HStack(spacing: 10) {
                        Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
                        Text("Have their code?")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.28)).fixedSize()
                        Rectangle().fill(Color.white.opacity(0.09)).frame(height: 1)
                    }

                    HStack(spacing: 12) {
                        TextField("Enter their code", text: $enteredCode)
                            .font(.system(size: 18, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white).autocorrectionDisabled()
                            .textInputAutocapitalization(.characters)
                            .onChange(of: enteredCode) { enteredCode = String($0.uppercased().prefix(6)) }
                            .padding(.horizontal, 18).padding(.vertical, 15)
                            .background(.ultraThinMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(enteredCode.isEmpty ? Color.white.opacity(0.07) : myColor.opacity(0.55), lineWidth: 1.5))
                            .animation(.easeInOut(duration: 0.2), value: enteredCode.isEmpty)

                        Button(action: {
                            guard !enteredCode.isEmpty else { return }
                            if premium.isPremium {
                                isConnecting = true
                                Task {
                                    await pls.connect(code: enteredCode)
                                    await MainActor.run { isConnecting = false; enteredCode = "" }
                                }
                            } else {
                                showPaywall = true
                            }
                        }) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(enteredCode.isEmpty
                                          ? AnyShapeStyle(Color.white.opacity(0.05))
                                          : AnyShapeStyle(LinearGradient(colors: [myColor, herColor],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing)))
                                if isConnecting { ProgressView().tint(.white) }
                                else {
                                    Text("Link")
                                        .font(.system(size: 15, weight: .bold, design: .rounded))
                                        .foregroundColor(enteredCode.isEmpty ? .white.opacity(0.22) : .white)
                                }
                            }
                            .frame(width: 72, height: 52)
                            .shadow(color: enteredCode.isEmpty ? .clear : myColor.opacity(0.4), radius: 12, y: 4)
                        }
                        .disabled(enteredCode.isEmpty || isConnecting)
                        .animation(.easeInOut(duration: 0.2), value: enteredCode.isEmpty)
                    }
                }
                .padding(.horizontal, 28)
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 22)
                .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.3), value: appeared)

                Spacer().frame(height: 16)

                Text("You can connect later in Settings → Partner Sync.")
                    .font(.system(size: 12, design: .rounded)).foregroundColor(.white.opacity(0.22))
                    .multilineTextAlignment(.center).padding(.horizontal, 28)
                    .opacity(appeared ? 1 : 0)
                    .animation(.easeIn(duration: 0.4).delay(0.45), value: appeared)

                Spacer().frame(height: 20)

                Button(action: onNext) {
                    HStack(spacing: 10) {
                        Text(pls.isLinked ? "Linked — Continue" : "Continue")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                        Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                    }
                    .foregroundColor(pls.isLinked ? .black : .white.opacity(0.8))
                    .frame(maxWidth: .infinity).frame(height: 58)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(pls.isLinked
                                  ? LinearGradient(colors: [myColor, Color(hex: "66F2CC")],
                                                   startPoint: .leading, endPoint: .trailing)
                                  : LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.07)],
                                                   startPoint: .leading, endPoint: .trailing))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(pls.isLinked ? 0 : 0.11), lineWidth: 1))
                    .shadow(color: pls.isLinked ? myColor.opacity(0.45) : .clear, radius: 20, y: 6)
                }
                .animation(.spring(response: 0.38), value: pls.isLinked)
                .padding(.horizontal, 28)
                .opacity(appeared ? 1 : 0).animation(.easeIn(duration: 0.4).delay(0.5), value: appeared)

                Spacer().frame(height: 100)
            }
        }
        .onAppear { appeared = true }
        .scrollDismissesKeyboard(.immediately)
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }
}

// MARK: - STEP 5: PERMISSIONS
struct OBPermissionsStep: View {
    let myHex: String
    let herHex: String
    let onBack: () -> Void
    let onNext: () -> Void

    @State private var appeared        = false
    @State private var locGranted      = false
    @State private var locChecked      = false
    @State private var notifGranted    = false
    @State private var notifChecked    = false
    // Must be persistent — a throwaway CLLocationManager() is deallocated before the dialog fires
    @State private var locationManager = CLLocationManager()

    private var myColor:  Color { Color(hex: myHex) }
    private var herColor: Color { Color(hex: herHex) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white.opacity(0.45))
                        .padding(10).background(Circle().fill(Color.white.opacity(0.08)))
                }
                Spacer()
            }
            .padding(.top, 20).padding(.horizontal, 24)

            Spacer().frame(height: 30)

            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [myColor.opacity(0.35), .clear],
                                         center: .center, startRadius: 0, endRadius: 60))
                    .frame(width: 120, height: 120)
                Circle().fill(.ultraThinMaterial).frame(width: 82, height: 82)
                    .overlay(Circle().stroke(
                        LinearGradient(colors: [myColor.opacity(0.5), herColor.opacity(0.3)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(LinearGradient(colors: [myColor, herColor],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .opacity(appeared ? 1 : 0).scaleEffect(appeared ? 1 : 0.72)
            .animation(.spring(response: 0.62, dampingFraction: 0.72).delay(0.1), value: appeared)

            Spacer().frame(height: 18)

            VStack(spacing: 6) {
                Text("A couple of\npermissions")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(.white).multilineTextAlignment(.center)
                Text("OurSky keeps your data private and on-device.")
                    .font(.system(size: 14, weight: .light, design: .rounded))
                    .foregroundColor(.white.opacity(0.4)).multilineTextAlignment(.center)
            }
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 10)
            .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.2), value: appeared)
            .padding(.horizontal, 28)

            Spacer().frame(height: 28)

            VStack(spacing: 12) {
                obPermCard(icon: "location.fill", color: myColor,
                           title: "Location",
                           subtitle: "Shows your local weather automatically. Stays on device.",
                           granted: locGranted, checked: locChecked) {
                    locationManager.requestWhenInUseAuthorization()
                    Task {
                        // Poll until status leaves .notDetermined (user responded to dialog), max ~10s
                        for _ in 0..<20 {
                            try? await Task.sleep(nanoseconds: 500_000_000)
                            let s = locationManager.authorizationStatus
                            guard s == .notDetermined else {
                                await MainActor.run {
                                    locGranted = s == .authorizedWhenInUse || s == .authorizedAlways
                                    locChecked = true
                                }
                                return
                            }
                        }
                        await MainActor.run { locChecked = true }
                    }
                }
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 14)
                .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.3), value: appeared)

                obPermCard(icon: "bell.fill", color: herColor,
                           title: "Notifications",
                           subtitle: "Morning forecast and alerts when you share the same sky.",
                           granted: notifGranted, checked: notifChecked) {
                    Task {
                        let ok = try? await UNUserNotificationCenter.current()
                            .requestAuthorization(options: [.alert, .sound, .badge])
                        await MainActor.run {
                            notifGranted = ok ?? false
                            notifChecked = true
                        }
                    }
                }
                .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 20)
                .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.4), value: appeared)
            }
            .padding(.horizontal, 28)

            Spacer()

            Button(action: onNext) {
                HStack(spacing: 10) {
                    Text("Continue")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Image(systemName: "arrow.right").font(.system(size: 14, weight: .bold))
                }
                .foregroundColor(.white.opacity(0.85))
                .frame(maxWidth: .infinity).frame(height: 58)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.white.opacity(0.11), lineWidth: 1))
            }
            .padding(.horizontal, 28).padding(.bottom, 100)
            .opacity(appeared ? 1 : 0).animation(.easeIn(duration: 0.4).delay(0.5), value: appeared)
        }
        .onAppear {
            appeared = true
            let s = locationManager.authorizationStatus
            locGranted = s == .authorizedWhenInUse || s == .authorizedAlways
            locChecked = s != .notDetermined
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                DispatchQueue.main.async {
                    notifGranted = settings.authorizationStatus == .authorized
                    notifChecked = settings.authorizationStatus != .notDetermined
                }
            }
        }
    }

    @ViewBuilder
    private func obPermCard(icon: String, color: Color, title: String, subtitle: String,
                            granted: Bool, checked: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().fill(granted ? color.opacity(0.18) : Color.white.opacity(0.07))
                    .frame(width: 52, height: 52)
                Image(systemName: granted ? "checkmark" : icon)
                    .font(.system(size: granted ? 18 : 20, weight: granted ? .bold : .medium))
                    .foregroundColor(granted ? color : (checked ? .white.opacity(0.3) : color))
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: granted)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 12, weight: .light, design: .rounded))
                    .foregroundColor(.white.opacity(0.4)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if granted {
                Text("Granted")
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundColor(color)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(color.opacity(0.12)).clipShape(Capsule())
            } else if !checked {
                Button(action: action) {
                    Text("Allow")
                        .font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(.black)
                        .padding(.horizontal, 14).padding(.vertical, 7)
                        .background(color).clipShape(Capsule())
                        .shadow(color: color.opacity(0.45), radius: 10, y: 3)
                }
                .buttonStyle(.plain)
            } else {
                Text("Skipped")
                    .font(.system(size: 12, design: .rounded)).foregroundColor(.white.opacity(0.22))
            }
        }
        .padding(18).background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(granted ? color.opacity(0.4) : Color.white.opacity(0.07), lineWidth: 1))
        .animation(.spring(response: 0.35), value: granted)
    }
}

// MARK: - STEP 6: READY
struct OBReadyScreen: View {
    let myName:      String
    let partnerName: String
    let myHex:       String
    let herHex:      String
    let onDone:      () -> Void

    @State private var appeared  = false
    @State private var cardFloat = false
    @State private var heartbeat = false

    private var myColor:  Color { Color(hex: myHex) }
    private var herColor: Color { Color(hex: herHex) }

    private func initials(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces)
            .components(separatedBy: " ").compactMap { $0.first.map(String.init) }
            .prefix(2).joined().uppercased()
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            // Mini dual-card preview
            ZStack {
                // Glow bloom
                Ellipse()
                    .fill(RadialGradient(
                        colors: [myColor.opacity(0.28), herColor.opacity(0.18), .clear],
                        center: .center, startRadius: 0, endRadius: 150))
                    .frame(width: 340, height: 200).blur(radius: 22)
                    .offset(y: cardFloat ? -10 : 5)

                HStack(spacing: 0) {
                    // My side
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(LinearGradient(colors: [myColor, myColor.opacity(0.55)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 28, height: 28)
                                Text(initials(myName).isEmpty ? "?" : initials(myName))
                                    .font(.system(size: initials(myName).count > 1 ? 10 : 12,
                                                  weight: .black, design: .rounded)).foregroundColor(.white)
                            }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(myName.uppercased())
                                    .font(.system(size: 8, weight: .heavy, design: .rounded))
                                    .foregroundColor(myColor).tracking(0.5)
                                Text("NOW").font(.system(size: 7, design: .rounded)).foregroundColor(.white.opacity(0.35))
                            }
                        }
                        Image(systemName: "sun.max.fill").font(.system(size: 36)).symbolRenderingMode(.multicolor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("24°").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundColor(.white)
                            Text("Sunny").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.5))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)

                    VStack(spacing: 4) {
                        Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1, height: 36)
                        Image(systemName: "airplane").font(.system(size: 11)).foregroundColor(.white.opacity(0.28))
                        Text("8,432 km").font(.system(size: 8, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.22))
                        Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1, height: 36)
                    }

                    // Partner side
                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(spacing: 8) {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(partnerName.uppercased())
                                    .font(.system(size: 8, weight: .heavy, design: .rounded))
                                    .foregroundColor(herColor).tracking(0.5)
                                Text("NOW").font(.system(size: 7, design: .rounded)).foregroundColor(.white.opacity(0.35))
                            }
                            ZStack {
                                Circle()
                                    .fill(LinearGradient(colors: [herColor, herColor.opacity(0.55)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 28, height: 28)
                                Text(initials(partnerName).isEmpty ? "?" : initials(partnerName))
                                    .font(.system(size: initials(partnerName).count > 1 ? 10 : 12,
                                                  weight: .black, design: .rounded)).foregroundColor(.white)
                            }
                        }
                        Image(systemName: "cloud.rain.fill").font(.system(size: 36)).symbolRenderingMode(.multicolor)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("17°").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundColor(.white)
                            Text("Rainy").font(.system(size: 11, weight: .medium, design: .rounded)).foregroundColor(.white.opacity(0.5))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing).padding(16)
                }
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(LinearGradient(
                            colors: [myColor.opacity(0.35), Color.white.opacity(0.07), herColor.opacity(0.35)],
                            startPoint: .leading, endPoint: .trailing), lineWidth: 1.5))
                .shadow(color: .black.opacity(0.45), radius: 36, y: 14)
                .offset(y: cardFloat ? -7 : 5)
                .animation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true), value: cardFloat)
            }
            .padding(.horizontal, 22)
            .opacity(appeared ? 1 : 0).scaleEffect(appeared ? 1 : 0.86)
            .animation(.spring(response: 0.72, dampingFraction: 0.75).delay(0.1), value: appeared)

            Spacer().frame(height: 48)

            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Text(myName)
                        .font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundColor(myColor)
                    Image(systemName: "heart.fill").font(.system(size: 18))
                        .foregroundColor(.white.opacity(0.8))
                        .scaleEffect(heartbeat ? 1.22 : 1.0)
                        .animation(.easeInOut(duration: 0.72).repeatForever(autoreverses: true), value: heartbeat)
                    Text(partnerName)
                        .font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundColor(herColor)
                }
                Text("You're sharing the sky.")
                    .font(.system(size: 17, weight: .light, design: .rounded)).foregroundColor(.white.opacity(0.42))
            }
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 14)
            .animation(.spring(response: 0.55, dampingFraction: 0.8).delay(0.35), value: appeared)

            Spacer().frame(height: 56)

            Button(action: onDone) {
                HStack(spacing: 12) {
                    Text("Open OurSky")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Image(systemName: "cloud.sun.fill").font(.system(size: 16)).symbolRenderingMode(.multicolor)
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity).frame(height: 58)
                .background(LinearGradient(colors: [myColor, herColor], startPoint: .leading, endPoint: .trailing))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: myColor.opacity(0.5), radius: 26, y: 9)
            }
            .padding(.horizontal, 32)
            .opacity(appeared ? 1 : 0).offset(y: appeared ? 0 : 22)
            .animation(.spring(response: 0.62, dampingFraction: 0.8).delay(0.52), value: appeared)

            Spacer()
        }
        .onAppear { appeared = true; cardFloat = true; heartbeat = true }
    }
}

// MARK: - ONBOARDING CITY SEARCH (isolated to prevent parent re-render freeze)
struct OnboardingCitySearch: View {
    let accent: Color
    var placeholder: String = "Search your city…"
    @Binding var cityDraft: String
    @Binding var selectedFullCity: String
    @Binding var selectedPlace: PlaceResult?
    @StateObject private var completer = LocationSearchCompleter()
    @State private var isConfirmed = false

    private var fieldEmpty: Bool { completer.searchQuery.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            // Search field — styled to match the name field exactly
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill((isConfirmed ? Color.green : accent).opacity(0.15))
                        .frame(width: 38, height: 38)
                    Image(systemName: isConfirmed ? "checkmark" : "mappin")
                        .font(.system(size: 16, weight: isConfirmed ? .bold : .medium))
                        .foregroundColor(isConfirmed ? .green : accent)
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isConfirmed)

                TextField(placeholder, text: $completer.searchQuery)
                    .foregroundColor(.white)
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.words)
                    .onChange(of: completer.searchQuery) { _ in
                        if !isConfirmed {
                            cityDraft = ""
                            selectedFullCity = ""
                            selectedPlace = nil
                        }
                    }
                if !fieldEmpty {
                    Button {
                        completer.searchQuery = ""
                        completer.completions = []
                        cityDraft = ""
                        selectedFullCity = ""
                        selectedPlace = nil
                        isConfirmed = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 17))
                            .foregroundColor(.white.opacity(0.4))
                    }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 15)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isConfirmed ? Color.green.opacity(0.6)
                                    : (fieldEmpty ? Color.white.opacity(0.08) : accent.opacity(0.6)),
                        lineWidth: 1.5))
            .animation(.easeInOut(duration: 0.22), value: fieldEmpty)

            // Dropdown
            if !completer.completions.isEmpty && !isConfirmed {
                VStack(spacing: 0) {
                    ForEach(completer.completions.prefix(4)) { result in
                        Button(action: {
                            // Retrieve exact coords from Mapbox then confirm
                            Task {
                                if let resolved = await completer.retrieve(result) {
                                    await MainActor.run {
                                        cityDraft        = resolved.title
                                        selectedFullCity = resolved.fullName
                                        selectedPlace    = resolved
                                        isConfirmed      = true
                                        completer.searchQuery = resolved.title
                                        completer.completions = []
                                    }
                                }
                            }
                        }) {
                            HStack(spacing: 10) {
                                Image(systemName: "mappin.circle.fill")
                                    .foregroundColor(accent.opacity(0.7))
                                    .font(.system(size: 14))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(result.title)
                                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        .foregroundColor(.white)
                                    if !result.subtitle.isEmpty {
                                        Text(result.subtitle)
                                            .font(.system(size: 11))
                                            .foregroundColor(.white.opacity(0.45))
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        if result.id != completer.completions.prefix(4).last?.id {
                            Divider().background(Color.white.opacity(0.08)).padding(.horizontal, 16)
                        }
                    }
                }
                .background(Color(red: 0.1, green: 0.11, blue: 0.2))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(accent.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
                .padding(.top, 8)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: completer.completions.count)
        .animation(.easeInOut(duration: 0.2), value: isConfirmed)
        .onAppear { completer.searchQuery = ""; isConfirmed = false; selectedPlace = nil }
    }
}
