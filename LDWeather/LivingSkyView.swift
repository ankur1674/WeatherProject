import SwiftUI
import CoreMotion
import Combine

// MARK: - Living Sky
// One continuous animated sky that fades from your weather (top) into your
// partner's (bottom) through a soft blend zone — no seam. The base gradient is
// the existing `getSkyColor` 4-stop; the animated celestial + particle layers
// are drawn on top in a Canvas, faded by height so the two skies merge.
//
// Three signature touches (all two-location aware):
//   • Reactive Meeting Line — the seam expresses the difference between you:
//     a warm golden thread when you're in sync, a churning front when one side
//     storms; it widens with the temperature gap.
//   • Real celestial position — each sun/moon is placed by that side's own
//     sunrise/sunset progress, so two suns sit at different heights and you feel
//     the time-zone gap.
//   • Parallax — stars, celestial and clouds shift gently by depth on device
//     tilt (CoreMotion). Scrolling moves the whole sky as one piece (see
//     SkyBackdrop), so nothing drifts behind the cards on its own.
//
// Battery guards (all on by default):
//   • 30fps cap via TimelineView(minimumInterval:)
//   • pauses when app isn't active (scenePhase)
//   • static single frame under Low Power Mode
//   • static single frame under Reduce Motion
//   • motion updates only run while animating; user opt-out via "animatedSky"
struct LivingSkyView: View {
    let topIcon: String
    let botIcon: String
    var topWind: Double = 0      // km/h
    var botWind: Double = 0
    var topSun: SkySun = SkySun()
    var botSun: SkySun = SkySun()
    var topMoonPhase: Double = 0.25   // 0 = new, 0.5 = full (API moon_phase)
    var botMoonPhase: Double = 0.25
    var tempSpread: Double = 0   // 0 = in sync, 1 = far apart
    /// How many screens tall the sky is drawn. >1 when the host scrolls the sky
    /// as a backdrop; sun/moon/seam sizes stay screen-relative regardless.
    var stretch: CGFloat = 1
    /// false renders a single still frame (secondary screens like Settings)
    var live: Bool = true
    /// false when both halves are the same sky (the group dashboard's backdrop)
    var showsMeetingLine: Bool = true

    @AppStorage("animatedSky") private var animatedSky = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var start = Date()
    @StateObject private var motion = SkyMotion()

    private let field = SkyField()

    private var shouldAnimate: Bool {
        live && animatedSky && !reduceMotion && !lowPower && scenePhase == .active
    }

