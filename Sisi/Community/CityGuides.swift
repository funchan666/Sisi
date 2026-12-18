import UIKit

struct CityGuide {
    let id: String
    let name: String
    let city: String
    let room: Station
    let portrait: String
    let focus: CGFloat
    let credit: String
    let story: String
    let colorPhoto: String
    let clues: String
    let framing: String
    let light: String

    static let all: [CityGuide] = [
        .init(id: "rin", name: "Rin", city: "Osaka", room: .blue,
              portrait: "blue-bokeh.jpg", focus: 0.24, credit: "Jobert Enamno",
              story: "I take the long way home past the aquarium. The whole block turns mint when the lights come on.",
              colorPhoto: "mist-halo.jpg", clues: "Look for mint in a window, a tiled wall and a reflection.",
              framing: "I put the edge of the window through the middle of the frame. It gives me one real street and one reflected street.",
              light: "Try the last few minutes of blue sky. Tap the mint glow and lower the exposure until the color comes back."),
        .init(id: "micah", name: "Micah", city: "Chicago", room: .blue,
              portrait: "sofa-wave.jpg", focus: 0.32, credit: "ANTONI SHKRABA production",
              story: "I keep a folder of blurry pictures from the train. My favorite one is just a purple streak.",
              colorPhoto: "purple-crossing.jpg", clues: "Catch violet in a sign, a shadow and something moving.",
              framing: "I keep one sharp line, like a window frame, in the corner. It makes the blur outside feel like speed.",
              light: "I wait for a stretch of shadow between two bright signs. That dark gap gives the purple streak somewhere to end."),
        .init(id: "zola", name: "Zola", city: "London", room: .blue,
              portrait: "neon-camera.jpg", focus: 0.22, credit: "PNW Production",
              story: "My first camera had a light leak. I still put the brightest shop sign just outside the frame.",
              colorPhoto: "neon-jade.jpg", clues: "Find a green glow on glass, metal and pavement.",
              framing: "Hide the sign just beyond the edge of the frame. I like leaving the green streak on the pavement as the only clue.",
              light: "Try a shop window from the side. Walk a few steps along the glass and watch where the green gets strongest."),
        .init(id: "bea", name: "Bea", city: "Lisbon", room: .blue,
              portrait: "street-camera.jpg", focus: 0.32, credit: "Matheus Bertelli",
              story: "I photograph old cafés at closing time. A single bulb can make the whole counter look like honey.",
              colorPhoto: "counter-lamp.jpg", clues: "Frame amber in a doorway, a lampshade and a wooden chair.",
              framing: "I shoot through the doorway and keep a little of the dark doorframe. It makes a narrow counter feel deeper.",
              light: "I wait for the street to turn blue. The café lamps look warmer against it without any extra editing."),

        .init(id: "lan", name: "Lan", city: "Taipei", room: .market,
              portrait: "choosing-citrus.jpg", focus: 0.12, credit: "Greta Hoffman",
              story: "I peel fruit in one long spiral. My camera roll is full of the curls I leave on the kitchen table.",
              colorPhoto: "lemon-row.jpg", clues: "Find lemon yellow in a fruit, a price tag and a shop awning.",
              framing: "I get close enough to see the pores in the peel, then follow the curve all the way to a corner.",
              light: "Try a table beside a window. Turn the fruit until the peel casts a thin, curved shadow."),
        .init(id: "dani", name: "Dani", city: "Montréal", room: .market,
              portrait: "orange-counter.jpg", focus: 0.4, credit: "Kampus Production",
              story: "My apron has a pocket just big enough for a film camera. I get one shot before the first customer.",
              colorPhoto: "grape-row.jpg", clues: "Look for fresh green in a crate, a bunch of leaves and a painted door.",
              framing: "I line up the slats of a crate with the edge of the photo. A single bunch of grapes breaking that line is enough.",
              light: "Try the edge of a market awning. I turn the crate toward the open sky until each grape catches a small highlight."),
        .init(id: "alma", name: "Alma", city: "Valencia", room: .market,
              portrait: "orange-stall.jpg", focus: 0.35, credit: "Hakim LEVEL",
              story: "I shop with a red canvas bag. On Sundays I try to match it to something at every stall.",
              colorPhoto: "ruby-fruit.jpg", clues: "Collect ruby red on a label, a piece of fruit and a fabric bag.",
              framing: "I look for two small patches of red at opposite corners. A bag and a price tag can pull the whole shot together.",
              light: "Direct sun can wash the detail out of red fruit. I step under a stall canopy and tap the brightest berry."),
        .init(id: "vera", name: "Vera", city: "Helsinki", room: .market,
              portrait: "living-room.jpg", focus: 0.38, credit: "Artem Podrez",
              story: "I buy the crooked flowers nobody takes home. They cast much better shadows on my windowsill.",
              colorPhoto: "pale-flower.jpg", clues: "Look for soft peach in petals, wrapping paper and a sunlit wall.",
              framing: "I leave more space on the side the flower leans toward. A bent stem makes a lovely diagonal.",
              light: "For a crisp shadow, move the flower close to a sunny wall. Pull it away for a softer outline."),

        .init(id: "jules", name: "Jules", city: "Vancouver", room: .vinyl,
              portrait: "guitar-at-home.jpg", focus: 0.52, credit: "Artem Podrez",
              story: "Most of my songs start as voice notes on the bus. I take a picture at each stop to remember the tune.",
              colorPhoto: "forest-deck.jpg", clues: "Find deep green on a bench, a street sign and a shaded tree.",
              framing: "I use the same corner of the bus window in every shot. Later the edges line up like frames in a film.",
              light: "I wait until the bus stops in shade. The deep greens outside show up more clearly when the glass has less glare."),
        .init(id: "nia", name: "Nia", city: "Bristol", room: .vinyl,
              portrait: "record-crates.jpg", focus: 0.32, credit: "Zaquia Kadra",
              story: "I let the sleeve pick the record. That’s how I ended up with three albums of trumpet solos.",
              colorPhoto: "red-record.jpg", clues: "Shoot a red circle, a red stripe and a single red letter.",
              framing: "I frame a red circle so it almost touches two sides of the photo. Then I try a second shot with half the circle missing.",
              light: "A record sleeve picks up every overhead light. I tilt it toward the window just until the white glare disappears."),
        .init(id: "mara", name: "Mara", city: "Madrid", room: .vinyl,
              portrait: "window-guitar-14s.jpg", focus: 0.29, credit: "ArtHouse Studio",
              story: "There’s a yellow chair by the window where I practice. It sneaks into nearly every photo of my guitar.",
              colorPhoto: "vinyl-label.jpg", clues: "Find a golden seat, a round sticker and a splash of sunlight.",
              framing: "I put the chair low in the frame and leave room for its shadow. Sometimes the shadow is my favorite part.",
              light: "Late afternoon light stretches across the seat. I meter on the yellow patch so the wood grain stays visible."),
        .init(id: "etta", name: "Etta", city: "Atlanta", room: .vinyl,
              portrait: "stage-rose.jpg", focus: 0.4, credit: "Yan Krukau",
              story: "I save a frame for the empty stage after a show. The last light to go out is always violet.",
              colorPhoto: "violet-string.jpg", clues: "Look for dusty violet on a poster, a curtain and a quiet corner.",
              framing: "I let the curtain take up one side. A coil of cable on the empty floor tells the rest of the story.",
              light: "I tap the violet pool of light and darken the shot a little. The shadows can go completely black."),

        .init(id: "mai", name: "Mai", city: "Sapporo", room: .rain,
              portrait: "rain-cup.jpg", focus: 0.3, credit: "Ron Lach",
              story: "My umbrella is clear so I can watch the leaves collect on top. October makes the best pictures.",
              colorPhoto: "falling-maple.jpg", clues: "Spot maple orange in a leaf, a puddle and a weathered railing.",
              framing: "I look straight up through the umbrella. Its ribs draw your eye to a single leaf.",
              light: "When the sky is bright, I tap the leaf and lift the exposure a touch until its veins show."),
        .init(id: "theo", name: "Theo", city: "Manchester", room: .rain,
              portrait: "late-night-mic.jpg", focus: 0.37, credit: "cottonbro studio",
              story: "I record the rain from different bus shelters. The one with the blue roof sounds like a snare drum.",
              colorPhoto: "sign-blue.jpg", clues: "Find rainy blue above you, at eye level and underfoot.",
              framing: "I line up the roof of the shelter with a blue strip on a building across the road. It looks like one long line.",
              light: "Try a cloudy afternoon. I turn away from bright gaps in the sky so the wet blue paint keeps its color."),
        .init(id: "ada", name: "Ada", city: "Dublin", room: .rain,
              portrait: "studio-conversation.jpg", focus: 0.36, credit: "George Milton",
              story: "I read poems into a little recorder. Between takes I photograph whatever is on the café table.",
              colorPhoto: "plum-coffee.jpg", clues: "Look for plum in a book cover, a napkin and a shopfront.",
              framing: "I crop the table down to the corner of a book, a fold in a napkin and the rim of a cup.",
              light: "I sit beside the window and put the cup on the far side of the book. Its soft shadow deepens the plum color."),
        .init(id: "inez", name: "Inez", city: "Boston", room: .rain,
              portrait: "coffee-for-two.jpg", focus: 0.55, credit: "Tim Douglas",
              story: "My best friend and I meet at the same red table every Friday. We’ve got a year of photos from that one seat.",
              colorPhoto: "rainy-signal.jpg", clues: "Catch red on a café table, a shop sign and a light reflected in glass.",
              framing: "I keep the curve of the red table in the bottom of each photo. The changing street above it tells me the season.",
              light: "Right after rain, I face the window at an angle. The red signs outside start to overlap with the table inside.")
    ]
}

