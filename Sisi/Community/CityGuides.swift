import UIKit

private struct CityGuide {
    let name: String
    let city: String
    let room: Station
    let portrait: String
    let focus: CGFloat
    let credit: String
    let story: String
    let colorPhoto: String
    let clues: String

    static let all: [CityGuide] = [
        .init(name: "Rin", city: "Osaka", room: .blue,
              portrait: "blue-bokeh.jpg", focus: 0.24, credit: "Jobert Enamno",
              story: "I take the long way home past the aquarium. The whole block turns mint when the lights come on.",
              colorPhoto: "mist-halo.jpg", clues: "Look for mint in a window, a tiled wall and a reflection."),
        .init(name: "Micah", city: "Chicago", room: .blue,
              portrait: "sofa-wave.jpg", focus: 0.32, credit: "ANTONI SHKRABA production",
              story: "I keep a folder of blurry pictures from the train. My favorite one is just a purple streak.",
              colorPhoto: "purple-crossing.jpg", clues: "Catch violet in a sign, a shadow and something moving."),
        .init(name: "Zola", city: "London", room: .blue,
              portrait: "neon-camera.jpg", focus: 0.22, credit: "PNW Production",
              story: "My first camera had a light leak. I still put the brightest shop sign just outside the frame.",
              colorPhoto: "neon-jade.jpg", clues: "Find a green glow on glass, metal and pavement."),
        .init(name: "Bea", city: "Lisbon", room: .blue,
              portrait: "street-camera.jpg", focus: 0.32, credit: "Matheus Bertelli",
              story: "I photograph old cafés at closing time. A single bulb can make the whole counter look like honey.",
              colorPhoto: "counter-lamp.jpg", clues: "Frame amber in a doorway, a lampshade and a wooden chair."),

        .init(name: "Lan", city: "Taipei", room: .market,
              portrait: "choosing-citrus.jpg", focus: 0.12, credit: "Greta Hoffman",
              story: "I peel fruit in one long spiral. My camera roll is full of the curls I leave on the kitchen table.",
              colorPhoto: "lemon-row.jpg", clues: "Find lemon yellow in a fruit, a price tag and a shop awning."),
        .init(name: "Dani", city: "Montréal", room: .market,
              portrait: "orange-counter.jpg", focus: 0.4, credit: "Kampus Production",
              story: "My apron has a pocket just big enough for a film camera. I get one shot before the first customer.",
              colorPhoto: "grape-row.jpg", clues: "Look for fresh green in a crate, a bunch of leaves and a painted door."),
        .init(name: "Alma", city: "Valencia", room: .market,
              portrait: "orange-stall.jpg", focus: 0.35, credit: "Hakim LEVEL",
              story: "I shop with a red canvas bag. On Sundays I try to match it to something at every stall.",
              colorPhoto: "ruby-fruit.jpg", clues: "Collect ruby red on a label, a piece of fruit and a fabric bag."),
        .init(name: "Vera", city: "Helsinki", room: .market,
              portrait: "living-room.jpg", focus: 0.38, credit: "Artem Podrez",
              story: "I buy the crooked flowers nobody takes home. They cast much better shadows on my windowsill.",
              colorPhoto: "pale-flower.jpg", clues: "Look for soft peach in petals, wrapping paper and a sunlit wall."),

        .init(name: "Jules", city: "Vancouver", room: .vinyl,
              portrait: "guitar-at-home.jpg", focus: 0.52, credit: "Artem Podrez",
              story: "Most of my songs start as voice notes on the bus. I take a picture at each stop to remember the tune.",
              colorPhoto: "forest-deck.jpg", clues: "Find deep green on a bench, a street sign and a shaded tree."),
        .init(name: "Nia", city: "Bristol", room: .vinyl,
              portrait: "record-crates.jpg", focus: 0.32, credit: "Zaquia Kadra",
              story: "I let the sleeve pick the record. That’s how I ended up with three albums of trumpet solos.",
              colorPhoto: "red-record.jpg", clues: "Shoot a red circle, a red stripe and a single red letter."),
        .init(name: "Mara", city: "Madrid", room: .vinyl,
              portrait: "window-guitar-14s.jpg", focus: 0.29, credit: "ArtHouse Studio",
              story: "There’s a yellow chair by the window where I practice. It sneaks into nearly every photo of my guitar.",
              colorPhoto: "vinyl-label.jpg", clues: "Find a golden seat, a round sticker and a splash of sunlight."),
        .init(name: "Etta", city: "Atlanta", room: .vinyl,
              portrait: "stage-rose.jpg", focus: 0.4, credit: "Yan Krukau",
              story: "I save a frame for the empty stage after a show. The last light to go out is always violet.",
              colorPhoto: "violet-string.jpg", clues: "Look for dusty violet on a poster, a curtain and a quiet corner."),

        .init(name: "Mai", city: "Sapporo", room: .rain,
              portrait: "rain-cup.jpg", focus: 0.3, credit: "Ron Lach",
              story: "My umbrella is clear so I can watch the leaves collect on top. October makes the best pictures.",
              colorPhoto: "falling-maple.jpg", clues: "Spot maple orange in a leaf, a puddle and a weathered railing."),
        .init(name: "Theo", city: "Manchester", room: .rain,
              portrait: "late-night-mic.jpg", focus: 0.37, credit: "cottonbro studio",
              story: "I record the rain from different bus shelters. The one with the blue roof sounds like a snare drum.",
              colorPhoto: "sign-blue.jpg", clues: "Find rainy blue above you, at eye level and underfoot."),
        .init(name: "Ada", city: "Dublin", room: .rain,
              portrait: "studio-conversation.jpg", focus: 0.36, credit: "George Milton",
              story: "I read poems into a little recorder. Between takes I photograph whatever is on the café table.",
              colorPhoto: "plum-coffee.jpg", clues: "Look for plum in a book cover, a napkin and a shopfront."),
        .init(name: "Inez", city: "Boston", room: .rain,
              portrait: "coffee-for-two.jpg", focus: 0.55, credit: "Tim Douglas",
              story: "My best friend and I meet at the same red table every Friday. We’ve got a year of photos from that one seat.",
              colorPhoto: "rainy-signal.jpg", clues: "Catch red on a café table, a shop sign and a light reflected in glass.")
    ]

