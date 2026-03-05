import ActivityKit
import WidgetKit
import SwiftUI

// 2. The Live Activity Engine (Notice: No @main tag here!)
struct DistanceWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SharedWeatherAttributes.self) { context in
            // MARK: - LOCK SCREEN BANNER
            LockScreenLiveActivityView(context: context)
            
        } dynamicIsland: { context in
            // MARK: - DYNAMIC ISLAND ENGINE
            DynamicIsland {
                // EXPANDED STATE (When you long-press the island)
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.attributes.myCity.prefix(4).uppercased())
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(.gray)
                        HStack(spacing: 4) {
                            Image(systemName: context.state.myIcon).foregroundColor(.cyan)
                            Text("\(context.state.myTemp)°").font(.system(size: 18, weight: .bold, design: .rounded))
                        }
                    }
                    .padding(.leading, 8)
                }
                
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.attributes.herCity.prefix(4).uppercased())
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundColor(.gray)
                        HStack(spacing: 4) {
                            Text("\(context.state.herTemp)°").font(.system(size: 18, weight: .bold, design: .rounded))
                            Image(systemName: context.state.herIcon).foregroundColor(.pink)
                        }
                    }
                    .padding(.trailing, 8)
                }
                
                DynamicIslandExpandedRegion(.center) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.pink.opacity(0.8))
                        .padding(.top, 12)
                }
                
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Sharing the sky")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundColor(.white.opacity(0.5))
                }
                
            } compactLeading: {
                // COMPACT STATE LEFT (Always visible)
                HStack(spacing: 2) {
                    Image(systemName: context.state.myIcon).foregroundColor(.cyan)
                    Text("\(context.state.myTemp)°").font(.system(size: 12, weight: .bold, design: .rounded))
                }
                .padding(.leading, 4)
                
            } compactTrailing: {
                // COMPACT STATE RIGHT (Always visible)
                HStack(spacing: 2) {
                    Text("\(context.state.herTemp)°").font(.system(size: 12, weight: .bold, design: .rounded))
                    Image(systemName: context.state.herIcon).foregroundColor(.pink)
                }
                .padding(.trailing, 4)
                
            } minimal: {
                // MINIMAL STATE (When multiple background apps are running)
                Image(systemName: "cloud.sun.fill").foregroundColor(.cyan)
            }
        }
    }
}

// MARK: - LOCK SCREEN UI COMPONENT
struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<SharedWeatherAttributes>
    
    var body: some View {
        HStack {
            // Left Side (You)
            VStack(alignment: .leading, spacing: 2) {
                Text(context.attributes.myCity.uppercased())
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                
                HStack(spacing: 6) {
                    Image(systemName: context.state.myIcon)
                        .font(.system(size: 20))
                        .foregroundColor(.cyan)
                    Text("\(context.state.myTemp)°")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
            }
            
            Spacer()
            
            // Center (Connection)
            VStack(spacing: 4) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.pink)
                Text("681 km")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.4))
            }
            
            Spacer()
            
            // Right Side (Her)
            VStack(alignment: .trailing, spacing: 2) {
                Text(context.attributes.herCity.uppercased())
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.6))
                
                HStack(spacing: 6) {
                    Text("\(context.state.herTemp)°")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                    Image(systemName: context.state.herIcon)
                        .font(.system(size: 20))
                        .foregroundColor(.pink)
                }
            }
        }
        .padding(20)
        .background(Color.black.opacity(0.4))
    }
}