    var body: some View {
        ZStack {
            // Base: existing 4-stop gradient (top two = your sky, bottom two = hers)
            LinearGradient(
                stops: [
                    .init(color: getSkyColor(for: topIcon, isTop: true),  location: 0.00),
                    .init(color: getSkyColor(for: topIcon, isTop: false), location: 0.35),
                    .init(color: getSkyColor(for: botIcon, isTop: true),  location: 0.65),
                    .init(color: getSkyColor(for: botIcon, isTop: false), location: 1.00),
                ],
                startPoint: .top, endPoint: .bottom
            )

            if shouldAnimate {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { tl in
                    Canvas { ctx, size in
                        draw(ctx, size, tl.date.timeIntervalSince(start), tilt: true)
                    }
                    .allowsHitTesting(false)
                }
            } else {
                // Static illustrated frame — still shows sun/moon/clouds, zero cost.
                Canvas { ctx, size in draw(ctx, size, 0, tilt: false) }
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
        .onAppear { updateMotion() }
        .onDisappear { motion.stop() }
        .onChange(of: scenePhase) { _ in updateMotion() }
        .onChange(of: animatedSky) { _ in updateMotion() }
        .onChange(of: reduceMotion) { _ in updateMotion() }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            updateMotion()
        }
    }

    private func updateMotion() {
        if shouldAnimate { motion.start() } else { motion.stop() }
    }

    // MARK: Render
    private func draw(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double, tilt: Bool) {
        let W = size.width, H = size.height

        // Parallax offset per layer depth (0 = anchored, 1 = nearest/most movement).
        // Tilt only, and kept small so the sky feels steady behind the cards.
        // Tilt is device-only (CoreMotion is inert in the Simulator).
        if tilt { motion.sample() }
        let tiltX = tilt ? motion.x : 0
        let tiltY = tilt ? motion.y : 0
        let par: (CGFloat) -> CGSize = { depth in
            CGSize(width: CGFloat(tiltX) * 14 * depth,
                   height: CGFloat(tiltY) * 14 * depth)
        }

        let top = Scene(icon: topIcon, wind: topWind, sun: topSun, moonPhase: topMoonPhase)
        let bot = Scene(icon: botIcon, wind: botWind, sun: botSun, moonPhase: botMoonPhase)
        drawScene(ctx, size, t, top, field.top, isTopHalf: true, par)
        drawScene(ctx, size, t, bot, field.bot, isTopHalf: false, par)

        // Reactive meeting line sits last so it reads as the boundary between you.
        if showsMeetingLine {
            drawMeetingLine(ctx, W, H, t, topTurb: top.turbulence, botTurb: bot.turbulence,
                            spread: tempSpread)
        }
    }

    // Smoothstep-based height fade so each half dissolves into the other
    private func fade(_ y: CGFloat, _ H: CGFloat, top: Bool) -> Double {
        let s = smoothstep(H * (top ? 0.34 : 0.36), H * (top ? 0.64 : 0.66), y)
        return top ? Double(1 - s) : Double(s)
    }

    private func drawScene(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double,
                           _ s: Scene, _ p: SkyField.Set, isTopHalf: Bool,
                           _ par: (CGFloat) -> CGSize) {
        let W = size.width, H = size.height
        let night = !s.isDay
        let heavy = s.cond == .storm || s.cond == .fog
        let cloudDim = (s.cond == .cloudy || s.cond == .rain || s.cond == .snow) ? 0.5 : 1.0
        let f: (CGFloat) -> Double = { self.fade($0, H, top: isTopHalf) }

        // Translated context copies for parallax by depth
        func layer(_ depth: CGFloat) -> GraphicsContext {
            var c = ctx
            let o = par(depth)
            c.translateBy(x: o.width, y: o.height)
            return c
        }

        // Stars (far — least movement)
        if night && !heavy {
            let g = layer(0.3)
            for st in p.stars {
                let x = st.nx * W, y = st.ny * H
                let a = (st.base + st.amp * sin(t * st.sp + st.ph)) * cloudDim * f(y)
                if a <= 0 { continue }
                let r = st.r
                g.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                       with: .color(Color(red: 0.86, green: 0.91, blue: 1.0).opacity(min(1, a))))
            }
        }

        // Celestial (clear / cloudy / aurora only) — positioned by real sun progress
        if !heavy && (s.cond == .clear || s.cond == .cloudy || s.cond == .aurora) {
            let g = layer(0.55)
            let pt = celestialPoint(W, H, sun: s.sun, isDay: s.isDay, isTopHalf: isTopHalf)
            let a = f(pt.y)
            if night { drawMoon(g, W, H, pt.x, pt.y, a, phase: s.moonPhase) }
            else     { drawSun(g, W, H, pt.x, pt.y, a, rays: s.cond == .clear, t: t) }
        }

        // Aurora
        if s.cond == .aurora && night {
            drawAurora(layer(0.4), W, H, baseY: isTopHalf ? H * 0.14 : H * 0.62, t: t, f: f)
        }

        // Clouds (near — most movement)
        if [.cloudy, .rain, .snow, .storm, .fog].contains(s.cond) {
            let g = layer(1.0)
            let col: Color = night ? Color(red: 0.47, green: 0.52, blue: 0.59)
                                    : Color(red: 0.92, green: 0.94, blue: 0.96)
            let alpha = s.cond == .fog ? 0.10 : (night ? 0.28 : 0.60)
            for c in p.clouds {
                let x = (c.phPx * (W + 160) + t * c.sp * s.windFactor).truncatingRemainder(dividingBy: W + 160) - 80
                drawCloud(g, x, c.ny * H, c.scale, col, alpha * f(c.ny * H))
            }
        }

        // Precipitation (mid depth)
        if s.cond == .rain || s.cond == .storm { drawRain(layer(0.7), W, H, t, s.windFactor, p, f) }
        if s.cond == .snow { drawSnow(layer(0.7), W, H, t, p, f) }
        if s.cond == .fog  { drawFog(layer(0.35), W, H, t, night, p, f) }
        if s.cond == .storm { drawStrike(ctx, W, H, t) }   // full-screen flash: no parallax
    }

