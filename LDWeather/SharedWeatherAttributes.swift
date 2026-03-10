import Foundation
import ActivityKit

struct SharedWeatherAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var myTemp: Int
        var herTemp: Int
        var myIcon: String
        var herIcon: String
        var distanceKm: Int
    }
    var myCity: String
    var herCity: String
}
