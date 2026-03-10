import ActivityKit
import WidgetKit
import SwiftUI

struct DistanceWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SharedWeatherAttributes.self) { context in
            LockScreenLiveActivityView(context: context)
            
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        // ⬅️ FIXED: Safely unwrapped with ?? ""
                        Text(context.attributes.myCity.components(separatedBy: " ").first?.uppercased() ?? "")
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
                        // ⬅️ FIXED: Safely unwrapped with ?? ""
                        Text(context.attributes.herCity.components(separatedBy: " ").first?.uppercased() ?? "")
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
                HStack(spacing: 2) {
                    Image(systemName: context.state.myIcon).foregroundColor(.cyan)
                    Text("\(context.state.myTemp)°").font(.system(size: 12, weight: .bold, design: .rounded))
                }
                .padding(.leading, 4)
                
            } compactTrailing: {
                HStack(spacing: 2) {
                    Text("\(context.state.herTemp)°").font(.system(size: 12, weight: .bold, design: .rounded))
                    Image(systemName: context.state.herIcon).foregroundColor(.pink)
                }
                .padding(.trailing, 4)
                
            } minimal: {
                Image(systemName: "cloud.sun.fill").foregroundColor(.cyan)
            }
        }
    }
}

struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<SharedWeatherAttributes>
    
    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    // ⬅️ FIXED: Safely unwrapped with ?? ""
                    Text(context.attributes.myCity.components(separatedBy: " ").first?.uppercased() ?? "")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.6))
                    
                    HStack(spacing: 6) {
                        Image(systemName: context.state.myIcon).font(.system(size: 22)).foregroundColor(.cyan)
                        Text("\(context.state.myTemp)°").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundColor(.white)
                    }
                }
                
                Spacer()
                
                VStack(spacing: 8) {
                    Image(systemName: "heart.fill").font(.system(size: 14)).foregroundColor(.pink)
                    widgetTensionBar(myTemp: context.state.myTemp, herTemp: context.state.herTemp)
                    
                    Text("\(context.state.distanceKm) km")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.4))
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 4) {
                    // ⬅️ FIXED: Safely unwrapped with ?? ""
                    Text(context.attributes.herCity.components(separatedBy: " ").first?.uppercased() ?? "")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.6))
                    
                    HStack(spacing: 6) {
                        Text("\(context.state.herTemp)°").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundColor(.white)
                        Image(systemName: context.state.herIcon).font(.system(size: 22)).foregroundColor(.pink)
                    }
                }
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 16)
        .background(Color(red: 0.08, green: 0.09, blue: 0.15).opacity(0.8))
    }
    
    @ViewBuilder
    func widgetTensionBar(myTemp: Int, herTemp: Int) -> some View {
        let diff = Double(herTemp - myTemp)
        let absDiff = abs(diff)
        let maxDiff: Double = 15.0
        let normalized = min(1.0, absDiff / maxDiff)
        let barWidth = max(8, 45 * normalized)
        
        HStack(spacing: 0) {
            if absDiff <= 1.0 { Circle().fill(Color.white.opacity(0.5)).frame(width: 6, height: 6) }
            else if diff > 0 { Circle().fill(Color.cyan.opacity(0.5)).frame(width: 6, height: 6); Spacer(); Capsule().fill(Color.pink).frame(width: barWidth, height: 4) }
            else { Capsule().fill(Color.cyan).frame(width: barWidth, height: 4); Spacer(); Circle().fill(Color.pink.opacity(0.5)).frame(width: 6, height: 6) }
        }.frame(width: 60)
    }
}
