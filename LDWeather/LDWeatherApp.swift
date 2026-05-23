import SwiftUI
import UIKit

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Register for remote notifications so CloudKit silent pushes are delivered
        application.registerForRemoteNotifications()
        return true
    }

    // Called when CloudKit fires a silent push (content-available: 1) after partner updates location
    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        NotificationCenter.default.post(name: .partnerLocationUpdated, object: nil)
        completionHandler(.newData)
    }
}

@main
struct LDWeatherApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var weatherService = WeatherService()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(weatherService)
        }
        .onChange(of: scenePhase) { phase in
            guard phase == .active else { return }
            // Push our location and pull partner's every time app comes to foreground
            Task {
                let pls = PartnerLocationService.shared
                guard pls.isLinked else { return }
                let lat  = UserDefaults.standard.double(forKey: "lastMyLat")
                let lon  = UserDefaults.standard.double(forKey: "lastMyLon")
                let city = UserDefaults.standard.string(forKey: "lastMyCity") ?? ""
                if lat != 0 || lon != 0 {
                    guard !UserDefaults.standard.bool(forKey: "pauseLocationSharing") else { return }
                    await pls.pushMyLocation(lat: lat, lon: lon, cityName: city)
                }
                await weatherService.fetchAllData()
            }
        }
    }
}