    static func inRoom(_ room: Station) -> [CityGuide] {
        all.filter { $0.room == room }
    }
}

extension WalkPage {
    func guidePreview(_ rooms: [Station], excluding covers: [String] = []) -> UIView {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
        let picks = rooms.enumerated().compactMap { index, room -> CityGuide? in
            let group = CityGuide.inRoom(room).filter { !covers.contains($0.portrait) }
            guard !group.isEmpty else { return nil }
            return group[(day + index) % group.count]
        }
        return guideSection(picks, opening: rooms.first ?? .blue)
    }

    func roomGuides(_ room: Station) -> UIView {
        guideSection(CityGuide.inRoom(room), opening: room)
    }

    private func guideSection(_ guides: [CityGuide], opening room: Station) -> UIView {
        let browse = Print.control("See all \(CityGuide.all.count)", ink: ink) { [weak self] in
            self?.push(GuideDirectoryPage(room))
        }
        browse.accessibilityLabel = "Browse all \(CityGuide.all.count) fictional city guides"
        let heading = adaptive([Print.display("City guides", size: 23, color: ink), Print.trailing(browse)],
                               minimum: 130, equal: false)
        let note = Print.text("Try a photo walk with a fictional Sisi guide.", size: 15, color: ink)
        return Print.column([heading, note, guideGrid(guides)], gap: 9)
    }

    fileprivate func guideGrid(_ guides: [CityGuide]) -> UIView {
        let rows = Print.column([], gap: 12)
        for start in stride(from: 0, to: guides.count, by: 2) {
            let pair = guides[start...].prefix(2)
            rows.addArrangedSubview(adaptive(pair.map { guideCard($0) }, minimum: 134))
        }
        return rows
    }

