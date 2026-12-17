import UIKit
import StoreKit

/// A balance label only subscribes while visible. The same account can have
/// a meter in Me, a card and the coin shop without opening multiple sockets.
final class CoinMeter: UIView {
    private let number: UILabel
    private let caption: UILabel
    private let wallet = CityWallet.shared
    private let compact: Bool

    init(compact: Bool = false) {
        self.compact = compact
        number = Print.display("…", size: compact ? 24 : 42, color: .lemonade)
        caption = Print.text("Checking balance…", size: 14, weight: .semibold, color: .paper)
        super.init(frame: .zero)
        number.numberOfLines = 1
        number.adjustsFontSizeToFitWidth = true
        number.minimumScaleFactor = 0.48
        let label = Print.text(compact ? "City Coins" : "AVAILABLE COINS", size: 14, weight: .bold,
                               color: .paper, mono: !compact)
        let copy = Print.column([label, number, caption], gap: 3)
        let panel = Print.sideBySide(copy, art: "CityCoin", width: compact ? 66 : 96, leading: compact)
        let face = Print.inset([panel], on: .indigoPrint, pad: compact ? 14 : 19)
        face.layer.cornerCurve = .continuous
        face.layer.cornerRadius = 21
        face.translatesAutoresizingMaskIntoConstraints = false
        addSubview(face)
        NSLayoutConstraint.activate([
            face.leadingAnchor.constraint(equalTo: leadingAnchor), face.topAnchor.constraint(equalTo: topAnchor),
            face.trailingAnchor.constraint(equalTo: trailingAnchor), face.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        isAccessibilityElement = true
        accessibilityLabel = "City Coins"
        NotificationCenter.default.addObserver(self, selector: #selector(update), name: CityWallet.changed, object: nil)
        update()
    }

    required init?(coder: NSCoder) { return nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        wallet.track(self)
        update()
    }

    @objc private func update() {
        let value = wallet.balance?.formatted() ?? "—"
        if number.text != value, window != nil, !UIAccessibility.isReduceMotionEnabled {
            UIView.transition(with: number, duration: 0.22, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                self.number.text = value
            }
        } else { number.text = value }
        if wallet.offline {
            caption.text = wallet.balance == nil ? "Offline · Balance unavailable" : "Last known balance · offline"
        } else if wallet.needsDelivery {
            caption.text = "Purchase awaiting verification"
        } else if wallet.hasApprovalRequest {
            caption.text = "Approval requested · Check purchases"
        } else if wallet.balance == nil {
            caption.text = "Checking balance…"
        } else {
            caption.text = compact ? "Top up & see costs" : "Coins never expire"
        }
        accessibilityValue = value + " coins. " + (caption.text ?? "")
        (superview as? PrintAction)?.accessibilityValue = accessibilityValue
    }
}

extension WalkPage {
    func openWalletButton() -> UIView {
        let meter = CoinMeter(compact: true)
        return PrintAction(meter, label: "City Coins, top up & see costs", detail: meter.accessibilityValue) {
            [weak self] in self?.push(CoinPage())
        }
    }
}

final class CoinPage: WalkPage {
    var requestedEdition: ColorEdition?
    private let shortfall = Print.column([], gap: 8)
    override var stock: UIColor { .lemonPaper }
    private let wallet = CityWallet.shared

    override func viewDidLoad() {
        super.viewDidLoad()
        header("City Coins")
        if requestedEdition != nil {
            body.addArrangedSubview(shortfall)
            NotificationCenter.default.addObserver(self, selector: #selector(updateShortfall),
                                                   name: CityWallet.changed, object: nil)
            updateShortfall()
        }
        body.addArrangedSubview(CoinMeter())
        let check = Print.link("Check purchases") { [weak self] in self?.checkPurchases() }
        check.accessibilityHint = "Refresh your balance and check unfinished purchases with Apple"
        check.contentHorizontalAlignment = .trailing
        check.titleLabel?.font = UIFontMetrics.default.scaledFont(for: .systemFont(ofSize: 15, weight: .bold))
        let heading = adaptive([Print.display("Top up", size: 27), check], minimum: 136)
        let pricing = Print.text("One-time packs in US dollars. Tap a pack to see your App Store price before you pay.", size: 15)
        let summary = ColorEdition.allCases.map { "\($0.name) · \($0.cost) coins" }.joined(separator: "\n")
        let costs = Print.text(summary, size: 15, weight: .semibold)
        let free = Print.text("Chat, calls, invitations and rooms are free.", size: 15)
        body.addArrangedSubview(Print.column([costs, free], gap: 5))
        body.addArrangedSubview(Print.column([heading, pricing], gap: 3))
        let packs = CoinPack.all
        let grid = Print.column([], gap: 10)
        for offset in stride(from: 0, to: packs.count, by: 3) {
            let row = packs.dropFirst(offset).prefix(3).map { pack in packButton(pack) }
            grid.addArrangedSubview(adaptive(row, minimum: 90))
        }
        body.addArrangedSubview(grid)
        let safety = Print.inset([
            Print.text("Keep your balance", size: 17, weight: .bold, color: .ink),
            Print.text("Signing out, switching phones or deleting the app can permanently end access to these coins. Delivered packs can’t move to another account.", size: 15, color: .ink),
            Print.text("Missing coins? Tap Check purchases before buying again.", size: 15, weight: .semibold, color: .ink)
        ], on: .paper, gap: 7)
        safety.layer.cornerCurve = .continuous
        safety.layer.cornerRadius = 16
        body.addArrangedSubview(safety)
        body.addArrangedSubview(Print.column([
            Print.display("Color lab costs", size: 24),
            Print.text("Pay once per edition on a finished card. Reopen it free in My book.", size: 16)
        ], gap: 5))
        for edition in ColorEdition.allCases {
            let detail = Print.column([
                Print.text(edition.name, size: 18, weight: .heavy),
                Print.text("\(edition.cost) coins", size: 15, weight: .bold, mono: true),
                Print.text(edition.note, size: 15)
            ], gap: 4)
            body.addArrangedSubview(Print.sideBySide(detail, art: edition == .neon ? "InstantPrint" : "FieldMap",
                                                   width: 64, leading: true))
        }
        body.addArrangedSubview(Print.link("Open My book") { [weak self] in
            guard let self else { return }
            if let book = self.navigationController?.viewControllers.last(where: { $0 is BookPage }) {
                self.navigationController?.popToViewController(book, animated: true)
            } else { self.push(BookPage()) }
        })
        if let base = SitePage.base {
            body.addArrangedSubview(adaptive([
                Print.link("Terms") { [weak self] in self?.push(SitePage("Terms", base.appending(path: "terms/"))) },
                Print.link("Privacy Policy") { [weak self] in self?.push(SitePage("Privacy Policy", base.appending(path: "privacy/"))) }
            ]))
        }
    }

    @objc private func updateShortfall() {
        shortfall.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let edition = requestedEdition, !wallet.offline, let balance = wallet.balance else { return }
        if balance >= edition.cost {
            shortfall.addArrangedSubview(Print.text("You have enough for \(edition.name). Confirm in Color lab to unlock it.", size: 16, weight: .semibold))
            shortfall.addArrangedSubview(Print.button("Back to Color lab", orange: true) { [weak self] in self?.pop() })
        } else {
            let text = "\(edition.name) costs \(edition.cost) coins. You need \((edition.cost - balance).formatted()) more. No coins were spent."
            let message = Print.inset([Print.text("Not enough coins", size: 19, weight: .heavy, color: .ink),
                                       Print.text(text, size: 16, color: .ink)], on: .petal)
            message.layer.cornerRadius = 15
            shortfall.addArrangedSubview(message)
        }
    }

    private func packButton(_ pack: CoinPack) -> UIView {
        let amount = Print.text(pack.coins.formatted(), size: 21, weight: .black, color: .ink)
        let unit = Print.text("coins", size: 13, weight: .medium, color: .ink)
        let price = Print.text(pack.basePrice, size: 15, weight: .bold, color: .paper)
        [amount, unit, price].forEach {
            $0.textAlignment = .center
            $0.numberOfLines = 1
            $0.adjustsFontSizeToFitWidth = true
            $0.minimumScaleFactor = 0.65
        }
        let quantity = Print.inset([amount, unit], on: .paper, pad: 7, gap: 1)
        let band = Print.inset([price], on: .indigoPrint, pad: 7)
        let face = Print.column([quantity, band], gap: 0)
        face.layer.borderWidth = 1
        face.layer.borderColor = UIColor.indigoPrint.withAlphaComponent(0.13).cgColor
        let action = PrintAction(face, label: "\(pack.coins) coins", detail: "US price \(pack.basePrice)") {
            [weak self] in self?.choose(pack)
        }
        action.accessibilityHint = "Check the local App Store price"
        return action
    }

    private func choose(_ pack: CoinPack) {
        guard let owner = cloud.user else { return }
        if wallet.needsDelivery {
            notice("Check your last purchase", "An earlier payment still needs verification. Check for your coins before buying again.",
                   confirm: "Check purchases") { [weak self] in self?.checkPurchases() }
            return
        }
        if wallet.awaitingApproval(for: pack) {
            notice("Approval requested", "If Apple is still reviewing this pack, wait for the result. A new purchase is a separate charge. Continue only if the earlier request was declined or cancelled.",
                   confirm: "Review a new purchase") { [weak self] in self?.review(pack, owner: owner) }
            return
        }
        review(pack, owner: owner)
    }

    // A pending transaction can arrive during either the lookup or the confirmation.
    private func offerReturnIfFunded(previous: Int?) -> Bool {
        guard let edition = requestedEdition, let balance = wallet.balance, !wallet.offline,
              balance >= edition.cost, (previous ?? 0) < edition.cost else { return false }
        notice("Balance updated", "You already have enough for \(edition.name). No new payment was started.",
               confirm: "Back to Color lab") { [weak self] in self?.pop() }
        return true
    }

    private func review(_ pack: CoinPack, owner: UUID) {
        performWork("Checking App Store price…") { [weak self] in
            guard let self else { return }
            let previous = self.wallet.balance
            let product = try await self.wallet.load(pack, for: owner)
            guard self.cloud.user == owner, self.navigationController?.topViewController === self else { return }
            guard !self.offerReturnIfFunded(previous: previous) else { return }
            self.notice("\(pack.coins.formatted()) City Coins",
                        "One-time purchase for \(product.displayPrice). Coins stay with this account. You can lose access if you sign out or switch phones.",
                        confirm: "Buy for \(product.displayPrice)") { [weak self] in
                guard let self, self.cloud.user == owner, !self.offerReturnIfFunded(previous: previous) else { return }
                self.purchase(product, owner: owner, pack: pack)
            }
        }
    }

    private func purchase(_ product: Product, owner: UUID, pack: CoinPack) {
        guard let scene = view.window?.windowScene, navigationController?.topViewController === self else { return }
        performWork("Confirming purchase…") { [weak self] in
            guard let self else { return }
            let outcome = try await self.wallet.buy(product, for: owner, in: scene)
            guard self.cloud.user == owner else { return }
            switch outcome {
            case .credited:
                let balance = self.wallet.balance
                let message = "\(pack.coins.formatted()) coins arrived. Your balance is \(balance?.formatted() ?? "—")."
                if let edition = self.requestedEdition, let balance, balance >= edition.cost {
                    self.notice("Coins added", message + " Confirm \(edition.name) in Color lab when you’re ready.",
                                confirm: "Back to Color lab") { [weak self] in self?.pop() }
                } else {
                    self.notice("Coins added", message)
                }
            case .pending:
                self.notice("Waiting for Apple", "Your coins will appear after approval and verification. Please don’t buy this pack again while you wait.")
            case .cancelled: break
            }
        }
    }

    private func checkPurchases() {
        guard let owner = cloud.user else { return }
        performWork("Checking purchases…") { [weak self] in
            guard let self else { return }
            await self.wallet.reconcile(owner)
            guard self.cloud.user == owner else { return }
            if self.wallet.offline || self.wallet.needsDelivery {
                self.notice("Still checking", "Keep this account. Try again when connected or contact Sisi support before buying again.", confirm: "Copy support email") {
                    UIPasteboard.general.string = SitePage.support
                }
            } else if self.wallet.hasApprovalRequest {
                self.notice("Approval requested", "No new payment was confirmed. Check the request with Apple before buying this pack again.")
            } else {
                self.notice("Balance checked", "You have \(self.wallet.balance?.formatted() ?? "—") coins. Purchases awaiting Apple’s approval will appear after verification.")
            }
        }
    }
}

final class WelcomeCoinsPage: WalkPage {
    var onWalk: (() -> Void)?
    override var stock: UIColor { .indigoPrint }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    private let coin = Print.art(UIImage(named: "CityCoin"), ratio: 0.46, fit: true)
    private var appeared = false

    override func viewDidLoad() {
        super.viewDidLoad()
        body.spacing = 11
        let city = Print.panorama("SunsetSteps")
        city.layer.cornerRadius = 18
        let cover = UIView()
        cover.addSubview(city)
        cover.addSubview(coin)
        city.translatesAutoresizingMaskIntoConstraints = false
        coin.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            city.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            city.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            city.topAnchor.constraint(equalTo: cover.topAnchor),
            coin.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            coin.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            coin.centerYAnchor.constraint(equalTo: city.bottomAnchor),
            coin.bottomAnchor.constraint(equalTo: cover.bottomAnchor)
        ])
        let title = Print.text("WELCOME TO SISI", size: 14, weight: .bold, color: .pool, mono: true)
        let amount = Print.display("+360 City Coins", size: 37, color: .lemonade)
        let detail = Print.text("Find today’s color in three photos. Make a card and share it with the city when you’re ready.", size: 18, weight: .medium, color: .paper)
        let guide = Print.text("Your coins are in Me. Try both Color lab editions on one finished card. Walks and chats are free.", size: 15, color: .paper)
        body.addArrangedSubview(cover)
        for label in [title, amount, detail, guide] {
            label.textAlignment = .center
            body.addArrangedSubview(label)
        }
        body.addArrangedSubview(Print.button("Open today’s walk", orange: true) { [weak self] in
            guard let self else { return }
            self.dismiss(animated: true, completion: self.onWalk)
        })
        body.addArrangedSubview(Print.link("Browse City wall", ink: .paper) { [weak self] in
            self?.dismiss(animated: true)
        })
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !appeared else { return }
        appeared = true
        CityWallet.shared.sawWelcome()
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        coin.transform = CGAffineTransform(translationX: 0, y: -42).rotated(by: -0.54).scaledBy(x: 0.34, y: 0.34)
        UIView.animate(withDuration: 0.78, delay: 0, usingSpringWithDamping: 0.61, initialSpringVelocity: 0.8,
                       options: [.allowUserInteraction, .curveEaseOut]) {
            self.coin.transform = .identity
        }
    }
}
