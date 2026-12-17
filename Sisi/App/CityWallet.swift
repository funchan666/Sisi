import UIKit
import StoreKit

struct CoinPack {
    let id: String
    let cents: Int
    let coins: Int
    var basePrice: String { String(format: "US$%d.%02d", cents / 100, cents % 100) }

    static let all = [
        CoinPack(id: "mvonpijjjpziojxy", cents: 99, coins: 500),
        CoinPack(id: "lpyfmvvkzuewvemm", cents: 199, coins: 1050),
        CoinPack(id: "rftnqkzpjwbsvxhe", cents: 299, coins: 1620),
        CoinPack(id: "ygwpllefomaegeav", cents: 499, coins: 2800),
        CoinPack(id: "fynulukwomjsaxbv", cents: 999, coins: 5900),
        CoinPack(id: "jtrkeznbudjwexxt", cents: 1999, coins: 12400),
        CoinPack(id: "ukdzgqhvxsrlcwna", cents: 2999, coins: 19200),
        CoinPack(id: "cxclcyrmtkbeyamd", cents: 4999, coins: 33500),
        CoinPack(id: "bfqcrxagwnzezmyy", cents: 9999, coins: 72000)
    ]
}

enum ColorEdition: String, CaseIterable {
    case neon, trail

    var cost: Int { self == .neon ? 120 : 240 }
    var name: String { self == .neon ? "Neon palette" : "Three-stop trail" }
    var note: String {
        switch self {
        case .neon: return "Turn three finds into six neon shades to save or hunt."
        case .trail: return "Follow three new color clues. Collect three photos at each stop."
        }
    }
}

struct CoinSnapshot: Decodable {
    let owner: UUID
    let balance, sandbox, gift, revision: Int
    let welcome: Bool
    let result: String
    let unlocks: Set<String>
}

@MainActor
final class CityWallet {
    static let shared = CityWallet()
    static let changed = Notification.Name("Sisi.CityWallet.changed")
    private let cloud = Cloud.shared
    private var ledger: CoinSnapshot?
    // A late network failure must not invalidate a receipt or fresher read.
    private var lastSync = UUID()
    private var sandbox = false
    private var listener: Task<Void, Never>?
    private var recovery: Task<Void, Never>?
    private var streaming: Task<Void, Never>?
    private var fallback: Task<Void, Never>?
    private var deliveries = [String: Task<Void, Error>]()
    private var pending = Set<String>()
    // StoreKit has no transaction to redeem until approval. Keep the warning
    // separate from verified unfinished purchases, scoped to this session.
    private var approvalRequests = Set<String>()
    var hasApprovalRequest: Bool { !approvalRequests.isEmpty }
    func awaitingApproval(for pack: CoinPack) -> Bool { approvalRequests.contains(pack.id) }
    private var presentedGift: UUID?
    private var giftAcknowledged = false
    private let meters = NSHashTable<UIView>.weakObjects()
    private(set) var offline = false
    private(set) var busy = false
    var settling: Bool { busy || !deliveries.isEmpty }
    var needsDelivery: Bool { !pending.isEmpty }

    var balance: Int? {
        guard let ledger, ledger.owner == cloud.user else { return nil }
        return ledger.gift + (sandbox ? ledger.sandbox : ledger.balance)
    }

    func owns(_ edition: ColorEdition, on card: UUID) -> Bool {
        let key = "\(sandbox):\(edition.rawValue):" + card.uuidString.lowercased()
        return ledger?.owner == cloud.user && ledger?.unlocks.contains(key) == true
    }

    func start() {
        guard listener == nil else { return }
        listener = Task {
            for await update in StoreKit.Transaction.updates {
                guard let owner = cloud.user else { continue }
                await process(update, for: owner)
            }
        }
        accountChanged()
    }

    func accountChanged() {
        recovery?.cancel()
        recovery = nil
        stopWatching()
        ledger = nil
        lastSync = UUID()
        pending.removeAll()
        approvalRequests.removeAll()
        sandbox = false
        offline = false
        presentedGift = nil
        giftAcknowledged = false
        notify()
        resume()
    }

    func resume() {
        guard let owner = cloud.user else { return }
        watchIfVisible()
        guard recovery == nil else { return }
        recovery = Task {
            if let app = try? await AppTransaction.shared, case .verified(let receipt) = app,
               owner == cloud.user, !Task.isCancelled {
                sandbox = receipt.environment == .sandbox
                notify()
            }
            guard owner == cloud.user, !Task.isCancelled else { return }
            await reconcile(owner)
            if owner == cloud.user && !Task.isCancelled { recovery = nil }
        }
    }

