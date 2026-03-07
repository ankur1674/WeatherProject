import WidgetKit
import SwiftUI

@main
struct DistanceWidgetBundle: WidgetBundle {
    var body: some Widget {
        DistanceWidget()             // ⬅️ Your Home Screen Widget
        DistanceWidgetLiveActivity() // ⬅️ Your Dynamic Island / Lock Screen
    }
}
