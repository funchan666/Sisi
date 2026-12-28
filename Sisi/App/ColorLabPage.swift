import UIKit

final class ColorLabPage: WalkPage {
    override var stock: UIColor { .albumPaper }
    private let card: UUID
    private let wallet = CityWallet.shared
    private let actions = Print.column([], gap: 14)
    private var walk: Walk? { book.walks.first { $0.id == card && $0.complete } }

    init(_ card: UUID) {
        self.card = card
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        header("Color lab")
        body.addArrangedSubview(openWalletButton())
        body.addArrangedSubview(actions)
        body.addArrangedSubview(Print.text("Each edition unlocks once for this card. Keep the original card in My book to reopen it. Your photos and sampled colors stay private.", size: 15))
        NotificationCenter.default.addObserver(self, selector: #selector(render), name: CityWallet.changed, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }

    @objc private func render() {
        actions.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let walk else {
            actions.addArrangedSubview(Print.text("Finish this card in My book to use Color lab."))
            return
        }
        actions.addArrangedSubview(strip(walk.finds.map(\.shade)))
        for edition in ColorEdition.allCases {
            let unlocked = wallet.owns(edition, on: card)
            let price: String
            if unlocked { price = "Open again · Free" }
            else if wallet.balance == nil { price = wallet.offline ? "Check connection" : "Checking access…" }
            else { price = "\(edition.cost) coins" }
            let content = Print.column([
                Print.display(edition.name, size: 23, color: .ink),
                Print.text(edition.note, size: 16, color: .ink),
                Print.text(price, size: 17, weight: .heavy, color: .indigoPrint)
            ], gap: 7)
            let line = Print.sideBySide(content, art: edition == .neon ? "InstantPrint" : "FieldMap", width: 86)
            let face = Print.inset([line], on: edition == .neon ? .petal : .pool, pad: 16)
            actions.addArrangedSubview(PrintAction(face, label: edition.name, detail: edition.note + " " + price) {
                [weak self] in self?.select(edition)
            })
        }
    }

    private func select(_ edition: ColorEdition) {
        guard let owner = cloud.user, let walk else { return }
        if wallet.owns(edition, on: card) {
            push(EditionPage(walk, edition))
            return
        }
        performWork("Checking balance…") { [weak self] in
            guard let self else { return }
            await self.wallet.refresh()
            guard self.cloud.user == owner, self.navigationController?.topViewController === self else { return }
            if self.wallet.owns(edition, on: self.card) {
                self.push(EditionPage(walk, edition))
                return
            }
            guard let balance = self.wallet.balance, !self.wallet.offline else {
                throw ServiceError("Couldn’t check your balance. Reconnect before unlocking this edition.")
            }
            guard balance >= edition.cost else { self.topUp(for: edition); return }
            let sandbox = self.wallet.sandbox
            self.notice("Unlock \(edition.name)?",
                        "Spend \(edition.cost) coins on this card. You’ll have \((balance - edition.cost).formatted()) left. Opening it again is free.",
                        confirm: "Spend \(edition.cost) coins") { [weak self] in
                self?.unlock(edition, owner: owner, quotedBalance: balance, sandbox: sandbox)
            }
        }
    }

    private func unlock(_ edition: ColorEdition, owner: UUID, quotedBalance: Int, sandbox: Bool) {
        guard let walk, navigationController?.topViewController === self else { return }
        performWork("Unlocking edition…") { [weak self] in
            guard let self, self.cloud.user == owner else { return }
            await self.wallet.refresh()
            guard self.cloud.user == owner, self.navigationController?.topViewController === self,
                  self.navigationController?.transitionCoordinator == nil else { return }
            if self.wallet.owns(edition, on: self.card) {
                self.push(EditionPage(walk, edition, receipt: "Already unlocked · No charge"))
                return
            }
            if let current = self.wallet.balance, !self.wallet.offline, current < edition.cost {
                self.topUp(for: edition)
                return
            }
            guard self.wallet.sandbox == sandbox, self.wallet.balance == quotedBalance,
                  !self.wallet.offline, !self.wallet.settling else {
                throw ServiceError("Check your current balance and confirm the unlock again. No coins were spent.")
            }
            let result: String
            do {
                result = try await self.wallet.spend(edition, on: self.card, owner: owner, quotedBalance: quotedBalance)
            } catch {
                await self.wallet.refresh()
                if self.cloud.user == owner && self.wallet.owns(edition, on: self.card) {
                    self.push(EditionPage(walk, edition, receipt: "Unlocked · Balance updated"))
                    return
                }
                throw ServiceError("Couldn’t confirm the unlock. Reopen this card to check. You won’t be charged twice for the same edition.")
            }
            guard owner == self.cloud.user else { return }
            if result == "short" { self.topUp(for: edition); return }
            if result == "changed" {
                throw ServiceError("Your balance changed. No coins were spent. Review the new balance and try again.")
            }
            guard self.wallet.owns(edition, on: self.card) else { throw ServiceError("Reopen this card to check your unlock.") }
            if result == "spent" { self.successFeedback() }
            let note = result == "spent" ? "\(edition.cost) coins spent" : "Already unlocked · No charge"
            let balance = self.wallet.balance?.formatted() ?? "—"
            self.push(EditionPage(walk, edition, receipt: "\(note) · \(balance) left"))
        }
    }

    private func topUp(for edition: ColorEdition) {
        let shop = CoinPage()
        shop.requestedEdition = edition
        push(shop)
    }
}

private final class EditionPage: WalkPage {
    override var stock: UIColor { edition == .neon ? .rosePaper : .mintPaper }
    private let walk: Walk
    private let edition: ColorEdition
    private var receipt: String?

    init(_ walk: Walk, _ edition: ColorEdition, receipt: String? = nil) {
        self.walk = walk
        self.edition = edition
        self.receipt = receipt
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        clear()
        header(edition.name)
        if let receipt {
            let status = Print.inset([Print.text(receipt, size: 16, weight: .bold, color: .ink)], on: .lemonade)
            status.layer.cornerRadius = 13
            body.addArrangedSubview(status)
            self.receipt = nil
        }
        switch edition {
        case .neon: neon()
        case .trail: trail()
        }
    }

    private func tint(_ find: Find, turns: CGFloat, saturation: CGFloat, light: CGFloat) -> Shade {
        var hue: CGFloat = 0
        var chroma: CGFloat = 0
        var brightness: CGFloat = 0
        find.shade.color.getHue(&hue, saturation: &chroma, brightness: &brightness, alpha: nil)
        if chroma < 0.05 { hue = brightness * 0.7 }
        let color = UIColor(hue: (hue + turns).truncatingRemainder(dividingBy: 1),
                            saturation: saturation, brightness: light, alpha: 1)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: nil)
        let channels = [red, green, blue].map { Int(($0 * 255).rounded()) }
        return Shade(rgb: channels[0] << 16 | channels[1] << 8 | channels[2])
    }

    private func neon() {
        let shades: [Shade] = walk.finds.enumerated().flatMap { index, find -> [Shade] in
            let arc = CGFloat(index) * 0.09
            return [tint(find, turns: arc, saturation: 0.99 - arc, light: 1),
                    tint(find, turns: arc + 0.5, saturation: 0.62 + arc, light: 1)]
        }
        body.addArrangedSubview(Print.panorama("RainStreet"))
        let display = Print.inset([
            Print.text("FROM THE STREET", size: 13, weight: .bold, color: .pool, mono: true),
            strip(walk.finds.map(\.shade)),
            Print.text("AFTER DARK", size: 13, weight: .bold, color: .petal, mono: true),
            strip(shades)
        ], on: .indigoPrint, gap: 10)
        display.layer.cornerRadius = 14
        body.addArrangedSubview(display)
        body.addArrangedSubview(Print.button("Save to Palette studio", orange: true) { [weak self] in
            guard let self else { return }
            do {
                try self.book.updateLog { log in
                    guard !log.palettes.contains(where: { $0.shades == shades }) else { return }
                    let name = "Neon · " + self.walk.quest.name
                    log.palettes.insert(InkSet(id: UUID(), title: name, shades: shades), at: 0)
                }
                self.notice("Palette saved", "Open Palette studio to name it or copy all six colors.")
            } catch { self.notice("Couldn’t save", error.localizedDescription) }
        })
        body.addArrangedSubview(Print.control("Copy six colors") { [weak self] in
            let text = shades.map(\.hex).joined(separator: "  ")
            UIPasteboard.general.string = text
            self?.notice("Palette copied", text)
        })
        body.addArrangedSubview(Print.display("Hunt a shade", size: 23))
        for i in stride(from: 0, to: shades.count, by: 2) {
            body.addArrangedSubview(adaptive([huntButton(shades[i]), huntButton(shades[i + 1])]))
        }
    }

    private func trail() {
        let clues = [
            ("Market stalls", "Look for painted signs, fruit crates and striped awnings."),
            ("Side streets", "Try a shutter, a tile and the frame of a parked bicycle."),
            ("Last light", "Find the glow in a window, a puddle and a shop sign.")
        ]
        body.addArrangedSubview(Print.panorama("MarketLane"))
        let stops = Print.column([], gap: 12)
        var done = 0
        for (index, find) in walk.finds.enumerated() {
            let shade = tint(find, turns: CGFloat(index + 1) * 0.25,
                             saturation: 0.54 + 0.09 * CGFloat(index), light: 0.89)
            let matches = book.walks.filter { $0.isFree && $0.quest.target == shade }
            let finished = matches.first(where: { $0.complete })
            let count = finished?.finds.count ?? matches.first?.finds.count ?? 0
            if finished != nil { done += 1 }
            let (title, clue) = clues[index]
            let verb = finished != nil ? "View card" : count > 0 ? "Continue" : "Start"
            let info = "\(verb) · \(count)/3 photos"
            let caption = Print.inset([
                Print.text("\(index + 1)   \(title)", size: 21, weight: .heavy, color: .ink),
                Print.text(clue, size: 16, color: .ink),
                Print.text(info, size: 16, weight: .bold, color: .indigoPrint)
            ], on: .paper, gap: 7)
            let face = Print.column([Print.swatch(shade), caption], gap: 0)
            stops.addArrangedSubview(PrintAction(face, label: title, detail: "\(shade.hex). \(clue) \(info)") {
                [weak self] in
                if let finished { self?.push(CardPage(finished)) } else { self?.hunt(shade) }
            })
        }
        body.addArrangedSubview(Print.display(done == 3 ? "Trail complete" : "\(done) of 3 stops", size: 28))
        body.addArrangedSubview(Print.text("Each stop uses a free walk in the target color. Matching cards in your book count too.", size: 15))
        body.addArrangedSubview(stops)
    }
}
