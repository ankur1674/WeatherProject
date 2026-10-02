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

// MARK: - STORM RADAR CARD
// MARK: - RainViewer data model

private struct RVFrame: Identifiable {
    let id   = UUID()
    let time: TimeInterval
    let path: String

    var ageLabel: String {
        let mins = Int((Date().timeIntervalSince1970 - time) / 60)
        if mins <= 0  { return "Live" }
        if mins < 60  { return "\(mins)m ago" }
        return "\(mins / 60)h \(mins % 60)m ago"
    }
}

@MainActor
private class RainViewerService: ObservableObject {
    @Published var frames:    [RVFrame] = []
    @Published var isLoading: Bool      = true
    @Published var failed:    Bool      = false

    func fetch() async {
        guard let url = URL(string: "https://api.rainviewer.com/public/weather-maps.json") else { return }
        guard let (data, _) = try? await URLSession.shared.data(from: url) else { failed = true; isLoading = false; return }
        struct Root: Decodable {
            struct Radar: Decodable {
                struct Frame: Decodable { let time: TimeInterval; let path: String }
                let past: [Frame]; let nowcast: [Frame]
            }
            let radar: Radar
        }
        guard let root = try? JSONDecoder().decode(Root.self, from: data) else { failed = true; isLoading = false; return }
        frames = (root.radar.past + root.radar.nowcast).map { RVFrame(time: $0.time, path: $0.path) }
        isLoading = false
    }
}

// MARK: - City annotation

private final class CityAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let title:      String?
    let uiColor:    UIColor
    init(_ title: String, lat: Double, lon: Double, color: UIColor) {
        self.coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
        self.title = title; self.uiColor = color
    }
}

// MARK: - Radar map (UIViewRepresentable)

private struct RadarMapView: UIViewRepresentable {
    let myLat:  Double; let myLon:  Double
    let herLat: Double; let herLon: Double
    let myCity: String; let herCity: String
    let myColor: UIColor; let herColor: UIColor
    let tilePath: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.overrideUserInterfaceStyle = .dark
        map.isScrollEnabled  = false; map.isZoomEnabled   = false
        map.isRotateEnabled  = false; map.isPitchEnabled   = false
        map.showsCompass     = false; map.showsScale        = false
        map.showsUserLocation = false
        map.delegate = context.coordinator

