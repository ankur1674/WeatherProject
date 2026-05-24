import SwiftUI
import UIKit

class AppDelegate: NSObject, UIApplicationDelegate {
    let weatherService = WeatherService()
    private var launchedFromLocation = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        application.registerForRemoteNotifications()
        // iOS relaunches a terminated app with this key when a significant location change fires.
        // Re-arm monitoring so the pending update is delivered to didUpdateLocations.
        if launchOptions?[.location] != nil {
            launchedFromLocation = true
            weatherService.locationManager.startSignificantLocationMonitoring()
        }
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
    @Environment(\.scenePhase) private var scenePhase

    private var weatherService: WeatherService { appDelegate.weatherService }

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