private extension ColorBook {
    func guideBlocks(for account: UUID) throws -> Set<String> {
        guard owner == account.uuidString else { throw WalkError.unavailable }
        return try log().blockedGuideIDs ?? []
    }

    func setGuide(_ guide: CityGuide, blocked: Bool, account: UUID) throws {
        guard owner == account.uuidString else { throw WalkError.unavailable }
        try updateLog { log in
            var ids = log.blockedGuideIDs ?? []
            if blocked {
                ids.insert(guide.id)
                log.followedGuideIDs?.remove(guide.id)
            } else { ids.remove(guide.id) }
            log.blockedGuideIDs = ids
        }
    }
}

extension WalkPage {
    func followedGuideList() -> UIView? {
        guard let account = cloud.user, book.owner == account.uuidString else { return nil }
        guard let prefs = try? book.log() else { return guidesUnavailable() }
        let following = prefs.followedGuideIDs ?? []
        let blocked = prefs.blockedGuideIDs ?? []
        let guides = CityGuide.all.filter { following.contains($0.id) && !blocked.contains($0.id) }
        guard !guides.isEmpty else { return nil }
        return Print.column([Print.display("Guides you follow", size: 22, color: ink),
                             Print.text("Fictional Sisi guides", size: 15, color: ink),
                             guideGrid(guides), ProgramPhoto.retryRow(ink: ink)], gap: 10)
    }

