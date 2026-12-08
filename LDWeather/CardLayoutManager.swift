import Foundation
import Combine
import SwiftUI

// MARK: - Card Item

struct CardItem: Identifiable, Codable, Equatable {
    let id: String
    var isVisible: Bool

    var displayName: String {
        switch id {
        case "sun_arcs":  return "Sun Arcs"
        case "data_grid": return "Weather Grid"
        case "radar":     return "Storm Radar"
        case "hourly":    return "Hourly Forecast"
        case "five_day":  return "5-Day Forecast"
        case "moon":      return "Moon Phase"
        case "same_sky":  return "Same Sky"
        case "sky_events": return "Sky Events"
        default:          return id
        }
    }

    var icon: String {
        switch id {
        case "sun_arcs":  return "sun.horizon.fill"
        case "data_grid": return "square.grid.2x2.fill"
        case "radar":     return "cloud.bolt.rain.fill"
        case "hourly":    return "clock.fill"
        case "five_day":  return "calendar"
        case "moon":      return "moon.stars.fill"
        case "same_sky":  return "sparkles"
        case "sky_events": return "star.fill"
        default:          return "square"
        }
    }

    var accentColor: Color {
        switch id {
        case "sun_arcs":  return Color(red: 1.0, green: 0.85, blue: 0.40)
        case "data_grid": return Color(red: 0.45, green: 0.78, blue: 1.0)
        case "radar":     return Color(red: 1.0, green: 0.68, blue: 0.3)
        case "hourly":    return Color(red: 0.65, green: 0.78, blue: 1.0)
        case "five_day":  return Color(red: 0.55, green: 0.90, blue: 0.75)
        case "moon":      return Color(red: 0.80, green: 0.70, blue: 1.0)
        case "same_sky":  return Color(red: 1.0, green: 0.80, blue: 0.45)
        case "sky_events": return Color(red: 0.78, green: 0.70, blue: 1.0)
        default:          return .white
        }
    }
}

// MARK: - Manager

@MainActor
final class CardLayoutManager: ObservableObject {
    static let shared = CardLayoutManager()

    static let defaultCards: [CardItem] = [
        CardItem(id: "sun_arcs",  isVisible: true),
        CardItem(id: "same_sky",  isVisible: true),
        CardItem(id: "sky_events", isVisible: true),
        CardItem(id: "data_grid", isVisible: true),
        CardItem(id: "radar",     isVisible: true),
        CardItem(id: "hourly",    isVisible: true),
        CardItem(id: "five_day",  isVisible: true),
        CardItem(id: "moon",      isVisible: true),
    ]

    @Published var cards: [CardItem] {
        didSet { persist() }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: "cardLayout"),
           let saved = try? JSONDecoder().decode([CardItem].self, from: data) {
            // Merge: keep saved order/visibility, slot any new cards in at their default position
            var merged = saved
            for (i, def) in Self.defaultCards.enumerated() where !saved.contains(where: { $0.id == def.id }) {
                merged.insert(def, at: min(i, merged.count))
            }
            cards = merged
        } else {
            cards = Self.defaultCards
        }
    }

    func move(from source: IndexSet, to destination: Int) {
        cards.move(fromOffsets: source, toOffset: destination)
    }

    func toggle(id: String) {
        guard let i = cards.firstIndex(where: { $0.id == id }) else { return }
        cards[i].isVisible.toggle()
    }

    func isVisible(_ id: String) -> Bool {
        cards.first(where: { $0.id == id })?.isVisible ?? true
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(cards) {
            UserDefaults.standard.set(data, forKey: "cardLayout")
        }
    }
}

// MARK: - Customization Sheet

struct CardCustomizationView: View {
    @StateObject private var layout = CardLayoutManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var editMode: EditMode = .active

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.06, green: 0.07, blue: 0.16),
                             Color(red: 0.04, green: 0.04, blue: 0.10)],
                    startPoint: .top, endPoint: .bottom
                ).ignoresSafeArea()

                List {
                    Section {
                        ForEach(layout.cards) { card in
                            cardRow(card)
                                .listRowBackground(Color.white.opacity(0.04))
                                .listRowSeparatorTint(Color.white.opacity(0.07))
                        }
                        .onMove { layout.move(from: $0, to: $1) }
                    } header: {
                        Text("Drag to reorder · Toggle to show/hide")
                            .font(.system(size: 11, design: .rounded))
                            .foregroundColor(.white.opacity(0.58))
                            .textCase(nil)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .environment(\.editMode, $editMode)
            }
            .navigationTitle("Cards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func cardRow(_ card: CardItem) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(card.accentColor.opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: card.icon)
                    .font(.system(size: 16))
                    .foregroundColor(card.accentColor)
            }

            Text(card.displayName)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundColor(.white)

            Spacer()

            Toggle("", isOn: Binding(
                get: { card.isVisible },
                set: { _ in layout.toggle(id: card.id) }
            ))
            .labelsHidden()
            .tint(card.accentColor)
            .scaleEffect(0.85)
        }
        .padding(.vertical, 4)
    }
}
