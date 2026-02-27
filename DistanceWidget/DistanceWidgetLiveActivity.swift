import ActivityKit
import WidgetKit
import SwiftUI

struct DistanceWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SharedWeatherAttributes.self) { context in
            // 1. LOCK SCREEN / NOTIFICATION BANNER UI
            HStack {
                VStack(alignment: .leading) {
                    Text(context.attributes.myCity.uppercased()).font(.caption2).foregroundColor(.gray)
                    HStack {
                        Image(systemName: context.state.myIcon).foregroundColor(.cyan)
                        Text("\(context.state.myTemp)°").font(.title2).bold()
                    }
                }
                Spacer()
                Image(systemName: "airplane").foregroundColor(.gray)
                Spacer()
                VStack(alignment: .trailing) {
                    Text(context.attributes.herCity.uppercased()).font(.caption2).foregroundColor(.gray)
                    HStack {
                        Text("\(context.state.herTemp)°").font(.title2).bold()
                        Image(systemName: context.state.herIcon).foregroundColor(.cyan)
                    }
                }
            }
            .padding(20)
            
        } dynamicIsland: { context in
            // 2. DYNAMIC ISLAND UI
            DynamicIsland {
                // EXPANDED ISLAND (When you long-press the pill)
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .center) {
                        Text("YOU").font(.caption2).foregroundColor(.gray)
                        Image(systemName: context.state.myIcon).font(.title2).foregroundColor(.cyan)
                        Text("\(context.state.myTemp)°").font(.title).bold()
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .center) {
                        Text("HER").font(.caption2).foregroundColor(.gray)
                        Image(systemName: context.state.herIcon).font(.title2).foregroundColor(.cyan)
                        Text("\(context.state.herTemp)°").font(.title).bold()
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    Image(systemName: "airplane").font(.caption).foregroundColor(.gray).padding(.top, 15)
                }
            } compactLeading: {
                // COMPACT LEFT: Your Icon & Temp
                HStack(spacing: 4) {
                    Image(systemName: context.state.myIcon).foregroundColor(.cyan)
                    Text("\(context.state.myTemp)°")
                }
            } compactTrailing: {
                // COMPACT RIGHT: Her Temp & Icon
                HStack(spacing: 4) {
                    Text("\(context.state.herTemp)°")
                    Image(systemName: context.state.herIcon).foregroundColor(.cyan)
                }
            } minimal: {
                // MINIMAL: When multiple apps are in the Island
                Image(systemName: context.state.herIcon).foregroundColor(.cyan)
            }
        }
    }
}
