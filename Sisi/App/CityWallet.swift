import UIKit
import StoreKit

struct CoinPack {
    let id: String
    let cents: Int
    let coins: Int
    var basePrice: String { String(format: "US$%d.%02d", cents / 100, cents % 100) }

    func acceptsPrice(_ price: Decimal, currency: String, country: String) -> Bool {
        guard price > 0, !country.isEmpty, !currency.isEmpty else { return false }
        return country != "USA" || (currency == "USD" && price == Decimal(cents) / 100)
    }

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
    let refunds: Set<String>?
}

struct CoinEntry: Decodable {
    let ref, created, kind: String
    let delta: Int

    var label: String {
        if ref.hasPrefix("void:") { return "Apple refund" }
        if ref.hasPrefix("restore:") { return "Refund reversed" }
        if kind == "welcome" { return "Welcome gift" }
        if kind.hasPrefix("live_"), let item = WalkGift(rawValue: String(kind.dropFirst(5))) {
            return "Room gift · " + item.name
        }
        return ColorEdition(rawValue: kind)?.name ?? "App Store top-up"
    }
}

struct PurchaseJournal: Codable {
    var approvals = Set<String>()
    var pending = Set<String>()
    var signed = [String:String]()
    var products: [String:String]?

    var awaitingProof: Bool { pending.contains { $0.hasSuffix(":unverified") } }

    func blocks(_ sku: String?) -> Bool {
        pending.contains { key in
            guard !key.hasSuffix(":unverified") else { return false }
            guard let sku, let product = products?[key] else { return true }
            return sku == product
        }
    }

    mutating func record(key: String, product: String, proof: String? = nil) {
        pending.insert(key)
        if let proof { signed[key] = proof }
        if products == nil { products = [:] }
        products?[key] = product
    }

    mutating func dismissDeclined(_ productID: String) {
        guard approvals.remove(productID) != nil else { return }
        for key in pending where key.hasSuffix(":unverified") && products?[key] == productID {
            complete(key)
        }
    }

    static func location(_ owner: UUID) -> URL {
        URL.applicationSupportDirectory.appending(path: "Walks-v1/\(owner.uuidString)/purchases.json")
    }

    static func read(_ owner: UUID) throws -> Self {
        let url = location(owner)
        guard FileManager.default.fileExists(atPath: url.path) else { return Self() }
        return try JSONDecoder().decode(Self.self, from:Data(contentsOf:url))
    }

    func save(_ owner: UUID) throws {
        let file = Self.location(owner)
        try PrivateFiles.prepare(file.deletingLastPathComponent())
        try JSONEncoder().encode(self).write(to:file, options:[.atomic,.completeFileProtection])
    }

    mutating func complete(_ key: String) {
        let id = String(key.prefix { $0 != ":" })
        let resolved = key.hasSuffix(":refund") ? [key, id + ":sale", id + ":unverified"] : [key, id + ":unverified"]
        for item in resolved {
            pending.remove(item)
            signed.removeValue(forKey:item)
            products?.removeValue(forKey:item)
        }
    }
}

@MainActor
final class CityWallet {
    static let shared = CityWallet()
    static let changed = Notification.Name("Sisi.CityWallet.changed")
    private let cloud = Cloud.shared
    private var ledger: CoinSnapshot?
    private var lastSync = UUID()
    private(set) var sandbox = false
    private var listener: Task<Void, Never>?
    private var recovery: Task<Void, Never>?
    private var streaming: Task<Void, Never>?
    private var fallback: Task<Void, Never>?
    private var deliveries = [String: Task<Void, Error>]()
    private var journal = PurchaseJournal()
    private var journalOwner: UUID?
    private var journalUnavailable = false
    private var reconciliation: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var refreshID = UUID()
    private var needsRefresh = false
    var checkingPurchases: Bool { reconciliation != nil || recovery != nil || historyCheck != nil }
    var hasApprovalRequest: Bool { !journal.approvals.isEmpty }
    func awaitingApproval(for pack: CoinPack) -> Bool { journal.approvals.contains(pack.id) }

    private func openJournal() {
        journal = PurchaseJournal()
        journalOwner = cloud.user
        journalUnavailable = false
        guard let owner = journalOwner else { return }
        do { journal = try PurchaseJournal.read(owner) }
        catch { journalUnavailable = true }
    }