    private func guideCard(_ guide: CityGuide) -> PrintAction {
        let portrait = ProgramCover(guide.portrait, tint: guide.room.theme, focus: guide.focus, pixels: 600)
        portrait.heightAnchor.constraint(equalTo: portrait.widthAnchor, multiplier: 0.95).isActive = true
        let name = Print.display(guide.name, size: 21, color: .ink, design: .serif)
        let city = Print.text(guide.city, size: 15, weight: .medium, color: .ink)
        let caption = Print.inset([name, city], on: guide.room.theme, pad: 11, gap: 2)
        let face = Print.column([portrait, caption], gap: 0)
        let card = PrintAction(face, label: guide.name + ", " + guide.city,
                               detail: "Fictional Sisi guide") { [weak self] in
            self?.push(GuideProfilePage(guide))
        }
        card.accessibilityHint = "Read the story and try a color walk"
        return card
    }
}

private final class GuideDirectoryPage: WalkPage {
    private var selected: Station
    private let choices = Print.column([], gap: 10)

    init(_ room: Station) {
        selected = room
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        header("City guides")
        body.addArrangedSubview(Print.text("Choose a fictional Sisi photographer and try their three-photo walk."))
        body.addArrangedSubview(choices)
        body.addArrangedSubview(ProgramPhoto.retryRow(ink: ink))
        showGuides()
    }

    private func showGuides() {
        choices.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let themes: [(Station, String)] = [(.blue, "Night"), (.market, "Market"), (.vinyl, "Music"), (.rain, "Rain")]
        let filters = themes.map { room, name in
            Print.option(name, selected: room == selected) { [weak self] in
                guard let self, self.selected != room else { return }
                self.selected = room
                self.showGuides()
                UIAccessibility.post(notification: .layoutChanged, argument: self.choices.arrangedSubviews.last)
            }
        }
        choices.addArrangedSubview(adaptive(filters, minimum: 68))
        choices.addArrangedSubview(guideGrid(CityGuide.inRoom(selected)))
    }
}

private final class GuideProfilePage: WalkPage {
    private let guide: CityGuide

    init(_ guide: CityGuide) {
        self.guide = guide
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = guide.name
        let cover = ProgramCover(guide.portrait, tint: guide.room.theme, focus: guide.focus,
                                 label: "Illustrative portrait for " + guide.name)
        addCover(cover, showsBack: true)
        let aspect = cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 0.95)
        aspect.priority = .defaultHigh
        let limit = cover.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor,
                                                  multiplier: 0.48)
        limit.priority = UILayoutPriority(990)
        NSLayoutConstraint.activate([aspect, limit, cover.heightAnchor.constraint(greaterThanOrEqualToConstant: 142)])

        let identity = Print.column([
            Print.display(guide.name, size: 34, design: .serif),
            Print.text(guide.city + " · Fictional Sisi guide", size: 16, weight: .bold)
        ], gap: 3)
        body.addArrangedSubview(Print.sideBySide(identity, art: "FieldMap", width: 62))
        body.addArrangedSubview(Print.text("“\(guide.story)”", size: 19))
        guard let prompt = guide.room.photoShelf.first(where: { $0.file == guide.colorPhoto }) else {
            body.addArrangedSubview(Print.text("This walk is unavailable. Choose another city guide."))
            return
        }
        let shade = prompt.shade
        let photo = ProgramPhoto(prompt.file, tint: guide.room.theme, ratio: 0.64, pixels: 960, label: prompt.title)
        let caption = Print.inset([
            Print.display(prompt.title, size: 24, color: shade.foreground),
            Print.text(shade.hex, size: 15, weight: .bold, color: shade.foreground, mono: true),
            Print.text(guide.clues, size: 16, color: shade.foreground)
        ], on: shade.color, pad: 15)
        let brief = Print.column([photo, caption], gap: 0)
        brief.layer.cornerRadius = 16
        brief.layer.cornerCurve = .continuous
        brief.clipsToBounds = true
        body.addArrangedSubview(brief)
        let clue = guide.name + "’s walk · " + guide.clues
        body.addArrangedSubview(Print.button("Try " + guide.name + "’s walk") { [weak self] in
            self?.hunt(shade, clue: clue)
        })
        body.addArrangedSubview(inviteToWalk(shade))
        body.addArrangedSubview(Print.text("Portrait by " + guide.credit + "\nColor photo by " + prompt.author, size: 14))
    }
}