        // Strip all POI clutter — show only land/water shapes
        if #available(iOS 16, *) {
            let cfg = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
            cfg.pointOfInterestFilter = .excludingAll
            cfg.showsTraffic = false
            map.preferredConfiguration = cfg
        } else {
            map.mapType = .mutedStandard
        }

        // Dark tint overlay — sits above tiles, below annotations
        let darkOverlay = UIView()
        darkOverlay.backgroundColor = UIColor(white: 0, alpha: 0.55)
        darkOverlay.isUserInteractionEnabled = false
        darkOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        map.addSubview(darkOverlay)

        let latMid  = (myLat + herLat) / 2
        let lonMid  = (myLon + herLon) / 2
        let latSpan = max(abs(myLat - herLat) * 2.2, 4.0)
        let lonSpan = max(abs(myLon - herLon) * 2.2, 4.0)
        map.setRegion(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: latMid, longitude: lonMid),
            span:   MKCoordinateSpan(latitudeDelta: latSpan, longitudeDelta: lonSpan)
        ), animated: false)

        map.addAnnotations([
            CityAnnotation(myCity,  lat: myLat,  lon: myLon,  color: myColor),
            CityAnnotation(herCity, lat: herLat, lon: herLon, color: herColor),
        ])
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        map.overlays.filter { $0 is MKTileOverlay }.forEach { map.removeOverlay($0) }
        guard !tilePath.isEmpty else { return }
        let overlay = MKTileOverlay(
            urlTemplate: "https://tilecache.rainviewer.com\(tilePath)/256/{z}/{x}/{y}/6/1_1.png")
        overlay.canReplaceMapContent = false
        map.addOverlay(overlay, level: .aboveLabels)
    }

    class Coordinator: NSObject, MKMapViewDelegate {
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let tile = overlay as? MKTileOverlay else { return MKOverlayRenderer(overlay: overlay) }
            let r = MKTileOverlayRenderer(tileOverlay: tile)
            r.alpha = 0.82
            return r
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let ann = annotation as? CityAnnotation else { return nil }
            let view = MKAnnotationView(annotation: annotation, reuseIdentifier: nil)
            view.canShowCallout = false

            let size: CGFloat = 12
            let dot = UIView(frame: CGRect(x: 0, y: 0, width: size, height: size))
            dot.backgroundColor     = ann.uiColor
            dot.layer.cornerRadius  = size / 2
            dot.layer.borderWidth   = 1.5
            dot.layer.borderColor   = UIColor.white.cgColor
            dot.layer.shadowColor   = ann.uiColor.cgColor
            dot.layer.shadowRadius  = 6
            dot.layer.shadowOpacity = 1.0
            dot.layer.shadowOffset  = .zero

            let label = UILabel()
            label.text      = String((ann.title ?? "").prefix(9)).uppercased()
            label.font      = UIFont.systemFont(ofSize: 7.5, weight: .heavy)
            label.textColor = UIColor.white.withAlphaComponent(0.9)
            label.sizeToFit()

            let pad: CGFloat = 4
            let bgW = label.frame.width + pad * 2
            let bgH = label.frame.height + pad
            let bg  = UIView(frame: CGRect(x: 0, y: 0, width: bgW, height: bgH))
            bg.backgroundColor    = UIColor(white: 0, alpha: 0.55)
            bg.layer.cornerRadius = bgH / 2
            label.center = CGPoint(x: bgW / 2, y: bgH / 2)
            bg.addSubview(label)
            bg.frame.origin = CGPoint(x: dot.frame.midX - bgW / 2, y: -(bgH + 4))

            let container = UIView()
            container.addSubview(bg)
            container.addSubview(dot)
            container.frame = CGRect(
                x: 0, y: 0,
                width: max(dot.frame.width, bgW),
                height: dot.frame.maxY + (bg.frame.height + 4)
            )
            dot.center.x = container.frame.width / 2
            bg.center.x  = container.frame.width / 2

            view.addSubview(container)
            view.frame = container.bounds
            view.centerOffset = CGPoint(x: 0, y: -dot.frame.midY)
            return view
        }
    }
}

// MARK: - Storm Radar Card

struct StormRadarCard: View {
    let myHourly:  [HourlyWeather]
    let herHourly: [HourlyWeather]
    let myIcon:    String
    let herIcon:   String
    let myCity:    String
    let herCity:   String
    let myAccent:  Color
    let herAccent: Color
    let myLat:     Double
    let myLon:     Double
    let herLat:    Double
    let herLon:    Double

    @StateObject private var radar     = RainViewerService()
    @State private var frameIndex      = 0
    @State private var isPlaying       = false
    @State private var animTimer: Timer? = nil

    private var currentFrame: RVFrame? { radar.frames.isEmpty ? nil : radar.frames[frameIndex] }

    private func startAnimation() {
        guard !radar.frames.isEmpty else { return }
        isPlaying = true
        animTimer = Timer.scheduledTimer(withTimeInterval: 0.65, repeats: true) { _ in
            frameIndex = (frameIndex + 1) % radar.frames.count
        }
    }

