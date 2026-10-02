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

// MARK: - WEATHER SCENE VIEW (SpriteKit bridge — replaces ParticleLayer)
struct WeatherSceneView: UIViewRepresentable {
    let myIcon:  String
    let herIcon: String

    private var dominantIcon: String {
        let priority = ["11","09","10","13","50","04","03","02","01"]
        for code in priority {
            if myIcon.contains(code) || herIcon.contains(code) {
                let isNight = myIcon.hasSuffix("n") && herIcon.hasSuffix("n")
                return code + (isNight ? "n" : "d")
            }
        }
        return myIcon
    }

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.backgroundColor          = .clear
        view.allowsTransparency       = true
        view.preferredFramesPerSecond = 30
        view.ignoresSiblingOrder      = true
        view.isUserInteractionEnabled = false
        let scene = WeatherScene(weatherType: dominantIcon)
        scene.size = UIScreen.main.bounds.size
        view.presentScene(scene)
        return view
    }

    func updateUIView(_ view: SKView, context: Context) {
        guard let scene = view.scene as? WeatherScene else { return }
        let newCode = dominantIcon
        if scene.weatherType != newCode { scene.weatherType = newCode }
    }
}

struct StarfieldView: View {
    // Pre-generate fixed positions so they don't re-randomize on re-render
    private struct Star { let x,y,size,duration,delay,opacity: Double }
    private let stars: [Star] = (0..<25).map { _ in
        Star(x:.random(in:0...1), y:.random(in:0...1),
             size:.random(in:1...2.5), duration:.random(in:1.5...3),
             delay:.random(in:0...2), opacity:.random(in:0.3...1))
    }
    @State private var on = false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(stars.indices, id:\.self) { i in
                    let s = stars[i]
                    Circle().fill(Color.white).frame(width:s.size,height:s.size)
                        .position(x:geo.size.width*s.x, y:geo.size.height*s.y)
                        .opacity(on ? s.opacity : s.opacity*0.3)
                        .animation(.easeInOut(duration:s.duration).repeatForever(autoreverses:true).delay(s.delay), value:on)
                }
            }
        }.onAppear { on=true }
    }
}

struct SnowView: View {
    private struct Flake { let x,size,dur,delay: Double }
    private let flakes:[Flake] = (0..<18).map { _ in
        Flake(x:.random(in:0...1), size:.random(in:2...5),
              dur:.random(in:4...9), delay:.random(in:0...5))
    }
    @State private var fall=false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(flakes.indices, id:\.self) { i in
                    let f=flakes[i]
                    Circle().fill(Color.white.opacity(0.75)).frame(width:f.size,height:f.size)
                        .position(x:geo.size.width*f.x, y:fall ? geo.size.height+30 : -20)
                        .animation(.linear(duration:f.dur).repeatForever(autoreverses:false).delay(f.delay), value:fall)
                }
            }
        }.onAppear { fall=true }
    }
}

struct RainView: View {
    private struct Drop { let x,h,dur,delay: Double }
    private let drops:[Drop] = (0..<30).map { _ in
        Drop(x:.random(in:0...1), h:.random(in:15...35),
             dur:.random(in:0.5...1.1), delay:.random(in:0...1))
    }
    @State private var fall=false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(drops.indices, id:\.self) { i in
                    let d=drops[i]
                    Capsule().fill(Color.white.opacity(0.25)).frame(width:1.2,height:d.h)
                        .position(x:geo.size.width*d.x, y:fall ? geo.size.height+60 : -40)
                        .rotationEffect(.degrees(8))
                        .animation(.linear(duration:d.dur).repeatForever(autoreverses:false).delay(d.delay), value:fall)
                }
            }
        }.onAppear { fall=true }
    }
}
