import SwiftUI

/// In-app privacy policy. Presented as a sheet from Settings so the app never
/// hands the user off to Safari for it.
///
/// The content here describes what the code in this app actually does. If a
/// data path changes (AIService, PartnerLocationService, WeatherService),
/// update the matching section and bump `lastUpdated`.
struct PrivacyPolicyView: View {
    @Environment(\.presentationMode) private var presentationMode

    private let lastUpdated = "August 2, 2026"
    private let contactEmail = "support@ourskyapp.com"

    var body: some View {
        ZStack {
            Color.appBG.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    header

                    summaryCard

                    section(icon: "location.fill", tint: .auroMint, title: "Your location") {
                        para("If you allow location access, the app reads your coordinates to look up the weather where you are and to name your city on screen.")
                        para("Coordinates go to Apple's WeatherKit to fetch a forecast. They are not sent to any server run by this app, and no location history is kept. Turn it off any time in iOS Settings, then set your city by hand instead.")
                    }

                    section(icon: "cloud.sun.fill", tint: .sunGold, title: "Weather data") {
                        para("Forecasts come from Apple WeatherKit. When the app asks for a forecast, Apple receives the location being looked up. Apple's handling of that request is covered by their privacy policy, not this one.")
                        para("City search suggestions come from Apple Maps, so what you type into the city field is sent to Apple to return matches.")
                    }

                    section(icon: "sparkles", tint: Color(hex: "B085FF"), title: "AI Vibe Check") {
                        para("This is the one feature that sends anything to a server run by this app, and only when you tap it.")
                        para("The request contains the two city names, the display names you picked, and the current conditions for both places: temperature, description, humidity and wind. It goes to a Cloudflare Worker, which passes it to an AI model to write the reading you see.")
                        para("It carries no account, no device identifier and no coordinates. The reading is returned to your phone and shown once. Never tap the button and nothing about you leaves the device this way.")
                    }

                    if FeatureFlags.partnerLocationSharing {
                        section(icon: "person.2.fill", tint: Color(hex: "FF99BF"), title: "Partner sync") {
                            para("If you pair with someone using a code, the app stores your latitude, longitude, city name, chosen display name, a random device identifier and a timestamp in Apple's iCloud, in a shared area readable by whoever holds that pair code.")
                            para("This only happens after you enter a code. Unlinking deletes the record. Do not share a pair code with anyone you would not share your location with.")
                        }
                    }

                    section(icon: "iphone", tint: .auroMint, title: "What stays on your phone") {
                        para("Names, accent colors, unit preferences, card layout, saved cities and whether you have seen the guide are all stored in the app's own storage on the device. They sync to the widget, the Live Activity and the Watch app through a shared container on the same device.")
                        para("Deleting the app removes all of it.")
                    }
 
                    section(icon: "creditcard.fill", tint: .sunGold, title: "Purchases") {
                        para("Subscriptions are handled entirely by Apple through the App Store. The app is told whether you have an active subscription and nothing more. Payment details are never visible to this app.")
                    }

                    section(icon: "hand.raised.fill", tint: .auroMint, title: "What the app does not do") {
                        bullet("No account and no sign up")
                        bullet("No advertising and no ad identifiers")
                        bullet("No analytics or tracking SDKs")
                        bullet("Nothing sold or shared with data brokers")
                        bullet("No location history stored anywhere")
                    }

                    section(icon: "bell.badge.fill", tint: Color(hex: "B085FF"), title: "Notifications") {
                        para("Notifications, widgets and the Live Activity are generated on your device from forecast data already fetched. Nothing extra is collected to power them.")
                    }

                    section(icon: "figure.child", tint: .sunGold, title: "Children") {
                        para("The app is not directed at children under 13 and does not knowingly collect anything from them.")
                    }

                    section(icon: "arrow.triangle.2.circlepath", tint: .auroMint, title: "Changes") {
                        para("If what the app collects changes, this page changes with it in the same update, and the date at the top moves. There is no separate copy hosted elsewhere to fall out of sync.")
                    }

                    contactCard

                    Text("Last updated \(lastUpdated)")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.58))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 22)
                .padding(.top, 8)
            }
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.auroMint.opacity(0.15))
                    .frame(width: 46, height: 46)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.auroMint)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Privacy Policy")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text("OurSky")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundColor(.white.opacity(0.64))
            }
            Spacer(minLength: 8)
            Button(action: {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                presentationMode.wrappedValue.dismiss()
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white.opacity(0.7))
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(PlainButtonStyle())
        }
        .padding(.top, 14)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("THE SHORT VERSION")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundColor(.auroMint)
                .tracking(1.2)
            Text("There is no account, so there is nothing to attach data to. Your location is used to fetch weather and is not stored on any server run by this app. The only thing sent out is what you ask for when you tap AI Vibe Check.")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.white.opacity(0.91))
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(3)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.auroMint.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(Color.auroMint.opacity(0.22), lineWidth: 1))
    }

    @ViewBuilder
    private func section<Content: View>(icon: String, tint: Color, title: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.15))
                        .frame(width: 32, height: 32)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(tint)
                }
                Text(title)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 9) {
                content()
            }
            .padding(.leading, 2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(Color.white.opacity(0.07), lineWidth: 1))
    }

    private func para(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13.5, weight: .regular, design: .rounded))
            .foregroundColor(.white.opacity(0.82))
            .fixedSize(horizontal: false, vertical: true)
            .lineSpacing(3)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Color.white.opacity(0.3))
                .frame(width: 4, height: 4)
                .padding(.top, 7)
            Text(text)
                .font(.system(size: 13.5, weight: .regular, design: .rounded))
                .foregroundColor(.white.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(3)
        }
    }

    private var contactCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Questions")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
            Text("Write to \(contactEmail) and you will get a real reply.")
                .font(.system(size: 13.5, weight: .regular, design: .rounded))
                .foregroundColor(.white.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .lineSpacing(3)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(Color.white.opacity(0.07), lineWidth: 1))
    }
}
