import Foundation
import StoreKit
import Combine

@MainActor
final class PremiumManager: ObservableObject {
    static let shared = PremiumManager()

    static let monthlyID = "com.ldweather.premium.monthly"
    static let annualID  = "com.ldweather.premium.annually"

    // Premium is cached as the subscription's expiration date, not a bare flag, so a
    // transiently empty entitlement scan can't lock out a paying user, yet access
    // still ends when the paid period does.
    private static let expiryKey = "premium_expiry"
    private static let legacyCacheKey = "premium_isPremium_cache"
    /// Grace given to installs that only have the old boolean cache, until their
    /// first successful entitlement scan replaces it with a real expiry.
    private static let legacyGrace: TimeInterval = 3 * 86_400

    @Published private(set) var isPremium: Bool
    @Published private(set) var products: [Product] = []
    @Published var isPurchasing  = false
    @Published var purchaseError: String? = nil

    private var expiry: Date? {
        didSet {
            UserDefaults.standard.set(expiry?.timeIntervalSince1970 ?? 0, forKey: Self.expiryKey)
            applyExpiry()
        }
    }
    private var listenerTask: Task<Void, Never>?
    private var expiryTask: Task<Void, Never>?

    private init() {
        let ud = UserDefaults.standard
        let stored = ud.double(forKey: Self.expiryKey)
        var initial: Date? = stored > 0 ? Date(timeIntervalSince1970: stored) : nil
        if initial == nil, ud.bool(forKey: Self.legacyCacheKey) {
            initial = Date().addingTimeInterval(Self.legacyGrace)
            ud.set(initial!.timeIntervalSince1970, forKey: Self.expiryKey)
        }
        ud.removeObject(forKey: Self.legacyCacheKey)
        isPremium = (initial ?? .distantPast) > Date()
        expiry = initial

        listenerTask = Task { [weak self] in
            await self?.loadProducts()
            await self?.refreshPremiumStatus()
            for await result in Transaction.updates {
                guard let self, let tx = Self.trusted(result) else { continue }
                await tx.finish()
                if tx.revocationDate == nil, let end = Self.accessEnd(tx), end > Date() {
                    self.extend(to: end)
                } else {
                    // Refunded or expired — re-scan, another plan may still be active
                    await self.refreshPremiumStatus()
                }
            }
        }
    }

    deinit {
        listenerTask?.cancel()
        expiryTask?.cancel()
    }

    // MARK: Verification

    /// The transaction if it can be trusted. Unverified transactions are only accepted
    /// outside production (Xcode / sandbox signing differs and often fails verification).
    private static func trusted(_ result: VerificationResult<Transaction>) -> Transaction? {
        switch result {
        case .verified(let t):
            return t
        case .unverified(let t, let error):
            #if DEBUG
            print("[PremiumManager] unverified transaction \(t.productID) (\(t.environment.rawValue)): \(error)")
            #endif
            return t.environment == .production ? nil : t
        }
    }

    /// When access from this transaction ends. Subscriptions carry an expiration date;
    /// anything without one (a lifetime purchase) never ends.
    private static func accessEnd(_ tx: Transaction) -> Date? {
        tx.expirationDate ?? .distantFuture
    }

    // MARK: Expiry bookkeeping

    private func extend(to end: Date) {
        if let current = expiry, current >= end { return }
        expiry = end
    }

    private func applyExpiry() {
        let active = (expiry ?? .distantPast) > Date()
        if isPremium != active { isPremium = active }

        // Re-check right after the period ends: it either renewed (a new transaction
        // extends the expiry) or it lapsed and premium switches off.
        expiryTask?.cancel()
        guard active, let end = expiry, end != .distantFuture else { return }
        expiryTask = Task { [weak self] in
            let wait = end.timeIntervalSinceNow + 5
            try? await Task.sleep(nanoseconds: UInt64(max(wait, 1) * 1_000_000_000))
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
                guard let tx = Self.trusted(verification) else {
                    purchaseError = "This purchase couldn't be verified with the App Store."
                    return
                }
                await tx.finish()
                // Grant from this transaction directly — currentEntitlements can lag
                // right after a purchase (especially in local StoreKit testing).
                if tx.revocationDate == nil, let end = Self.accessEnd(tx) { extend(to: end) }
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
        } catch {
            purchaseError = "Restore failed. Try again later."
        }
    }

    // MARK: Status

    func refreshPremiumStatus() async {
        var latestEnd: Date?
        var seen = 0
        for await result in Transaction.currentEntitlements {
            seen += 1
            // The app only sells premium products, so any active entitlement means
            // premium. Intentionally NOT keyed on an exact productID.
            guard let tx = Self.trusted(result), tx.revocationDate == nil,
                  let end = Self.accessEnd(tx), end > Date() else { continue }
            latestEnd = max(latestEnd ?? end, end)
        }
        #if DEBUG
        print("[PremiumManager] refreshPremiumStatus: entitlements=\(seen) end=\(String(describing: latestEnd)) cached=\(String(describing: expiry))")
        #endif
        if let latestEnd {
            expiry = latestEnd
        } else if seen == 0 {
            // An empty scan can be a sync hiccup (or broken local StoreKit testing),
            // so fall back to the cached expiry — it still runs out on its own date.
            applyExpiry()
        } else {
            // Entitlements came back but none are active (revoked/expired/untrusted)
            expiry = nil
        }
    }
}
