import Foundation
import ActivityKit

struct SharedWeatherAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var myTemp: Int
        var herTemp: Int
        var myFeelsLike: Int
        var herFeelsLike: Int
        var myIcon: String
        var herIcon: String
        var distanceKm: Int
        var connectionBadge: String   // e.g. "Sharing the Sky", "Perfect Match", etc.
        var badgeIcon: String         // SF Symbol name for the badge
    }
    var myCity: String
    var herCity: String
}
