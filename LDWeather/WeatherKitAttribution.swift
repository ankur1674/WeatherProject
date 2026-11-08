import SwiftUI
import WeatherKit

/// Apple Weather trademark + legal source link, required wherever WeatherKit data is shown.
struct WeatherKitAttributionView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var attribution: WeatherAttribution?

    var body: some View {
        VStack(spacing: 6) {
            if let attribution {
                AsyncImage(url: colorScheme == .dark ? attribution.combinedMarkDarkURL
                                                      : attribution.combinedMarkLightURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Text(" Weather")
                }
                .frame(height: 14)
                Link("Other data sources", destination: attribution.legalPageURL)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
            } else {
                Text(" Weather")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                Link("Other data sources", destination: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
            }
        }
        .foregroundColor(.white.opacity(0.7))
        .frame(maxWidth: .infinity)
        .task {
            attribution = try? await WeatherKit.WeatherService.shared.attribution
        }
    }
}
