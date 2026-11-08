import SwiftUI

struct DissolvePreview: View {
    @State private var showAdvice = false
    
    var body: some View {
        ZStack {
            Color(red: 0.08, green: 0.09, blue: 0.15).ignoresSafeArea()
            
            HStack(alignment: .center) {
                // LEFT SIDE: The Swapping Data
                ZStack(alignment: .leading) {
                    // Standard Weather Info
                    VStack(alignment: .leading, spacing: 6) {
                        Text("CHICAGO").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.7)).tracking(1)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("-1°").font(.system(size: 54, weight: .semibold, design: .rounded)).foregroundColor(.white)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Snowing").font(.system(size: 14, weight: .medium)).foregroundColor(.white.opacity(0.94))
                                Text("H:2° L:-4°").font(.system(size: 12, weight: .medium)).foregroundColor(.white.opacity(0.7))
                            }
                        }
                    }
                    // The blur out effect
                    .opacity(showAdvice ? 0 : 1)
                    .blur(radius: showAdvice ? 10 : 0)
                    .scaleEffect(showAdvice ? 0.95 : 1, anchor: .leading)
                    
                    // The Mood/Outfit Advice
                    VStack(alignment: .leading, spacing: 8) {
                        Text("VIBE CHECK").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundColor(.cyan).tracking(1)
                        Text("Heavy coat weather. ❄️\nPerfect time to grab a hot coffee, stay cozy indoors, and send her a message.")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundColor(.white)
                            .lineSpacing(4)
                    }
                    // The blur in effect
                    .opacity(showAdvice ? 1 : 0)
                    .blur(radius: showAdvice ? 0 : 10)
                    .scaleEffect(showAdvice ? 1 : 1.05, anchor: .leading)
                }
                .animation(.spring(response: 0.5, dampingFraction: 0.8), value: showAdvice)
                
                Spacer()
                
                // RIGHT SIDE: The Tappable Icon
                Button(action: {
                    let impact = UIImpactFeedbackGenerator(style: .medium)
                    impact.impactOccurred()
                    showAdvice.toggle()
                }) {
                    Image(systemName: "cloud.snow.fill")
                        .font(.system(size: 45))
                        .symbolRenderingMode(.multicolor)
                        // Adds a subtle glow when active
                        .shadow(color: showAdvice ? .cyan.opacity(0.5) : .black.opacity(0.2), radius: showAdvice ? 15 : 5)
                        .scaleEffect(showAdvice ? 1.1 : 1.0)
                        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: showAdvice)
                }
                .buttonStyle(PlainButtonStyle())
            }
            .padding(24)
            .background(.ultraThinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding()
        }
    }
}

#Preview {
    DissolvePreview()
}
