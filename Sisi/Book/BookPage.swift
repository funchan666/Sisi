import UIKit

extension WalkPage {
    func triptych(_ walk: Walk, compact: Bool) -> UIStackView {
        var tiles: [UIView] = []
        for (i, find) in walk.finds.enumerated() {
            let print = book.preview(find, pixels: compact ? 360 : 1024)
            let tile = UIButton(type: .custom)
            tile.setImage(print, for: .normal)
            tile.accessibilityLabel = "Photo \(i+1), \(find.shade.hex)"
            tile.imageView?.contentMode = .scaleAspectFill
            tile.contentVerticalAlignment = .fill
            tile.contentHorizontalAlignment = .fill
            tile.clipsToBounds = true
            tile.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            tile.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
            let ratio: CGFloat = !compact && i == 2 ? 0.61 : 1
            tile.heightAnchor.constraint(equalTo: tile.widthAnchor, multiplier: ratio).isActive = true
            tile.backgroundColor = find.shade.color
            if self is SubmissionPage {
                tile.isEnabled = false
                tile.adjustsImageWhenDisabled = false
            } else {
                tile.addAction(UIAction { [weak self] _ in self?.openSample(walk, find: find) }, for: .touchUpInside)
            }
            tiles.append(tile)
        }
        if compact {
            for _ in tiles.count..<3 {
                let vacant = Print.art(UIImage(named: "Prints"), ratio: 1, fit: true)
                vacant.alpha = 0.24
                tiles.append(vacant)
            }
        }
        let col = Print.column([], gap: 5)
        if tiles.count == 3 && !compact { col.addArrangedSubview(tiles.removeLast()) }
        col.addArrangedSubview(Print.row(tiles, gap: 5))
        if !compact {
            let shades = walk.finds.map { Print.swatch($0.shade) }
            col.addArrangedSubview(adaptive(shades))
        }
        return col
    }

    private func openSample(_ walk: Walk, find: Find) {
        if self is CardPage {
            let detail = WalkPage()
            detail.loadViewIfNeeded()
            detail.header(find.shade.hex)
            let image = book.preview(find, pixels: 2048)
            detail.body.addArrangedSubview(Print.art(image, ratio: (image?.size.height ?? 1) / (image?.size.width ?? 1), fit: true))
            detail.body.addArrangedSubview(Print.button("Extract palette", orange: true) { [weak detail] in
                guard let detail else { return }
                detail.extractPrint(from: detail.book.file(find))
            })
            detail.body.addArrangedSubview(Print.link("Hunt this shade") { [weak detail] in detail?.hunt(find.shade) })
            detail.body.addArrangedSubview(Print.link("Remove from book") { [weak detail] in
                let hasEdition = ColorEdition.allCases.contains { CityWallet.shared.owns($0, on: walk.id) }
                let effect = hasEdition ? " Color lab needs a finished card. Deleting its last photo removes access to the unlocks on this card." : ""
                detail?.notice("Remove this find?", "This removes the private photo. Existing City wall posts stay online until you delete them separately." + effect, confirm: "Remove") { [weak detail] in
                    guard let detail else { return }
                    do {
                        try detail.book.remove(find, from: walk)
                        if walk.finds.count == 1 {
                            let stack = detail.navigationController?.viewControllers ?? []
                            detail.navigationController?.setViewControllers(Array(stack.dropLast(2)), animated: true)
                        } else { detail.pop() }
                    } catch { detail.notice("Couldn’t remove photo", error.localizedDescription) }
                }
            })
            push(detail)
        } else { push(CardPage(walk)) }
    }
}

final class BookPage: WalkPage {
    override var stock: UIColor { .albumPaper }
    private var limit = 12
    private var filter = 0

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }

    private func render() {
        clear()
        header("My book")
        if book.failed {
            body.addArrangedSubview(Print.text(WalkError.unavailable.rawValue))
            body.addArrangedSubview(Print.link("Try again") { [weak self] in
                guard let self else { return }
                self.book.open(self.cloud.user)
                self.render()
            })
            return
        } else if book.walks.isEmpty {
            body.addArrangedSubview(Print.panorama("AlbumDesk"))
            body.addArrangedSubview(Print.display("Your first page", size: 34, design: .serif))
            body.addArrangedSubview(Print.text("Pick a shade from one photo. Save three finds to make a city card."))
            body.addArrangedSubview(Print.button("Find " + ColorQuest.today().name, orange: true) { [weak self] in
                self?.openToday()
            })
        } else {
            let total = book.walks.reduce(0) { $0 + $1.finds.count }
            let roll = Print.column([Print.display("Photo roll", size: 31, color: .ink, design: .serif),
                                     Print.text("\(total) finds   ·   Browse photos", size: 16, color: .ink)], gap: 4)
            let face = Print.inset([Print.sideBySide(roll, art: "FilmRoll", width: 82)], on: .lilac)
            body.addArrangedSubview(PrintAction(face, label: "Photo roll", detail: "\(total) finds") {
                [weak self] in self?.push(PhotoRollPage())
            })
        }
        body.addArrangedSubview(adaptive([
            Print.shortcut("Cities", art: "Town", on: .cornflower) { [weak self] in self?.push(CityIndexPage()) },
            Print.shortcut("Passport", art: "PocketBook", on: .spearmint) { [weak self] in self?.push(PassportPage()) },
            Print.shortcut("Palettes", art: "SwatchFan", on: .petal) { [weak self] in self?.push(StudioPage()) }
        ]))
        if !book.walks.isEmpty {
            let options = ["All walks", "Open", "Finished"].enumerated().map { index, title in
                Print.option(title, selected: index == filter) { [weak self] in
                    guard let self, self.filter != index else { return }
                    self.filter = index
                    self.limit = 12
                    self.render()
                }
            }
            body.addArrangedSubview(adaptive(options))
            let walks = book.walks.filter { filter == 0 || $0.complete == (filter == 2) }
            if walks.isEmpty {
                let text = filter == 1 ? "You’ve finished every walk." : "Collect three finds on one walk to finish a card."
                body.addArrangedSubview(Print.text(text))
            }
            for walk in walks.prefix(limit) {
                let city = walk.city.isEmpty ? walk.quest.name : walk.city
                let type = walk.isFree ? "Free" : "Daily"
                let status = "\(walk.quest.day)   ·   \(type)   ·   \(walk.finds.count) / 3"
                let title = Print.display(city, size: 27, color: walk.quest.target.foreground, design: .serif)
                let line = Print.text(status, size: 14, weight: .semibold, color: walk.quest.target.foreground, mono: true)
                let caption = Print.inset([title, line], on: walk.quest.target.color, pad: 12, gap: 4)
                let open = PrintAction(caption, label: (walk.complete ? "View " : "Continue ") + city,
                                       detail: status) { [weak self] in self?.push(CardPage(walk)) }
                body.addArrangedSubview(Print.column([triptych(walk, compact: true), open], gap: 4))
            }
            if walks.count > limit {
                body.addArrangedSubview(Print.link("Older walks") { [weak self] in
                    self?.limit += 12
                    self?.render()
                })
            }
        }

    }
}

