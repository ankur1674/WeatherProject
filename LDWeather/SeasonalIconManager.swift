import UIKit

enum AppSeason: String, CaseIterable {
    case spring = "Spring"
    case summer = "Summer"
    case autumn = "Autumn"
    case winter = "Winter"

    // Northern-hemisphere meteorological seasons — matches the months used
    // throughout the icon designs (Mar–May, Jun–Aug, Sep–Nov, Dec–Feb).
    static func current(for date: Date = Date(), calendar: Calendar = .current) -> AppSeason {
        switch calendar.component(.month, from: date) {
        case 3...5:  return .spring
        case 6...8:  return .summer
        case 9...11: return .autumn
        default:     return .winter   // 12, 1, 2
        }
    }

    // Matches the asset catalog set name: AppIcon-Spring.appiconset, etc.
    var iconName: String { "AppIcon-\(rawValue)" }
}

@MainActor
enum SeasonalIconManager {
    // Applies the alternate icon matching the current season — but only when
    // it actually differs from what's already set. setAlternateIconName shows
    // a system confirmation dialog every time it's called with a new value, so
    // this must stay a silent no-op on every ordinary launch/foreground where
    // the season hasn't changed since the last check.
    static func syncIfNeeded() {
        guard UserDefaults.standard.object(forKey: "seasonalIconEnabled") as? Bool ?? true else { return }
        guard UIApplication.shared.supportsAlternateIcons else { return }

        let target = AppSeason.current().iconName
        guard UIApplication.shared.alternateIconName != target else { return }

        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(target)
            } catch {
                print("[SeasonalIconManager] failed to set icon \(target): \(error)")
            }
        }
    }

    // Reverts to the primary AppIcon (nil = default). Used when the user turns
    // seasonal switching off — otherwise a seasonal icon would linger until
    // the next month boundary.
    static func resetToDefault() {
        guard UIApplication.shared.supportsAlternateIcons else { return }
        guard UIApplication.shared.alternateIconName != nil else { return }
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(nil)
            } catch {
                print("[SeasonalIconManager] failed to reset to default icon: \(error)")
            }
        }
    }
}
