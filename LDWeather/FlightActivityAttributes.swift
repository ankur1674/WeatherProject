import Foundation
import ActivityKit

// MARK: - FLIGHT LIVE ACTIVITY MODEL
// Shared by the app (starts the activity) and the widget extension (draws it).
// ContentState's keys must match `contentState()` in flight-worker/src/index.js,
// which pushes updates through APNs. Times are Unix epoch seconds.
struct FlightActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var phase:     String     // scheduled, departed, airborne, landed, arrived, cancelled, diverted
        var status:    String     // FlightAware's own wording
        var depTime:   Double     // best known departure (actual › estimated › scheduled)
        var arrTime:   Double     // best known arrival
        var gateDep:   String?
        var gateArr:   String?
        var termDep:   String?
        var progress:  Int        // 0–100
        var delayMin:  Int
        var updatedAt: Double
    }

    var faFlightId: String
    var ident:      String        // "AC 856"
    var originCode: String
    var originCity: String
    var originTZ:   String
    var destCode:   String
    var destCity:   String
    var destTZ:     String
}

extension FlightActivityAttributes.ContentState {
    var isOver: Bool { ["landed", "arrived", "cancelled"].contains(phase) }
    var inAir: Bool { phase == "airborne" || phase == "departed" }

    /// Short, friendly status: "On time", "Delayed 30 min", "In the air", "Landed", "Cancelled".
    var label: String {
        switch phase {
        case "cancelled":          return "Cancelled"
        case "diverted":           return "Diverted"
        case "landed", "arrived":  return "Landed"
        case "airborne", "departed": return delayMin >= 15 ? "In the air · \(delayMin) min late" : "In the air"
        default:                   return delayMin >= 5 ? "Delayed \(delayMin) min" : "On time"
        }
    }

    /// Very short form for the Dynamic Island's compact view.
    var shortLabel: String {
        switch phase {
        case "cancelled":          return "Cancelled"
        case "landed", "arrived":  return "Landed"
        case "airborne", "departed": return "\(progress)%"
        default:                   return delayMin >= 5 ? "+\(delayMin)m" : "On time"
        }
    }

    /// 0 green (fine), 1 orange (late), 2 red (cancelled/diverted), 3 blue (flying).
    var tone: Int {
        switch phase {
        case "cancelled", "diverted": return 2
        case "airborne", "departed":  return 3
        case "landed", "arrived":     return 0
        default:                      return delayMin >= 5 ? 1 : 0
        }
    }
}

/// "6:05 PM" in an airport's own time zone.
func flightClock(_ epoch: Double, tz: String, use24h: Bool = false) -> String {
    guard epoch > 0 else { return "--:--" }
    let f = DateFormatter()
    f.dateFormat = use24h ? "HH:mm" : "h:mm a"
    f.timeZone = TimeZone(identifier: tz) ?? .current
    return f.string(from: Date(timeIntervalSince1970: epoch))
}
