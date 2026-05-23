import CloudKit
import Combine
import Foundation
import SwiftUI

extension Notification.Name {
    static let partnerLocationUpdated = Notification.Name("partnerLocationUpdated")
}

@MainActor
final class PartnerLocationService: ObservableObject {
    static let shared = PartnerLocationService()

    private let db = CKContainer(identifier: "iCloud.com.ankur.LDWeather").publicCloudDatabase

    // Stable per-device ID — generated once, never changes
    let myDeviceID: String = {
        if let id = UserDefaults.standard.string(forKey: "ck_deviceID") { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "ck_deviceID")
        return id
    }()

    // The shareable 6-char code you give to your partner
    var myCode: String {
        String(myDeviceID.replacingOccurrences(of: "-", with: "").prefix(6)).uppercased()
    }

    // The shared CloudKit room code — same value on both devices once paired
    @Published var pairCode: String = UserDefaults.standard.string(forKey: "ck_pairCode") ?? ""
    // True only when a partner record has actually been found in CloudKit
    @Published var isLinked: Bool = UserDefaults.standard.bool(forKey: "ck_isLinked")
    @Published var partnerLastSeen: Date? = nil

    private init() {
        // Auto-seed pairCode to myCode so this device is discoverable
        // the moment someone else enters this code. Does NOT set isLinked.
        if pairCode.isEmpty {
            let selfCode = String(
                (UserDefaults.standard.string(forKey: "ck_deviceID") ?? "")
                    .replacingOccurrences(of: "-", with: "").prefix(6)
            ).uppercased()
            if !selfCode.isEmpty {
                pairCode = selfCode
                UserDefaults.standard.set(selfCode, forKey: "ck_pairCode")
            }
        }
    }

    // Called when the user explicitly enters their partner's code
    func connect(code: String) async {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else { return }
        pairCode = trimmed
        UserDefaults.standard.set(trimmed, forKey: "ck_pairCode")
        await subscribeToPartnerUpdates()
        isLinked = true
        UserDefaults.standard.set(true, forKey: "ck_isLinked")
        // Push this device's last known location immediately so the partner
        // can see it without waiting for the next GPS update
        let lat  = UserDefaults.standard.double(forKey: "lastMyLat")
        let lon  = UserDefaults.standard.double(forKey: "lastMyLon")
        let city = UserDefaults.standard.string(forKey: "lastMyCity") ?? ""
        if lat != 0 || lon != 0 {
            await pushMyLocation(lat: lat, lon: lon, cityName: city)
        }
    }

    // Write this device's GPS location to CloudKit
    func pushMyLocation(lat: Double, lon: Double, cityName: String) async {
        guard !pairCode.isEmpty else { return }
        let recordID = CKRecord.ID(recordName: myDeviceID)
        let record: CKRecord
        do {
            record = try await db.record(for: recordID)
        } catch {
            record = CKRecord(recordType: "PartnerLocation", recordID: recordID)
        }
        record["pairCode"]  = pairCode as CKRecordValue
        record["deviceID"]  = myDeviceID as CKRecordValue
        record["latitude"]  = lat as CKRecordValue
        record["longitude"] = lon as CKRecordValue
        record["cityName"]  = cityName as CKRecordValue
        record["updatedAt"] = Date() as CKRecordValue
        try? await db.save(record)
    }

    // Read the partner's latest location from CloudKit
    func fetchPartnerLocation() async -> (lat: Double, lon: Double, cityName: String)? {
        guard !pairCode.isEmpty else { return nil }
        let predicate = NSPredicate(format: "pairCode == %@ AND deviceID != %@", pairCode, myDeviceID)
        let query = CKQuery(recordType: "PartnerLocation", predicate: predicate)
        query.sortDescriptors = [NSSortDescriptor(key: "updatedAt", ascending: false)]
        do {
            let (results, _) = try await db.records(matching: query, resultsLimit: 1)
            for (_, result) in results {
                let record = try result.get()
                let lat  = record["latitude"]  as? Double ?? 0
                let lon  = record["longitude"] as? Double ?? 0
                let city = record["cityName"]  as? String ?? ""
                partnerLastSeen = record["updatedAt"] as? Date
                if !isLinked {
                    isLinked = true
                    UserDefaults.standard.set(true, forKey: "ck_isLinked")
                }
                return (lat, lon, city)
            }
        } catch {
            print("CloudKit fetch partner: \(error.localizedDescription)")
        }
        return nil
    }

    // Subscribe to CloudKit so a silent push fires when partner updates their location
    func subscribeToPartnerUpdates() async {
        guard !pairCode.isEmpty else { return }
        let subscriptionID = "partner-\(pairCode)"
        if let existing = try? await db.allSubscriptions(),
           existing.contains(where: { $0.subscriptionID == subscriptionID }) { return }

        let sub = CKQuerySubscription(
            recordType: "PartnerLocation",
            predicate: NSPredicate(format: "pairCode == %@", pairCode),
            subscriptionID: subscriptionID,
            options: [.firesOnRecordCreation, .firesOnRecordUpdate]
        )
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true  // silent push, no permission needed
        sub.notificationInfo = info
        try? await db.save(sub)
    }

    // Unlink both devices and clean up CloudKit records
    func disconnect() async {
        let subscriptionID = "partner-\(pairCode)"
        try? await db.deleteSubscription(withID: subscriptionID)
        try? await db.deleteRecord(withID: CKRecord.ID(recordName: myDeviceID))
        pairCode = ""
        isLinked = false
        partnerLastSeen = nil
        UserDefaults.standard.removeObject(forKey: "ck_pairCode")
        UserDefaults.standard.removeObject(forKey: "ck_isLinked")
    }
}
