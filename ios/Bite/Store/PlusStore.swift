import Foundation
import StoreKit

/// Bite Plus: a one-time, non-consumable in-app purchase.
/// Every tracking tool is free; Plus only adds extras (currently CSV export).
@MainActor
@Observable
final class PlusStore {
    static let productID = "com.mpbunce.Bite.plus"

    private(set) var product: Product?
    private(set) var ownsPlus = false
    private(set) var isWorking = false
    private(set) var hasLoaded = false
    var errorMessage: String?

    #if DEBUG
    /// Lets you try Plus features in the simulator without a StoreKit config. Never ships.
    var debugUnlocked = UserDefaults.standard.bool(forKey: "debugPlusUnlocked") {
        didSet { UserDefaults.standard.set(debugUnlocked, forKey: "debugPlusUnlocked") }
    }
    var isPlus: Bool { ownsPlus || debugUnlocked }
    #else
    var isPlus: Bool { ownsPlus }
    #endif

    private var updatesTask: Task<Void, Never>?

    /// Call once at launch.
    func start() async {
        if updatesTask == nil {
            // Purchases made elsewhere (other devices, Ask to Buy approvals, refunds).
            updatesTask = Task { [weak self] in
                for await update in Transaction.updates {
                    if case .verified(let transaction) = update { await transaction.finish() }
                    await self?.refreshEntitlement()
                }
            }
        }
        await loadProduct()
        await refreshEntitlement()
        hasLoaded = true
    }

    func loadProduct() async {
        product = try? await Product.products(for: [Self.productID]).first
    }

    func refreshEntitlement() async {
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        ownsPlus = owned
    }

    func purchase() async {
        guard let product else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    errorMessage = "The purchase couldn't be verified."
                    return
                }
                await transaction.finish()
                ownsPlus = true
            case .pending:
                errorMessage = "Your purchase is waiting for approval."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restore() async {
        isWorking = true
        defer { isWorking = false }
        try? await AppStore.sync()
        await refreshEntitlement()
        if !ownsPlus { errorMessage = "No previous Bite Plus purchase was found for this Apple Account." }
    }
}