    func reconcile(_ owner: UUID) async {
        for await item in StoreKit.Transaction.unfinished {
            guard cloud.user == owner, !Task.isCancelled else { break }
            await process(item, for: owner)
        }
        if cloud.user == owner && !Task.isCancelled { await refresh() }
    }

    private func process(_ item: VerificationResult<StoreKit.Transaction>, for owner: UUID) async {
        guard owner == cloud.user else { return }
        switch item {
        case .verified(let tx):
            guard tx.appAccountToken == owner,
                  CoinPack.all.contains(where: { $0.id == tx.productID }) else { return }
            try? await deliver(item)
        case .unverified(let tx, _):
            // Only use this ID to flag a retry. It cannot grant any credits.
            guard tx.appAccountToken == owner,
                  CoinPack.all.contains(where: { $0.id == tx.productID }) else { return }
            approvalRequests.remove(tx.productID)
            pending.insert(String(tx.id) + ":unverified")
            notify()
        }
    }

    private func notify() {
        NotificationCenter.default.post(name: Self.changed, object: self)
    }

    private func apply(_ state: CoinSnapshot) throws {
        guard cloud.user == state.owner else { throw CancellationError() }
        guard state.revision >= (ledger?.revision ?? 0) else { return }
        let update = offline || ledger?.revision != state.revision
        ledger = state
        lastSync = UUID()
        offline = false
        if !state.welcome { giftAcknowledged = false }
        if update { notify() }
    }

    func refresh() async {
        guard let owner = cloud.user else { return }
        let previousSync = lastSync
        do {
            let snapshot = try await cloud.coins(giftAcknowledged && presentedGift == owner ? "seen" : "read")
            try apply(snapshot)
        } catch {
            guard !Task.isCancelled, owner == cloud.user, previousSync == lastSync, !offline else { return }
            offline = true
            notify()
        }
    }

    func takeWelcome() -> Bool {
        guard let ledger, ledger.owner == cloud.user, ledger.welcome,
              presentedGift != ledger.owner else { return false }
        presentedGift = ledger.owner
        return true
    }

    func sawWelcome() {
        guard let owner = cloud.user, owner == presentedGift else { return }
        giftAcknowledged = true
        Task {
            guard owner == cloud.user else { return }
            await refresh()
        }
    }

    func track(_ meter: UIView) {
        if meter.window == nil { meters.remove(meter) } else { meters.add(meter) }
        if meters.allObjects.isEmpty { stopWatching() } else { watchIfVisible() }
    }

    func stopWatching() {
        streaming?.cancel()
        streaming = nil
        fallback?.cancel()
        fallback = nil
    }

    private func watchIfVisible() {
        guard streaming == nil, !meters.allObjects.isEmpty,
              UIApplication.shared.applicationState != .background, let owner = cloud.user else { return }
        streaming = Task {
            var delay = 2
            while !Task.isCancelled && owner == cloud.user {
                await refresh()
                guard !Task.isCancelled, owner == cloud.user else { return }
                try? await cloud.watchCoins(for: owner) { [weak self] in
                    delay = 2
                    await self?.refresh()
                }
                try? await Task.sleep(for: .seconds(delay))
                delay = min(delay * 2, 30)
            }
        }
        fallback = Task {
            while !Task.isCancelled && owner == cloud.user {
                do { try await Task.sleep(for: .seconds(45)) } catch { return }
                if needsDelivery { await reconcile(owner) } else { await refresh() }
            }
        }
    }

