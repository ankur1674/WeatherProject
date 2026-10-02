import SwiftUI
import Contacts
import ContactsUI
import WeatherKit
import SpriteKit
import MapKit
import Combine
import ActivityKit
import LinkPresentation
import Charts
import UIKit
import CoreLocation
import StoreKit
import UserNotifications

// MARK: - ROUTER
struct ContentView: View {
    @StateObject private var weatherService = WeatherService()
    @StateObject private var aiService = AIService.shared
    @State private var mySearchQuery  = UserDefaults.standard.string(forKey: "lastMyCity")  ?? ""
    @State private var herSearchQuery = UserDefaults.standard.string(forKey: "lastHerCity") ?? ""
    @State private var selectedTab    = 0
    @AppStorage("onboardingDone")      private var onboardingDone = false
    @AppStorage("interactionGuideSeen") private var interactionGuideSeen = false
    @AppStorage("myAccentColorHex")    private var myAccentHex   = "7CB98A"

    init() {
        // Stock bar is fully hidden — replaced by the custom FloatingTabBar overlay.
        UITabBar.appearance().isHidden = true
    }

    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                DashboardView(weatherService: weatherService,
                              mySearchQuery: $mySearchQuery,
                              herSearchQuery: $herSearchQuery)
                    .tabItem { Label("OurSky", systemImage: "cloud.sun.fill") }.tag(0)
                SearchView(weatherService: weatherService,
                           mySearchQuery: $mySearchQuery,
                           herSearchQuery: $herSearchQuery,
                           selectedTab: $selectedTab)
                    .tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(1)
                SettingsView(weatherService: weatherService)
                    .tabItem { Label("Settings", systemImage: "gearshape.fill") }.tag(2)
            }
            .tint(Color(hex: myAccentHex))
            .preferredColorScheme(.dark)
            .overlay(alignment: .bottom) {
                if onboardingDone {
                    FloatingTabBar(selection: $selectedTab, accent: Color(hex: myAccentHex))
                        .padding(.bottom, 6)
                        .ignoresSafeArea(.keyboard, edges: .bottom)
                }
            }

            if !onboardingDone {
                OnboardingView(weatherService: weatherService,
                               mySearchQuery: $mySearchQuery,
                               herSearchQuery: $herSearchQuery,
                               onDone: { onboardingDone = true })
                    .transition(.opacity)
                    .zIndex(10)
            }

            // First-launch interaction guide — surfaces the tap/swap/hold gestures
            // that reveal detail pages. Shown once the app is ready (post-onboarding).
            if onboardingDone && !interactionGuideSeen {
                WelcomeGuideView(accent: Color(hex: myAccentHex)) {
                    withAnimation(.easeInOut(duration: 0.35)) { interactionGuideSeen = true }
                }
                .transition(.opacity)
                .zIndex(20)
            }
        }
    }
}
