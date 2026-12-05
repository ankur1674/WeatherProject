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

// MARK: - FACETIME CONTACT PICKER
// Presents the system CNContactPickerViewController — nothing is stored.
// The user picks a contact, we extract a FaceTime-compatible identifier
// (phone or email), open facetime:<identifier>, and dismiss immediately.
// No contact data ever touches UserDefaults, logs, or any server.
struct FaceTimeContactPicker: UIViewControllerRepresentable {

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        // Only show contacts that have a phone number or email — FaceTime requires one
        picker.predicateForEnablingContact = NSPredicate(
            format: "phoneNumbers.@count > 0 OR emailAddresses.@count > 0"
        )
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: CNContactPickerViewController, context: Context) {}

    class Coordinator: NSObject, CNContactPickerDelegate {
        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {}

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            // Prefer phone number for FaceTime video; fall back to email
            let identifier: String? = {
                if let phone = contact.phoneNumbers.first?.value.stringValue {
                    // Strip non-numeric except leading + so facetime: scheme works
                    let digits = phone.components(separatedBy: CharacterSet.decimalDigits.union(CharacterSet(charactersIn: "+")).inverted).joined()
                    return digits.isEmpty ? nil : digits
                }
                if let email = contact.emailAddresses.first?.value as String? {
                    return email
                }
                return nil
            }()

            guard let id = identifier,
                  let url = URL(string: "facetime:\(id)") else { return }

            // Open FaceTime video call — no data retained after this point
            DispatchQueue.main.async {
                UIApplication.shared.open(url)
            }
        }
    }
}

// MARK: - SHARE SHEET
// Custom activity item source — prevents iOS from adding white border/preview chrome
class ShareImageSource: NSObject, UIActivityItemSource {
    let image: UIImage
    let title: String

    init(image: UIImage, title: String) {
        self.image = image
        self.title = title
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        return image
    }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                 itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        return image
    }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                 subjectForActivityType activityType: UIActivity.ActivityType?) -> String {
        return title
    }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        metadata.iconProvider = NSItemProvider(object: image)
        metadata.imageProvider = NSItemProvider(object: image)
        return metadata
    }
}

struct IdentifiableImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct ShareSheet: UIViewControllerRepresentable {
    let image: IdentifiableImage
    let title: String

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let source = ShareImageSource(image: image.image, title: title)
        let vc = UIActivityViewController(activityItems: [source], applicationActivities: nil)
        vc.excludedActivityTypes = [.assignToContact, .addToReadingList]
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - SHARE CARD VIEW
struct ShareCardView: View {
    let myWeather:   OneCallResponse
    let herWeather:  OneCallResponse
    let myName:      String
    let partnerName: String
    let myCity:      String
    let herCity:     String
    let useImperial: Bool
    @AppStorage(Relation.storeKey) private var relationRaw = Relation.partner.rawValue
    private var relation: Relation { Relation(rawValue: relationRaw) ?? .partner }

    private func fmtTemp(_ t: Double) -> String {
        useImperial ? "\(Int(t * 9/5 + 32))°" : "\(Int(t.rounded()))°"
    }
    private func fmtFeels(_ t: Double) -> String {
        useImperial ? "Feels \(Int(t * 9/5 + 32))°" : "Feels \(Int(t.rounded()))°"
    }
    private func fmtWind(_ s: Double) -> String {
        useImperial ? "\(Int(s * 0.621371)) mph" : "\(Int(s)) km/h"
    }

    private var myIcon:    String { myWeather.current.weather.first?.icon  ?? "01d" }
    private var herIcon:   String { herWeather.current.weather.first?.icon ?? "01d" }

    private var isNight:   Bool { myIcon.hasSuffix("n") }
    private var isRain:    Bool { myIcon.contains("10") || myIcon.contains("09") }
    private var isThunder: Bool { myIcon.contains("11") }
    private var isSnow:    Bool { myIcon.contains("13") }
    private var isFog:     Bool { myIcon.contains("50") }
    private var isCloudy:  Bool { myIcon.contains("02") || myIcon.contains("03") || myIcon.contains("04") }
    private var isClear:   Bool { myIcon.contains("01") }

