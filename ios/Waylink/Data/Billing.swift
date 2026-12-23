import Foundation
import StoreKit
import UIKit

/// One-time support products. Prices are final, GST included. ₹120 unlocks the Paper themes, ₹220 (suggested) also
/// turns ads off, and ₹520 adds early access, future premium features and priority support. The product ids must
/// match the in-app purchases created in App Store Connect (the same ids as on Google Play).
enum Support {
    struct Tier: Identifiable { let id: String; let price: Int; let icon, name, pitch: String; let perks: [String]; let adFree, early: Bool }
    static let TIERS = [
        Tier(id: "friend_120", price: 120, icon: "palette", name: "Friend", pitch: "Keeps Waylink free, and the Paper themes are yours.",
             perks: ["The Paper themes"], adFree: false, early: false),
        Tier(id: "backer_220", price: 220, icon: "love", name: "Backer", pitch: "Everything in Friend, plus a calm, ad-free app.",
             perks: ["Everything in Friend", "No ads"], adFree: true, early: false),
        Tier(id: "patron_520", price: 520, icon: "sparkles", name: "Patron", pitch: "Everything in Backer, plus new features first and priority help.",
             perks: ["Everything in Backer", "Early access to new features", "Future premium features", "Priority support"], adFree: true, early: true),
    ]
    /// Preselected on the Support sheet.
    static let SUGGESTED = 1
    static func tier(_ id: String) -> Tier? { TIERS.first { $0.id == id } }
}

/// StoreKit 2 for the support products (Android: Google Play Billing). Purchases are one-time non-consumables, so they
/// come back on a reinstall or a new phone (restore). Transactions are verified on the phone by StoreKit, which is
/// enough for a cosmetic unlock. [onSupporter] runs with what the owned products unlock.
@MainActor
final class Billing: ObservableObject {
    @Published private(set) var prices: [String: String] = [:]
    @Published private(set) var owned: Set<String> = []
    private var products: [String: Product] = [:]
    private let onSupporter: (_ adFree: Bool, _ early: Bool) -> Void
    private let onMessage: (String) -> Void
    private let onThanks: (String) -> Void
    private var updates: Task<Void, Never>?

    init(onSupporter: @escaping (Bool, Bool) -> Void, onMessage: @escaping (String) -> Void, onThanks: @escaping (String) -> Void) {
        self.onSupporter = onSupporter; self.onMessage = onMessage; self.onThanks = onThanks
    }

    func start() {
        updates?.cancel()
        updates = Task { [weak self] in
            for await r in Transaction.updates {
                guard let self else { return }
                if case .verified(let t) = r { await t.finish(); await self.refreshOwned() }
            }
        }
        Task { await load() }
    }

    private func load() async {
        if let list = try? await Product.products(for: Support.TIERS.map(\.id)) {
            for p in list { products[p.id] = p; prices[p.id] = p.displayPrice }
        }
        await refreshOwned()
    }

    @discardableResult
    private func refreshOwned() async -> Bool {
        var mine = Set<String>()
        for await r in Transaction.currentEntitlements {
            if case .verified(let t) = r, t.revocationDate == nil { mine.insert(t.productID) }
        }
        owned = mine
        let tiers = mine.compactMap(Support.tier)
        if !tiers.isEmpty { onSupporter(tiers.contains { $0.adFree }, tiers.contains { $0.early }) }
        return !tiers.isEmpty
    }

    /// Asks the App Store for what this Apple ID already owns. [announce] says so in a toast either way.
    func restore(announce: Bool = false) {
        Task {
            do { try await AppStore.sync() } catch {
                if announce { onMessage("Couldn’t reach the App Store. Try again in a moment.") }
                return
            }
            let unlocked = await refreshOwned()
            if announce { onMessage(unlocked ? "Support restored. Thank you!" : "No earlier support found on this Apple ID.") }
        }
    }

    /// Opens the App Store's payment sheet for [id].
    func buy(_ id: String) {
        Task {
            if products[id] == nil { await load() }
            guard let p = products[id] else { onMessage("App Store payments aren’t available on this phone right now."); return }
            if owned.contains(id) { onMessage("You’ve already given this one. Thank you!"); return }
            do {
                switch try await p.purchase() {
                case .success(let r):
                    guard case .verified(let t) = r else { onMessage("The payment couldn’t be checked. Nothing was unlocked."); return }
                    await t.finish()
                    await refreshOwned()
                    onThanks(t.productID)
                case .pending: onMessage("Your payment is pending. Your unlocks turn on once it clears.")
                case .userCancelled: break
                @unknown default: break
                }
            } catch { onMessage("The payment didn’t go through. Nothing was charged.") }
        }
    }
}