    fileprivate func visibleGuides() -> [CityGuide]? {
        guard let owner = cloud.user, let ids = try? book.guideBlocks(for: owner) else { return nil }
        return CityGuide.all.filter { !ids.contains($0.id) }
    }

    fileprivate func guidesUnavailable() -> UIView {
        Print.text("Can’t read your guide preferences. Reopen My book and try again.", size: 15, color: ink)
    }

    fileprivate func emptyGuideGroup() -> UIView {
        let manage = Print.control("Manage blocked guides", ink: ink) { [weak self] in
            self?.push(BlockedPage())
        }
        return Print.column([Print.text("No visible guides in this group.", size: 15, color: ink), manage], gap: 6)
    }

    func guidePreview(_ rooms: [Station], excluding covers: [String] = []) -> UIView {
        guard let visible = visibleGuides() else { return guidesUnavailable() }
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
        let picks = rooms.enumerated().compactMap { index, room -> CityGuide? in
            let available = visible.filter { $0.room == room }
            let fresh = available.filter { !covers.contains($0.portrait) }
            let group = fresh.isEmpty ? available : fresh
            guard !group.isEmpty else { return nil }
            return group[(day + index) % group.count]
        }
        let shown = picks.isEmpty ? Array(visible.prefix(2)) : picks
        return guideSection(shown, total: visible.count, opening: shown.first?.room ?? .blue)
    }

    func roomGuides(_ room: Station) -> UIView {
        guard let visible = visibleGuides() else { return guidesUnavailable() }
        return guideSection(visible.filter { $0.room == room }, total: visible.count, opening: room)
    }

    private func guideSection(_ guides: [CityGuide], total: Int, opening room: Station) -> UIView {
        guard total > 0 else {
            let empty = UIView()
            empty.isHidden = true
            return empty
        }
        let browse = Print.control("See all \(total)", ink: ink) { [weak self] in
            self?.push(GuideDirectoryPage(room))
        }
        browse.accessibilityLabel = "Browse all \(total) fictional city guides"
        let heading = adaptive([Print.display("City guides", size: 23, color: ink), Print.trailing(browse)],
                               minimum: 130, equal: false)
        let note = Print.text("Try a photo walk with a fictional Sisi guide.", size: 15, color: ink)
        return Print.column([heading, note, guideGrid(guides)], gap: 9)
    }

