import UIKit

struct InkSet: Codable, Identifiable {
    let id: UUID
    var title: String
    let shades: [Shade]
}

struct Score: Codable {
    var plays = 0
    var best = 0
    var perfect = 0
}

struct PlayLog: Codable {
    var palettes: [InkSet] = []
    var records: [String:Score] = [:]
    var savedRooms: Set<String>?
    fileprivate var blockedGuideIDs: Set<String>?
    fileprivate var followedGuideIDs: Set<String>?
}

extension ColorBook {
    private var playFile: URL {
        URL.applicationSupportDirectory.appending(path: "Walks-v1/\(owner)/play.json")
    }

    func log() throws -> PlayLog {
        guard !failed else { throw WalkError.unavailable }
        guard FileManager.default.fileExists(atPath: playFile.path) else { return PlayLog() }
        return try JSONDecoder().decode(PlayLog.self, from: Data(contentsOf: playFile))
    }

    func legacyGuideRelations() throws -> [String: [String]]? {
        let previous = try log()
        guard previous.blockedGuideIDs != nil || previous.followedGuideIDs != nil else { return nil }
        return ["blocked": Array(previous.blockedGuideIDs ?? []),
                "followed": Array(previous.followedGuideIDs ?? [])]
    }

    func removeLegacyGuideRelations() throws {
        try updateLog {
            $0.blockedGuideIDs = nil
            $0.followedGuideIDs = nil
        }
    }

    @discardableResult
    func updateLog(_ edit: (inout PlayLog) -> Void) throws -> PlayLog {
        var result = try log()
        edit(&result)
        try PrivateFiles.prepare(playFile.deletingLastPathComponent())
        try JSONEncoder().encode(result).write(to: playFile, options: [.atomic, .completeFileProtection])
        return result
    }
}

extension WalkPage {
    func huntButton(_ shade: Shade) -> UIButton {
        let button = Print.link(shade.hex, ink: shade.foreground) { [weak self] in self?.hunt(shade) }
        button.backgroundColor = shade.color
        button.accessibilityHint = "Start or resume a walk in this color"
        button.layer.cornerRadius = 10
        button.titleLabel?.font = UIFontMetrics.default.scaledFont(for: .monospacedSystemFont(ofSize: 15, weight: .bold))
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        return button
    }

    func hunt(_ shade: Shade, clue: String? = nil) {
        guard !book.failed else { notice("Book unavailable", WalkError.unavailable.rawValue); return }
        let walk = book.freeWalk(for: shade, clue: clue)
        if let nav = navigationController, let previous = nav.viewControllers.first(where: {
            ($0 as? CardPage)?.id == walk.id
        }) {
            nav.popToViewController(previous, animated: true)
        } else {
            push(CardPage(walk))
        }
    }

}

final class ExplorePage: WalkPage {
    override var stock: UIColor { .lemonPaper }
    private let deck = LiveWalk.allCases.flatMap { room in room.scenes.map { (room, $0) } }.shuffled()
    private var position = 0
    private var picks = [Int:PartyScene.Option]()
    private let pickSlot = Print.column([], gap: 0)
    private var player: UUID?

    override func viewDidLoad() {
        super.viewDidLoad()
        player = cloud.user
        draw()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard player != cloud.user else { return }
        player = cloud.user
        picks.removeAll()
        position = 0
        draw()
    }

    private func updatePicks() {
        pickSlot.arrangedSubviews.forEach { $0.removeFromSuperview() }
        pickSlot.isHidden = picks.isEmpty
        guard !picks.isEmpty else { return }
        pickSlot.addArrangedSubview(Print.control("My endings · \(picks.count) of \(deck.count)", ink: .ink, fill: .spearmint) { [weak self] in
            guard let self, self.player == self.cloud.user else { return }
            let page = MyEndingsPage()
            for index in self.deck.indices {
                guard let option = self.picks[index] else { continue }
                let (room, scene) = self.deck[index]
                page.endings.append((room, scene, option))
            }
            self.push(page)
        })
    }

