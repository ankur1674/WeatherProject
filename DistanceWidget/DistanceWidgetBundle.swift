import WidgetKit
import SwiftUI

@main
struct DistanceWidgetBundle: WidgetBundle {
    var body: some Widget {
        DistanceWidget()             // ⬅️ Your Home Screen Widget
        BedsideWidget()              // ⬅️ StandBy / nightstand clock
        DistanceWidgetLiveActivity() // ⬅️ Your Dynamic Island / Lock Screen
    }
}