    fileprivate func guideGrid(_ guides: [CityGuide]) -> UIView {
        guard !guides.isEmpty else { return emptyGuideGroup() }
        let rows = Print.column([], gap: 12)
        for start in stride(from: 0, to: guides.count, by: 2) {
            let pair = guides[start...].prefix(2)
            rows.addArrangedSubview(adaptive(pair.map { guideCard($0, single: pair.count == 1) }, minimum: 134))
        }
        return rows
    }

    private func guideCard(_ guide: CityGuide, single: Bool) -> PrintAction {
        let portrait = ProgramCover(guide.portrait, tint: guide.room.theme, focus: guide.focus, pixels: 600)
        portrait.heightAnchor.constraint(equalTo: portrait.widthAnchor, multiplier: 0.95).isActive = true
        let name = Print.display(guide.name, size: 21, color: .ink, design: .serif)
        let city = Print.text(guide.city, size: 15, weight: .medium, color: .ink)
        let caption = Print.inset([name, city], on: guide.room.theme, pad: 11, gap: 2)
        let face: UIStackView
        if single {
            let size = portrait.widthAnchor.constraint(equalToConstant: 96)
            size.priority = UILayoutPriority(765)
            size.isActive = true
            face = Print.row([portrait, caption], gap: 0, equal: false)
            face.alignment = .center
            face.backgroundColor = guide.room.theme
            portrait.widthAnchor.constraint(lessThanOrEqualTo: face.widthAnchor, multiplier: 0.34).isActive = true
        } else {
            face = Print.column([portrait, caption], gap: 0)
        }
        let card = PrintAction(face, label: guide.name + ", " + guide.city,
                               detail: "Fictional Sisi guide") { [weak self] in
            guard let self, let owner = self.cloud.user, let ids = try? self.book.guideBlocks(for: owner),
                  !ids.contains(guide.id) else { return }
            self.push(GuideProfilePage(guide, owner: owner))
        }
        card.accessibilityHint = "Open the profile to follow, ask photo questions or try a color walk"
        return card
    }
}

extension BlockedPage {
    func blockedGuides(for owner: UUID) -> UIView? {
        guard let ids = try? book.guideBlocks(for: owner) else { return guidesUnavailable() }
        let hidden = CityGuide.all.filter { ids.contains($0.id) }
        guard !hidden.isEmpty else { return nil }
        let section = Print.column([Print.display("Blocked guides", size: 22)], gap: 12)
        for guide in hidden {
            let label = Print.column([
                Print.text(guide.name, size: 18, weight: .heavy),
                Print.text(guide.city + " · Sisi guide", size: 15)
            ], gap: 3)
            let unblock = Print.control("Unblock", ink: .ink, fill: .spearmint) { [weak self] in
                guard let self, self.cloud.user == owner else { return }
                self.notice("Unblock " + guide.name + "?", "This guide can appear in City, Find friends and Rooms again.",
                            confirm: "Unblock") { [weak self] in
                    guard let self, self.cloud.user == owner else { return }
                    do {
                        try self.book.setGuide(guide, blocked: false, account: owner)
                        self.refresh()
                        UIAccessibility.post(notification: .announcement, argument: guide.name + " unblocked")
                    } catch {
                        self.notice("Couldn’t unblock guide", "Your list hasn’t changed. Try again.")
                    }
                }
            }
            unblock.accessibilityLabel = "Unblock guide " + guide.name
            section.addArrangedSubview(adaptive([label, unblock], minimum: 130))
        }
        return section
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
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        showGuides()
    }

    private func showGuides() {
        choices.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let visible = visibleGuides() else {
            choices.addArrangedSubview(guidesUnavailable())
            return
        }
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
        choices.addArrangedSubview(guideGrid(visible.filter { $0.room == selected }))
    }
}

private final class GuideProfilePage: WalkPage {
    private let guide: CityGuide
    private let owner: UUID
    private let interactions = Print.column([], gap: 8)
    private let controls = Print.column([], gap: 0)
    private weak var askButton: UIButton?
    private let questions = Print.column([], gap: 10)
    private let exchange = Print.column([], gap: 6)