    // MARK: Celestial positioning
    // Places the sun/moon along that side's own daylight arc: horizon at the seam
    // (low), zenith at the outer edge (high). Two suns end up at different heights
    // whenever the two locations are at different points in their day.
    private func celestialPoint(_ W: CGFloat, _ H: CGFloat, sun: SkySun,
                                isDay: Bool, isTopHalf: Bool) -> CGPoint {
        let px: CGFloat, elev: CGFloat
        if let p = solarProgress(sun, isDay: isDay) {
            px = 0.15 + CGFloat(p) * 0.70            // sunrise left → sunset right
            elev = CGFloat(sin(p * .pi))             // 0 at horizon, 1 at noon/midnight
        } else {
            px = 0.72; elev = 0.7                     // fallback: fixed pleasant spot
        }
        let x = W * px
        let y = isTopHalf ? H * 0.44 - elev * (H * 0.44 - H * 0.06)
                          : H * 0.56 + elev * (H * 0.94 - H * 0.56)
        return CGPoint(x: x, y: y)
    }

    // Fraction along the visible arc: [sunrise, sunset] by day, [sunset, next
    // sunrise] by night. Returns nil when times are unavailable.
    private func solarProgress(_ s: SkySun, isDay: Bool) -> Double? {
        guard s.valid else { return nil }
        if isDay {
            return clamp01((s.now - s.sunrise) / (s.sunset - s.sunrise))
        } else {
            let nightLen = max(1, 86_400 - (s.sunset - s.sunrise))
            let elapsed = s.now >= s.sunset ? (s.now - s.sunset)
                                            : (s.now + 86_400 - s.sunset)
            return clamp01(elapsed / nightLen)
        }
    }

    // MARK: Reactive Meeting Line
    // Encodes the relationship between the two skies in the seam itself:
    //   • temp spread → band width (in sync = thin thread, far apart = wide haze)
    //   • turbulence  → warmth→cool colour + wave amplitude + shimmer speed
    private func drawMeetingLine(_ ctx: GraphicsContext, _ W: CGFloat, _ H: CGFloat,
                                 _ t: Double, topTurb: Double, botTurb: Double,
                                 spread: Double) {
        let seamY = H * 0.5
        let turb = max(topTurb, botTurb)          // stormier side drives the front
        let calm = 1 - turb

        // Colour: warm gold (calm & in sync) → cool slate (turbulent front)
        let col = Color(red: lerp(1.00, 0.62, turb),
                        green: lerp(0.86, 0.70, turb),
                        blue: lerp(0.55, 0.82, turb))

        // Breath is slow & gentle when calm, a faster shimmer when turbulent
        let breath = 0.8 + 0.2 * sin(t * (0.6 + turb * 2.2))
        let alpha = (0.06 + 0.16 * calm + 0.12 * turb) * breath

        // Band width grows with the temperature gap; wave amplitude with turbulence
        let bandH = H / stretch * (0.035 + 0.09 * spread + 0.03 * turb)
        let amp = bandH * (0.15 + 0.85 * turb)

        var path = Path()
        var x: CGFloat = 0
        while x <= W {
            let y = seamY
                  + sin(x * 0.012 + t * (0.4 + turb)) * amp
                  + sin(x * 0.030 - t * (0.6 + turb)) * amp * 0.4
            if x == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else      { path.addLine(to: CGPoint(x: x, y: y)) }
            x += 6
        }

        // Soft glow (its width is the temp-gap readout), then a crisp thread
        ctx.stroke(path, with: .color(col.opacity(alpha * 0.5)),
                   style: StrokeStyle(lineWidth: bandH, lineCap: .round, lineJoin: .round))
        ctx.stroke(path, with: .color(col.opacity(min(1, alpha * 1.7))),
                   style: StrokeStyle(lineWidth: 1.6 + turb * 1.6, lineCap: .round, lineJoin: .round))
    }