    private var bgGradient: [Color] {
        if isThunder { return [Color(red:0.03,green:0.02,blue:0.15), Color(red:0.07,green:0.04,blue:0.22), Color(red:0.04,green:0.02,blue:0.18)] }
        if isNight   { return [Color(red:0.02,green:0.02,blue:0.14), Color(red:0.04,green:0.04,blue:0.20), Color(red:0.03,green:0.03,blue:0.18)] }
        if isSnow    { return [Color(red:0.12,green:0.16,blue:0.34), Color(red:0.20,green:0.28,blue:0.50), Color(red:0.14,green:0.20,blue:0.40)] }
        if isRain    { return [Color(red:0.04,green:0.07,blue:0.20), Color(red:0.07,green:0.12,blue:0.30), Color(red:0.10,green:0.16,blue:0.36)] }
        if isFog     { return [Color(red:0.10,green:0.12,blue:0.24), Color(red:0.16,green:0.18,blue:0.32), Color(red:0.12,green:0.14,blue:0.26)] }
        if isCloudy  { return [Color(red:0.07,green:0.11,blue:0.26), Color(red:0.12,green:0.18,blue:0.38), Color(red:0.09,green:0.14,blue:0.30)] }
        return [Color(red:0.04,green:0.12,blue:0.42), Color(red:0.07,green:0.20,blue:0.56), Color(red:0.05,green:0.15,blue:0.48)]
    }

    private var romanticLine: String {
        let diff = abs(myWeather.current.temp - herWeather.current.temp)
        if myIcon.prefix(3) == herIcon.prefix(3) && diff < 2 { return "Same sky, different cities" }
        if isThunder               { return "Even storms can't reach you" }
        // Romantic lines for a partner; the same moments, warmly, for anyone else
        let love = relation == .partner
        if isSnow                  { return love ? "Snow can't freeze what we have" : "Snow days, miles apart" }
        if isRain                  { return "Every raindrop, thinking of you" }
        if isClear && herIcon.contains("01") { return love ? "Clear skies and clearer hearts" : "Clear skies in both cities" }
        if isNight                 { return "Sharing the same stars tonight" }
        if diff < 4                { return "Almost the same weather today" }
        if myWeather.current.temp > herWeather.current.temp { return "\(myName) sends warmth your way" }
        return "\(partnerName) is the warmer one today"
    }

