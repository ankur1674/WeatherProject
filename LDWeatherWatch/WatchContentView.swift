import SwiftUI

struct WatchContentView: View {
    @State private var pair = WatchWeatherStore.loadPair()
    @State private var snap = WatchWeatherStore.lastSnapshot()
    @State private var loading = false

    var body: some View {
        Group {
            if pair.valid {
                List {
                    personRow(name: pair.myName, city: pair.myCity,
                              temp: snap?.myTemp, symbol: snap?.mySymbol,
                              tint: Color(red: 0.49, green: 0.73, blue: 0.54))
                    personRow(name: pair.herName, city: pair.herCity,
                              temp: snap?.herTemp, symbol: snap?.herSymbol,
                              tint: Color(red: 1.0, green: 0.60, blue: 0.75))
                    if let f = snap?.fetched {
                        Text("Updated \(f.formatted(date: .omitted, time: .shortened))")
                            .font(.footnote).foregroundStyle(.secondary)
                            .listRowBackground(Color.clear)
                    }
                }
                .navigationTitle("OurSky")
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "iphone.and.arrow.forward")
                        .font(.title2).foregroundStyle(.secondary)
                    Text("Open OurSky on your iPhone to sync your cities.")
                        .font(.footnote).multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
        }
        .task { await refresh() }
        .onTapGesture { Task { await refresh() } }
    }

    private func refresh() async {
        guard !loading else { return }
        loading = true
        pair = WatchWeatherStore.loadPair()
        if let s = await WatchWeatherStore.fetch() { snap = s }
        loading = false
    }

    @ViewBuilder
    private func personRow(name: String, city: String, temp: Int?, symbol: String?, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol ?? "cloud.fill")
                .symbolRenderingMode(.multicolor)
                .font(.title3)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.headline).foregroundStyle(tint)
                if !city.isEmpty {
                    Text(city).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            Text(temp.map { "\($0)°" } ?? "—")
                .font(.system(.title2, design: .rounded, weight: .bold))
        }
        .padding(.vertical, 2)
    }
}