final class CardPage: HuntPage {
    let id: UUID
    private let initial: Walk
    private let city = Print.field("City name (optional)")
    init(_ walk: Walk) {
        id = walk.id
        initial = walk
        super.init(nibName: nil, bundle: nil)
        city.text = walk.city
    }
    required init?(coder: NSCoder) { return nil }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }
    private func render() {
        clear()
        header(initial.isFree ? "Free walk" : "My book")
        let stored = book.walks.first(where: { $0.id == id })
        guard stored != nil || initial.finds.isEmpty else {
            body.addArrangedSubview(Print.text(WalkError.missing.rawValue))
            return
        }
        let walk = stored ?? initial
        if walk.finds.isEmpty {
            let shade = walk.quest.target
            let heading = Print.display(walk.quest.name, size: 38, color: shade.foreground)
            let colors = Print.column([heading, Print.text(shade.hex, size: 17, weight: .bold,
                                                          color: shade.foreground, mono: true)])
            body.addArrangedSubview(Print.inset([Print.sideBySide(colors, art: "FieldMap", width: 110)],
                                               on: shade.color, pad: 18))
            body.addArrangedSubview(Print.display("Find three shades", size: 30))
            body.addArrangedSubview(Print.text(walk.quest.clue))
            body.addArrangedSubview(sources(for: walk))
            body.addArrangedSubview(Print.text("Your first photo starts a new page in My book. Today’s challenge stays separate.", size: 15))
            body.addArrangedSubview(inviteToWalk(shade))
            return
        }
        body.addArrangedSubview(triptych(walk, compact: false))
        let title = Print.display(walk.city.isEmpty ? walk.quest.name : walk.city, size: 42, design: .serif)
        let date = Print.text("\(walk.quest.name)  /  \(walk.quest.day)", size: 15, mono: true)
        body.addArrangedSubview(Print.column([title, date], gap: 5))
        if !walk.complete {
            body.addArrangedSubview(Print.swatch(walk.quest.target, name: "Target"))
            body.addArrangedSubview(Print.text(walk.quest.clue))
            body.addArrangedSubview(Print.text("Find \(3 - walk.finds.count) more to finish this page."))
            body.addArrangedSubview(sources(for: walk))
        } else {
            let copy: () -> Void = { [weak self] in
                let shades = walk.finds.map { $0.shade.hex }.joined(separator: "  ")
                UIPasteboard.general.string = shades
                self?.notice("Three colors copied", shades)
            }
            if cloud.configured && cloud.user != nil {
                body.addArrangedSubview(Print.button("Post to wall", orange: true) { [weak self] in
                    guard let self, let updated = self.saveCity(walk) else { return }
                    self.push(SubmissionPage(updated))
                })
                body.addArrangedSubview(Print.link("Copy colors", action: copy))
            } else {
                body.addArrangedSubview(Print.button("Copy colors", orange: true, action: copy))
            }
        }
        if walk.complete && cloud.user != nil {
            body.addArrangedSubview(Print.story("Color lab", note: "Neon palette · 120 coins     Three-stop trail · 240 coins",
                                                scene: "RainStreet", paper: .pool) { [weak self] in
                self?.push(ColorLabPage(walk.id))
            })
        }
        body.addArrangedSubview(inviteToWalk(walk.quest.target))
        body.addArrangedSubview(city)
        body.addArrangedSubview(Print.link("Save city") { [weak self] in
            guard let self, let updated = self.saveCity(walk) else { return }
            self.city.text = updated.city
            self.render()
            self.notice("Saved", "Your color card is in My book.")
        })
        body.addArrangedSubview(Print.text("Tap a photo to view or remove it. Your photos stay private until you submit them.", size: 15))
    }

    private func saveCity(_ walk: Walk) -> Walk? {
        let name = (city.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.unicodeScalars.count <= 48 else {
            notice("City name too long", "Use up to 48 characters.")
            return nil
        }
        do {
            try book.rename(walk, city: name)
            return book.walks.first { $0.id == id }
        } catch { notice("Couldn’t save city", error.localizedDescription); return nil }
    }
}
