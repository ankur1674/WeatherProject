import SwiftUI

// MARK: - Living Sky
// One continuous animated sky that fades from your weather (top) into your
// partner's (bottom) through a soft blend zone — no seam. The base gradient is
// the existing `getSkyColor` 4-stop; the animated celestial + particle layers
// are drawn on top in a Canvas, faded by height so the two skies merge.
//
// Battery guards (all on by default):
//   • 30fps cap via TimelineView(minimumInterval:)
//   • pauses when app isn't active (scenePhase)
//   • static single frame under Low Power Mode
//   • static single frame under Reduce Motion
//   • user opt-out via the "animatedSky" AppStorage toggle
struct LivingSkyView: View {
    let topIcon: String
    let botIcon: String
    var topWind: Double = 0      // km/h
    var botWind: Double = 0

    @AppStorage("animatedSky") private var animatedSky = true
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var start = Date()

    private let field = SkyField()

    private var shouldAnimate: Bool {
        animatedSky && !reduceMotion && !lowPower && scenePhase == .active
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
                        draw(ctx, size, tl.date.timeIntervalSince(start))
                    }
                    .allowsHitTesting(false)
                }
            } else {
                // Static illustrated frame — still shows sun/moon/clouds, zero cost
                Canvas { ctx, size in draw(ctx, size, 0) }
                    .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    // MARK: Render
    private func draw(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        let W = size.width, H = size.height

        // Faint light where the two skies meet
        let meetRect = CGRect(x: 0, y: H * 0.42, width: W, height: H * 0.16)
        ctx.fill(Path(meetRect), with: .linearGradient(
            Gradient(stops: [
                .init(color: .white.opacity(0),    location: 0),
                .init(color: .white.opacity(0.05), location: 0.5),
                .init(color: .white.opacity(0),    location: 1),
            ]),
            startPoint: CGPoint(x: 0, y: meetRect.minY),
            endPoint:   CGPoint(x: 0, y: meetRect.maxY)))

        let top = Scene(icon: topIcon, wind: topWind)
        let bot = Scene(icon: botIcon, wind: botWind)
        drawScene(ctx, size, t, top, field.top, celYFrac: 0.22, isTopHalf: true)
        drawScene(ctx, size, t, bot, field.bot, celYFrac: 0.78, isTopHalf: false)
    }

    // Smoothstep-based height fade so each half dissolves into the other
    private func fade(_ y: CGFloat, _ H: CGFloat, top: Bool) -> Double {
        let s = smoothstep(H * (top ? 0.34 : 0.36), H * (top ? 0.64 : 0.66), y)
        return top ? Double(1 - s) : Double(s)
    }

    private func drawScene(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double,
                           _ s: Scene, _ p: SkyField.Set, celYFrac: CGFloat, isTopHalf: Bool) {
        let W = size.width, H = size.height
        let night = !s.isDay
        let heavy = s.cond == .storm || s.cond == .fog
        let cloudDim = (s.cond == .cloudy || s.cond == .rain || s.cond == .snow) ? 0.5 : 1.0
        let f: (CGFloat) -> Double = { self.fade($0, H, top: isTopHalf) }

        // Stars
        if night && !heavy {
            for st in p.stars {
                let x = st.nx * W, y = st.ny * H
                let a = (st.base + st.amp * sin(t * st.sp + st.ph)) * cloudDim * f(y)
                if a <= 0 { continue }
                let r = st.r
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                         with: .color(Color(red: 0.86, green: 0.91, blue: 1.0).opacity(min(1, a))))
            }
        }

        // Celestial (clear / cloudy / aurora only)
        if !heavy && (s.cond == .clear || s.cond == .cloudy || s.cond == .aurora) {
            let cy = H * celYFrac
            let a = f(cy)
            if night { drawMoon(ctx, W, H, cy, a) }
            else     { drawSun(ctx, W, H, cy, a, rays: s.cond == .clear, t: t) }
        }

        // Aurora
        if s.cond == .aurora && night {
            drawAurora(ctx, W, H, baseY: isTopHalf ? H * 0.14 : H * 0.62, t: t, f: f)
        }

        // Clouds
        if [.cloudy, .rain, .snow, .storm, .fog].contains(s.cond) {
            let col: Color = night ? Color(red: 0.47, green: 0.52, blue: 0.59)
                                    : Color(red: 0.92, green: 0.94, blue: 0.96)
            let alpha = s.cond == .fog ? 0.10 : (night ? 0.28 : 0.60)
            for c in p.clouds {
                let x = (c.phPx * (W + 160) + t * c.sp * s.windFactor).truncatingRemainder(dividingBy: W + 160) - 80
                drawCloud(ctx, x, c.ny * H, c.scale, col, alpha * f(c.ny * H))
            }
        }

        // Precipitation
        if s.cond == .rain || s.cond == .storm { drawRain(ctx, W, H, t, s.windFactor, p, f) }
        if s.cond == .snow { drawSnow(ctx, W, H, t, p, f) }
        if s.cond == .fog  { drawFog(ctx, W, H, t, night, p, f) }
        if s.cond == .storm { drawStrike(ctx, W, H, t) }
    }

    // MARK: Layers
    private func drawSun(_ ctx: GraphicsContext, _ W: CGFloat, _ H: CGFloat,
                         _ cy: CGFloat, _ alpha: Double, rays: Bool, t: Double) {
        var g = ctx; g.opacity = alpha
        let x = W * 0.72, r = H * 0.055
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

    private func drawMoon(_ ctx: GraphicsContext, _ W: CGFloat, _ H: CGFloat,
                          _ cy: CGFloat, _ alpha: Double) {
        var g = ctx; g.opacity = alpha
        let x = W * 0.72, r = H * 0.05
        // Glow
        g.fill(Path(ellipseIn: CGRect(x: x - r * 3, y: cy - r * 3, width: r * 6, height: r * 6)),
               with: .radialGradient(
                Gradient(colors: [Color(red: 0.70, green: 0.80, blue: 1.0).opacity(0.28),
                                  Color(red: 0.70, green: 0.80, blue: 1.0).opacity(0)]),
                center: CGPoint(x: x, y: cy), startRadius: 0, endRadius: r * 3))
        // Crescent = outer disc minus offset inner disc, via even-odd fill
        var cres = Path()
        cres.addEllipse(in: CGRect(x: x - r, y: cy - r, width: r * 2, height: r * 2))
        cres.addEllipse(in: CGRect(x: x + r * 0.42 - r * 0.8, y: cy - r * 0.12 - r * 0.8,
                                   width: r * 1.6, height: r * 1.6))
        g.fill(cres, with: .radialGradient(
            Gradient(stops: [
                .init(color: .white, location: 0),
                .init(color: Color(red: 0.86, green: 0.91, blue: 1.0), location: 0.5),
                .init(color: Color(red: 0.66, green: 0.75, blue: 0.91), location: 1)]),
            center: CGPoint(x: x - r * 0.2, y: cy - r * 0.2), startRadius: 0, endRadius: r),
            style: FillStyle(eoFill: true))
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

// MARK: - Scene descriptor
private struct Scene {
    enum Cond { case clear, cloudy, rain, storm, snow, fog, aurora }
    let cond: Cond
    let isDay: Bool
    let wind: Double

    init(icon: String, wind: Double) {
        self.isDay = !icon.hasSuffix("n")
        self.wind = wind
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
        let stars = (0..<70).map { _ in
            Star(nx: CGFloat(r.next()), ny: y(), r: 0.4 + CGFloat(r.next()) * 0.9,
                 base: 0.15 + CGFloat(r.next()) * 0.45, amp: 0.1 + CGFloat(r.next()) * 0.3,
                 sp: 0.6 + CGFloat(r.next()) * 1.6, ph: CGFloat(r.next()) * .pi * 2) }
        let rain = (0..<90).map { _ in
            Drop(nx: CGFloat(r.next()), ny: CGFloat(r.next()),
                 len: 9 + CGFloat(r.next()) * 11, sp: 260 + CGFloat(r.next()) * 180) }
        let snow = (0..<60).map { _ in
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
