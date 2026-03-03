import ActivityKit
import WidgetKit
import SwiftUI

struct DistanceWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SharedWeatherAttributes.self) { context in
            // 🔒 LOCK SCREEN UI
            HStack {
                VStack(alignment: .leading) {
                    Text(context.attributes.myCity.uppercased()).font(.caption2.bold()).foregroundColor(.white.opacity(0.5)).tracking(1)
                    HStack {
                        Image(systemName: context.state.myIcon).foregroundColor(.white)
                        Text("\(context.state.myTemp)°").font(.system(size: 32, weight: .semibold, design: .rounded)).foregroundColor(.white)
                    }
                }
                Spacer()
                Image(systemName: "airplane").font(.system(size: 20)).foregroundColor(.white.opacity(0.2))
                Spacer()
                VStack(alignment: .trailing) {
                    Text(context.attributes.herCity.uppercased()).font(.caption2.bold()).foregroundColor(.white.opacity(0.5)).tracking(1)
                    HStack {
                        Text("\(context.state.herTemp)°").font(.system(size: 32, weight: .semibold, design: .rounded)).foregroundColor(.white)
                        Image(systemName: context.state.herIcon).foregroundColor(.white)
                    }
                }
            }
            .padding(20)
            .background(Color(red: 0.1, green: 0.1, blue: 0.15))
            
        } dynamicIsland: { context in
            // 🏝️ DYNAMIC ISLAND UI
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .center) {
                        Text(context.attributes.myCity.prefix(3).uppercased()).font(.caption2).foregroundColor(.gray)
                        HStack(spacing: 4) {
                            Image(systemName: context.state.myIcon).font(.caption).foregroundColor(.cyan)
                            Text("\(context.state.myTemp)°").font(.headline).foregroundColor(.white)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .center) {
                        Text(context.attributes.herCity.prefix(3).uppercased()).font(.caption2).foregroundColor(.gray)
                        HStack(spacing: 4) {
                            Text("\(context.state.herTemp)°").font(.headline).foregroundColor(.white)
                            Image(systemName: context.state.herIcon).font(.caption).foregroundColor(.pink)
                        }
                    }
                }
            } compactLeading: {
                Text("\(context.state.myTemp)°").foregroundColor(.cyan).font(.system(.body, design: .rounded).bold())
            } compactTrailing: {
                Text("\(context.state.herTemp)°").foregroundColor(.pink).font(.system(.body, design: .rounded).bold())
            } minimal: {
                Image(systemName: "cloud.sun.fill").foregroundColor(.cyan)
            }
        }
    }
}