    // MARK: Layers
    private func drawSun(_ ctx: GraphicsContext, _ W: CGFloat, _ H: CGFloat,
                         _ x: CGFloat, _ cy: CGFloat, _ alpha: Double, rays: Bool, t: Double) {
        var g = ctx; g.opacity = alpha
        let r = H / stretch * 0.055
        if rays {
            for i in 0..<12 {
                let a = Double(i) / 12 * .pi * 2 + t * 0.05
                var ray = Path()
                ray.move(to: CGPoint(x: x + sin(a) * r * 1.4,  y: cy - cos(a) * r * 1.4))
                ray.addLine(to: CGPoint(x: x + sin(a) * r * 1.75, y: cy - cos(a) * r * 1.75))
                g.stroke(ray, with: .color(Color(red: 1, green: 0.86, blue: 0.55).opacity(0.35)),
                         style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
        }
        // Glow
        g.fill(Path(ellipseIn: CGRect(x: x - r * 3.2, y: cy - r * 3.2, width: r * 6.4, height: r * 6.4)),
               with: .radialGradient(
                Gradient(colors: [Color(red: 1, green: 0.84, blue: 0.55).opacity(0.5),
                                  Color(red: 1, green: 0.84, blue: 0.55).opacity(0)]),
                center: CGPoint(x: x, y: cy), startRadius: 0, endRadius: r * 3.2))
        // Disc
        g.fill(Path(ellipseIn: CGRect(x: x - r, y: cy - r, width: r * 2, height: r * 2)),
               with: .radialGradient(
                Gradient(stops: [
                    .init(color: .white, location: 0),
                    .init(color: Color(red: 1, green: 0.89, blue: 0.60), location: 0.5),
                    .init(color: Color(red: 1, green: 0.70, blue: 0.28), location: 1)]),
                center: CGPoint(x: x, y: cy), startRadius: 0, endRadius: r))
    }

    // Phase-accurate moon: dark disc + lit semicircle + terminator ellipse.
    // phase: 0 = new, 0.25 = first quarter, 0.5 = full, 0.75 = last quarter.
    private func drawMoon(_ ctx: GraphicsContext, _ W: CGFloat, _ H: CGFloat,
                          _ x: CGFloat, _ cy: CGFloat, _ alpha: Double, phase: Double) {
        var g = ctx; g.opacity = alpha
        let r = H / stretch * 0.05
        let p = min(1, max(0, phase))
        let lit = (p <= 0.5 ? p * 2 : (1 - p) * 2)   // illumination fraction 0…1

        // Glow scales with how lit the moon is
        g.fill(Path(ellipseIn: CGRect(x: x - r * 3, y: cy - r * 3, width: r * 6, height: r * 6)),
               with: .radialGradient(
                Gradient(colors: [Color(red: 0.70, green: 0.80, blue: 1.0).opacity(0.10 + 0.22 * lit),
                                  Color(red: 0.70, green: 0.80, blue: 1.0).opacity(0)]),
                center: CGPoint(x: x, y: cy), startRadius: 0, endRadius: r * 3))

        let disc = CGRect(x: x - r, y: cy - r, width: r * 2, height: r * 2)
        let dark = Color(red: 0.20, green: 0.23, blue: 0.34)
        let litShading = GraphicsContext.Shading.radialGradient(
            Gradient(stops: [
                .init(color: .white, location: 0),
                .init(color: Color(red: 0.86, green: 0.91, blue: 1.0), location: 0.55),
                .init(color: Color(red: 0.66, green: 0.75, blue: 0.91), location: 1)]),
            center: CGPoint(x: x - r * 0.2, y: cy - r * 0.2), startRadius: 0, endRadius: r * 1.15)

        // Dark side base (faintly visible — "earthshine")
        g.fill(Path(ellipseIn: disc), with: .color(dark.opacity(0.85)))

        if p > 0.02 && p < 0.98 {
            let waxing = p < 0.5
            let cosV = CGFloat(abs(cos(p * 2 * .pi)))   // terminator x-scale: 1 at new/full, 0 at quarters
            let gibbous = p > 0.25 && p < 0.75
            let litHalf  = CGRect(x: waxing ? x : x - r, y: cy - r, width: r, height: r * 2)
            let darkHalf = CGRect(x: waxing ? x - r : x, y: cy - r, width: r, height: r * 2)
            let terminator = CGRect(x: x - r * cosV, y: cy - r, width: r * 2 * cosV, height: r * 2)

            // Lit semicircle
            var half = g
            half.clip(to: Path(litHalf))
            half.fill(Path(ellipseIn: disc), with: litShading)

            if gibbous {
                // Bulge past the middle: lit terminator ellipse on the dark half
                var bulge = g
                bulge.clip(to: Path(darkHalf))
                bulge.fill(Path(ellipseIn: terminator), with: litShading)
            } else {
                // Crescent: dark terminator ellipse eats into the lit half
                var bite = g
                bite.clip(to: Path(litHalf))
                bite.fill(Path(ellipseIn: terminator), with: .color(dark))
            }
        }
    }

    private func drawCloud(_ ctx: GraphicsContext, _ cx: CGFloat, _ cy: CGFloat,
                           _ scale: CGFloat, _ col: Color, _ alpha: Double) {
        if alpha <= 0 { return }
        let puffs: [(CGFloat, CGFloat, CGFloat)] = [(-34, 6, 26), (-12, -6, 34), (14, -4, 32), (36, 6, 24), (0, 10, 30)]
        for (dx, dy, pr) in puffs {
            let x = cx + dx * scale, y = cy + dy * scale, r = pr * scale
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                     with: .radialGradient(
                        Gradient(colors: [col.opacity(alpha), col.opacity(0)]),
                        center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
        }
    }

    private func drawRain(_ ctx: GraphicsContext, _ W: CGFloat, _ H: CGFloat, _ t: Double,
                          _ wind: Double, _ p: SkyField.Set, _ f: (CGFloat) -> Double) {
        let ang = wind * 10
        for d in p.rain {
            let y = (d.ny * H + t * d.sp).truncatingRemainder(dividingBy: H + d.len)
            let a = f(y); if a <= 0 { continue }
            let x = d.nx * W + (y / H) * ang
            var path = Path()
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x + ang * 0.14, y: y + d.len))
            ctx.stroke(path, with: .color(Color(red: 0.75, green: 0.84, blue: 1.0).opacity(0.42 * a)),
                       style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        }
    }

    private func drawSnow(_ ctx: GraphicsContext, _ W: CGFloat, _ H: CGFloat, _ t: Double,
                          _ p: SkyField.Set, _ f: (CGFloat) -> Double) {
        for fl in p.snow {
            let y = (fl.ny * H + t * fl.sp).truncatingRemainder(dividingBy: H + 8)
            let a = f(y); if a <= 0 { continue }
            let x = fl.nx * W + sin(t * fl.sw + fl.ph) * fl.drift
            let r = fl.r
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                     with: .color(.white.opacity(0.85 * a)))
        }
    }

    private func drawFog(_ ctx: GraphicsContext, _ W: CGFloat, _ H: CGFloat, _ t: Double,
                         _ night: Bool, _ p: SkyField.Set, _ f: (CGFloat) -> Double) {
        let col: Color = night ? Color(red: 0.59, green: 0.63, blue: 0.69)
                                : Color(red: 0.88, green: 0.90, blue: 0.93)
        for b in p.fog {
            let y = b.ny * H + sin(t * 0.3 + b.ph) * b.amp
            let a = f(y); if a <= 0 { continue }
            ctx.fill(Path(CGRect(x: 0, y: y - b.h, width: W, height: b.h * 2)),
                     with: .linearGradient(
                        Gradient(stops: [
                            .init(color: col.opacity(0), location: 0),
                            .init(color: col.opacity(0.16 * a), location: 0.5),
                            .init(color: col.opacity(0), location: 1)]),
                        startPoint: CGPoint(x: 0, y: y - b.h),
                        endPoint:   CGPoint(x: 0, y: y + b.h)))
        }
    }

    private func drawAurora(_ ctx: GraphicsContext, _ W: CGFloat, _ H: CGFloat,
                            baseY: CGFloat, t: Double, f: (CGFloat) -> Double) {
        let bands: [(Color, CGFloat, Double)] = [
            (Color(red: 0.27, green: 0.94, blue: 0.67), 0,   0.16),
            (Color(red: 0.35, green: 0.67, blue: 1.0),  -14, 0.12),
            (Color(red: 0.63, green: 0.35, blue: 1.0),  12,  0.10),
        ]
        for (col, off, amax) in bands {
            var path = Path()
            var firstY = baseY
            var x: CGFloat = 0
            while x <= W {
                let y = baseY + off + sin(x * 0.02 + t * 0.6) * 14 + sin(x * 0.008 - t * 0.3) * 10
                if x == 0 { firstY = y; path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
                x += 8
            }
            path.addLine(to: CGPoint(x: W, y: firstY - 70))
            path.addLine(to: CGPoint(x: 0, y: firstY - 70))
            path.closeSubpath()
            ctx.fill(path, with: .linearGradient(
                Gradient(stops: [
                    .init(color: col.opacity(0), location: 0),
                    .init(color: col.opacity(amax * f(baseY)), location: 0.6),
                    .init(color: col.opacity(0), location: 1)]),
                startPoint: CGPoint(x: 0, y: baseY - 70),
                endPoint:   CGPoint(x: 0, y: baseY + 20)))
        }
    }

    // Deterministic, stateless lightning: one strike per ~4.5s window
    private func drawStrike(_ ctx: GraphicsContext, _ W: CGFloat, _ H: CGFloat, _ t: Double) {
        let period = 4.5
        let phase = t.truncatingRemainder(dividingBy: period)
        guard phase < 0.4 else { return }
        let intensity = (0.4 - phase) / 0.4
        // Flash
        ctx.fill(Path(CGRect(x: 0, y: 0, width: W, height: H * 0.6)),
                 with: .color(Color(red: 0.78, green: 0.86, blue: 1.0).opacity(intensity * 0.28)))
        // Bolt — seeded by which window we're in so it's stable during the flash
        var rng = LCG(seed: UInt64(t / period) &* 2654435761 &+ 1)
        var path = Path()
        var x = W * (0.3 + rng.next() * 0.4)
        var y: CGFloat = 0
        path.move(to: CGPoint(x: x, y: y))
        while y < H * 0.55 {
            y += 20 + rng.next() * 20
            x += (rng.next() - 0.5) * 48
            path.addLine(to: CGPoint(x: x, y: y))
        }
        ctx.stroke(path, with: .color(Color(red: 0.86, green: 0.92, blue: 1.0).opacity(intensity)),
                   style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }
}

// MARK: - Sun times (epoch seconds, timezone-independent)
// MARK: - Shared backdrop
/// The live two-location sky built from WeatherService. Used behind the dashboard
/// and Settings so every top-level screen sits in the same sky.
struct SkyBackdrop: View {
    @ObservedObject var weatherService: WeatherService
    var scrollOffset: CGFloat = 0
    /// >1 draws the sky taller than the screen and scrolls it at a fraction of
    /// the content speed, so the seam rises and their sky comes up behind the
    /// cards about them. 1 keeps it fixed.
    var stretch: CGFloat = 1
    var live: Bool = true
    @AppStorage("useFahrenheit") private var useImperial = false

    var body: some View {
        let myCur  = weatherService.myWeather?.current
        let herCur = weatherService.herWeather?.current
        let now = Date().timeIntervalSince1970
        // Normalised temperature gap: 12°C (≈22°F) or more reads as fully "far apart"
        let spread: Double = {
            guard let a = myCur?.temp, let b = herCur?.temp else { return 0 }
            return min(1, abs(a - b) / (useImperial ? 22 : 12))
        }()
        GeometryReader { g in
            let screenH = g.size.height
            let travel  = screenH * (stretch - 1)
            LivingSkyView(topIcon: myCur?.weather.first?.icon  ?? "01d",
                          botIcon: herCur?.weather.first?.icon ?? "01d",
                          topWind: myCur?.wind_speed ?? 0, botWind: herCur?.wind_speed ?? 0,
                          topSun: SkySun(sunrise: myCur?.sunrise ?? 0, sunset: myCur?.sunset ?? 0, now: now),
                          botSun: SkySun(sunrise: herCur?.sunrise ?? 0, sunset: herCur?.sunset ?? 0, now: now),
                          topMoonPhase: weatherService.myWeather?.daily.first?.moon_phase  ?? 0.25,
                          botMoonPhase: weatherService.herWeather?.daily.first?.moon_phase ?? 0.25,
                          tempSpread: spread,
                          stretch: stretch, live: live)
                .frame(width: g.size.width, height: screenH * stretch)
                .offset(y: max(-travel, min(0, scrollOffset * 0.25)))
        }
    }
}

extension SkyTint {
    /// Deep zenith stop of each live sky — what cards saturate their SkyGlass with
    static func live(_ ws: WeatherService) -> SkyTint {
        SkyTint(top: getSkyColor(for: ws.myWeather?.current.weather.first?.icon ?? "01d", isTop: true),
                bottom: getSkyColor(for: ws.herWeather?.current.weather.first?.icon ?? "01d", isTop: true))
    }
}

struct SkySun {
    var sunrise: TimeInterval = 0
    var sunset: TimeInterval = 0
    var now: TimeInterval = 0
    var valid: Bool { sunrise > 0 && sunset > 0 && now > 0 && sunset > sunrise }
}

// MARK: - Device tilt for parallax
// Non-@Published on purpose: the Canvas is redrawn every TimelineView tick and
// reads x/y live, so we don't want CoreMotion to also invalidate the view.
final class SkyMotion: ObservableObject {
    private(set) var x: Double = 0   // -1…1 roll  (tilt left/right from rest)
    private(set) var y: Double = 0   // -1…1 pitch (tilt toward/away from rest)
    private let mgr = CMMotionManager()
    private var ref: (roll: Double, pitch: Double)?   // orientation when tracking began

    func start() {
        guard mgr.isDeviceMotionAvailable, !mgr.isDeviceMotionActive else { return }
        ref = nil
        mgr.deviceMotionUpdateInterval = 1.0 / 60.0
        mgr.startDeviceMotionUpdates()   // no queue — we poll the latest value each frame
    }

    func stop() {
        guard mgr.isDeviceMotionActive else { return }
        mgr.stopDeviceMotionUpdates()
        x = 0; y = 0; ref = nil
    }

    /// Poll the freshest attitude and advance the smoothed tilt. Call once per frame
    /// from the render loop — avoids CoreMotion callbacks starving on the main queue.
    /// Tilt is measured RELATIVE to however the phone is first held (absolute pitch is
    /// ~90° in portrait, which would otherwise peg the vertical axis and never respond).
    func sample() {
        guard let m = mgr.deviceMotion else { return }
        let roll = m.attitude.roll, pitch = m.attitude.pitch
        if ref == nil { ref = (roll, pitch) }
        let tx = max(-1, min(1, (roll  - ref!.roll ) / (.pi / 9)))   // full at ~20°
        let ty = max(-1, min(1, (pitch - ref!.pitch) / (.pi / 9)))
        x += (tx - x) * 0.18   // low-pass smoothing
        y += (ty - y) * 0.18
    }
}

// MARK: - Scene descriptor
private struct Scene {
    enum Cond { case clear, cloudy, rain, storm, snow, fog, aurora }
    let cond: Cond
    let isDay: Bool
    let wind: Double
    let sun: SkySun
    let moonPhase: Double

    init(icon: String, wind: Double, sun: SkySun, moonPhase: Double = 0.25) {
        self.isDay = !icon.hasSuffix("n")
        self.wind = wind
        self.sun = sun
        self.moonPhase = moonPhase
        if icon.contains("01")      { cond = .clear }
        else if icon.contains("02") || icon.contains("03") || icon.contains("04") { cond = .cloudy }
        else if icon.contains("09") || icon.contains("10") { cond = .rain }
        else if icon.contains("11") { cond = .storm }
        else if icon.contains("13") { cond = .snow }
        else if icon.contains("50") { cond = .fog }
        else { cond = .clear }
    }

    // Normalised motion multiplier from wind (km/h)
    var windFactor: Double { min(2.0, max(0.5, wind / 18.0)) }

    // How stormy this side is (0 calm … 1 violent) — drives the meeting line
    var turbulence: Double {
        switch cond {
        case .clear:  return 0.0
        case .aurora: return 0.15
        case .cloudy: return 0.30
        case .fog:    return 0.45
        case .snow:   return 0.50
        case .rain:   return 0.65
        case .storm:  return 1.00
        }
    }
}

// MARK: - Particle field (stable, generated once)
final class SkyField {
    struct Star  { let nx, ny, r, base, amp, sp, ph: CGFloat }
    struct Drop  { let nx, ny, len, sp: CGFloat }
    struct Flake { let nx, ny, r, sp, drift, ph, sw: CGFloat }
    struct Cloud { let ny, scale, sp, phPx: CGFloat }
    struct Band  { let ny, amp, ph, h: CGFloat }
    struct Set {
        let stars: [Star]; let rain: [Drop]; let snow: [Flake]
        let clouds: [Cloud]; let fog: [Band]
    }

    let top: Set
    let bot: Set

    init() {
        // Top half occupies upper region, bottom half the lower — with overlap
        top = SkyField.make(yLo: 0.00, yHi: 0.66, seed: 0x51ED)
        bot = SkyField.make(yLo: 0.34, yHi: 1.00, seed: 0xB0A7)
    }

    private static func make(yLo: CGFloat, yHi: CGFloat, seed: UInt64) -> Set {
        var r = LCG(seed: seed)
        func y() -> CGFloat { yLo + CGFloat(r.next()) * (yHi - yLo) }
        let stars = (0..<80).map { _ in
            Star(nx: CGFloat(r.next()), ny: y(), r: 0.4 + CGFloat(r.next()) * 1.0,
                 base: 0.30 + CGFloat(r.next()) * 0.50, amp: 0.1 + CGFloat(r.next()) * 0.3,
                 sp: 0.6 + CGFloat(r.next()) * 1.6, ph: CGFloat(r.next()) * .pi * 2) }
        let rain = (0..<64).map { _ in
            Drop(nx: CGFloat(r.next()), ny: CGFloat(r.next()),
                 len: 9 + CGFloat(r.next()) * 11, sp: 260 + CGFloat(r.next()) * 180) }
        let snow = (0..<44).map { _ in
            Flake(nx: CGFloat(r.next()), ny: CGFloat(r.next()), r: 1 + CGFloat(r.next()) * 1.8,
                  sp: 26 + CGFloat(r.next()) * 34, drift: 6 + CGFloat(r.next()) * 14,
                  ph: CGFloat(r.next()) * .pi * 2, sw: 0.5 + CGFloat(r.next()) * 0.9) }
        let clouds = (0..<5).map { _ in
            Cloud(ny: y(), scale: 0.7 + CGFloat(r.next()) * 0.55,
                  sp: 4 + CGFloat(r.next()) * 10, phPx: CGFloat(r.next())) }
        let fog = (0..<3).map { i in
            Band(ny: yLo + (yHi - yLo) * (0.25 + CGFloat(i) * 0.3),
                 amp: 6 + CGFloat(r.next()) * 8, ph: CGFloat(r.next()) * .pi * 2,
                 h: 30 + CGFloat(r.next()) * 30) }
        return Set(stars: stars, rain: rain, snow: snow, clouds: clouds, fog: fog)
    }
}

// MARK: - Helpers
private struct LCG {
    var s: UInt64
    init(seed: UInt64) { s = seed == 0 ? 0x9E3779B9 : seed }
    mutating func next() -> CGFloat {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat(s >> 11) / CGFloat(UInt64(1) << 53)
    }
}

private func smoothstep(_ e0: CGFloat, _ e1: CGFloat, _ x: CGFloat) -> CGFloat {
    let t = min(1, max(0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)
}

private func clamp01(_ x: Double) -> Double { min(1, max(0, x)) }
private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
