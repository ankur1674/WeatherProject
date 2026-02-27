import Foundation
import ActivityKit

public struct SharedWeatherAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        // The dynamic data that updates live
        var myTemp: Int
        var myIcon: String
        var herTemp: Int
        var herIcon: String
    }

    // The static data (city names)
    var myCity: String
    var herCity: String
}
