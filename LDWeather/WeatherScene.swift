import Foundation
import SpriteKit
import UIKit

class WeatherScene: SKScene {
    var weatherType: String
    private var emitter: SKEmitterNode?
    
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
        setupParticles()
        if weatherType.contains("thunderstorm") || weatherType.contains("bolt") {
            setupLightning()
        }
    }
    
    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        emitter?.position = CGPoint(x: size.width / 2, y: size.height + 50)
        emitter?.particlePositionRange = CGVector(dx: size.width, dy: 0)
    }
    
    private func createDropTexture() -> SKTexture {
        let size = CGSize(width: 8, height: 8)
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        let context = UIGraphicsGetCurrentContext()!
        context.setFillColor(UIColor.white.withAlphaComponent(0.8).cgColor)
        context.fillEllipse(in: CGRect(origin: .zero, size: size))
        let image = UIGraphicsGetImageFromCurrentImageContext()!
        UIGraphicsEndImageContext()
        return SKTexture(image: image)
    }
    
    func setupParticles() {
        emitter?.removeFromParent()
        let newEmitter = SKEmitterNode()
        newEmitter.particleTexture = createDropTexture()
        newEmitter.emissionAngle = -.pi / 2
        
        if weatherType.contains("rain") || weatherType.contains("drizzle") {
            newEmitter.particleBirthRate = 180
            newEmitter.particleLifetime = 2.5
            newEmitter.particleSpeed = 700
            newEmitter.yAcceleration = -900
            newEmitter.particleSize = CGSize(width: 1.5, height: 25)
            newEmitter.particleAlpha = 0.4
            newEmitter.particleColor = .white
        } else if weatherType.contains("snow") {
            newEmitter.particleBirthRate = 40
            newEmitter.particleLifetime = 10.0
            newEmitter.particleSpeed = 40
            newEmitter.yAcceleration = -30
            newEmitter.xAcceleration = 10
            newEmitter.particleSize = CGSize(width: 4, height: 4)
            newEmitter.particleAlpha = 0.7
            newEmitter.particleAlphaRange = 0.3
            newEmitter.particleScale = 0.5
            newEmitter.particleScaleRange = 0.5
            newEmitter.particleColor = .white
            newEmitter.particleAction = SKAction.repeatForever(SKAction.sequence([
                SKAction.moveBy(x: 20, y: 0, duration: 2),
                SKAction.moveBy(x: -20, y: 0, duration: 2)
            ]))
        } else { return }
        
        newEmitter.position = CGPoint(x: size.width / 2, y: size.height + 50)
        newEmitter.particlePositionRange = CGVector(dx: size.width, dy: 0)
        newEmitter.advanceSimulationTime(5.0)
        addChild(newEmitter)
        self.emitter = newEmitter
    }
    
    func setupLightning() {
        let flash = SKAction.sequence([
            SKAction.wait(forDuration: 2.0, withRange: 5.0),
            SKAction.run { [weak self] in
                let flashNode = SKSpriteNode(color: .white, size: self?.size ?? .zero)
                flashNode.position = CGPoint(x: (self?.size.width ?? 0)/2, y: (self?.size.height ?? 0)/2)
                flashNode.alpha = 0
                flashNode.zPosition = -1
                self?.addChild(flashNode)
                flashNode.run(SKAction.sequence([
                    SKAction.fadeAlpha(to: 0.3, duration: 0.1),
                    SKAction.fadeAlpha(to: 0, duration: 0.2),
                    SKAction.removeFromParent()
                ]))
            }
        ])
        run(SKAction.repeatForever(flash))
    }
}
