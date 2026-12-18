import UIKit

struct StreetStamps {
    struct Match {
        let walk: Walk
        let find: Find
        let distance: Double
    }

    let quests = ColorQuest.collection(on: ColorQuest.today().day)
    private(set) var matches: [String:[Match]] = [:]
    private(set) var cities = 0
    private(set) var cards = 0

    private static let targets = ColorQuest.collection(on: "").map { ($0.name, $0.target.lab) }

    static func nearest(_ shade: Shade) -> (name: String, distance: Double)? {
        let lab = shade.lab
        var closest = 0.14 * 0.14
        var name: String?
        for (key, target) in targets {
            let d = lab - target
            let squared = d.x*d.x + d.y*d.y + d.z*d.z
            if squared < closest {
                closest = squared
                name = key
            }
        }
        guard let name else { return nil }
        return (name, sqrt(closest))
    }

    init(_ walks: [Walk]) {
        cards = walks.filter(\.complete).count
        cities = Set(walks.map { $0.city.lowercased() }.filter { !$0.isEmpty }).count
        var bestByPhoto = [String:(String, Match)]()
        for walk in walks {
            for find in walk.finds {
                guard let hit = Self.nearest(find.shade),
                      hit.distance < (bestByPhoto[find.digest]?.1.distance ?? .infinity) else { continue }
                bestByPhoto[find.digest] = (hit.name, Match(walk: walk, find: find, distance: hit.distance))
            }
        }
        for (name, match) in bestByPhoto.values { matches[name, default: []].append(match) }
        for key in Array(matches.keys) {
            matches[key]?.sort {
                $0.distance == $1.distance ? $0.find.id.uuidString < $1.find.id.uuidString : $0.distance < $1.distance
            }
        }
    }
}

private extension WalkPage {
    func stampGrid(_ quests: [ColorQuest], stamps: StreetStamps) -> UIStackView {
        let grid = Print.column([], gap: 6)
        for start in stride(from: 0, to: quests.count, by: 3) {
            let row = quests[start..<min(quests.count, start+3)].map { quest -> UIView in
                let hit = stamps.matches[quest.name]?.first
                let button = UIButton(type: .custom)
                let info = Print.text(quest.name, size: 15, weight: .bold, color: quest.target.foreground)
                info.textAlignment = .center
                info.backgroundColor = quest.target.color
                info.heightAnchor.constraint(greaterThanOrEqualToConstant: 36).isActive = true
                let photo = Print.art(hit.flatMap { book.preview($0.find, pixels: 360) }, ratio: 0.72)
                photo.backgroundColor = quest.target.color
                let tile = Print.column([photo, info], gap: 0)
                tile.isUserInteractionEnabled = false
                tile.translatesAutoresizingMaskIntoConstraints = false
                button.addSubview(tile)
                NSLayoutConstraint.activate([
                    tile.leadingAnchor.constraint(equalTo: button.leadingAnchor),
                    tile.trailingAnchor.constraint(equalTo: button.trailingAnchor),
                    tile.topAnchor.constraint(equalTo: button.topAnchor),
                    tile.bottomAnchor.constraint(equalTo: button.bottomAnchor)
                ])
                button.accessibilityLabel = quest.name + (hit == nil ? ", still to find" : ", collected")
                button.accessibilityHint = "Show clue and matching photos"
                button.addAction(UIAction { [weak self] _ in self?.push(StampPage(quest)) }, for: .touchUpInside)
                button.addAction(UIAction { [weak tile] _ in tile?.alpha = 0.65 }, for: [.touchDown, .touchDragEnter])
                button.addAction(UIAction { [weak tile] _ in tile?.alpha = 1 }, for: [.touchDragExit, .touchUpInside, .touchUpOutside, .touchCancel])
                return button
            }
            let empty = (row.count..<3).map { _ in UIView() }
            grid.addArrangedSubview(Print.row(row + empty, gap: 6))
        }
        return grid
    }

    func explainStamps() {
        notice("How to fill a square", "Pick a color, tap Start free walk and save a photo. Each photo counts once, for its closest passport color if it’s near enough. All your saved walks count. Removing a photo updates the board.")
    }
}

