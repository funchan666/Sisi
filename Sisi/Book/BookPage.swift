import UIKit

extension WalkPage {
    func bookUnavailable(reload: @escaping () -> Void) -> UIView {
        let retry = Print.control("Try again", ink: .ink, fill: .lemonade) { [weak self] in
            guard let self else { return }
            self.book.open(self.cloud.user)
            reload()
        }
        return emptyState("Book unavailable", WalkError.unavailable.rawValue, art: "PocketBook", action: retry)
    }

    func triptych(_ walk: Walk, compact: Bool) -> UIStackView {
        var tiles: [UIView] = []
        for (i, find) in walk.finds.enumerated() {
            let print = book.preview(find, pixels: compact ? 360 : 1024)
            let label = "Photo \(i+1), \(find.shade.hex)"
            let ratio: CGFloat = compact ? 1 : 1.38
            if self is SubmissionPage {
                let photo = Print.art(print, ratio: ratio, label: label)
                photo.backgroundColor = find.shade.color
                tiles.append(photo)
                continue
            }
            let tile = UIButton(type: .custom)
            tile.setImage(print, for: .normal)
            tile.accessibilityLabel = label
            tile.imageView?.contentMode = .scaleAspectFill
            tile.contentVerticalAlignment = .fill
            tile.contentHorizontalAlignment = .fill
            tile.clipsToBounds = true
            tile.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            tile.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
            tile.heightAnchor.constraint(equalTo: tile.widthAnchor, multiplier: ratio).isActive = true
            tile.backgroundColor = find.shade.color
            tile.addAction(UIAction { [weak self] _ in self?.openSample(walk, find: find) }, for: .touchUpInside)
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
        col.addArrangedSubview(Print.row(tiles, gap: 5))
        if !compact {
            let shades = walk.finds.map { find in
                let swatch = Print.swatch(find.shade)
                swatch.numberOfLines = 1
                swatch.adjustsFontSizeToFitWidth = true
                swatch.minimumScaleFactor = 0.5
                swatch.accessibilityLabel = "Photo color " + find.shade.hex
                return swatch
            }
            col.addArrangedSubview(Print.row(shades, gap: 5))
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
            detail.body.addArrangedSubview(Print.control("Hunt this shade") { [weak detail] in detail?.hunt(find.shade) })
            detail.body.addArrangedSubview(Print.control("Remove from book", ink: .removalInk) { [weak detail] in
                let hasEdition = ColorEdition.allCases.contains { CityWallet.shared.owns($0, on: walk.id) }
                let effect: String
                if walk.finds.count == 1 {
                    effect = " This is the last photo. Removing it deletes this card and access to any Color lab unlocks for it."
                } else if hasEdition {
                    effect = " Finish this card again to reopen its Color lab unlocks for free."
                } else { effect = "" }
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
            body.addArrangedSubview(bookUnavailable { [weak self] in self?.render() })
            return
        } else if book.walks.isEmpty {
            let start = Print.control("Find " + ColorQuest.today().name, ink: .ink, fill: .lemonade) { [weak self] in
                self?.openToday()
            }
            body.addArrangedSubview(emptyState("Your first page",
                "Pick a shade from a photo to start your book. Three finds make a city card.",
                art: "AlbumDesk", action: start))
        } else {
            let total = book.walks.reduce(0) { $0 + $1.finds.count }
            let roll = Print.column([Print.display("Photo roll", size: 31, color: .ink, design: .serif),
                                     Print.text("\(total) finds   ·   Browse photos", size: 16, color: .ink)], gap: 4)
            let face = Print.inset([Print.sideBySide(roll, art: "FilmRoll", width: 82)], on: .lilac)
            body.addArrangedSubview(PrintAction(face, label: "Photo roll", detail: "\(total) finds") {
                [weak self] in self?.push(PhotoRollPage())
            })
        }
        let tools = adaptive([
            Print.shortcut("Cities", art: "Town", on: .paper) { [weak self] in self?.push(CityIndexPage()) },
            Print.shortcut("Passport", art: "PocketBook", on: .paper) { [weak self] in self?.push(PassportPage()) },
            Print.shortcut("Palettes", art: "SwatchFan", on: .paper) { [weak self] in self?.push(StudioPage()) }
        ], minimum: 90)
        tools.spacing = 6
        body.addArrangedSubview(tools)
        if !book.walks.isEmpty {
            let options = ["All walks", "Open", "Finished"].enumerated().map { index, title in
                Print.option(title, selected: index == filter) { [weak self] in
                    guard let self, self.filter != index else { return }
                    self.filter = index
                    self.limit = 12
                    self.render()
                }
            }
            body.addArrangedSubview(adaptive(options, minimum: 88))
            let walks = book.walks.filter { filter == 0 || $0.complete == (filter == 2) }
            if walks.isEmpty {
                let finished = filter == 1
                let all = Print.control("Show all walks", ink: .ink, fill: .lilac) { [weak self] in
                    self?.filter = 0
                    self?.limit = 12
                    self?.render()
                }
                body.addArrangedSubview(emptyState(finished ? "All walks finished" : "No finished cards yet",
                    finished ? "Every walk in your book has three finds." : "Pick up an open walk and collect three finds to finish a card.",
                    art: finished ? "Prize" : "Steps", layout: .section, action: all))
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
                caption.layer.cornerRadius = 0
                let page = Print.column([triptych(walk, compact: true), open], gap: 4)
                page.layer.cornerCurve = .continuous
                page.layer.cornerRadius = 18
                page.clipsToBounds = true
                body.addArrangedSubview(page)
            }
            if walks.count > limit {
                body.addArrangedSubview(Print.control("Older walks") { [weak self] in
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
    private let city = Print.field("City (optional)")
    private var cityWasEdited = false
    private var postRequest: Task<Void, Never>?
    init(_ walk: Walk) {
        id = walk.id
        initial = walk
        super.init(nibName: nil, bundle: nil)
        city.text = walk.city
        city.addAction(UIAction { [weak self] _ in self?.cityWasEdited = true }, for: .editingChanged)
    }
    required init?(coder: NSCoder) { return nil }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }
    override func allowsBackNavigation() -> Bool {
        guard cityWasEdited, let current = book.walks.first(where: { $0.id == id }),
              current.city != (city.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) else { return true }
        notice("Discard the city change?", "Cancel to stay on this card and save the city. Your photos are already saved.",
               confirm: "Discard change") { [weak self] in
            self?.cityWasEdited = false
            self?.pop()
        }
        return false
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        postRequest?.cancel()
    }
    private func render() {
        postRequest?.cancel()
        clear()
        if book.failed {
            header(initial.isFree ? "Free walk" : "Color card")
            body.addArrangedSubview(bookUnavailable { [weak self] in self?.render() })
            return
        }
        let stored = book.walks.first(where: { $0.id == id })
        guard stored != nil || initial.finds.isEmpty else {
            header(initial.isFree ? "Free walk" : "Color card")
            body.addArrangedSubview(emptyState("Card unavailable", WalkError.missing.rawValue, art: "PocketBook"))
            return
        }
        let walk = stored ?? initial
        if !cityWasEdited { city.text = walk.city }
        if walk.finds.isEmpty {
            header(walk.isFree ? "Free walk" : "Color card")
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
        let name = walk.city.isEmpty ? walk.quest.name : walk.city
        title = name
        let heading = Print.display(name, size: 32, design: .serif)
        let metadata: [String?] = [walk.isFree ? "Free walk" : nil, walk.city.isEmpty ? nil : walk.quest.name, walk.quest.day]
        let subject = metadata.compactMap { $0 }.joined(separator: " · ")
        let date = Print.text(subject, size: 15, weight: .medium, color: .printInk.withAlphaComponent(0.78))
        backRow(Print.column([heading, date], gap: 3))
        body.addArrangedSubview(triptych(walk, compact: !walk.complete))
        if !walk.complete {
            let progress = "\(walk.finds.count) of 3 saved · Find \(walk.quest.name.lowercased())"
            let target = walk.quest.target
            let clue = Print.inset([
                Print.text(progress, size: 19, weight: .heavy, color: target.foreground),
                Print.text(walk.quest.clue, size: 16, color: target.foreground)
            ], on: target.color)
            clue.layer.cornerRadius = 14
            body.addArrangedSubview(clue)
            body.addArrangedSubview(sources(for: walk))
        } else {
            if cloud.configured, let owner = cloud.user {
                let publication = Print.column([], gap: 9)
                body.addArrangedSubview(publication)
                showPublication(walk, in: publication, owner: owner)
            }
            let copy = Print.control("Copy colors") { [weak self] in
                let shades = walk.finds.map { $0.shade.hex }.joined(separator: "  ")
                UIPasteboard.general.string = shades
                self?.notice("Three colors copied", shades)
            }
            let invite = Print.quickLink("Invite a friend", art: "FieldMap", on: .spearmint, compact: true) { [weak self] in
                self?.openMessages(invite: .color(walk.quest.target))
            }
            body.addArrangedSubview(adaptive([copy, invite], minimum: 149))
        }

        let save = Print.control("Save city", ink: .paper, fill: .indigoPrint) { [weak self] in
            guard let self, let updated = self.saveCity(walk) else { return }
            self.city.text = updated.city
            self.render()
            self.notice("City saved", "Your book has been updated. Existing posts are unchanged.")
        }
        let editor = adaptive([city, save], minimum: 151)
        body.addArrangedSubview(editor)
        body.addArrangedSubview(Print.text("Tap a photo to view or remove it. Changes in My book don’t change existing posts.", size: 15))
        if !walk.complete { body.addArrangedSubview(inviteToWalk(walk.quest.target)) }
        if walk.complete && cloud.user != nil {
            let note = ColorEdition.allCases.map { edition in
                let price = CityWallet.shared.owns(edition, on: walk.id) ? "Unlocked" : "\(edition.cost) coins"
                return "\(edition.name) · \(price)"
            }.joined(separator: "\n")
            let summary = Print.column([
                Print.display("Color lab", size: 23, color: .ink),
                Print.text(note, size: 15, weight: .medium, color: .ink)
            ], gap: 4)
            let label = Print.sideBySide(summary, art: "SwatchFan", width: 64)
            let face = Print.inset([label], on: .pool, pad: 14)
            body.addArrangedSubview(PrintAction(face, label: "Color lab", detail: note) { [weak self] in
                self?.push(ColorLabPage(walk.id))
            })
        }
    }

    private func showPublication(_ walk: Walk, in slot: UIStackView, owner: UUID) {
        postRequest?.cancel()
        slot.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let create: () -> Void = { [weak self] in
            guard let self, self.cloud.user == owner, let current = self.saveCity(walk) else { return }
            self.push(SubmissionPage(current))
        }
        let firstPost = { [weak slot] in
            guard let slot else { return }
            slot.addArrangedSubview(Print.text("Saved in My book. Review your photos and caption before sharing.", size: 16))
            slot.addArrangedSubview(Print.button("Post to City wall", orange: true, action: create))
        }
        guard let id = walk.pendingPostID ?? walk.lastPostID else { firstPost(); return }
        slot.addArrangedSubview(Print.text("Checking your last post…", size: 16))
        postRequest = Task { [weak self, weak slot] in
            do {
                let posts: [WallCard] = try await Cloud.shared.rpc("wall", ["id": id.uuidString])
                guard let self, let slot, !Task.isCancelled, self.cloud.user == owner else { return }
                slot.arrangedSubviews.forEach { $0.removeFromSuperview() }
                let match = posts.first(where: { $0.id == id && $0.author == owner })
                if walk.pendingPostID == id {
                    try self.book.recordSubmission(id, state: match == nil ? .absent : .received, for: walk, owner: owner)
                    if match == nil, let previous = self.book.walks.first(where: { $0.id == walk.id }),
                       previous.lastPostID != nil {
                        self.showPublication(previous, in: slot, owner: owner)
                        return
                    }
                }
                guard let post = match else {
                    firstPost()
                    return
                }
                let state: String
                switch post.status {
                case "approved": state = "Last post · Published on City wall"
                case "pending": state = "Last post · In review"
                default: state = "Last post · Not published"
                }
                let label = Print.text(state, size: 17, weight: .bold)
                slot.addArrangedSubview(label)
                slot.addArrangedSubview(Print.button("View last post", orange: true) { [weak self] in
                    self?.push(DiscussionPage(id))
                })
                slot.addArrangedSubview(Print.control("Create another post") { [weak self] in
                    self?.notice("Create a separate post?", "Your previous post stays as it is. To change its caption, open it and tap More.",
                                 confirm: "New post", action: create)
                })
            } catch {
                guard let self, let slot, !Task.isCancelled, self.cloud.user == owner else { return }
                slot.arrangedSubviews.forEach { $0.removeFromSuperview() }
                let note = walk.pendingPostID == nil ? "Your card is saved. Couldn’t check the last post." :
                    "Your last submission may have arrived. Check its status before posting again."
                slot.addArrangedSubview(Print.text(note, size: 16))
                slot.addArrangedSubview(Print.control("Retry post status") { [weak self, weak slot] in
                    if let slot { self?.showPublication(walk, in: slot, owner: owner) }
                })
            }
        }
    }

    private func saveCity(_ walk: Walk) -> Walk? {
        let name = (city.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.unicodeScalars.count <= 48 else {
            notice("City name too long", "Use up to 48 characters.")
            return nil
        }
        do {
            if cityWasEdited { try book.rename(walk, city: name) }
            cityWasEdited = false
            return book.walks.first { $0.id == id }
        } catch { notice("Couldn’t save city", error.localizedDescription); return nil }
    }
}