    private func draw() {
        clear()
        let (room, scene) = deck[position]
        body.addArrangedSubview(Print.partyTitle("Twist cards", sticker: "MatchPair", size: 33))
        body.addArrangedSubview(Print.text("Try an ending, then send the question to a friend. What will they pick?", size: 16, weight: .medium))
        let number = Print.text("\(room.topic.uppercased())   /   \(position + 1) OF \(deck.count)", size: 14, weight: .bold, color: room.accent)
        let prompt = Print.display(scene.question, size: 27, color: .paper)
        let heading = Print.sideBySide(Print.column([number, prompt], gap: 8), art: "Detective", width: 72)
        let pick = picks[position]
        let reveal = Print.text(pick?.ending ?? "Choose a twist to see what happens.", size: 17, weight: .semibold, color: .lemonade)
        let row = adaptive([], minimum: 87)
        let panel = Print.inset([heading, row, reveal], on: .indigoPrint, pad: 16, gap: 18)
        panel.layer.cornerRadius = 24
        panel.layer.cornerCurve = .continuous
        for option in scene.options {
            let current = pick?.label == option.label
            let button = Print.control(option.label, ink: .ink, fill: current ? room.accent : .paper) { [weak self, weak row, weak reveal] in
                guard let self, self.player == self.cloud.user else { return }
                self.picks[self.position] = option
                self.updatePicks()
                for case let item as UIButton in row?.arrangedSubviews ?? [] {
                    let selected = item.accessibilityLabel == option.label
                    item.backgroundColor = selected ? room.accent : .paper
                    if selected { item.accessibilityTraits.insert(.selected) }
                    else { item.accessibilityTraits.remove(.selected) }
                }
                reveal?.text = option.ending
                UIAccessibility.post(notification: .announcement, argument: option.ending)
            }
            button.accessibilityLabel = option.label
            if current { button.accessibilityTraits.insert(.selected) }
            row.addArrangedSubview(button)
        }
        body.addArrangedSubview(panel)
        let send = Print.quickLink("Send card", art: "Mailbox", on: .lemonade, compact: true) { [weak self] in
            self?.openMessages(invite: .twist(scene))
        }
        let next = Print.quickLink("Next card", art: "MatchPair", on: .lilac, compact: true) { [weak self] in
            guard let self else { return }
            self.position = (self.position + 1) % self.deck.count
            self.draw()
            self.scroll.setContentOffset(.zero, animated: false)
            UIAccessibility.post(notification: .layoutChanged, argument: self.body.arrangedSubviews.first)
        }
        body.addArrangedSubview(adaptive([send, next], minimum: 132))
        updatePicks()
        body.addArrangedSubview(pickSlot)
        body.addArrangedSubview(Print.display("Play together", size: 24))
        let invite = Print.column([Print.display("Invite a friend", size: 22, color: .ink),
                                   Print.text("Watch together and pick a twist.", size: 15, color: .ink)], gap: 3)
        let face = Print.inset([Print.sideBySide(invite, art: "FilmRoll", width: 58)], on: .cornflower)
        body.addArrangedSubview(PrintAction(face, label: "Invite a friend to a watch room") { [weak self] in
            self?.chooseWatchRoom()
        })
        body.addArrangedSubview(Print.display("Solo extras", size: 24))
        body.addArrangedSubview(adaptive([
            Print.quickLink("Arcade", art: "Joystick", on: .paper) { [weak self] in self?.push(ArcadePage()) },
            Print.quickLink("Color games", art: "SwatchFan", on: .paper) { [weak self] in self?.push(ColorCollectionPage()) }
        ], minimum: 135))
    }
}

private final class MyEndingsPage: WalkPage {
    var endings: [(LiveWalk, PartyScene, PartyScene.Option)] = []
    override var stock: UIColor { .lemonPaper }

    override func viewDidLoad() {
        super.viewDidLoad()
        header("My endings")
        body.addArrangedSubview(Print.text("Your picks for this deck. Ask a friend the same question without giving away your ending.", size: 16))
        for (room, scene, option) in endings {
            let send = Print.control("Ask a friend", ink: .ink, fill: room.accent) { [weak self] in
                self?.openMessages(invite: .twist(scene))
            }
            let card = Print.inset([
                Print.text(room.topic.uppercased(), size: 14, weight: .bold, color: room.accent),
                Print.display(scene.question, size: 22, color: .paper),
                Print.text(option.label, weight: .bold, color: .lemonade),
                Print.text(option.ending, color: .paper), send
            ], on: .indigoPrint, pad: 18, gap: 10)
            card.layer.cornerRadius = 22
            body.addArrangedSubview(card)
        }
    }
}