    init(_ guide: CityGuide, owner: UUID) {
        self.guide = guide
        self.owner = owner
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = guide.name
        let cover = ProgramCover(guide.portrait, tint: guide.room.theme, focus: guide.focus,
                                 label: "Illustrative portrait for " + guide.name)
        addCover(cover, showsBack: true)
        let aspect = cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 0.79)
        aspect.priority = .defaultHigh
        let limit = cover.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor,
                                                  multiplier: 0.38)
        limit.priority = UILayoutPriority(990)
        NSLayoutConstraint.activate([aspect, limit, cover.heightAnchor.constraint(greaterThanOrEqualToConstant: 142)])

        let identity = Print.column([
            Print.display(guide.name, size: 34, design: .serif),
            Print.text(guide.city + " · Fictional Sisi guide", size: 16, weight: .bold)
        ], gap: 3)
        body.addArrangedSubview(Print.sideBySide(identity, art: "FieldMap", width: 62))
        let prompt = guide.room.photoShelf.first { $0.file == guide.colorPhoto }
        interactions.addArrangedSubview(controls)
        let hint = "Message opens free photo Q&A. Voice and video let you check your mic and camera privately."
        interactions.addArrangedSubview(Print.text(hint, size: 15, color: .printInk.withAlphaComponent(0.82)))
        body.addArrangedSubview(interactions)
        makeQuestions()
        body.addArrangedSubview(Print.text("“\(guide.story)”", size: 19))
        guard let prompt else {
            body.addArrangedSubview(Print.text("This walk is unavailable. Choose another city guide."))
            return
        }
        let shade = prompt.shade
        let invite = inviteToWalk(shade)
        invite.accessibilityHint = "Choose a friend and review this color invitation"
        body.addArrangedSubview(invite)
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
            guard let self, self.cloud.user == self.owner else { return }
            self.hunt(shade, clue: clue)
        })
        body.addArrangedSubview(Print.text("Portrait by " + guide.credit + "\nColor photo by " + prompt.author, size: 14))
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        guard cloud.user == owner, book.owner == owner.uuidString, let prefs = try? book.log(),
              prefs.blockedGuideIDs?.contains(guide.id) != true else {
            clear()
            header("Guide unavailable")
            body.addArrangedSubview(Print.text("Go back to choose another guide."))
            return
        }
        renderControls(following: prefs.followedGuideIDs?.contains(guide.id) == true)
    }

    private func renderControls(following: Bool) {
        let follow = Print.quickLink(following ? "Following" : "Follow", art: "Walker",
                                     on: following ? .lilac : .lemonade) { [weak self] in
            guard let self, self.cloud.user == self.owner else { return }
            if following {
                self.notice("Unfollow " + self.guide.name + "?", "Remove this guide from Me → Following.",
                            confirm: "Unfollow") { [weak self] in self?.followGuide(false) }
            } else { self.followGuide(true) }
        }
        if following { follow.accessibilityTraits.insert(.selected) }
        follow.accessibilityHint = following ? "Unfollow this guide" : "Save this guide in Me, Following"
        let message = Print.quickLink("Message", art: "Mailbox", on: .petal) { [weak self] in
            self?.toggleQuestions()
        }
        message.accessibilityHint = "Show or hide free photo questions and prewritten tips"
        message.accessibilityValue = questions.superview == nil ? "Collapsed" : "Expanded"
        askButton = message
        let actions = profileActions(name: guide.name, follow: follow, message: message, call: { [weak self] kind in
            guard let self, self.cloud.user == self.owner else { return }
            self.push(CallPage(.guide(self.guide), kind: kind))
        }, report: { [weak self] in self?.reportGuide() },
           block: { [weak self] in self?.blockGuide() })
        controls.arrangedSubviews.forEach { $0.removeFromSuperview() }
        controls.addArrangedSubview(actions)
    }

    private func followGuide(_ following: Bool) {
        guard cloud.user == owner, book.owner == owner.uuidString else { return }
        do {
            let prefs = try book.updateLog { log in
                var ids = log.followedGuideIDs ?? []
                if following && log.blockedGuideIDs?.contains(guide.id) != true { ids.insert(guide.id) }
                else { ids.remove(guide.id) }
                log.followedGuideIDs = ids
            }
            let saved = prefs.followedGuideIDs?.contains(guide.id) == true
            renderControls(following: saved)
            UIAccessibility.post(notification: .announcement, argument: (saved ? "Following " : "Unfollowed ") + guide.name)
        } catch {
            notice("Couldn’t update Following", "Your list hasn’t changed. Try again.")
        }
    }

    private func makeQuestions() {
        questions.addArrangedSubview(Print.display("Free photo Q&A", size: 22))
        questions.addArrangedSubview(Print.text("Prewritten tips for " + guide.name + "’s photo walk.", size: 15))
        questions.addArrangedSubview(exchange)
        let prompts = [("What should I photograph?", guide.clues),
                       ("How would you frame it?", guide.framing),
                       ("What light works best?", guide.light)]
        for (question, reply) in prompts {
            let row = Print.column([], gap: 0)
            let option = Print.control(question) { [weak self, weak row] in
                guard let self, let row, row.superview === self.questions, self.cloud.user == self.owner else { return }
                row.removeFromSuperview()
                self.showTip(question, reply: reply)
            }
            row.addArrangedSubview(option)
            questions.addArrangedSubview(row)
        }
        questions.addArrangedSubview(Print.control("Close Q&A") { [weak self] in self?.toggleQuestions() })
    }

    private func toggleQuestions() {
        guard cloud.user == owner else { return }
        let opening = questions.superview == nil
        if opening {
            interactions.addArrangedSubview(questions)
        } else {
            questions.removeFromSuperview()
        }
        askButton?.accessibilityValue = opening ? "Expanded" : "Collapsed"
        view.layoutIfNeeded()
        let target = opening ? questions : interactions
        scrollToHeading(target, animated: !UIAccessibility.isReduceMotionEnabled)
        UIAccessibility.post(notification: .layoutChanged, argument: target.arrangedSubviews.first)
    }

    private func showTip(_ question: String, reply: String) {
        guard cloud.user == owner else { return }
        let prompt = Print.inset([Print.text(question, weight: .semibold, color: .paper)], on: .indigoPrint, pad: 12)
        let answer = Print.inset([
            Print.text(guide.name + " · Sisi guide", size: 14, weight: .bold, color: .ink),
            Print.text(reply, color: .ink)
        ], on: guide.room.theme, pad: 12)
        for bubble in [prompt, answer] {
            bubble.layer.cornerCurve = .continuous
            bubble.layer.cornerRadius = 14
        }
        let outgoing = Print.column([prompt], gap: 0)
        outgoing.alignment = .trailing
        let turn = Print.column([outgoing, answer], gap: 6)
        exchange.addArrangedSubview(turn)
        view.layoutIfNeeded()
        scrollToHeading(turn, animated: !UIAccessibility.isReduceMotionEnabled)
        UIAccessibility.post(notification: .layoutChanged, argument: answer.arrangedSubviews.last)
    }

    private func blockGuide() {
        guard cloud.user == owner else { return }
        notice("Block " + guide.name + "?",
               "Unfollow this guide and hide them in City, Find friends and Rooms. You can unblock them in Me → Blocked people.",
               confirm: "Block") { [weak self] in
            guard let self, self.cloud.user == self.owner else { return }
            do {
                try self.book.setGuide(self.guide, blocked: true, account: self.owner)
                self.pop()
                UIAccessibility.post(notification: .announcement, argument: self.guide.name + " blocked")
            } catch {
                self.notice("Couldn’t block guide", "Your list hasn’t changed. Try again.")
            }
        }
    }

    private func reportGuide() {
        guard cloud.user == owner else { return }
        let subject = "Sisi guide report – " + guide.name + " (" + guide.city + ")"
        notice("Report " + guide.name + "?", "Describe the issue in an email to " + SitePage.support +
               ". Review the email and tap Send to submit it.", confirm: "Write email") { [weak self] in
            guard let self, self.cloud.user == self.owner else { return }
            var mail = URLComponents()
            mail.scheme = "mailto"
            mail.path = SitePage.support
            mail.queryItems = [URLQueryItem(name: "subject", value: subject)]
            guard let url = mail.url else { self.showSupportEmail(subject); return }
            UIApplication.shared.open(url, options: [:]) { [weak self] opened in
                if !opened { self?.showSupportEmail(subject) }
            }
        }
    }

    private func showSupportEmail(_ subject: String) {
        notice("Email unavailable", "Send your report to \(SitePage.support) with the subject “\(subject)”.",
               confirm: "Copy email") { UIPasteboard.general.string = SitePage.support }
    }
}
