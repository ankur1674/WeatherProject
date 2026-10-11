import Foundation
import StoreKit
import Combine

@MainActor
final class PremiumManager: ObservableObject {
    static let shared = PremiumManager()

    static let monthlyID = "com.ldweather.premium.monthly"
    static let annualID  = "com.ldweather.premium.annually"

    // Cache the subscription's expiration date rather than a bare Bool, so a
    // lapsed/cancelled subscription locks again on its own even when
    // currentEntitlements comes back empty (which is exactly what an expired
    // subscription looks like).
    private static let expiryCacheKey = "premium_expiry_cache"
    private static let legacyCacheKey = "premium_isPremium_cache"

    @Published private(set) var isPremium: Bool
    @Published private(set) var products: [Product] = []
    @Published var isPurchasing  = false
    @Published var purchaseError: String? = nil

    private var cachedExpiry: Date?
    private var listenerTask: Task<Void, Never>?
    private var expiryTimer: Task<Void, Never>?

    private init() {
        // Optimistic restore from local cache so a transiently-empty entitlement
        // scan (currentEntitlements can return nothing for a beat — or, in local
        // StoreKit testing, be broken outright) never flashes a paying user back
        // to "locked" on launch. The cache carries its own expiry, so it can't
        // outlive the subscription.
        UserDefaults.standard.removeObject(forKey: Self.legacyCacheKey)
        let expiry = UserDefaults.standard.object(forKey: Self.expiryCacheKey) as? Date
        cachedExpiry = expiry
        isPremium = (expiry ?? .distantPast) > Date()

        listenerTask = Task { [weak self] in
            await self?.loadProducts()
            await self?.refreshPremiumStatus()
            for await result in Transaction.updates {
                guard let tx = Self.trustedTransaction(result) else { continue }
                await tx.finish()
                // Renewals, refunds and cancellations all arrive here. Re-scan so
                // the newest state wins (an old renewal update must not resurrect
                // access), falling back to this transaction if the scan is empty.
                await self?.refreshPremiumStatus(fallback: tx)
            }
        }
        scheduleExpiryCheck()
    }

    deinit {
        listenerTask?.cancel()
        expiryTimer?.cancel()
    }

    // Accept verified transactions everywhere; accept unverified ones only in
    // the Xcode / sandbox test environments, whose signing chain differs from
    // production. In production an unverified transaction is forged or tampered.
    private static func trustedTransaction(_ result: VerificationResult<Transaction>) -> Transaction? {
        switch result {
        case .verified(let t):
            return t
        case .unverified(let t, let error):
            #if DEBUG
            print("[PremiumManager] unverified transaction \(t.productID): \(error)")
            #endif
            return t.environment == .production ? nil : t
        }
    }

    private static func isActive(_ tx: Transaction) -> Bool {
        tx.revocationDate == nil && (tx.expirationDate ?? .distantFuture) > Date()
    }

    private func setExpiry(_ expiry: Date?) {
        cachedExpiry = expiry
        if let expiry {
            UserDefaults.standard.set(expiry, forKey: Self.expiryCacheKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.expiryCacheKey)
        }
        isPremium = (expiry ?? .distantPast) > Date()
        scheduleExpiryCheck()
    }

    // Re-check entitlements when the cached subscription period ends, so a
    // session that stays open across expiry locks (or picks up the renewal).
    private func scheduleExpiryCheck() {
        expiryTimer?.cancel()
        guard let expiry = cachedExpiry, expiry > Date() else { return }
        let delay = expiry.timeIntervalSinceNow + 2
        expiryTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await self?.refreshPremiumStatus()
        }
    }

    // MARK: Load

    func loadProducts() async {
        do {
            let fetched = try await Product.products(for: [Self.monthlyID, Self.annualID])
            products = fetched.sorted { $0.price < $1.price }
        } catch {
            print("[PremiumManager] product load failed: \(error)")
        }
    }

    // MARK: Purchase

    func purchase(_ product: Product) async {
        isPurchasing = true
        purchaseError = nil
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                guard let tx = Self.trustedTransaction(verification) else {
                    purchaseError = "We couldn't verify this purchase. Please try Restore Purchases."
                    return
                }
                await tx.finish()
                // Grant directly from the just-purchased transaction — don't rely
                // on Transaction.currentEntitlements, which can lag or be empty
                // right after a purchase (especially in local StoreKit testing).
                if Self.isActive(tx) {
                    setExpiry(tx.expirationDate ?? .distantFuture)
                }
            case .userCancelled, .pending:
                // The "You're already subscribed" system dialog returns
                // .userCancelled on OK — re-check entitlements so an existing
                // subscription still unlocks premium.
                await refreshPremiumStatus()
            @unknown default:
                await refreshPremiumStatus()
            }
        } catch {
            purchaseError = "Purchase failed. Please try again."
        }
    }

    // MARK: Restore

    func restorePurchases() async {
        do {
            try await AppStore.sync()
            await refreshPremiumStatus()
            if !isPremium {
                purchaseError = "No active subscription was found for this Apple Account."
            }
        } catch {
            purchaseError = "Restore failed. Try again later."
        }
    }

    // MARK: Status

    func refreshPremiumStatus(fallback: Transaction? = nil) async {
        var latestExpiry: Date? = nil
        var seen = 0
        for await result in Transaction.currentEntitlements {
            seen += 1
            guard let tx = Self.trustedTransaction(result) else { continue }
            // The app only sells premium products, so any active entitlement
            // means premium. Intentionally NOT keyed on an exact productID — a
            // single ID typo must never silently lock a user out.
            guard Self.isActive(tx) else { continue }
            let expiry = tx.expirationDate ?? .distantFuture
            if expiry > (latestExpiry ?? .distantPast) { latestExpiry = expiry }
        }
        #if DEBUG
        print("[PremiumManager] refreshPremiumStatus: entitlements=\(seen) expiry=\(String(describing: latestExpiry)) cached=\(String(describing: cachedExpiry))")
        #endif
        if let latestExpiry {
            setExpiry(latestExpiry)
        } else if seen > 0 {
            // Entitlements came back but none are active: revoked or expired.
            setExpiry(nil)
        } else if let fallback {
            // Empty scan right after an update: trust the update itself.
            setExpiry(Self.isActive(fallback) ? (fallback.expirationDate ?? .distantFuture) : nil)
        } else {
            // Empty scan with nothing else to go on. It may be transient, so keep
            // the cache — but the cache expires on its own, so a lapsed
            // subscription still locks once its period ends.
            isPremium = (cachedExpiry ?? .distantPast) > Date()
        }
    }
}
