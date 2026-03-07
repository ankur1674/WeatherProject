import Foundation
import SpriteKit
import UIKit

class WeatherScene: SKScene {

    var weatherType: String {
        didSet { if weatherType != oldValue { transition(to: weatherType) } }
    }

    private var lightningTimer: Timer?

    // Exact original init signature
    init(weatherType: String) {
        self.weatherType = weatherType.lowercased()
        super.init(size: UIScreen.main.bounds.size)
        self.backgroundColor = .clear
        self.scaleMode = .resizeFill
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        view.allowsTransparency = true
        view.backgroundColor = .clear
        build(for: weatherType)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        for child in children {
            if let emitter = child as? SKEmitterNode {
                emitter.position = CGPoint(x: size.width / 2, y: size.height + 60)
                emitter.particlePositionRange = CGVector(dx: size.width * 1.4, dy: 0)
            }
        }
    }

    // Original method names kept for compatibility
    func setupParticles() { build(for: weatherType) }
    func setupLightning()  { buildLightning() }

    // MARK: - Transition
    private func transition(to code: String) {
        run(SKAction.sequence([
            SKAction.fadeOut(withDuration: 0.5),
            SKAction.run { [weak self] in self?.tearDown(); self?.build(for: code) },
            SKAction.fadeIn(withDuration: 0.7)
        ]), withKey: "wx")
    }

    private func tearDown() {
        lightningTimer?.invalidate(); lightningTimer = nil
        removeAllChildren()
    }

    // MARK: - Router
    private func build(for code: String) {
        let night = code.hasSuffix("n")
        switch true {
        case code.contains("01"):
            night ? buildNightSky() : buildClearSky()
        case code.contains("02"):
            if night { buildNightSky(); buildClouds(count: 2, opacity: 0.22) }
            else     { buildClearSky(); buildClouds(count: 2, opacity: 0.28) }
        case code.contains("03"), code.contains("04"):
            if night { buildNightSky(dim: true); buildClouds(count: 5, opacity: 0.35) }
            else     { buildClouds(count: 5, opacity: 0.50) }
        case code.contains("09"), code.contains("10"):
            buildClouds(count: 6, opacity: 0.55, dark: true)
            buildRain(heavy: code.contains("10"))
        case code.contains("11"):
            buildClouds(count: 7, opacity: 0.70, dark: true)
            buildRain(heavy: true)
            buildLightning()
        case code.contains("13"):
            if night { buildNightSky(dim: true) }
            buildClouds(count: 4, opacity: 0.35)
            buildSnow()
        case code.contains("50"):
            buildFog()
        default:
            night ? buildNightSky() : buildClearSky()
        }
    }

    // MARK: - Clear Day
    private func buildClearSky() {
        let pos = CGPoint(x: size.width * 0.72, y: size.height * 0.82)
        let pulse = SKAction.repeatForever(SKAction.sequence([
            SKAction.scale(to: 1.15, duration: 2.5),
            SKAction.scale(to: 0.95, duration: 2.5)
        ]))

        let outer = SKShapeNode(circleOfRadius: 120)
        outer.position = pos; outer.zPosition = 1
        outer.fillColor = UIColor(red: 1, green: 0.92, blue: 0.55, alpha: 0.18)
        outer.strokeColor = .clear; outer.run(pulse)

        let mid = SKShapeNode(circleOfRadius: 70)
        mid.position = pos; mid.zPosition = 2
        mid.fillColor = UIColor(red: 1, green: 0.96, blue: 0.70, alpha: 0.30)
        mid.strokeColor = .clear; mid.run(pulse)

        let core = SKShapeNode(circleOfRadius: 28)
        core.position = pos; core.zPosition = 3
        core.fillColor = UIColor(red: 1, green: 0.98, blue: 0.88, alpha: 0.85)
        core.strokeColor = UIColor(red: 1, green: 0.95, blue: 0.60, alpha: 0.4)
        core.lineWidth = 2

        let rays = SKNode()
        rays.position = pos; rays.zPosition = 2
        for i in 0..<12 {
            let ray = SKShapeNode()
            let p = CGMutablePath()
            let len = CGFloat.random(in: 38...60)
            p.move(to: CGPoint(x: 36, y: 0))
            p.addLine(to: CGPoint(x: 36 + len, y: 0))
            ray.path = p
            ray.strokeColor = UIColor(red: 1, green: 0.96, blue: 0.65,
                                      alpha: CGFloat.random(in: 0.12...0.28))
            ray.lineWidth = CGFloat.random(in: 1.2...2.5)
            ray.zRotation = CGFloat(i) * (.pi * 2 / 12)
            rays.addChild(ray)
        }
        rays.run(SKAction.repeatForever(SKAction.rotate(byAngle: .pi * 2, duration: 60)))

        [outer, mid, rays, core].forEach { addChild($0) }
    }

