import Combine
import StoreKit

/// The one-time Pro purchase. StoreKit is the source of truth; the last known
/// answer is cached so Pro still works before StoreKit replies.
@MainActor
final class ProStore: ObservableObject {
    static let shared = ProStore()
    static let productID = "dev.sijun.crownprix.pro"
    private static let cacheKey = "pro.unlocked"

    @Published private(set) var isPro: Bool
    @Published private(set) var product: Product?
    @Published var errorMessage: String?

    private var updates: Task<Void, Never>?

    private init() {
        #if SCREENSHOTS
        isPro = !["pro-locked", "garage-free"].contains(ProcessInfo.processInfo.environment["CP_SCREEN"])
        #else
        isPro = UserDefaults.standard.bool(forKey: Self.cacheKey)
        #endif
    }

    func start() {
        guard updates == nil else { return }
        // Purchases made elsewhere (another device, Ask to Buy, refunds) arrive here.
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(result)
            }
        }
        Task {
            await refresh()
            await loadProduct()
        }
    }

    func loadProduct() async {
        do {
            product = try await Product.products(for: [Self.productID]).first
        } catch {
            print("[Pro] product load failed: \(error)")
        }
    }

    func refresh() async {
        var owned = false
        if case .verified(let transaction)? = await Transaction.currentEntitlement(for: Self.productID),
           transaction.revocationDate == nil {
            owned = true
        }
        setPro(owned)
    }

    /// Takes the result of the SwiftUI `purchase` environment action.
    func complete(_ result: Product.PurchaseResult) async {
        switch result {
        case .success(let verification):
            await handle(verification)
        case .pending, .userCancelled:
            break
        @unknown default:
            break
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            errorMessage = error.localizedDescription
        }
        await refresh()
    }

    private func handle(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        if transaction.productID == Self.productID {
            await refresh()
        }
        await transaction.finish()
    }

    private func setPro(_ value: Bool) {
        isPro = value
        UserDefaults.standard.set(value, forKey: Self.cacheKey)
        PhoneConnectivityManager.shared.sendProStatus(value)
    }
}