final class PassportPage: WalkPage {
    override var stock: UIColor { .mintPaper }
    private var onlyMissing = false

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }

    private func render() {
        clear()
        header("Color passport")
        if book.failed {
            body.addArrangedSubview(bookUnavailable { [weak self] in self?.render() })
            return
        }
        let stamps = StreetStamps(book.walks)
        let title = Print.display("\(stamps.matches.count) / \(stamps.quests.count)", size: 43)
        let note = Print.text("\(stamps.cards) finished cards\n\(stamps.cities) cities", size: 16, weight: .medium)
        body.addArrangedSubview(Print.sideBySide(Print.column([title, note], gap: 3), art: "PocketBook", width: 106))
        let filter = ["All colors", "Still to find"].enumerated().map { i, text in
            Print.option(text, selected: onlyMissing == (i == 1)) { [weak self] in
                guard let self else { return }
                self.onlyMissing = i == 1
                self.render()
            }
        }
        body.addArrangedSubview(adaptive(filter))
        let colors = stamps.quests.filter { !onlyMissing || stamps.matches[$0.name] == nil }
        if colors.isEmpty {
            body.addArrangedSubview(emptyState("All \(stamps.quests.count) colors collected!",
                "Open All colors to look back at the photos that filled your passport.", art: "Prize", layout: .section))
        } else {
            body.addArrangedSubview(Print.text("Tap a shade to see your photos or start a walk.", size: 16))
            body.addArrangedSubview(stampGrid(colors, stamps: stamps))
        }
        body.addArrangedSubview(Print.link("How do colors count?") { [weak self] in self?.explainStamps() })
    }
}

enum StreetBoard: Int, CaseIterable {
    case market, rain, evening

    var name: String {
        switch self {
        case .market: return "Market day"
        case .rain: return "After rain"
        case .evening: return "Golden hour"
        }
    }
    var art: String {
        switch self {
        case .market: return "MarketLane"
        case .rain: return "RainStreet"
        case .evening: return "SunsetSteps"
        }
    }
    var tint: UIColor {
        switch self {
        case .market: return .lemonade
        case .rain: return .pool
        case .evening: return .petal
        }
    }
    var colors: [String] {
        switch self {
        case .market: return ["Tomato","Jade","Ginkgo","Oat","Tangerine","Guava","Fern","Lemon","Clay"]
        case .rain: return ["Slate","Pool blue","Jade","Wisteria","Fern","Cobalt","Lagoon","Marine","Mint"]
        case .evening: return ["Peach","Marine","Rose","Mulberry","Apricot","Clay","Ginkgo","Pistachio","Tangerine"]
        }
    }
    var clue: String {
        switch self {
        case .market: return "Start at the fruit stalls."
        case .rain: return "Search the reflections."
        case .evening: return "Follow the last light."
        }
    }
    func count(in stamps: StreetStamps) -> Int {
        colors.filter { stamps.matches[$0] != nil }.count
    }
    static var featured: StreetBoard {
        let color = ColorQuest.today().name
        return allCases.first { $0.colors.contains(color) } ?? .market
    }
}

final class RoutesPage: WalkPage {
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }

    private func render() {
        clear()
        title = "Pick a route"
        backRow(Print.display("Pick a route", size: 33, design: .serif))
        if book.failed {
            body.addArrangedSubview(bookUnavailable { [weak self] in self?.render() })
            return
        }
        let stamps = StreetStamps(book.walks)
        for route in StreetBoard.allCases {
            let note = "\(route.count(in: stamps)) / 9    \(route.clue)"
            body.addArrangedSubview(Print.story(route.name, note: note, scene: route.art, paper: route.tint) {
                [weak self] in self?.push(BingoPage(route))
            })
        }
    }
}

final class BingoPage: WalkPage {
    private var route: StreetBoard
    private let lines = [[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]]
    init(_ route: StreetBoard) {
        self.route = route
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }

    private func render() {
        clear()
        header(route.name)
        if book.failed {
            body.addArrangedSubview(bookUnavailable { [weak self] in self?.render() })
            return
        }
        let stamps = StreetStamps(book.walks)
        let colors = route.colors
        let lookup = Dictionary(uniqueKeysWithValues: stamps.quests.map { ($0.name, $0) })
        let quests = colors.compactMap { lookup[$0] }
        let strikes = lines.filter { indices in indices.allSatisfy { stamps.matches[colors[$0]] != nil } }
        let missing = quests.filter { stamps.matches[$0.name] == nil }
        let progress = "\(9 - missing.count) of 9 photos   ·   \(strikes.count) of 8 lines"
        let summary = Print.text(progress, size: 15, weight: .bold, color: .ink, mono: true)
        summary.textAlignment = .center
        let scene = Print.column([Print.panorama(route.art), Print.inset([summary], on: route.tint, pad: 10)], gap: 0)
        body.addArrangedSubview(scene)
        body.addArrangedSubview(stampGrid(quests, stamps: stamps))
        if missing.isEmpty {
            body.addArrangedSubview(Print.sideBySide(Print.display("Full board!", size: 31), art: "Prize"))
        } else {
            if let first = strikes.first {
                body.addArrangedSubview(Print.text("Bingo! " + first.map { colors[$0] }.joined(separator: " · "), weight: .bold))
            } else {
                body.addArrangedSubview(Print.text("Find three in a row, column or diagonal. Tap a square to start."))
            }
            body.addArrangedSubview(Print.button("Pick a missing color", orange: true) { [weak self] in
                if let q = missing.randomElement() { self?.push(StampPage(q)) }
            })
        }
        let all = StreetBoard.allCases
        let next = all[(route.rawValue + 1) % all.count]
        body.addArrangedSubview(Print.control("Next board · " + next.name) { [weak self] in
            guard let self else { return }
            self.route = next
            self.render()
            self.scroll.setContentOffset(.zero, animated: false)
            self.reveal(self.body)
            UIAccessibility.post(notification: .screenChanged, argument: self.body.arrangedSubviews.first)
        })
        body.addArrangedSubview(Print.link("How do colors count?") { [weak self] in self?.explainStamps() })
    }
}

private final class StampPage: WalkPage {
    let quest: ColorQuest
    private var limit = 8
    init(_ quest: ColorQuest) {
        self.quest = quest
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }

    private func render() {
        clear()
        header(quest.name)
        if book.failed {
            body.addArrangedSubview(bookUnavailable { [weak self] in self?.render() })
            return
        }
        let hits = StreetStamps(book.walks).matches[quest.name] ?? []
        let walk = book.freeWalk(for: quest.target)
        body.addArrangedSubview(Print.swatch(quest.target, name: hits.isEmpty ? "Find this color" : "Collected"))
        body.addArrangedSubview(Print.text(quest.clue, size: 23, weight: .bold))
        let start = walk.finds.isEmpty ? "Start free walk" : "Continue · \(walk.finds.count) of 3"
        body.addArrangedSubview(Print.button(start, orange: true) { [weak self] in self?.hunt(walk.quest.target) })
        if hits.isEmpty {
            body.addArrangedSubview(emptyState("No matches yet",
                "One close match fills this square. Three finds on a walk make a card.", art: "MatchPair", layout: .section))
            return
        }
        body.addArrangedSubview(Print.text("Your matches", size: 25, weight: .black))
        for hit in hits.prefix(limit) {
            let place = hit.walk.city.isEmpty ? hit.walk.quest.name : hit.walk.city
            let view = Print.art(book.preview(hit.find, pixels: 680), ratio: 0.55, label: place)
            body.addArrangedSubview(view)
            body.addArrangedSubview(Print.swatch(hit.find.shade))
            body.addArrangedSubview(Print.control("Open \(place) · \(hit.walk.quest.day)") { [weak self] in
                self?.push(CardPage(hit.walk))
            })
        }
        if hits.count > limit {
            body.addArrangedSubview(Print.control("More photos") { [weak self] in
                guard let self else { return }
                self.limit += 8
                self.render()
            })
        }
    }
}