    var body: some View {
        ZStack {
            // ── BACKGROUND GRADIENT ────────────────────────────────────
            LinearGradient(colors: bgGradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            // ── WEATHER CONDITION LAYER ────────────────────────────────
            weatherLayer

            // ── AMBIENT GLOWS ──────────────────────────────────────────
            Circle()
                .fill(Color(red:0.20,green:0.45,blue:1.0).opacity(0.22))
                .frame(width: 360, height: 360).blur(radius: 100)
                .offset(x: -140, y: -200)
            Circle()
                .fill(Color(red:1.0,green:0.30,blue:0.60).opacity(0.18))
                .frame(width: 320, height: 320).blur(radius: 90)
                .offset(x: 150, y: 240)

            // ── GRAIN TEXTURE ──────────────────────────────────────────
            LinearGradient(
                colors: [Color.white.opacity(0.05), .clear, Color.white.opacity(0.02), .clear],
                startPoint: .topLeading, endPoint: .bottomTrailing)

            // ── CONTENT ────────────────────────────────────────────────
            VStack(spacing: 0) {

                // HEADER
                HStack(alignment: .center) {
                    OurSkyWatermark()
                    Spacer()
                    Text(Date(), format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.57))
                }
                .padding(.horizontal, 26)
                .padding(.top, 34)
                .padding(.bottom, 8)

                Spacer(minLength: 0)

                // SIDE-BY-SIDE CITIES
                HStack(alignment: .center, spacing: 0) {

                    // MY CITY
                    cityColumn(
                        name:    myName,
                        city:    myCity.isEmpty ? "My City" : myCity,
                        weather: myWeather,
                        icon:    myIcon,
                        accent:  Color(red: 0.55, green: 0.82, blue: 1.00),
                        leading: true
                    )

                    // CENTRE DIVIDER + HEART
                    VStack(spacing: 10) {
                        Rectangle()
                            .fill(LinearGradient(
                                colors: [.clear, Color.white.opacity(0.15), .clear],
                                startPoint: .top, endPoint: .bottom))
                            .frame(width: 0.5, height: 110)
                        Image(systemName: relation.matchIcon)
                            .font(.system(size: 13))
                            .foregroundColor(Color(red: 1.0, green: 0.55, blue: 0.75))
                            .shadow(color: Color(red: 1.0, green: 0.55, blue: 0.75).opacity(0.5), radius: 6)
                        Rectangle()
                            .fill(LinearGradient(
                                colors: [.clear, Color.white.opacity(0.15), .clear],
                                startPoint: .top, endPoint: .bottom))
                            .frame(width: 0.5, height: 110)
                    }
                    .frame(width: 34)

                    // HER CITY
                    cityColumn(
                        name:    partnerName,
                        city:    herCity.isEmpty ? "Their City" : herCity,
                        weather: herWeather,
                        icon:    herIcon,
                        accent:  Color(red: 1.00, green: 0.65, blue: 0.80),
                        leading: false
                    )
                }
                .padding(.horizontal, 22)

                Spacer(minLength: 0)

                // STATS STRIP
                HStack(spacing: 0) {
                    statPair(icon: "drop.fill",
                             myVal: "\(Int((myWeather.hourly.first?.pop ?? 0) * 100))%",
                             herVal: "\(Int((herWeather.hourly.first?.pop ?? 0) * 100))%",
                             label: "RAIN",
                             color: Color(red: 0.45, green: 0.78, blue: 1.0))
                    statDivider
                    statPair(icon: "wind",
                             myVal: fmtWind(myWeather.current.wind_speed),
                             herVal: fmtWind(herWeather.current.wind_speed),
                             label: "WIND",
                             color: Color(red: 1.0, green: 0.85, blue: 0.40))
                    statDivider
                    statPair(icon: "humidity.fill",
                             myVal: "\(myWeather.daily.first?.humidity ?? 0)%",
                             herVal: "\(herWeather.daily.first?.humidity ?? 0)%",
                             label: "HUMID",
                             color: Color(red: 0.55, green: 0.90, blue: 0.75))
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 14)
                .background(Color.white.opacity(0.04))
                .overlay(Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 0.5), alignment: .top)

                // FOOTER
                VStack(spacing: 8) {
                    Rectangle()
                        .fill(LinearGradient(
                            colors: [.clear, Color.white.opacity(0.12), .clear],
                            startPoint: .leading, endPoint: .trailing))
                        .frame(height: 0.5)
                        .padding(.horizontal, 16)
                    Text(romanticLine)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.73))
                        .multilineTextAlignment(.center)
                        .italic()
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 14)
                .padding(.bottom, 28)
                .padding(.horizontal, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 390, height: 680)
        .clipShape(RoundedRectangle(cornerRadius: 46, style: .continuous))
    }

    // MARK: City column
    @ViewBuilder
    private func cityColumn(name: String, city: String, weather: OneCallResponse,
                             icon: String, accent: Color, leading: Bool) -> some View {
        VStack(alignment: leading ? .leading : .trailing, spacing: 5) {
            Text(city.uppercased())
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundColor(accent.opacity(0.85))
                .tracking(2.5)
                .lineLimit(1)
            Text(name)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(.white.opacity(0.64))

            HStack(alignment: .top, spacing: 4) {
                if !leading {
                    Image(systemName: getWeatherIcon(for: icon))
                        .font(.system(size: 18))
                        .symbolRenderingMode(.multicolor)
                        .shadow(color: .white.opacity(0.25), radius: 4)
                        .padding(.top, 14)
                }
                Text(fmtTemp(weather.current.temp))
                    .font(.system(size: 68, weight: .thin, design: .rounded))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.30), radius: 8, y: 4)
                if leading {
                    Image(systemName: getWeatherIcon(for: icon))
                        .font(.system(size: 18))
                        .symbolRenderingMode(.multicolor)
                        .shadow(color: .white.opacity(0.25), radius: 4)
                        .padding(.top, 14)
                }
            }
            .padding(.vertical, -10)

