import SwiftUI
import WatchConnectivity
import WidgetKit

@main
struct LDWeatherWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup {
            WatchContentView()
        }
    }
}

final class WatchAppDelegate: NSObject, WKApplicationDelegate, WCSessionDelegate {
    func applicationDidFinishLaunching() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        // Pull whatever context the phone last pushed
        if !session.receivedApplicationContext.isEmpty {
            WatchWeatherStore.save(context: session.receivedApplicationContext)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // Phone pushed fresh locations/names/units
    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        WatchWeatherStore.save(context: applicationContext)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