    // MARK: - Night Sky
    private func buildNightSky(dim: Bool = false) {
        for _ in 0..<(dim ? 30 : 55) {
            let star = SKShapeNode(circleOfRadius: CGFloat.random(in: 0.8...2.2))
            star.position = CGPoint(x: CGFloat.random(in: 0...size.width),
                                    y: CGFloat.random(in: size.height * 0.25...size.height))
            star.fillColor = UIColor.white.withAlphaComponent(CGFloat.random(in: 0.4...0.9))
            star.strokeColor = .clear; star.zPosition = 1
            star.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.wait(forDuration: Double.random(in: 0...3)),
                SKAction.fadeAlpha(to: CGFloat.random(in: 0.1...0.3), duration: Double.random(in: 0.5...1.5)),
                SKAction.fadeAlpha(to: CGFloat.random(in: 0.6...1.0), duration: Double.random(in: 0.5...1.5))
            ])))
            addChild(star)
        }
        let mPos = CGPoint(x: size.width * 0.76, y: size.height * 0.80)
        let halo = SKShapeNode(circleOfRadius: 52)
        halo.position = mPos; halo.zPosition = 1
        halo.fillColor = UIColor(red: 0.88, green: 0.92, blue: 1, alpha: 0.07)
        halo.strokeColor = UIColor(red: 0.88, green: 0.92, blue: 1, alpha: 0.12)
        halo.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.scale(to: 1.08, duration: 3), SKAction.scale(to: 0.96, duration: 3)
        ])))
        let moon = SKShapeNode(circleOfRadius: 32)
        moon.position = mPos; moon.zPosition = 2
        moon.fillColor = UIColor(red: 0.95, green: 0.96, blue: 0.88, alpha: 0.92)
        moon.strokeColor = UIColor(red: 1, green: 1, blue: 0.85, alpha: 0.25)
        moon.lineWidth = 3
        [halo, moon].forEach { addChild($0) }
    }

    // MARK: - Clouds
    private func buildClouds(count: Int, opacity: CGFloat, dark: Bool = false) {
        let color = dark
            ? UIColor(red: 0.25, green: 0.27, blue: 0.32, alpha: opacity)
            : UIColor(red: 0.95, green: 0.96, blue: 1.00, alpha: opacity)
        for i in 0..<count {
            let cloud = makeCloud(color: color)
            cloud.position = CGPoint(x: CGFloat.random(in: -200...size.width + 100),
                                     y: size.height * (0.55 + CGFloat(i) * 0.07))
            cloud.zPosition = 5 + CGFloat(i)
            cloud.setScale(CGFloat.random(in: 0.7...1.4))
            let dist = size.width + 500
            cloud.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.moveBy(x: dist, y: CGFloat.random(in: -15...15), duration: Double.random(in: 28...55)),
                SKAction.moveBy(x: -dist, y: 0, duration: 0)
            ])))
            addChild(cloud)
        }
    }

    private func makeCloud(color: UIColor) -> SKNode {
        let node = SKNode()
        let bubbles: [(CGFloat,CGFloat,CGFloat,CGFloat)] = [
            (0,0,80,44),(-48,-8,56,36),(48,-8,56,36),(-24,10,52,32),(24,10,52,32),(0,14,60,30)
        ]
        for (x,y,w,h) in bubbles {
            let b = SKShapeNode(ellipseOf: CGSize(width: w, height: h))
            b.position = CGPoint(x: x, y: y); b.fillColor = color; b.strokeColor = .clear
            node.addChild(b)
        }
        return node
    }

    // MARK: - Rain
    private func buildRain(heavy: Bool) {
        let e = SKEmitterNode()
        e.particleBirthRate     = heavy ? 280 : 160
        e.particleLifetime      = 1.2; e.particleLifetimeRange = 0.4
        e.particleSpeed         = heavy ? 900 : 650; e.particleSpeedRange = 120
        e.emissionAngle         = -.pi / 2 + 0.12; e.emissionAngleRange = 0.06
        e.yAcceleration         = -200
        e.particleSize          = CGSize(width: heavy ? 1.8 : 1.2, height: heavy ? 22 : 16)
        e.particleAlpha         = heavy ? 0.45 : 0.32; e.particleAlphaRange = 0.15
        e.particleColor         = UIColor(red: 0.75, green: 0.88, blue: 1, alpha: 1)
        e.particleColorBlendFactor = 1
        e.particleTexture       = rainTexture()
        e.position              = CGPoint(x: size.width / 2, y: size.height + 60)
        e.particlePositionRange = CGVector(dx: size.width * 1.4, dy: 0)
        e.zPosition             = 10
        e.advanceSimulationTime(2.5)
        addChild(e)

        let s = SKEmitterNode()
        s.particleBirthRate     = heavy ? 60 : 30
        s.particleLifetime      = 0.5; s.particleSpeed = 40; s.particleSpeedRange = 30
        s.emissionAngle         = .pi / 2; s.emissionAngleRange = .pi * 0.6
        s.particleSize          = CGSize(width: 2, height: 2)
        s.particleAlpha         = 0.35; s.particleAlphaRange = 0.2; s.yAcceleration = -120
        s.particleColor         = UIColor(red: 0.75, green: 0.88, blue: 1, alpha: 1)
        s.particleColorBlendFactor = 1
        s.position              = CGPoint(x: size.width / 2, y: 4)
        s.particlePositionRange = CGVector(dx: size.width, dy: 0)
        s.zPosition             = 10
        s.advanceSimulationTime(1.0)
        addChild(s)
    }

    private func rainTexture() -> SKTexture {
        let sz = CGSize(width: 2, height: 18)
        let img = UIGraphicsImageRenderer(size: sz).image { ctx in
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [UIColor.clear.cgColor, UIColor.white.cgColor] as CFArray,
                               locations: [0,1])!
            ctx.cgContext.drawLinearGradient(g, start: .zero,
                                             end: CGPoint(x: 0, y: sz.height), options: [])
        }
        return SKTexture(image: img)
    }

    // MARK: - Snow
    private func buildSnow() {
        let e = SKEmitterNode()
        e.particleBirthRate     = 28
        e.particleLifetime      = 9.0; e.particleLifetimeRange = 3.0
        e.particleSpeed         = 55;  e.particleSpeedRange = 25
        e.emissionAngle         = -.pi / 2; e.emissionAngleRange = 0.35
        e.xAcceleration         = 12;  e.yAcceleration = -22
        e.particleSize          = CGSize(width: 8, height: 8)
        e.particleScale         = 0.6; e.particleScaleRange = 0.5
        e.particleAlpha         = 0.80; e.particleAlphaRange = 0.25
        e.particleRotationRange = .pi * 2; e.particleRotationSpeed = 0.3
        e.particleColor         = UIColor(red: 0.90, green: 0.95, blue: 1, alpha: 1)
        e.particleColorBlendFactor = 1
        e.particleTexture       = snowflakeTexture()
        e.position              = CGPoint(x: size.width / 2, y: size.height + 40)
        e.particlePositionRange = CGVector(dx: size.width * 1.2, dy: 0)
        e.zPosition             = 10
        e.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.moveBy(x: 18, y: 0, duration: 2.2),
            SKAction.moveBy(x: -18, y: 0, duration: 2.2)
        ])))
        e.advanceSimulationTime(6.0)
        addChild(e)
    }

    private func snowflakeTexture() -> SKTexture {
        let sz = CGSize(width: 12, height: 12)
        let img = UIGraphicsImageRenderer(size: sz).image { ctx in
            let c = ctx.cgContext
            c.setFillColor(UIColor.white.withAlphaComponent(0.9).cgColor)
            c.fillEllipse(in: CGRect(x: 2, y: 2, width: 8, height: 8))
            c.setStrokeColor(UIColor.white.withAlphaComponent(0.7).cgColor)
            c.setLineWidth(1)
            c.move(to: CGPoint(x: 6, y: 0));  c.addLine(to: CGPoint(x: 6, y: 12))
            c.move(to: CGPoint(x: 0, y: 6));  c.addLine(to: CGPoint(x: 12, y: 6))
            c.strokePath()
        }
        return SKTexture(image: img)
    }

    // MARK: - Lightning
    private func buildLightning() {
        lightningTimer = Timer.scheduledTimer(
            withTimeInterval: Double.random(in: 2.5...7.0), repeats: false
        ) { [weak self] _ in self?.flash(); self?.buildLightning() }
    }

    private func flash() {
        let f = SKSpriteNode(color: .white, size: size)
        f.position = CGPoint(x: size.width/2, y: size.height/2)
        f.alpha = 0; f.zPosition = 20; addChild(f)
        f.run(SKAction.sequence([
            SKAction.fadeAlpha(to: CGFloat.random(in: 0.18...0.38), duration: 0.04),
            SKAction.fadeAlpha(to: 0.04, duration: 0.08),
            SKAction.fadeAlpha(to: CGFloat.random(in: 0.12...0.28), duration: 0.04),
            SKAction.fadeAlpha(to: 0, duration: 0.20),
            SKAction.removeFromParent()
        ]))
        let bolt = makeBolt()
        bolt.zPosition = 21; addChild(bolt)
        bolt.run(SKAction.sequence([
            SKAction.fadeIn(withDuration: 0.02),
            SKAction.wait(forDuration: 0.18),
            SKAction.fadeOut(withDuration: 0.15),
            SKAction.removeFromParent()
        ]))
    }

    private func makeBolt() -> SKShapeNode {
        let path = CGMutablePath()
        var x = CGFloat.random(in: size.width * 0.25...size.width * 0.75)
        var y = size.height * 0.95
        path.move(to: CGPoint(x: x, y: y))
        while y > size.height * 0.10 {
            x += CGFloat.random(in: -45...45)
            y -= CGFloat.random(in: 40...90)
            path.addLine(to: CGPoint(x: max(10, min(size.width-10, x)), y: y))
        }
        let bolt = SKShapeNode(path: path)
        bolt.strokeColor = UIColor(red: 0.85, green: 0.92, blue: 1, alpha: 0.9)
        bolt.lineWidth = CGFloat.random(in: 1.5...3.0)
        bolt.glowWidth = 6; bolt.alpha = 0
        return bolt
    }

    // MARK: - Fog
    private func buildFog() {
        for i in 0..<4 {
            let band = SKShapeNode(rect: CGRect(x: -50,
                                               y: CGFloat(i) * size.height * 0.28 - 30,
                                               width: size.width + 100,
                                               height: size.height * 0.22))
            band.fillColor = UIColor(red: 0.82, green: 0.86, blue: 0.90,
                                     alpha: CGFloat.random(in: 0.06...0.13))
            band.strokeColor = .clear; band.zPosition = 5
            band.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.moveBy(x: CGFloat.random(in: 20...50),
                                y: CGFloat.random(in: -8...8),
                                duration: Double.random(in: 12...20)),
                SKAction.moveBy(x: CGFloat.random(in: -50...(-20)),
                                y: CGFloat.random(in: -8...8),
                                duration: Double.random(in: 12...20))
            ])))
            addChild(band)
        }
    }
}