private final class ColorCollectionPage: WalkPage {
    override var stock: UIColor { .lemonPaper }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        clear()
        header("Color games")
        let stamps = StreetStamps(book.walks)
        let available = stamps.quests.filter { stamps.matches[$0.name] == nil }
        let front = StreetBoard.featured
        let note = "\(front.name)  ·  \(front.count(in: stamps)) of 9 found. See all three routes."
        let street = Print.panorama(front.art)
        let label = Print.inset([
            Print.display("Street bingo", size: 30, color: .ink, design: .serif),
            Print.text(note, size: 16, weight: .medium, color: .ink)
        ], on: front.tint, pad: 16, gap: 4)
        let caption = UIView()
        caption.backgroundColor = front.tint
        caption.addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        let face = Print.column([street, caption], gap: 0)
        let bingo = PrintAction(face, label: "Street bingo", detail: note) { [weak self] in
            self?.push(RoutesPage())
        }
        body.addArrangedSubview(bingo)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: body.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: body.trailingAnchor),
            label.topAnchor.constraint(equalTo: caption.topAnchor),
            label.bottomAnchor.constraint(equalTo: caption.bottomAnchor)
        ])

        let today = ColorQuest.today()
        body.addArrangedSubview(Print.control("Today’s challenge · " + today.name, ink: today.target.foreground, fill: today.target.color) { [weak self] in
            self?.openToday()
        })
        let invite = Print.text("Invite a friend to find " + today.name, size: 16, weight: .semibold,
                                color: today.target.foreground)
        let heading = Print.display("Walk together", size: 23, color: today.target.foreground)
        let line = Print.sideBySide(Print.column([heading, invite], gap: 3), art: "FieldMap", width: 62)
        body.addArrangedSubview(PrintAction(Print.inset([line], on: today.target.color),
                                          label: invite.text ?? "Invite a friend") { [weak self] in
            self?.openMessages(invite: .color(today.target))
        })

        let arcade = Print.column([
            Print.display("Color arcade", size: 25, color: .paper),
            Print.text("Three games with your own colors", size: 16, color: .lemonade)
        ], gap: 3)
        let night = Print.inset([Print.sideBySide(arcade, art: "Joystick", width: 68, leading: true)], on: .indigoPrint)
        body.addArrangedSubview(PrintAction(night, label: "Color arcade", detail: "Three games") {
            [weak self] in self?.push(ArcadePage())
        })

        let progress = "\(stamps.matches.count) of \(stamps.quests.count) colors found"
        let passport = Print.column([
            Print.display("Color passport", size: 23),
            Print.text(progress, size: 16, weight: .semibold)
        ], gap: 4)
        let cover = Print.sideBySide(passport, art: "PocketBook", width: 54, leading: true)
        body.addArrangedSubview(PrintAction(cover, label: "Color passport", detail: progress) {
            [weak self] in self?.push(PassportPage())
        })
        let studio = Print.sideBySide(Print.display("Palette studio", size: 23),
                                      art: "InstantPrint", width: 54, leading: true)
        body.addArrangedSubview(PrintAction(studio, label: "Palette studio") {
            [weak self] in self?.push(StudioPage())
        })
        let hint = available.isEmpty ? "Revisit a color in your passport." : "\(available.count) passport colors left to find."
        body.addArrangedSubview(Print.column([Print.display("Free walks", size: 26), Print.text(hint)], gap: 5))
        body.addArrangedSubview(Print.button("Pick a color for me", orange: true) { [weak self] in
            let pool = available.isEmpty ? stamps.quests : available
            if let quest = pool.randomElement() { self?.hunt(quest.target) }
        })
        body.addArrangedSubview(adaptive([
            Print.control("Choose a HEX color") { [weak self] in self?.push(HexPage()) },
            Print.control("My book") { [weak self] in self?.push(BookPage()) }
        ]))
    }
}

private final class HexPage: WalkPage {
    override var stock: UIColor { .rosePaper }
    private let field = Print.field("HEX color, e.g. #FF702C")
    private let preview = Print.column([])

    override func viewDidLoad() {
        super.viewDidLoad()
        header("Choose a color")
        let prompt = Print.column([Print.display("Make it yours", size: 32),
                                   Print.text("Type or paste three or six HEX digits, with or without #.")])
        body.addArrangedSubview(Print.sideBySide(prompt, art: "SwatchFan", width: 104))
        field.autocorrectionType = .no
        field.autocapitalizationType = .allCharacters
        field.keyboardType = .asciiCapable
        field.addAction(UIAction { [weak self] _ in self?.updatePreview() }, for: .editingChanged)
        body.addArrangedSubview(field)
        body.addArrangedSubview(preview)
        body.addArrangedSubview(Print.control("Use today’s color") { [weak self] in
            self?.field.text = ColorQuest.today().target.hex
            self?.updatePreview()
        })
    }

    private func updatePreview() {
        preview.arrangedSubviews.forEach { $0.removeFromSuperview() }
        var code = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if code.isEmpty { return }
        if code.first == "#" { code.removeFirst() }
        if code.count == 3 { code = code.map { String(repeating: String($0), count: 2) }.joined() }
        guard code.utf8.count == 6, code.allSatisfy({ $0.isASCII && $0.isHexDigit }),
              let value = Int(code, radix: 16) else {
            preview.addArrangedSubview(Print.text("Use digits 0–9 and letters A–F.", size: 15))
            return
        }
        let shade = Shade(rgb: value)
        preview.addArrangedSubview(Print.swatch(shade, name: "Your color"))
        if let hit = StreetStamps.nearest(shade) {
            preview.addArrangedSubview(Print.text("Closest passport color · \(hit.name)"))
        }
        preview.addArrangedSubview(Print.button("Hunt this shade", orange: true) { [weak self] in
            self?.view.endEditing(true)
            self?.hunt(shade)
        })
    }
}
