import Combine
import StoreKit

/// The one-time Pro purchase on the watch. Pro counts if the watch's own
/// StoreKit sees it or the paired iPhone reports it.
@MainActor
final class ProStore: ObservableObject {
    static let shared = ProStore()
    static let productID = "dev.sijun.crownprix.pro"
    private static let ownedKey = "pro.unlocked"
    private static let phoneKey = "pro.unlockedOnPhone"
    nonisolated private static let activeKey = "pro.active"

    /// isPro for code outside the main actor, such as SpriteKit setup.
    nonisolated static var isProCached: Bool {
        UserDefaults.standard.bool(forKey: activeKey)
    }

    @Published private(set) var isPro: Bool
    @Published private(set) var product: Product?
    @Published var errorMessage: String?

    private var ownedHere: Bool
    private var ownedOnPhone: Bool
    private var updates: Task<Void, Never>?

    private init() {
        ownedHere = UserDefaults.standard.bool(forKey: Self.ownedKey)
        ownedOnPhone = UserDefaults.standard.bool(forKey: Self.phoneKey)
        isPro = ownedHere || ownedOnPhone
        UserDefaults.standard.set(isPro, forKey: Self.activeKey)
    }

    func start() {
        guard updates == nil else { return }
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
        ownedHere = owned
        UserDefaults.standard.set(owned, forKey: Self.ownedKey)
        update()
    }

    func setOwnedOnPhone(_ value: Bool) {
        // A freshly installed phone app can report false before its StoreKit
        // has synced; check the watch's own entitlement before Pro is lost.
        if !value && ownedOnPhone {
            Task { await refresh() }
        }
        ownedOnPhone = value
        UserDefaults.standard.set(value, forKey: Self.phoneKey)
        update()
    }

    func purchase() async {
        guard let product else { return }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                await handle(verification)
            case .pending, .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = error.localizedDescription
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

    private func update() {
        isPro = ownedHere || ownedOnPhone
        UserDefaults.standard.set(isPro, forKey: Self.activeKey)
    }
}
