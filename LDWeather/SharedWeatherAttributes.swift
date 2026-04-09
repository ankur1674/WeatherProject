import Foundation
import ActivityKit

struct SharedWeatherAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var myTemp:       Int
        var herTemp:      Int
        var myFeelsLike:  Int
        var herFeelsLike: Int
        var myIcon:       String   // SF Symbol name
        var herIcon:      String
        var myIconCode:   String   // raw OWM code e.g. "01n" — for background tinting
        var herIconCode:  String
        var myPop:        Int      // rain chance %
        var herPop:       Int
        var distanceKm:   Int
        var connectionBadge: String
        var badgeIcon:    String
        var myAccentHex:  String   // personalised accent colours
        var herAccentHex: String
        var myName:       String
        var herName:      String
    }
    var myCity: String
    var herCity: String
}
