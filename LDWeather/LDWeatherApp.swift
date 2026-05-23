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

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(weatherService)
        }
    }
}
