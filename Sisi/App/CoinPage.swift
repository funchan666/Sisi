import UIKit
import StoreKit

final class CoinMeter: UIView {
    private let number: UILabel
    private let caption: UILabel
    private let wallet = CityWallet.shared
    private let compact: Bool

    init(compact: Bool = false) {
        self.compact = compact
        number = Print.display("…", size: compact ? 24 : 36, color: .lemonade)
        caption = Print.text("Checking balance…", size: 14, weight: .semibold, color: .paper)
        super.init(frame: .zero)
        number.numberOfLines = 1
        number.adjustsFontSizeToFitWidth = true
        number.minimumScaleFactor = 0.48
        let label = Print.text(compact ? "City Coins" : "AVAILABLE COINS", size: 14, weight: .bold,
                               color: .paper, mono: !compact)
        let copy = Print.column([label, number, caption], gap: 3)
        let panel = Print.sideBySide(copy, art: "CityCoin", width: compact ? 66 : 80, leading: compact)
        let face = Print.inset([panel], on: .indigoPrint, pad: compact ? 14 : 15)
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
        let value = wallet.offline ? "—" : (wallet.balance?.formatted() ?? "—")
        if number.text != value, window != nil, !UIAccessibility.isReduceMotionEnabled {
            UIView.transition(with: number, duration: 0.22, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                self.number.text = value
            }
        } else { number.text = value }
        if wallet.offline {
            caption.text = "Connect to see your balance"
        } else if wallet.needsDelivery || wallet.needsVerification {
            caption.text = "Purchase awaiting verification"
        } else if wallet.hasApprovalRequest {
            caption.text = "Unconfirmed purchase · Check purchases"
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
    private weak var linkEmailControl: UIButton?
    private let accountHint = Print.text("", size: 15, color: .ink)

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        linkEmailControl?.isHidden = !cloud.isDeviceAccount
        accountHint.text = accountNotice + " Coins can’t be transferred."
    }

    var requestedEdition: ColorEdition?
    private let shortfall = Print.column([], gap: 8)
    override var stock: UIColor { .lemonPaper }
    private let wallet = CityWallet.shared
    private var accountNotice: String {
        cloud.isDeviceAccount
            ? "Link an email in Me before signing out or switching phones. Otherwise you can lose access to your coins."
            : "Sign in with the same email to use your coins on another phone."
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        body.spacing = 12
        header("City Coins")
        if requestedEdition != nil {
            body.addArrangedSubview(shortfall)
            NotificationCenter.default.addObserver(self, selector: #selector(updateShortfall),
                                                   name: CityWallet.changed, object: nil)
            updateShortfall()
        }
        body.addArrangedSubview(CoinMeter())
        if cloud.isDeviceAccount, let owner = cloud.user {
            let link = Print.control("Protect your coins · Link email", ink: .ink, fill: .spearmint) { [weak self] in
                guard let self, self.cloud.user == owner, self.cloud.isDeviceAccount else { return }
                let page = AccountAccessPage()
                page.purpose = .link(owner)
                page.initialAddress = self.cloud.linkingEmail ?? ""
                self.push(page)
            }
            linkEmailControl = link
            body.addArrangedSubview(link)
        }
        let check = Print.control("Check purchases") { [weak self] in self?.checkPurchases() }
        check.accessibilityHint = "Refresh your balance and check unfinished purchases with Apple"
        let heading = adaptive([Print.display("Top up", size: 24), Print.trailing(check)], minimum: 132, equal: false)
        let pricing = Print.text("One-time purchases. Tap a pack to check your App Store price before you pay.", size: 15)
        let summary = ColorEdition.allCases.map { "\($0.name) · \($0.cost) coins" }.joined(separator: "\n")
        let costs = Print.text(summary, size: 15, weight: .semibold)
        let roomCosts = WalkGift.allCases.map { item in
            let name = Print.text(item.name, size: 15, weight: .bold, color: .ink)
            let cost = Print.text(item.priceLabel, size: 14, weight: .medium, color: .ink)
            name.textAlignment = .center
            cost.textAlignment = .center
            let copy = Print.column([name, cost], gap: 2)
            let art = Print.art(UIImage(named: item.art), ratio: 1, fit: true, aspectPriority: .defaultLow)
            art.heightAnchor.constraint(equalToConstant: 40).isActive = true
            return Print.column([art, copy], gap: 3)
        }
        let gifts = Print.inset([Print.text("Room gifts · Per send", size: 16, weight: .bold, color: .ink),
                                 adaptive(roomCosts, minimum: 80)], on: .petal, pad: 12)
        gifts.layer.cornerRadius = 16
        let free = Print.text("Watching, voting, chat, invitations and color picks are free. Gifts are room effects, with no cash value or payout.", size: 15)
        body.addArrangedSubview(Print.column([heading, pricing], gap: 8))
        let packs = CoinPack.all
        let grid = Print.column([], gap: 8)
        for offset in stride(from: 0, to: packs.count, by: 3) {
            let row = packs.dropFirst(offset).prefix(3).map { pack in packButton(pack) }
            grid.addArrangedSubview(adaptive(row, minimum: 84))
        }
        body.addArrangedSubview(grid)
        body.addArrangedSubview(Print.display("Ways to use coins", size: 23))
        body.addArrangedSubview(gifts)
        body.addArrangedSubview(Print.column([costs, free], gap: 7))
        let safety = Print.inset([
            Print.text("Keep your balance", size: 17, weight: .bold, color: .ink),
            accountHint,
            Print.text("Missing coins? Tap Check purchases before buying again.", size: 15, weight: .semibold, color: .ink)
        ], on: .paper, gap: 7)
        safety.layer.cornerCurve = .continuous
        safety.layer.cornerRadius = 16
        body.addArrangedSubview(safety)
        body.addArrangedSubview(adaptive([
            Print.control("Coin activity") { [weak self] in self?.push(CoinHistoryPage()) },
            Print.control("Purchase help") { [weak self] in
                self?.notice("Missing coins?", "Check purchases first. If your balance still looks wrong, email " + SitePage.support + " with the transaction number and date. Never share payment details.",
                             confirm: "Copy support email") { UIPasteboard.general.string = SitePage.support }
            }
        ], minimum: 142))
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
        body.addArrangedSubview(Print.control("Open My book") { [weak self] in
            guard let self else { return }
            if let book = self.navigationController?.viewControllers.last(where: { $0 is BookPage }) {
                self.navigationController?.popToViewController(book, animated: true)
            } else { self.push(BookPage()) }
        })
        body.addArrangedSubview(adaptive([
            siteLink("Terms", .terms),
            siteLink("Privacy Policy", .privacy)
        ]))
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
        let quantity = Print.inset([amount, unit], on: .paper, pad: 6, gap: 1)
        let band = Print.inset([price], on: .indigoPrint, pad: 6)
        let face = Print.column([quantity, band], gap: 0)
        face.layer.borderWidth = 1
        face.layer.borderColor = UIColor.indigoPrint.withAlphaComponent(0.13).cgColor
        let action = PrintAction(face, label: "\(pack.coins) coins", detail: "US price \(pack.basePrice)") {
            [weak self] in self?.choose(pack)
        }
        action.accessibilityHint = "See your App Store price before paying"
        return action
    }

    private func choose(_ pack: CoinPack) {
        guard let owner = cloud.user else { return }
        if wallet.blocksPurchase(pack.id) {
            notice("Check your last purchase", "An earlier payment still needs verification. Check for your coins before buying again.",
                   confirm: "Check purchases") { [weak self] in self?.checkPurchases() }
            return
        }
        if wallet.awaitingApproval(for: pack) {
            notice("Check your earlier request", "Wait if Apple is still reviewing this pack. Clear the reminder only if Apple declined or cancelled the request. This won’t start a purchase.",
                   confirm: "Declined or cancelled") { [weak self] in
                self?.performWork("Checking purchases…") { [weak self] in
                    try await self?.wallet.clearDeclined(pack, owner: owner)
                }
            }
            return
        }
        if wallet.needsVerification || wallet.needsDelivery {
            notice("Check your purchase history", "Another payment needs verification. If you were charged, use Check purchases or contact support before buying again. Viewing this price won’t charge you.",
                   confirm: "Review this pack", dismissTitle: "Go back") { [weak self] in
                guard let self, self.cloud.user == owner else { return }
                self.review(pack, owner: owner)
            }
            return
        }
        review(pack, owner: owner)
    }

    private func offerReturnIfFunded() -> Bool {
        guard let edition = requestedEdition, let balance = wallet.balance, !wallet.offline,
              balance >= edition.cost else { return false }
        notice("You have enough coins", "You already have enough for \(edition.name). No new payment was started.",
               confirm: "Back to Color lab") { [weak self] in self?.pop() }
        return true
    }

    private func review(_ pack: CoinPack, owner: UUID) {
        guard !offerReturnIfFunded() else { return }
        performWork("Checking App Store price…") { [weak self] in
            guard let self else { return }
            let quote = try await self.wallet.load(pack, for: owner)
            guard self.cloud.user == owner, self.navigationController?.topViewController === self else { return }
            guard !self.offerReturnIfFunded() else { return }
            let price = quote.product.displayPrice
            self.notice("\(pack.coins.formatted()) City Coins",
                        "One-time purchase for \(price). Your current balance is \(quote.balance.formatted()) coins. \(self.accountNotice)",
                        confirm: "Buy for \(price)") { [weak self] in
                guard let self, self.cloud.user == owner, !self.offerReturnIfFunded() else { return }
                self.purchase(quote)
            }
        }
    }

    private func purchase(_ quote: CityWallet.Quote) {
        guard navigationController?.topViewController === self else { return }
        performWork("Confirming purchase…") { [weak self] in
            guard let self else { return }
            let outcome = try await self.wallet.buy(quote) {
                guard self.navigationController?.topViewController === self,
                      self.presentedViewController == nil else { return nil }
                return self.viewIfLoaded?.window?.windowScene
            }
            guard self.cloud.user == quote.owner else { return }
            switch outcome {
            case .credited:
                self.successFeedback()
                let balance = self.wallet.balance
                let message = "Your balance is \(balance?.formatted() ?? "—") coins."
                if let edition = self.requestedEdition, let balance, balance >= edition.cost {
                    self.notice("Purchase confirmed", message + " Confirm \(edition.name) in Color lab when you’re ready.",
                                confirm: "Back to Color lab") { [weak self] in self?.pop() }
                } else {
                    self.notice("Purchase confirmed", message)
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
            await self.wallet.checkHistory(owner)
            guard self.cloud.user == owner else { return }
            if self.wallet.offline || self.wallet.needsDelivery || self.wallet.needsVerification {
                self.notice("Still checking", "Keep this account. Try again when connected or contact Sisi support before buying again.", confirm: "Copy support email") {
                    UIPasteboard.general.string = SitePage.support
                }
            } else if self.wallet.hasApprovalRequest {
                let amounts = CoinPack.all.filter { self.wallet.awaitingApproval(for: $0) }
                    .map { $0.coins.formatted() + " coins" }.joined(separator: ", ")
                self.notice("Unconfirmed purchase", "\(amounts)\nCheck your Apple purchase history before buying again. If Apple declined or cancelled a request, tap that pack to clear its reminder.")
            } else {
                self.notice("Balance checked", "You have \(self.wallet.balance?.formatted() ?? "—") coins. Purchases awaiting Apple’s approval will appear after verification.")
            }
        }
    }
}

final class CoinHistoryPage: WalkPage {
    private let rows = Print.column([], gap: 10)
    private let actions = Print.column([], gap: 6)
    private var cursor: CoinEntry?
    private var request: Task<Void, Never>?
    private var environment: Bool?
    override var stock: UIColor { .lemonPaper }

    override func viewDidLoad() {
        super.viewDidLoad()
        header("Coin activity")
        body.addArrangedSubview(CoinMeter())
        body.addArrangedSubview(rows)
        body.addArrangedSubview(actions)
        NotificationCenter.default.addObserver(self, selector: #selector(reloadActivity),
                                               name:CityWallet.changed, object:nil)
        reloadActivity()
    }

    @objc private func reloadActivity() {
        request?.cancel()
        cursor = nil
        environment = CityWallet.shared.sandbox
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }
        fetch()
    }

    private func fetch() {
        guard let owner = cloud.user, let environment else { return }
        actions.arrangedSubviews.forEach { $0.removeFromSuperview() }
        actions.addArrangedSubview(Print.loading("Loading activity"))
        request = Task { [weak self] in
            guard let self else { return }
            do {
                let page = try await cloud.coinHistory(sandbox:environment, before:cursor)
                guard !Task.isCancelled, cloud.user == owner else { return }
                actions.arrangedSubviews.forEach { $0.removeFromSuperview() }
                for entry in page {
                    let value = (entry.delta > 0 ? "+" : "") + entry.delta.formatted()
                    let title = Print.text("\(entry.label)  \(value)", size:17, weight:.bold, color:.ink)
                    let date = Print.text(LetterTime.label(entry.created) ?? entry.created, size:14, color:.ink)
                    var items: [UIView] = [title, date]
                    if entry.ref.contains("apple:"), let number = entry.ref.split(separator:":").last {
                        items.append(Print.control("Copy transaction number") { [weak self] in
                            UIPasteboard.general.setItems([["public.utf8-plain-text": String(number)]],
                                options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
                            self?.notice("Number copied", "Paste it into your support email within five minutes.")
                        })
                    }
                    let card = Print.inset(items, on:entry.delta < 0 ? .petal : .paper, gap:6)
                    card.layer.cornerRadius = 14
                    rows.addArrangedSubview(card)
                }
                if page.isEmpty && cursor == nil {
                    actions.addArrangedSubview(emptyState("No activity yet",
                        "Welcome coins, room gifts, top-ups and Color lab unlocks will appear here.", art: "CityCoin"))
                }
                if let last = page.last { cursor = last }
                if page.count == 30 {
                    actions.addArrangedSubview(Print.control("Earlier activity") { [weak self] in self?.fetch() })
                }
            } catch {
                guard !Task.isCancelled, cloud.user == owner else { return }
                if !NetworkPolicy.transient(error) { rows.arrangedSubviews.forEach { $0.removeFromSuperview() }; cursor = nil }
                actions.arrangedSubviews.forEach { $0.removeFromSuperview() }
                if cursor == nil {
                    let retry = Print.control("Try again", ink: .ink, fill: .lemonade) { [weak self] in self?.fetch() }
                    actions.addArrangedSubview(emptyState("Activity unavailable",
                        "Check your connection and try loading your coin history again.", art: "CityCoin", action: retry))
                } else {
                    actions.addArrangedSubview(Print.control("Couldn’t load earlier activity · Retry") { [weak self] in self?.fetch() })
                }
            }
        }
    }
}

final class WelcomeCoinsPage: WalkPage {
    var onParty: (() -> Void)?
    override var stock: UIColor { .indigoPrint }
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    private let coin = Print.art(UIImage(named: "CityCoin"), ratio: 0.46, fit: true)
    private var appeared = false

    override func viewDidLoad() {
        super.viewDidLoad()
        body.spacing = 11
        let city = Print.panorama("SunsetSteps", fullWidth: true)
        let cover = UIView()
        cover.addSubview(city)
        cover.addSubview(coin)
        addCover(cover, showsBack: false, panorama: city)
        city.translatesAutoresizingMaskIntoConstraints = false
        coin.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            city.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            city.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            city.topAnchor.constraint(equalTo: cover.topAnchor),
            coin.centerXAnchor.constraint(equalTo: body.centerXAnchor),
            coin.widthAnchor.constraint(equalTo: body.widthAnchor),
            coin.centerYAnchor.constraint(equalTo: city.bottomAnchor),
            coin.bottomAnchor.constraint(equalTo: cover.bottomAnchor)
        ])
        let title = Print.text("WELCOME TO SISI", size: 14, weight: .bold, color: .pool, mono: true)
        let amount = Print.display("+360 City Coins", size: 37, color: .lemonade)
        let detail = Print.text("Join a party, meet new people and vote on how the story ends.", size: 18, weight: .medium, color: .paper)
        let guide = Print.text("Chat and voting are free. Keep your coins for optional room effects or Color lab. Find your balance in Me.", size: 15, color: .paper)
        for label in [title, amount, detail, guide] {
            label.textAlignment = .center
            body.addArrangedSubview(label)
        }
        body.addArrangedSubview(Print.button("Join Plot Party", orange: true) { [weak self] in
            guard let self else { return }
            self.dismiss(animated: true, completion: self.onParty)
        })
        body.addArrangedSubview(Print.control("Explore Sisi", ink: .paper) { [weak self] in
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
