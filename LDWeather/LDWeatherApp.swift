import SwiftUI
import UIKit
import UserNotifications

class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    let weatherService = WeatherService()
    private var launchedFromLocation = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Self.migrateThemeIfNeeded()
        application.registerForRemoteNotifications()
        UNUserNotificationCenter.current().delegate = self
        WatchSync.shared.activate()
        // iOS relaunches a terminated app with this key when a significant location change fires.
        // Re-arm monitoring so the pending update is delivered to didUpdateLocations.
        if launchOptions?[.location] != nil {
            launchedFromLocation = true
            weatherService.locationManager.startSignificantLocationMonitoring()
        }
        Task { @MainActor in SeasonalIconManager.syncIfNeeded() }
        return true
    }

    // One-time move off the old sky-blue "you" accent to the sage default.
    // Only touches installs that never changed it away from the old blue.
    private static func migrateThemeIfNeeded() {
        let ud = UserDefaults.standard
        guard !ud.bool(forKey: "didMigrateEarthyTheme") else { return }
        if (ud.string(forKey: "myAccentColorHex") ?? "73C7FF") == "73C7FF" {
            ud.set("7CB98A", forKey: "myAccentColorHex")
        }
        ud.set(true, forKey: "didMigrateEarthyTheme")
    }

    // Scheduled notifications (e.g. a Same Sky moment) still show as a banner when
    // they come due while the app is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    // Called when CloudKit fires a silent push (content-available: 1) after partner updates location.
    // Runs in the background too — fetch fresh weather so the Live Activity / widgets
    // update even while the app is suspended, then complete within the ~30s budget.
    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        NotificationCenter.default.post(name: .partnerLocationUpdated, object: nil)
        Task { @MainActor in
            await weatherService.fetchAllData()
            completionHandler(.newData)
        }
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
            SeasonalIconManager.syncIfNeeded()
            // Catch expiries/refunds that happened while the app was closed
            Task { await PremiumManager.shared.refreshPremiumStatus() }
            // Push our location and pull partner's every time app comes to foreground
            Task {
                let pls = PartnerLocationService.shared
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