            Text(weather.current.weather.first?.description.capitalized ?? "")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.79))
            Text(fmtFeels(weather.current.feels_like))
                .font(.system(size: 10, weight: .regular, design: .rounded))
                .foregroundColor(.white.opacity(0.59))
        }
        .frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
    }

    // MARK: Stat pair
    @ViewBuilder
    private func statPair(icon: String, myVal: String, herVal: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 7, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.53))
                .tracking(0.8)
            HStack(spacing: 5) {
                Text(myVal)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 0.55, green: 0.82, blue: 1.0))
                Text("·")
                    .font(.system(size: 8))
                    .foregroundColor(.white.opacity(0.15))
                Text(herVal)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 1.0, green: 0.65, blue: 0.80))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(width: 0.5, height: 36)
    }

    // MARK: Weather Layer
    @ViewBuilder
    private var weatherLayer: some View {
        if isClear   { clearLayer   }
        if isThunder { thunderLayer }
        if isRain    { rainLayer    }
        if isSnow    { snowLayer    }
        if isNight   { nightLayer   }
        if isFog     { fogLayer     }
        if isCloudy  { cloudyLayer  }
    }

    // Clear — warm sun + fanned crepuscular rays
    private var clearLayer: some View {
        ZStack {
            Circle()
                .fill(Color(red:1.0,green:0.90,blue:0.45).opacity(0.28))
                .frame(width: 320, height: 320).blur(radius: 75)
                .offset(x: 50, y: -280)
            Circle()
                .fill(Color(red:1.0,green:0.95,blue:0.60).opacity(0.40))
                .frame(width: 110, height: 110).blur(radius: 25)
                .offset(x: 50, y: -280)
            ForEach(0..<18, id: \.self) { i in
                Rectangle()
                    .fill(LinearGradient(
                        colors: [Color(red:1.0,green:0.92,blue:0.5).opacity(0.12), .clear],
                        startPoint: .top, endPoint: .bottom))
                    .frame(width: 55, height: 560)
                    .rotationEffect(.degrees(Double(i) * 20.0))
                    .blur(radius: 2)
                    .offset(x: 50, y: -80)
            }
            LinearGradient(
                colors: [.clear, Color(red:1.0,green:0.85,blue:0.35).opacity(0.06)],
                startPoint: .top, endPoint: .bottom)
        }
    }

    // Thunder — dramatic forked lightning + electric glow
    private var thunderLayer: some View {
        ZStack {
            // Storm cloud mass
            Ellipse()
                .fill(Color(red:0.20,green:0.10,blue:0.40).opacity(0.55))
                .frame(width: 500, height: 200).blur(radius: 45)
                .offset(y: -330)
            // Main bolt — solid bright
            ShareLightningBolt()
                .fill(Color.white.opacity(0.90))
                .frame(width: 48, height: 290)
                .offset(x: 25, y: -140)
            // Bolt glow — wide soft
            ShareLightningBolt()
                .fill(Color(red:0.70,green:0.78,blue:1.0).opacity(0.35))
                .frame(width: 48, height: 290)
                .blur(radius: 22)
                .offset(x: 25, y: -140)
            // Bolt glow — tight yellow
            ShareLightningBolt()
                .fill(Color(red:1.0,green:0.95,blue:0.5).opacity(0.20))
                .frame(width: 48, height: 290)
                .blur(radius: 8)
                .offset(x: 25, y: -140)
            // Electric ambient
            Circle()
                .fill(Color(red:0.55,green:0.65,blue:1.0).opacity(0.20))
                .frame(width: 280, height: 280).blur(radius: 90)
                .offset(x: 30, y: -120)
            // Small fork branches
            ForEach(0..<4, id: \.self) { i in
                let ox = CGFloat([-18, 12, -8, 22][i])
                let oy = CGFloat([350, 380, 400, 360][i])
                Path { p in
                    p.move(to: CGPoint(x: 205 + ox, y: oy))
                    p.addLine(to: CGPoint(x: 195 + ox + CGFloat(i % 2 == 0 ? -20 : 20), y: oy + 60))
                }
                .stroke(Color.white.opacity(0.25), lineWidth: 1.0)
                .blur(radius: 1.5)
            }
        }
    }

    // Rain — dense angled streaks + cloud top + ripples
    private var rainLayer: some View {
        ZStack {
            Ellipse()
                .fill(Color(red:0.18,green:0.22,blue:0.48).opacity(0.55))
                .frame(width: 500, height: 180).blur(radius: 35)
                .offset(y: -330)
            ForEach(0..<48, id: \.self) { i in
                let x   = CGFloat((i * 17 + 5) % 440) - 20
                let y   = CGFloat((i * 29 + 10) % 700)
                let len = CGFloat(18 + (i % 6) * 9)
                let op  = 0.14 + Double(i % 5) * 0.07
                Capsule()
                    .fill(Color(red:0.65,green:0.82,blue:1.0).opacity(op))
                    .frame(width: 1.5, height: len)
                    .rotationEffect(.degrees(14))
                    .position(x: x, y: y)
            }
            // Puddle ripples near bottom
            ForEach(0..<5, id: \.self) { i in
                Ellipse()
                    .stroke(Color(red:0.55,green:0.78,blue:1.0).opacity(0.12 - Double(i) * 0.015), lineWidth: 1)
                    .frame(width: CGFloat(16 + i * 20), height: CGFloat(5 + i * 4))
                    .offset(x: CGFloat([-70, 30, -20, 90, -40][i]), y: 295)
                    .blur(radius: 0.5)
            }
        }
    }

    // Snow — varied flakes + soft ground glow
    private var snowLayer: some View {
        ZStack {
            LinearGradient(
                colors: [Color.white.opacity(0.09), .clear],
                startPoint: .top, endPoint: .init(x: 0.5, y: 0.4))
            ForEach(0..<55, id: \.self) { i in
                let x  = CGFloat((i * 13 + 7) % 400)
                let y  = CGFloat((i * 27 + 11) % 700)
                let sz = CGFloat([3.0,4.5,3.5,5.5,3.0,6.0,4.0,2.5][i % 8])
                let op = Double([0.40,0.60,0.50,0.70,0.45,0.55,0.65,0.35][i % 8])
                Circle()
                    .fill(Color.white.opacity(op))
                    .frame(width: sz, height: sz)
                    .position(x: x, y: y)
                    .blur(radius: sz * 0.12)
            }
            LinearGradient(
                colors: [.clear, Color.white.opacity(0.10)],
                startPoint: .init(x: 0.5, y: 0.7), endPoint: .bottom)
        }
    }

    // Night — crescent moon + stars + moonbeam
    private var nightLayer: some View {
        ZStack {
            // Wide moon halo
            Circle()
                .fill(Color(red:0.92,green:0.92,blue:0.76).opacity(0.18))
                .frame(width: 300, height: 300).blur(radius: 65)
                .offset(x: 110, y: -240)
            // Tight moon glow
            Circle()
                .fill(Color(red:0.95,green:0.95,blue:0.82).opacity(0.28))
                .frame(width: 90, height: 90).blur(radius: 20)
                .offset(x: 110, y: -240)
            // Crescent (two offset circles)
            ZStack {
                Circle()
                    .fill(Color(red:0.95,green:0.95,blue:0.84).opacity(0.60))
                    .frame(width: 58, height: 58)
                Circle()
                    .fill(Color(red:0.03,green:0.03,blue:0.17))
                    .frame(width: 50, height: 50)
                    .offset(x: 12, y: -5)
            }
            .offset(x: 110, y: -240)
            // Moonbeam shaft
            Rectangle()
                .fill(LinearGradient(
                    colors: [Color(red:0.9,green:0.9,blue:0.75).opacity(0.07), .clear],
                    startPoint: .top, endPoint: .bottom))
                .frame(width: 90, height: 560).blur(radius: 28)
                .offset(x: 110, y: 0)
            // Stars (varied brightness + size)
            ForEach(0..<38, id: \.self) { i in
                let px = CGFloat((i * 83 + 19) % 380)
                let py = CGFloat((i * 47 + 11) % 520)
                let sz = CGFloat([1.5,2.0,2.5,1.2,2.0,1.0,2.8][i % 7])
                let op = Double([0.5,0.75,0.9,0.45,0.80,0.55,0.65][i % 7])
                Circle()
                    .fill(Color.white.opacity(op))
                    .frame(width: sz, height: sz)
                    .position(x: px, y: py)
            }
        }
    }

    // Fog — dense horizontal bands
    private var fogLayer: some View {
        ZStack {
            ForEach(0..<9, id: \.self) { i in
                Capsule()
                    .fill(Color.white.opacity(0.06 + Double(i % 3) * 0.03))
                    .frame(width: 620, height: CGFloat(24 + i * 5))
                    .blur(radius: 14 + Double(i) * 2)
                    .offset(y: CGFloat(-300 + i * 82))
            }
            Rectangle().fill(Color.white.opacity(0.03)).blur(radius: 20)
        }
    }

    // Cloudy — layered billowing clouds
    private var cloudyLayer: some View {
        ZStack {
            Ellipse()
                .fill(Color.white.opacity(0.13))
                .frame(width: 380, height: 170).blur(radius: 40)
                .offset(x: -15, y: -270)
            Ellipse()
                .fill(Color.white.opacity(0.10))
                .frame(width: 300, height: 130).blur(radius: 32)
                .offset(x: 90, y: -195)
            Ellipse()
                .fill(Color.white.opacity(0.08))
                .frame(width: 340, height: 140).blur(radius: 35)
                .offset(x: -30, y: -110)
            Ellipse()
                .fill(Color.white.opacity(0.07))
                .frame(width: 420, height: 150).blur(radius: 42)
                .offset(y: 120)
        }
    }
}

