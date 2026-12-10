import WidgetKit
import SwiftUI

@main
struct DistanceWidgetBundle: WidgetBundle {
    var body: some Widget {
        DistanceWidget()             // ⬅️ Your Home Screen Widget
        BedsideWidget()              // ⬅️ StandBy / nightstand clock
        FlightLiveActivityWidget()   // ⬅️ Travel-day flight (Lock Screen / Dynamic Island)
        DistanceWidgetLiveActivity() // ⬅️ Your Dynamic Island / Lock Screen
    }
}
