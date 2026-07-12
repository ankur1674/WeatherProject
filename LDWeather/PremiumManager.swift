import Foundation
import StoreKit
import Combine

@MainActor
final class PremiumManager: ObservableObject {
    static let shared = PremiumManager()

    static let monthlyID = "com.ldweather.premium.monthly"
    static let annualID  = "com.ldweather.premium.annually"

    private static let cacheKey = "premium_isPremium_cache"

    @Published private(set) var isPremium: Bool
    @Published private(set) var products: [Product] = []
    @Published var isPurchasing  = false
    @Published var purchaseError: String? = nil

    private var listenerTask: Task<Void, Never>?

    private init() {
        // Optimistic restore from local cache so a transiently-empty entitlement
        // scan (currentEntitlements can return nothing for a beat — or, in local
        // StoreKit testing, be broken outright) never flashes a paying user back
        // to "locked" on launch.
        isPremium = UserDefaults.standard.bool(forKey: Self.cacheKey)

        listenerTask = Task { [weak self] in
            await self?.loadProducts()
            await self?.refreshPremiumStatus()
            for await result in Transaction.updates {
                let tx: Transaction?
                switch result {
                case .verified(let t):      tx = t
                case .unverified(let t, _): tx = t
                }
                guard let tx else { continue }
                await tx.finish()
                // An update always carries a concrete transaction — trust it
                // directly rather than re-scanning currentEntitlements.
                self?.setPremium(tx.revocationDate == nil)
            }
        }
    }

    deinit { listenerTask?.cancel() }

    private func setPremium(_ value: Bool) {
        isPremium = value
        UserDefaults.standard.set(value, forKey: Self.cacheKey)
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
                // Grant directly from the just-purchased transaction — don't rely
                // on Transaction.currentEntitlements, which is flaky in the Xcode
                // test environment. Accept verified or unverified (test signing).
                let tx: Transaction?
                switch verification {
                case .verified(let t):        tx = t
                case .unverified(let t, _):   tx = t
                }
                await tx?.finish()
                // Trust this transaction directly — do NOT call refreshPremiumStatus()
                // here. currentEntitlements can lag or be empty right after a purchase
                // (especially in local StoreKit testing), and calling it immediately
                // would silently flip isPremium back to false a moment after unlocking.
                setPremium(true)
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
        var active = false
        var sawRevoked = false
        var seen = 0
        for await result in Transaction.currentEntitlements {
            seen += 1
            // Extract the transaction from BOTH verified and unverified results.
            // The Xcode/sandbox StoreKit test environments frequently return
            // .unverified (their signing chain differs from production), so a
            // verified-only check leaves paying testers locked out. We trust
            // unverified transactions everywhere EXCEPT production.
            let tx: Transaction
            switch result {
            case .verified(let t):
                tx = t
            case .unverified(let t, let error):
                #if DEBUG
                print("[PremiumManager] unverified entitlement \(t.productID): \(error)")
                #endif
                if t.environment == .production { continue }
                tx = t
            }
            // The app only sells premium products, so any active, non-revoked
            // entitlement means premium. Intentionally NOT keyed on an exact
            // productID — a single ID typo must never silently lock a user out.
            if tx.revocationDate == nil {
                active = true
                break
            } else {
                sawRevoked = true
            }
        }
        #if DEBUG
        print("[PremiumManager] refreshPremiumStatus: entitlements=\(seen) active=\(active) cached=\(isPremium)")
        #endif
        if active {
            setPremium(true)
        } else if seen == 0 {
            // No entitlements came back at all. This is indistinguishable from
            // "genuinely never purchased" — but it's also exactly what a
            // transiently-empty or broken scan looks like (a known issue in
            // local StoreKit testing, and possible even in production during a
            // brief sync hiccup). Never let an empty scan alone downgrade a
            // cached premium user; only an explicit revocation should do that.
            return
        } else if sawRevoked {
            setPremium(false)
        }
    }
}
