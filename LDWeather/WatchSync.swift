import Foundation
import WatchConnectivity

// Pushes the pair's locations/names/units to the Apple Watch so the watch app
// and its complications can fetch their own weather. Uses application context:
// latest-wins, delivered even if the watch app isn't running.
final class WatchSync: NSObject, WCSessionDelegate {
    static let shared = WatchSync()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func push(myLat: Double, myLon: Double, herLat: Double, herLon: Double,
              myCity: String, herCity: String) {
        let s = WCSession.default
        guard WCSession.isSupported(), s.activationState == .activated,
              s.isPaired, s.isWatchAppInstalled else { return }
        let ud = UserDefaults.standard
        let ctx: [String: Any] = [
            "myLat": myLat, "myLon": myLon, "herLat": herLat, "herLon": herLon,
            "myCity": myCity, "herCity": herCity,
            "myName":  ud.string(forKey: "myName")      ?? "Me",
            "herName": ud.string(forKey: "partnerName") ?? "Them",
            "useImperial": ud.bool(forKey: "useFahrenheit"),
            "syncedAt": Date().timeIntervalSince1970,   // ensures delivery on unit/name change
        ]
        try? s.updateApplicationContext(ctx)
    }

    // MARK: WCSessionDelegate
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
