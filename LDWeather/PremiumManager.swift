import Foundation
import StoreKit
import Combine

@MainActor
final class PremiumManager: ObservableObject {
    static let shared = PremiumManager()

    static let monthlyID = "com.ldweather.premium.monthly"
    static let annualID  = "com.ldweather.premium.annual"

    @Published private(set) var isPremium        = false
    @Published private(set) var products: [Product] = []
    @Published var isPurchasing  = false
    @Published var purchaseError: String? = nil

    private var listenerTask: Task<Void, Never>?

    private init() {
        listenerTask = Task { [weak self] in
            await self?.loadProducts()
            await self?.refreshPremiumStatus()
            for await result in Transaction.updates {
                if case .verified(let tx) = result {
                    await tx.finish()
                    await self?.refreshPremiumStatus()
                }
            }
        }
    }

    deinit { listenerTask?.cancel() }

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
                if case .verified(let tx) = verification { await tx.finish() }
                await refreshPremiumStatus()
            case .userCancelled, .pending:
                break
            @unknown default:
                break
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
        for await result in Transaction.currentEntitlements {
            guard case .verified(let tx) = result else { continue }
            if (tx.productID == Self.monthlyID || tx.productID == Self.annualID),
               tx.revocationDate == nil {
                active = true
                break
            }
        }
        isPremium = active
    }
}