    private func stopAnimation() {
        animTimer?.invalidate(); animTimer = nil; isPlaying = false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            // ── Header ──────────────────────────────────────────────
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.green.opacity(0.9))
                    Text("LIVE RADAR")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundColor(.white.opacity(0.55))
                        .tracking(1.5)
                }
                Spacer()
                if !radar.isLoading, let frame = currentFrame {
                    HStack(spacing: 4) {
                        Circle().fill(.green).frame(width: 5, height: 5)
                            .opacity(isPlaying ? 1 : 0.5)
                        Text(frame.ageLabel)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.38))
                            .contentTransition(.numericText())
                    }
                }
            }
            .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 14)

            // ── Map (with dark vignette mask) ────────────────────────
            ZStack {
                if radar.isLoading {
                    ZStack {
                        Color.white.opacity(0.03)
                        VStack(spacing: 10) {
                            ProgressView().tint(.white.opacity(0.4))
                            Text("Fetching radar…")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundColor(.white.opacity(0.28))
                        }
                    }
                } else if radar.failed || radar.frames.isEmpty {
                    ZStack {
                        Color.white.opacity(0.03)
                        Text("Radar unavailable")
                            .font(.system(size: 13, design: .rounded))
                            .foregroundColor(.white.opacity(0.28))
                    }
                } else {
                    RadarMapView(
                        myLat: myLat, myLon: myLon,
                        herLat: herLat, herLon: herLon,
                        myCity: myCity, herCity: herCity,
                        myColor:  UIColor(myAccent),
                        herColor: UIColor(herAccent),
                        tilePath: currentFrame?.path ?? ""
                    )
                    // Gradient mask: fades map into card at top & bottom
                    .mask(
                        VStack(spacing: 0) {
                            LinearGradient(colors: [.clear, .black],
                                           startPoint: .top, endPoint: .bottom)
                                .frame(height: 28)
                            Color.black
                            LinearGradient(colors: [.black, .clear],
                                           startPoint: .top, endPoint: .bottom)
                                .frame(height: 28)
                        }
                    )
                }
            }
            .frame(height: 190)

            // ── City legend overlaid at bottom of map ────────────────
            if !radar.isLoading && !radar.failed {
                HStack(spacing: 14) {
                    cityChip(name: myCity, color: myAccent)
                    cityChip(name: herCity, color: herAccent)
                    Spacer()
                    // Precipitation scale
                    HStack(spacing: 4) {
                        Text("Light")
                            .font(.system(size: 8, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.28))
                        LinearGradient(
                            colors: [Color(red: 0.15, green: 0.75, blue: 0.35),
                                     Color(red: 0.15, green: 0.45, blue: 1.0),
                                     Color(red: 1.0, green: 0.75, blue: 0.0),
                                     Color(red: 1.0, green: 0.18, blue: 0.0)],
                            startPoint: .leading, endPoint: .trailing)
                        .frame(width: 44, height: 3)
                        .clipShape(Capsule())
                        Text("Heavy")
                            .font(.system(size: 8, weight: .medium, design: .rounded))
                            .foregroundColor(.white.opacity(0.28))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }

            // ── Timeline ─────────────────────────────────────────────
            if !radar.isLoading && !radar.failed && !radar.frames.isEmpty {
                HStack(spacing: 8) {
                    // Play / pause
                    Button {
                        if isPlaying { stopAnimation() } else {
                            // jump to start then play
                            frameIndex = 0
                            startAnimation()
                        }
                    } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white.opacity(0.75))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(Color.white.opacity(0.1)))
                            .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    // Frame pills — tappable
                    HStack(spacing: 3) {
                        ForEach(Array(radar.frames.enumerated()), id: \.offset) { i, _ in
                            let isCurrent = i == frameIndex
                            Capsule()
                                .fill(isCurrent ? Color.white : Color.white.opacity(0.18))
                                .frame(width: isCurrent ? 18 : 6, height: 4)
                                .animation(.spring(response: 0.28, dampingFraction: 0.8), value: frameIndex)
                                .onTapGesture { stopAnimation(); frameIndex = i }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    Text(currentFrame?.ageLabel ?? "")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.35))
                        .frame(width: 46, alignment: .trailing)
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 18)
            } else if radar.isLoading {
                Spacer().frame(height: 18)
            }
        }
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(Color.white.opacity(0.1), lineWidth: 1))
        .task { await radar.fetch() }
        .onDisappear { stopAnimation() }
    }

    @ViewBuilder
    private func cityChip(name: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
                .shadow(color: color.opacity(0.8), radius: 3)
            Text(name.prefix(10))
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.55))
                .lineLimit(1)
        }
    }
}
