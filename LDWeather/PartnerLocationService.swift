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

    // The shared CloudKit room code
    @Published var pairCode: String = UserDefaults.standard.string(forKey: "ck_pairCode") ?? ""
    // True only when a partner record has actually been confirmed in CloudKit
    @Published var isLinked: Bool = UserDefaults.standard.bool(forKey: "ck_isLinked")
    @Published var partnerLastSeen: Date? = nil
    // Partner's self-reported name and city from their CloudKit record
    @Published var partnerDisplayName: String = UserDefaults.standard.string(forKey: "ck_partnerName") ?? ""
    @Published var partnerCityName: String    = UserDefaults.standard.string(forKey: "ck_partnerCity") ?? ""

    // True when a code was entered but partner hasn't responded yet
    // Computed — no extra state needed: entered someone else's code but not yet confirmed
    var isPendingLink: Bool { !isLinked && !pairCode.isEmpty && pairCode != myCode }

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

    // Called when the user explicitly enters their partner's code.
    // Returns true if partner was found immediately, false if pending.
    @discardableResult
    func connect(code: String) async -> Bool {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty, trimmed != myCode else { return false }

        // Canonical room code: lexicographic min of the two device codes.
        // This means both users land in the same CloudKit room whether A enters B's
        // code, B enters A's code, or both enter each other's — the room is always
        // min(myCode, partnerCode), computed independently on each device.
        let oldPairCode = pairCode
        let roomCode    = min(myCode, trimmed)
        pairCode = roomCode
        UserDefaults.standard.set(roomCode, forKey: "ck_pairCode")

        // Clear all stale partner state from previous session
        isLinked           = false
        partnerLastSeen    = nil
        partnerDisplayName = ""
        partnerCityName    = ""
        UserDefaults.standard.removeObject(forKey: "lastHerLat")
        UserDefaults.standard.removeObject(forKey: "lastHerLon")
        UserDefaults.standard.removeObject(forKey: "lastHerCity")
        UserDefaults.standard.removeObject(forKey: "ck_partnerName")
        UserDefaults.standard.removeObject(forKey: "ck_partnerCity")
        UserDefaults.standard.removeObject(forKey: "ck_isLinked")

        // Remove the old subscription so we don't receive stale pushes
        if !oldPairCode.isEmpty && oldPairCode != roomCode {
            try? await db.deleteSubscription(withID: "partner-\(oldPairCode)")
        }

        // Subscribe to the new room
        await subscribeToPartnerUpdates()

        // Push our own location immediately so partner can find us in the room
        let lat  = UserDefaults.standard.double(forKey: "lastMyLat")
        let lon  = UserDefaults.standard.double(forKey: "lastMyLon")
        let city = UserDefaults.standard.string(forKey: "lastMyCity") ?? ""
        if lat != 0 || lon != 0 {
            await pushMyLocation(lat: lat, lon: lon, cityName: city)
        }

        return false
    }

    // Write this device's GPS location to CloudKit (includes display name so partner can see who this is)
    func pushMyLocation(lat: Double, lon: Double, cityName: String) async {
        guard !pairCode.isEmpty else { return }
        let recordID = CKRecord.ID(recordName: myDeviceID)
        let record: CKRecord
        do {
            record = try await db.record(for: recordID)
        } catch {
            record = CKRecord(recordType: "PartnerLocation", recordID: recordID)
        }
        record["pairCode"]     = pairCode as CKRecordValue
        record["deviceID"]     = myDeviceID as CKRecordValue
        record["latitude"]     = lat as CKRecordValue
        record["longitude"]    = lon as CKRecordValue
        record["cityName"]     = cityName as CKRecordValue
        record["updatedAt"]    = Date() as CKRecordValue
        let myName = UserDefaults.standard.string(forKey: "myName") ?? ""
        record["displayName"]  = myName as CKRecordValue
        try? await db.save(record)
    }

    // Read the partner's latest location from CloudKit.
    // Both devices land in the same room (pairCode = canonical min of both codes),
    // so we simply query the room and skip our own record by deviceID.
    func fetchPartnerLocation() async -> (lat: Double, lon: Double, cityName: String)? {
        // Only fetch if we've actually connected to a partner (pairCode ≠ own code means
        // we entered someone's code; pairCode == myCode means we're still discoverable
        // but haven't paired yet — don't waste a CloudKit call).
        guard !pairCode.isEmpty, pairCode != myCode else { return nil }

        let predicate = NSPredicate(format: "pairCode == %@", pairCode)
        let query     = CKQuery(recordType: "PartnerLocation", predicate: predicate)
        query.sortDescriptors = [NSSortDescriptor(key: "updatedAt", ascending: false)]
        do {
            let (results, _) = try await db.records(matching: query, resultsLimit: 10)
            for (_, result) in results {
                let record = try result.get()
                // Skip our own record — the partner is whoever else is in the room
                guard record.recordID.recordName != myDeviceID else { continue }

                let lat  = record["latitude"]  as? Double ?? 0
                let lon  = record["longitude"] as? Double ?? 0
                let city = record["cityName"]  as? String ?? ""
                let name = record["displayName"] as? String ?? ""

                guard lat != 0 || lon != 0 else { continue }

                partnerLastSeen = record["updatedAt"] as? Date
                partnerCityName = city
                if !name.isEmpty {
                    partnerDisplayName = name
                    UserDefaults.standard.set(name, forKey: "ck_partnerName")
                }
                UserDefaults.standard.set(city, forKey: "ck_partnerCity")
                if !isLinked {
                    isLinked = true
                    UserDefaults.standard.set(true, forKey: "ck_isLinked")
                }
                return (lat, lon, city)
            }
            // No partner record found — clear linked state so UI doesn't show stale "connected"
            if isLinked {
                isLinked = false
                UserDefaults.standard.removeObject(forKey: "ck_isLinked")
            }
        } catch {
            print("[PartnerLocationService] CloudKit query failed: \(error.localizedDescription)")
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
        try? await db.deleteSubscription(withID: "partner-\(pairCode)")
        try? await db.deleteRecord(withID: CKRecord.ID(recordName: myDeviceID))
        // Reset pairCode to own code so device stays discoverable for a new pair
        pairCode           = myCode
        isLinked           = false
        partnerLastSeen    = nil
        partnerDisplayName = ""
        partnerCityName    = ""
        UserDefaults.standard.set(myCode, forKey: "ck_pairCode")
        UserDefaults.standard.removeObject(forKey: "ck_isLinked")
        UserDefaults.standard.removeObject(forKey: "ck_partnerName")
        UserDefaults.standard.removeObject(forKey: "ck_partnerCity")
        UserDefaults.standard.removeObject(forKey: "lastHerLat")
        UserDefaults.standard.removeObject(forKey: "lastHerLon")
        UserDefaults.standard.removeObject(forKey: "lastHerCity")
    }
}