// MARK: - OURSKY WATERMARK
struct OurSkyWatermark: View {
    var body: some View {
        HStack(spacing: 8) {
            // Two overlapping rings — symbolises two people, two cities
            ZStack {
                Circle()
                    .fill(Color(red: 0.55, green: 0.82, blue: 1.0).opacity(0.75))
                    .frame(width: 13, height: 13)
                    .offset(x: -4.5)
                Circle()
                    .stroke(Color(red: 0.55, green: 0.82, blue: 1.0).opacity(0.40), lineWidth: 1)
                    .frame(width: 13, height: 13)
                    .offset(x: -4.5)
                Circle()
                    .fill(Color(red: 1.0, green: 0.65, blue: 0.80).opacity(0.75))
                    .frame(width: 13, height: 13)
                    .offset(x: 4.5)
                Circle()
                    .stroke(Color(red: 1.0, green: 0.65, blue: 0.80).opacity(0.40), lineWidth: 1)
                    .frame(width: 13, height: 13)
                    .offset(x: 4.5)
            }
            .frame(width: 22, height: 13)
            Text("OurSky")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundColor(.white.opacity(0.69))
                .tracking(0.4)
        }
    }
}

// MARK: - LIGHTNING BOLT SHAPE (for share card)
struct ShareLightningBolt: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to:    CGPoint(x: w * 0.68, y: 0))
        p.addLine(to: CGPoint(x: w * 0.22, y: h * 0.46))
        p.addLine(to: CGPoint(x: w * 0.55, y: h * 0.46))
        p.addLine(to: CGPoint(x: w * 0.12, y: h))
        p.addLine(to: CGPoint(x: w * 0.62, y: h * 0.54))
        p.addLine(to: CGPoint(x: w * 0.35, y: h * 0.54))
        p.closeSubpath()
        return p
    }
}
