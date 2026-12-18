import UIKit

private struct Place {
    let key: String
    let name: String
    let walks: [Walk]

    static func list(in walks: [Walk]) -> [Place] {
        let buckets = Dictionary(grouping: walks) { $0.city.lowercased() }
        return buckets.map { key, pages in
            let name = key.isEmpty ? "No city yet" : pages.first?.city ?? key
            return Place(key: key, name: name, walks: pages)
        }.sorted {
            if $0.key.isEmpty != $1.key.isEmpty { return !$0.key.isEmpty }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}

final class CityIndexPage: WalkPage {
    override var stock: UIColor { .streetPaper }
    private var limit = 10

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }

    private func render() {
        clear()
        header("City index")
        if book.failed {
            body.addArrangedSubview(bookUnavailable { [weak self] in self?.render() })
            return
        }
        let places = Place.list(in: book.walks)
        if places.isEmpty {
            let start = Print.control("Today’s walk", ink: .ink, fill: .lemonade) { [weak self] in self?.openToday() }
            body.addArrangedSubview(emptyState("Your first city",
                "Save a photo on a walk, then add a city name to the card in My book.", art: "Town", action: start))
            return
        }
        let intro = Print.column([Print.display("Where you walked", size: 31, design: .serif),
                                  Print.text("Grouped by the names you wrote on your cards.", size: 16)])
        body.addArrangedSubview(Print.sideBySide(intro, art: "Town"))
        for place in places.prefix(limit) {
            let photos = place.walks.flatMap(\.finds)
            let samples = photos.prefix(3).map { find -> UIView in
                let view = Print.art(book.preview(find, pixels: 460), ratio: 0.82)
                view.backgroundColor = find.shade.color
                return view
            }
            let info = "\(place.walks.count) walks   ·   \(photos.count) finds"
            let title = Print.display(place.name, size: 26, color: .ink)
            let summary = Print.text(info, size: 15, weight: .bold, color: .ink, mono: true)
            let contents = Print.inset([title, summary], on: .cornflower, pad: 12, gap: 4)
            let face = Print.column([Print.row(samples, gap: 3), contents], gap: 0)
            body.addArrangedSubview(PrintAction(face, label: place.name, detail: info) { [weak self] in
                self?.push(PhotoRollPage(city: place.key))
            })
        }
        if places.count > limit {
            body.addArrangedSubview(Print.control("More cities") { [weak self] in
                self?.limit += 10
                self?.render()
            })
        }
    }
}

final class PhotoRollPage: WalkPage {
    private let city: String?
    private var items: [(walk: Walk, find: Find)] = []
    private var position = 0
    private let plate = Print.column([], gap: 14)

    init(city: String? = nil) {
        self.city = city
        super.init(nibName: nil, bundle: nil)
        dark = true
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        header(city == nil ? "Photo roll" : "City collection")
        body.addArrangedSubview(plate)
        for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(turn(_:)))
            swipe.direction = direction
            if let back = navigationController?.interactivePopGestureRecognizer { swipe.require(toFail: back) }
            plate.addGestureRecognizer(swipe)
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadPhotos()
    }

    private func reloadPhotos() {
        let id = items.indices.contains(position) ? items[position].find.id : nil
        items = book.walks.filter { city == nil || $0.city.lowercased() == city }
            .flatMap { walk in walk.finds.reversed().map { (walk: walk, find: $0) } }
        position = items.firstIndex { $0.find.id == id } ?? min(position, max(0, items.count - 1))
        render()
    }

    @objc private func turn(_ swipe: UISwipeGestureRecognizer) {
        move(swipe.direction == .left ? 1 : -1)
    }

    private func move(_ step: Int) {
        guard items.indices.contains(position + step) else { return }
        position += step
        render()
        reveal(plate)
        scroll.setContentOffset(.zero, animated: false)
        UIAccessibility.post(notification: .layoutChanged, argument: plate.arrangedSubviews.first)
    }

    private func render() {
        plate.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if book.failed {
            plate.addArrangedSubview(bookUnavailable { [weak self] in self?.reloadPhotos() })
            return
        }
        guard items.indices.contains(position) else {
            let back = Print.control(city == nil ? "Back to My book" : "Back to cities", ink: .ink, fill: .cornflower) { [weak self] in
                self?.pop()
            }
            plate.addArrangedSubview(emptyState("No photos here",
                city == nil ? "Photos you save on walks will appear here." : "This collection has no photos. Check the city names on your cards.",
                art: "FilmRoll", action: back))
            return
        }
        let (walk, find) = items[position]
        let title = walk.city.isEmpty ? walk.quest.name : walk.city
        let count = "\(position + 1) / \(items.count)"
        let image = book.preview(find, pixels: 1600)
        let printView = Print.art(image, ratio: 0.94, label: "\(title), \(count), \(find.shade.hex)", fit: true)
        if image == nil {
            plate.addArrangedSubview(Print.text("This photo is unavailable.", color: .paper))
        } else {
            plate.addArrangedSubview(printView)
        }
        let name = Print.display(title, size: 32, color: find.shade.foreground, design: .serif)
        let label = Print.text("\(walk.quest.day)    \(find.shade.hex)", size: 15, weight: .bold,
                               color: find.shade.foreground, mono: true)
        plate.addArrangedSubview(Print.inset([name, label], on: find.shade.color, pad: 14))
        let back = Print.control("Previous", ink: .paper) { [weak self] in self?.move(-1) }
        let next = Print.control("Next", ink: .paper) { [weak self] in self?.move(1) }
        back.isEnabled = position > 0
        next.isEnabled = position + 1 < items.count
        let page = Print.text(count, size: 15, weight: .bold, color: .paper, mono: true)
        page.textAlignment = .center
        plate.addArrangedSubview(adaptive([back, page, next], minimum: 87))
        plate.addArrangedSubview(Print.button("Open color card", orange: true) { [weak self] in
            self?.push(CardPage(walk))
        })
        plate.addArrangedSubview(Print.control("Hunt \(find.shade.hex)", ink: .paper) { [weak self] in
            self?.hunt(find.shade)
        })
    }
}