    @discardableResult private func persistJournal() -> Bool {
        guard !journalUnavailable, let owner = journalOwner, owner == cloud.user else { return false }
        do { try journal.save(owner); return true }
        catch { cloud.report("store"); return false }
    }

    func clearDeclined(_ pack: CoinPack, owner: UUID) async throws {
        guard owner == cloud.user, !settling else { throw CancellationError() }
        await reconcile(owner)
        await checkHistory(owner)
        guard owner == cloud.user, !offline, !settling, !blocksPurchase(pack.id) else { throw Self.awaitingCredit }
        try clearRequest(pack.id, owner: owner, declined: true)
    }

    private func clearRequest(_ productID: String, owner: UUID, declined: Bool = false) throws {
        guard owner == cloud.user else { throw CancellationError() }
        guard journal.approvals.contains(productID) else { return }
        let previous = journal
        if declined { journal.dismissDeclined(productID) }
        else { journal.approvals.remove(productID) }
        guard persistJournal() else {
            journal = previous
            notify()
            throw ServiceError("Couldn’t clear the purchase reminder. Check purchases before trying again.")
        }
        notify()
    }

    private var presentedGift: UUID?
    private var giftAcknowledged = false
    private let meters = NSHashTable<UIView>.weakObjects()
    private(set) var offline = false
    private(set) var busy = false
    var settling: Bool { busy || !deliveries.isEmpty }
    var needsDelivery: Bool { journalUnavailable || journal.blocks(nil) }
    var needsVerification: Bool { journal.awaitingProof || historyIncomplete }
    private var historyIncomplete = false
    private var historyCheck: Task<Void, Never>?
    func blocksPurchase(_ sku: String) -> Bool {
        if journalUnavailable || journal.blocks(sku) { return true }
        return journal.pending.contains {
            $0.hasSuffix(":unverified") && (journal.products?[$0] == nil || journal.products?[$0] == sku)
        }
    }
    var canSignOut: Bool {
        guard !settling else { return false }
        if !cloud.isDeviceAccount && cloud.accountEmail != nil { return true }
        return !checkingPurchases && balance != nil && !offline && !needsDelivery && !needsVerification && !hasApprovalRequest
    }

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
        historyCheck?.cancel()
        historyCheck = nil
        historyIncomplete = false
        recovery?.cancel()
        recovery = nil
        reconciliation?.cancel()
        reconciliation = nil
        stopWatching()
        ledger = nil
        lastSync = UUID()
        openJournal()
        refreshTask?.cancel()
        refreshTask = nil
        refreshID = UUID()
        needsRefresh = false
        sandbox = false
        offline = false
        presentedGift = nil
        giftAcknowledged = false
        notify()
        resume()
    }

    func resume() {
        guard let owner = cloud.user else { return }
        guard recovery == nil else { watchIfVisible(); return }
        recovery = Task(priority: .userInitiated) {
            defer {
                if owner == cloud.user && !Task.isCancelled {
                    recovery = nil
                    notify()
                }
            }
            await reconcile(owner)
            guard owner == cloud.user, !Task.isCancelled else { return }
            if let app = try? await AppTransaction.shared, case .verified(let receipt) = app,
               owner == cloud.user, !Task.isCancelled {
                sandbox = receipt.environment == .sandbox
                notify()
            }
            guard owner == cloud.user, !Task.isCancelled else { return }
            await checkHistory(owner)
        }
        watchIfVisible()
    }

    func checkHistory(_ owner: UUID) async {
        guard cloud.user == owner, !Task.isCancelled else { return }
        if let historyCheck { await historyCheck.value; return }
        let task = Task<Void, Never> {
            defer { if self.cloud.user == owner && !Task.isCancelled { self.historyCheck = nil } }
            guard let known = self.ledger, known.owner == owner, let refunds = known.refunds, !self.offline else { return }
            var failed = false
            for await item in StoreKit.Transaction.all {
                guard self.cloud.user == owner, !Task.isCancelled else { return }
                guard case .verified(let tx) = item, tx.appAccountToken == owner,
                      tx.appBundleID == Bundle.main.bundleIdentifier, tx.productType == .consumable,
                      tx.purchasedQuantity == 1, tx.environment == .production || tx.environment == .sandbox,
                      CoinPack.all.contains(where: { $0.id == tx.productID }) else { continue }
                let ref = "apple:\(tx.environment == .sandbox):\(tx.id)"
                let key = "\(tx.id):unverified"
                guard (tx.revocationDate != nil) != refunds.contains(ref) || self.journal.pending.contains(key) else { continue }
                do {
                    let receipt = try await self.cloud.redeem(item.jwsRepresentation)
                    guard !Task.isCancelled, self.cloud.user == owner, receipt.owner == owner,
                          ["recorded","duplicate","refunded"].contains(receipt.result) else { failed = true; continue }
                    try self.apply(receipt)
                    if receipt.refunds?.contains(ref) != (tx.revocationDate != nil) {
                        failed = true
                        continue
                    }
                    if self.journal.pending.contains(key) {
                        let previous = self.journal
                        self.journal.approvals.remove(tx.productID)
                        self.journal.complete(key)
                        if !self.persistJournal() { self.journal = previous; failed = true }
                    }
                } catch { failed = true }
            }
            guard self.cloud.user == owner, !Task.isCancelled else { return }
            self.historyIncomplete = failed
            self.notify()
        }
        historyCheck = task
        await task.value
    }

    func reconcile(_ owner: UUID) async {
        guard cloud.user == owner, !Task.isCancelled else { return }
        if let reconciliation {
            await reconciliation.value
            return
        }
        let task = Task<Void, Never> {
            await reconcilePurchases(owner)
            if !Task.isCancelled { reconciliation = nil }
        }
        reconciliation = task
        await task.value
    }

    private func reconcilePurchases(_ owner: UUID) async {
        guard owner == cloud.user, !Task.isCancelled else { return }
        if journalUnavailable { openJournal() }
        var attempted = Set<String>()
        for await item in StoreKit.Transaction.unfinished {
            guard cloud.user == owner, !Task.isCancelled else { break }
            if case .verified(let tx) = item, tx.appAccountToken == owner {
                attempted.insert(String(tx.id) + (tx.revocationDate == nil ? ":sale" : ":refund"))
            }
            await process(item, for: owner)
        }
        for (key, proof) in journal.signed where !attempted.contains(key) {
            guard owner == cloud.user, !Task.isCancelled else { return }
            guard deliveries[key] == nil, journal.signed[key] == proof else { continue }
            if let receipt = try? await cloud.redeem(proof), owner == cloud.user, !Task.isCancelled,
               journal.signed[key] == proof, deliveries[key] == nil,
               receipt.owner == owner, ["recorded","duplicate","refunded"].contains(receipt.result) {
                do { try apply(receipt) } catch { continue }
                let previous = journal
                journal.complete(key)
                if !persistJournal() { journal = previous }
                notify()
            }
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
            guard tx.appAccountToken == owner, tx.appBundleID == Bundle.main.bundleIdentifier,
                  tx.productType == .consumable,
                  CoinPack.all.contains(where: { $0.id == tx.productID }) else { return }
            if journalUnavailable { openJournal() }
            guard !journalUnavailable else { return }
            journal.record(key: String(tx.id) + ":unverified", product: tx.productID)
            persistJournal()
            cloud.report("store")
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
        if let refreshTask {
            needsRefresh = true
            await refreshTask.value
            return
        }
        let version = UUID()
        refreshID = version
        let task = Task<Void, Never> {
            repeat {
                guard owner == cloud.user, !Task.isCancelled, refreshID == version else { return }
                needsRefresh = false
                await readBalance(owner)
            } while needsRefresh
            if refreshID == version { refreshTask = nil }
        }
        refreshTask = task
        await task.value
    }

    private func readBalance(_ owner: UUID) async {
        let previousSync = lastSync
        let wasOffline = offline
        do {
            let snapshot = try await cloud.coins(giftAcknowledged && presentedGift == owner ? "seen" : "read")
            try apply(snapshot)
            if wasOffline, !offline, owner == cloud.user, !Task.isCancelled,
               recovery == nil, reconciliation == nil, !settling, needsDelivery || needsVerification {
                resume()
            }
        } catch {
            guard !Task.isCancelled, owner == cloud.user, previousSync == lastSync else { return }
            let invalidated = !NetworkPolicy.transient(error) && ledger != nil
            guard !offline || invalidated else { return }
            offline = true
            if invalidated { ledger = nil }
            cloud.report("store")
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
                try? await Task.sleep(for: .seconds(delay + Int.random(in: 0...2)))
                delay = min(delay * 2, 90)
            }
        }
        fallback = Task {
            while !Task.isCancelled && owner == cloud.user {
                do { try await Task.sleep(for: .seconds(offline ? 90 : 45)) } catch { return }
                if needsDelivery { await reconcile(owner) } else { await refresh() }
            }
        }
    }

    struct Quote {
        let owner: UUID
        let product: Product
        let storefrontID: String
        let balance: Int
        let sandbox: Bool
    }

    func load(_ pack: CoinPack, for owner: UUID) async throws -> Quote {
        guard !busy, owner == cloud.user, !Task.isCancelled else { throw CancellationError() }
        guard AppStore.canMakePayments else { throw ServiceError("In-app purchases are disabled.") }
        busy = true
        defer { busy = false }
        await reconcile(owner)
        guard owner == cloud.user, !Task.isCancelled else { throw CancellationError() }
        guard !blocksPurchase(pack.id) && deliveries.isEmpty else { throw Self.awaitingCredit }
        guard !awaitingApproval(for: pack) else { throw Self.awaitingCredit }
        let initialStore = await Storefront.current
        guard let product = try await Product.products(for: [pack.id]).first,
              product.id == pack.id, product.type == .consumable else {
            throw ServiceError("This pack isn’t available in the App Store right now.")
        }
        guard let store = await Storefront.current, !store.id.isEmpty else {
            throw ServiceError("Couldn’t check your App Store region. Please try again.")
        }
        if let initialStore, store.id != initialStore.id { throw Self.storeChanged }
        guard pack.acceptsPrice(product.price, currency: product.priceFormatStyle.currencyCode, country: store.countryCode) else {
            throw ServiceError("The App Store price has changed. Please try again later.")
        }
        guard owner == cloud.user else { throw CancellationError() }
        let offer = try await cloud.coins("quote", ["code": pack.id, "cents": pack.cents, "coins": pack.coins])
        guard offer.result == "ok", offer.owner == owner else {
            throw ServiceError("This pack couldn’t be confirmed. Please choose it again.")
        }
        try apply(offer)
        guard owner == cloud.user, !Task.isCancelled else { throw CancellationError() }
        guard let balance, !offline, !blocksPurchase(pack.id), deliveries.isEmpty, !awaitingApproval(for: pack) else {
            throw ServiceError("Check your balance and earlier purchases before buying this pack.")
        }
        return Quote(owner: owner, product: product, storefrontID: store.id, balance: balance, sandbox: sandbox)
    }

    enum Outcome { case credited, cancelled, pending }

    func buy(_ quote: Quote, currentScene: () -> UIWindowScene?) async throws -> Outcome {
        let owner = quote.owner
        let product = quote.product
        guard !busy, owner == cloud.user, !Task.isCancelled else { throw CancellationError() }
        busy = true
        defer { busy = false }
        await reconcile(owner)
        guard owner == cloud.user, !Task.isCancelled else { throw CancellationError() }
        try await cloud.checkCoinService()
        guard await Storefront.current?.id == quote.storefrontID else { throw Self.storeChanged }
        guard owner == cloud.user, !Task.isCancelled, let scene = currentScene(),
              scene.activationState == .foregroundActive else { throw CancellationError() }
        guard !blocksPurchase(product.id), deliveries.isEmpty else { throw Self.awaitingCredit }
        guard !offline, balance == quote.balance, sandbox == quote.sandbox else {
            throw ServiceError("Review your latest balance before choosing a pack again. No payment was started.")
        }
        guard AppStore.canMakePayments else { throw ServiceError("In-app purchases are disabled.") }
        guard journal.approvals.insert(product.id).inserted else { throw Self.awaitingCredit }
        guard persistJournal() else {
            journal.approvals.remove(product.id)
            throw ServiceError("Couldn’t save the purchase request. No payment was started.")
        }
        let outcome: Product.PurchaseResult
        do { outcome = try await product.purchase(confirmIn: scene, options: [.appAccountToken(owner)]) }
        catch StoreKitError.userCancelled { outcome = .userCancelled }
        catch Product.PurchaseError.purchaseNotAllowed {
            try clearRequest(product.id, owner: owner)
            throw ServiceError("Apple hasn’t allowed purchases on this account.")
        }
        catch Product.PurchaseError.productUnavailable {
            try clearRequest(product.id, owner: owner)
            throw ServiceError("This pack isn’t available in the App Store right now.")
        }
        catch {
            if cloud.user == owner { cloud.report("store"); notify() }
            throw Self.awaitingCredit
        }
        guard cloud.user == owner else { throw CancellationError() }
        switch outcome {
        case .userCancelled:
            try clearRequest(product.id, owner: owner)
            return .cancelled
        case .pending:
            notify()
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

    private static let storeChanged = ServiceError("Your App Store region changed. Select the pack again to check the price. No payment was started.")
    private static let awaitingCredit = ServiceError("Your purchase is awaiting verification. Keep this account and use Check purchases. Please don’t buy again.")

    private func deliver(_ signed: VerificationResult<StoreKit.Transaction>) async throws {
        guard case .verified(let tx) = signed, let owner = cloud.user, tx.appAccountToken == owner,
              tx.appBundleID == Bundle.main.bundleIdentifier, tx.productType == .consumable,
              tx.purchasedQuantity == 1, tx.environment == .production || tx.environment == .sandbox,
              CoinPack.all.contains(where: { $0.id == tx.productID }) else {
            throw Self.awaitingCredit
        }
        if journalUnavailable { openJournal() }
        guard !journalUnavailable, journalOwner == owner else { throw Self.awaitingCredit }
        if tx.revocationDate == nil || journal.pending.contains(String(tx.id) + ":unverified") {
            journal.approvals.remove(tx.productID)
        }
        let key = String(tx.id) + (tx.revocationDate == nil ? ":sale" : ":refund")
        if let inFlight = deliveries[key] {
            do { return try await inFlight.value }
            catch { throw Self.awaitingCredit }
        }
        journal.record(key: key, product: tx.productID, proof: signed.jwsRepresentation)
        guard persistJournal() else {
            notify()
            throw Self.awaitingCredit
        }
        let delivery = Task<Void, Error> {
            guard owner == cloud.user else { throw CancellationError() }
            let receipt = try await cloud.redeem(signed.jwsRepresentation)
            guard owner == receipt.owner, owner == cloud.user,
                  ["recorded", "duplicate", "refunded"].contains(receipt.result) else { throw Self.awaitingCredit }
            if tx.revocationDate == nil, receipt.result != "refunded" {
                sandbox = tx.environment == .sandbox
            }
            try apply(receipt)
            let previous = journal
            journal.complete(key)
            guard persistJournal() else { journal = previous; throw Self.awaitingCredit }
            await tx.finish()
            if receipt.result == "refunded" { throw ServiceError("This purchase was refunded by Apple. No coins were added.") }
        }
        deliveries[key] = delivery
        defer { deliveries[key] = nil; notify() }
        do { try await delivery.value }
        catch {
            if cloud.user == owner { cloud.report("store") }
            if !journal.pending.contains(key), let reason = error as? ServiceError { throw reason }
            throw Self.awaitingCredit
        }
    }

    func sendGift(_ item: WalkGift, visit: WalkVisit, key: UUID, quoted: Int, test: Bool) async throws -> WalkAudience {
        guard item.price > 0, visit.owner == cloud.user, !settling, !offline, test == sandbox, balance == quoted else {
            throw ServiceError("Please check your balance and try again.")
        }
        busy = true
        defer { busy = false; notify() }
        let result: WalkAudience = try await visit.update("send", [
            "id": key.uuidString, "kind": "gift", "body": item.rawValue,
            "cost": String(item.price), "sandbox": String(test), "quoted": String(quoted)
        ])
        guard let snapshot = result.wallet else { throw ServiceError("Check your coin history before sending again.") }
        try apply(snapshot)
        return result
    }

    func spend(_ edition: ColorEdition, on card: UUID, owner: UUID, quotedBalance: Int) async throws -> String {
        guard !settling, owner == cloud.user else { throw ServiceError("Wait for your coin request to finish.") }
        guard !offline, balance == quotedBalance else {
            throw ServiceError("Your balance changed. Review the latest amount before unlocking.")
        }
        busy = true
        defer { busy = false }
        let snapshot = try await cloud.coins("spend", [
            "code": edition.rawValue, "card": card.uuidString, "cost": edition.cost,
            "sandbox": sandbox, "quoted": quotedBalance
        ])
        try apply(snapshot)
        return snapshot.result
    }
}