    // The only product lookup in Sisi. A tap chooses exactly one SKU.
    func load(_ pack: CoinPack, for owner: UUID) async throws -> Product {
        guard !busy, owner == cloud.user else { throw CancellationError() }
        guard AppStore.canMakePayments else { throw ServiceError("In-app purchases are disabled.") }
        busy = true
        defer { busy = false }
        // A previous launch could have stopped just after Apple took payment.
        // Reconcile before quoting again even if the background check is still starting.
        await reconcile(owner)
        guard owner == cloud.user else { throw CancellationError() }
        guard !needsDelivery && deliveries.isEmpty else { throw Self.awaitingCredit }
        guard let product = try await Product.products(for: [pack.id]).first,
              product.id == pack.id, product.type == .consumable, product.price > 0 else {
            throw ServiceError("This pack isn’t available in the App Store right now.")
        }
        if await Storefront.current?.countryCode == "USA",
           product.price != Decimal(pack.cents) / Decimal(100) || product.priceFormatStyle.currencyCode != "USD" {
            throw ServiceError("The App Store price has changed. Please try again later.")
        }
        guard owner == cloud.user else { throw CancellationError() }
        try apply(try await cloud.coins("quote", ["code": pack.id, "cents": pack.cents, "coins": pack.coins]))
        try await cloud.checkCoinService()
        guard owner == cloud.user else { throw CancellationError() }
        return product
    }

    enum Outcome { case credited, cancelled, pending }

    func buy(_ product: Product, for owner: UUID, in scene: UIWindowScene) async throws -> Outcome {
        guard !busy, owner == cloud.user, scene.activationState == .foregroundActive else {
            throw CancellationError()
        }
        guard !needsDelivery && deliveries.isEmpty else { throw Self.awaitingCredit }
        busy = true
        defer { busy = false }
        switch try await product.purchase(confirmIn: scene, options: [.appAccountToken(owner)]) {
        case .userCancelled: return .cancelled
        case .pending:
            if owner == cloud.user {
                approvalRequests.insert(product.id)
                notify()
            }
            return .pending
        case .success(let signed):
            if case .unverified = signed {
                await process(signed, for: owner)
                throw Self.awaitingCredit
            }
            guard case .verified(let tx) = signed, tx.productID == product.id,
                  tx.revocationDate == nil else {
                throw ServiceError("Apple couldn’t confirm this purchase. Check your purchase history before trying again.")
            }
            try await deliver(signed)
            return .credited
        @unknown default: throw Self.awaitingCredit
        }
    }

    private static let awaitingCredit = ServiceError("Your purchase is awaiting verification. Keep this account and use Check purchases. Please don’t buy again.")

    private func deliver(_ signed: VerificationResult<StoreKit.Transaction>) async throws {
        guard case .verified(let tx) = signed, let owner = cloud.user, tx.appAccountToken == owner,
              tx.appBundleID == Bundle.main.bundleIdentifier, tx.productType == .consumable,
              tx.purchasedQuantity == 1, tx.environment == .production || tx.environment == .sandbox,
              CoinPack.all.contains(where: { $0.id == tx.productID }) else {
            throw Self.awaitingCredit
        }
        if tx.revocationDate == nil { approvalRequests.remove(tx.productID) }
        // A refund for an earlier delivery must still reach the ledger.
        let key = String(tx.id) + (tx.revocationDate == nil ? ":sale" : ":refund")
        if let inFlight = deliveries[key] {
            do { return try await inFlight.value }
            catch { throw Self.awaitingCredit }
        }
        let delivery = Task<Void, Error> {
            guard owner == cloud.user else { throw CancellationError() }
            let receipt = try await cloud.redeem(signed.jwsRepresentation)
            guard owner == receipt.owner, owner == cloud.user,
                  ["recorded", "duplicate"].contains(receipt.result) else { throw Self.awaitingCredit }
            sandbox = tx.environment == .sandbox
            try apply(receipt)
            await tx.finish()
        }
        deliveries[key] = delivery
        defer { deliveries[key] = nil; notify() }
        do {
            try await delivery.value
            pending.remove(String(tx.id) + ":unverified")
            if tx.revocationDate != nil { pending.remove(String(tx.id) + ":sale") }
            pending.remove(key)
        } catch {
            if owner == cloud.user { pending.insert(key) }
            throw Self.awaitingCredit
        }
    }

    func spend(_ edition: ColorEdition, on card: UUID, owner: UUID, quotedBalance: Int) async throws -> String {
        guard !settling, owner == cloud.user else { throw ServiceError("Wait for your coin request to finish.") }
        guard !offline, balance == quotedBalance else {
            throw ServiceError("Your balance changed. Review the latest amount before unlocking.")
        }
        busy = true
        defer { busy = false }
        let snapshot = try await cloud.coins("spend", [
            "code": edition.rawValue, "card": card.uuidString, "cost": edition.cost, "sandbox": sandbox
        ])
        try apply(snapshot)
        return snapshot.result
    }
}
