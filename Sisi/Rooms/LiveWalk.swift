import UIKit
import AVFoundation

enum LiveWalk: String, CaseIterable {
    case neon, bloom, cafe

    var name: String {
        switch self {
        case .neon: return "Neon Pulse"
        case .bloom: return "Sunroom"
        case .cafe: return "Vinyl Glow"
        }
    }

    var invitation: String { "Watch \(name) with me · Sisi Live chat" }
    var topic: String {
        switch self {
        case .neon: return "Chaos"
        case .bloom: return "Magic"
        case .cafe: return "Mystery"
        }
    }

    var prompt: String {
        switch self {
        case .neon: return "An ordinary night goes off script."
        case .bloom: return "Impossible things before breakfast."
        case .cafe: return "There’s a secret in every song."
        }
    }

    var scenes: [PartyScene] {
        switch self {
        case .neon: return [
            PartyScene("The lights cut out. Who stole the show?", ("A pigeon", "A pigeon takes a bow. The crowd asks for an encore."), ("My ex", "Your ex starts a slow clap. Nobody joins in."), ("A hologram", "The hologram freezes in the middle of a wink.")),
            PartyScene("The DJ hands you the mic. You…", ("Sing", "One note in, the ceiling starts singing harmony."), ("Confess", "You confess to stealing the disco ball. It blinks."), ("Vanish", "There’s a puff of smoke. Only your shoes remain.")),
            PartyScene("The dance floor is moving. Where to?", ("Orbit", "Gravity clocks out. Everyone nails the moonwalk."), ("The past", "It’s 1999. Someone hands you a glittery pager."), ("Next door", "You slide into a wedding and catch the bouquet.")),
            PartyScene("Your shadow starts dancing. What now?", ("Battle", "Your shadow wins. It already knew your moves."), ("Duet", "You both take a bow. There are three shadows."), ("Run", "You bolt. Your shadow stays for one more song.")),
            PartyScene("An unmarked door opens onto the stage…", ("Open it", "Behind it is the same party, ten minutes ahead."), ("Knock", "It knocks back in perfect time with the beat."), ("Hide", "The door follows you. It’s terribly shy too.")),
            PartyScene("Everyone suddenly swaps voices with…", ("A cat", "Six hundred cats hit the high note together."), ("A robot", "The DJ reboots mid-chorus. Nobody notices."), ("A crush", "Your crush uses your voice to ask you out."))
        ]
        case .bloom: return [
            PartyScene("She wakes up with one tiny superpower…", ("Rewind", "She rewinds five seconds and saves the last pancake."), ("Float", "She drifts up. Her slippers refuse to join her."), ("Teleport", "She lands inside her own vacation photo.")),
            PartyScene("The mirror leaves a message. It says…", ("Trade?", "Your reflection takes the day off. You’re on mirror duty."), ("Wake up", "Another alarm rings. This time it’s the mirror’s."), ("Smile", "The mirror prints a photo from next Tuesday.")),
            PartyScene("The sun is late. What fills in?", ("Moon", "The moon puts on sunglasses and works a double shift."), ("A lamp", "A tiny lamp gets a standing ovation."), ("Fireflies", "Ten thousand fireflies spell out GOOD MORNING.")),
            PartyScene("Something in the room starts talking…", ("Coffee", "The coffee asks you to wake it up first."), ("Flowers", "The flowers know every secret in the building."), ("Pillow", "The pillow demands five more minutes.")),
            PartyScene("A cloud drifts through the window…", ("Hug it", "The cloud blushes and turns the room pink."), ("Ride it", "The cloud drops you at the top of a rainbow."), ("Name it", "You call it Dot. Three more clouds answer.")),
            PartyScene("The day is stuck on repeat. To escape…", ("Dance", "One spin too many and now it’s next month."), ("Nap", "You wake up in somebody else’s dream."), ("Laugh", "The walls laugh too. The spell breaks."))
        ]
        case .cafe: return [
            PartyScene("A hidden track starts with a voice. Whose?", ("Future me", "Future you whispers one word. Duck."), ("The host", "The host reveals a second room behind the record sleeve."), ("A stranger", "The stranger knows exactly what you’ll say next.")),
            PartyScene("The record spins backwards. What changes?", ("Time", "The clock winds back to the very first dance."), ("The lyrics", "The chorus turns into a treasure map."), ("The room", "The ceiling becomes a floor full of tiny footprints.")),
            PartyScene("One sound slips into the mix…", ("A knock", "The same knock comes from inside the headphones."), ("Waves", "A seashell rolls out from under the turntable."), ("A giggle", "Somebody in the album photo is laughing.")),
            PartyScene("There’s a note inside the sleeve. It’s a…", ("Ticket", "It’s a ticket to a concert that ended years ago."), ("Love song", "The last line is still being written."), ("Warning", "It reads: never let the needle reach the middle.")),
            PartyScene("Only one person hears the final verse…", ("The DJ", "The DJ quietly locks the record in a safe."), ("A neighbor", "A neighbor taps out the verse through the wall."), ("You", "You hum it back. A hidden panel slides open.")),
            PartyScene("The needle skips. Something disappears…", ("A memory", "You know every lyric but can’t remember the title."), ("A face", "The singer has vanished from every album cover."), ("A minute", "Every clock in town is sixty seconds fast."))
        ]
        }
    }

    func scene(_ id: Int) -> PartyScene {
        let deck = scenes
        return deck[max(0, id) % deck.count]
    }

    var cover: String { clip.slug + ".jpg" }

    var clip: (slug: String, seconds: Double) {
        switch self {
        case .neon: return ("stage-neon", 29.166667)
        case .bloom: return ("stage-amber", 32.44)
        case .cafe: return ("at-the-turntable", 33.76)
        }
    }

    var sources: (credit: String, pages: [String]) {
        switch self {
        case .neon: return ("RDNE Stock project", ["young-woman-dancing-while-sitting-on-the-floor-8111740", "young-woman-dancing-while-sitting-on-the-floor-8111734"])
        case .bloom: return ("Pavel Danilyuk", ["a-woman-dancing-6446331", "a-woman-dancing-in-her-pajamas-6446328"])
        case .cafe: return ("cottonbro studio", ["woman-listening-on-her-turntable-6875066"])
        }
    }

    var colors: [(name: String, rgb: Int)] {
        switch self {
        case .neon: return [("Disco", 0xFF91B5), ("Violet", 0xB896FF), ("Laser", 0x7BE9FF)]
        case .bloom: return [("Apricot", 0xFFB07D), ("Linen", 0xFFF2D8), ("Sage", 0xA8D8AB)]
        case .cafe: return [("Honey", 0xFFCC65), ("Cherry", 0xFF776C), ("Foam", 0xFFF0DB)]
        }
    }

    @MainActor var accent: UIColor { Shade(rgb: colors[0].rgb).color }
}

enum WalkGift: String, CaseIterable {
    case camera, postcard, trophy
    var price: Int {
        switch self {
        case .camera: return 0
        case .postcard: return 20
        case .trophy: return 60
        }
    }
    var priceLabel: String { price == 0 ? "Free" : "\(price) coins" }
    var art: String {
        switch self {
        case .camera: return "Camera"
        case .postcard: return "InstantPrint"
        case .trophy: return "Prize"
        }
    }
    var name: String {
        switch self {
        case .camera: return "Flash"
        case .postcard: return "Postcard"
        case .trophy: return "Bravo"
        }
    }
}

struct PartyScene {
    struct Option {
        let label: String
        let ending: String
    }
    let question: String
    let options: [Option]

    init(_ question: String, _ first: (String, String), _ second: (String, String), _ third: (String, String)) {
        self.question = question
        options = [first, second, third].map { Option(label: $0.0, ending: $0.1) }
    }
}

struct PartyRound: Decodable, Equatable {
    let id: Int
    let open: Bool
    let choice: Int?
    let votes: [Int]

    var total: Int { votes.reduce(0, +) }

    func stageLabel(remaining: TimeInterval) -> String {
        guard remaining > 0 else { return "SYNCING…" }
        guard open else { return "THE REVEAL" }
        if choice != nil { return "VOTE LOCKED" }
        return remaining <= 5 ? "LAST CALL TO VOTE" : "PICK A TWIST"
    }

    func remaining(at serverTime: TimeInterval) -> TimeInterval? {
        guard id >= 0, serverTime.isFinite, votes.count == 3,
              votes.allSatisfy({ (0...Int(Int32.max)).contains($0) }) else { return nil }
        if let choice, !votes.indices.contains(choice) || votes[choice] == 0 { return nil }
        let elapsed = serverTime - Double(id) * 60
        guard elapsed >= 0, elapsed < 60, open == (elapsed < 45) else { return nil }
        return (open ? 45 : 60) - elapsed
    }

    func result(in scene: PartyScene) -> String {
        guard votes.count == scene.options.count, let best = votes.max(), best > 0 else {
            return "No votes this time. A fresh twist is coming."
        }
        let winners = votes.indices.filter { votes[$0] == best }
        guard winners.count > 1 else { return scene.options[winners[0]].ending }
        return "Tie! " + winners.map { scene.options[$0].ending }.joined(separator: " ")
    }
}

struct WalkAudience: Decodable {
    struct Viewer: Decodable, Equatable {
        let id: UUID
        let name: String
        let avatar: String?
    }
    struct Event: Decodable, Equatable {
        let id, author: UUID
        let name, kind, body: String
        let avatar: String?
        var gift: WalkGift? { kind == "gift" ? WalkGift(rawValue: body) : nil }

        func caption(in room: LiveWalk) -> String {
            if let gift { return "sent \(gift.name)" }
            if kind == "color", let i = Int(body), room.colors.indices.contains(i) {
                return "spotted " + room.colors[i].name
            }
            return body
        }
    }
    let wallet: CoinSnapshot?
    let now: Double
    let total: Int
    let host: Viewer?
    let viewers: [Viewer]
    let events: [Event]

    let round: PartyRound?

    var uniqueEvents: [Event] {
        var seen = Set<UUID>()
        return Array(events.reversed().filter { seen.insert($0.id).inserted }.reversed())
    }

    func arrivals(after previous: WalkAudience) -> [Viewer] {
        guard total == viewers.count + 1, previous.total == previous.viewers.count + 1 else { return [] }
        let previousIDs = Set(previous.viewers.map(\.id))
        return viewers.filter { !previousIDs.contains($0.id) }
    }
}

final class RoomPortrait: UIView {
    private let photo = UIImageView()
    private let initials = UILabel()
    private var path: String?
    private var request: Task<Void, Never>?

    init(side: CGFloat, ring: UIColor) {
        super.init(frame: .zero)
        layer.cornerRadius = side / 2
        layer.borderWidth = 1.6
        layer.borderColor = ring.cgColor
        clipsToBounds = true
        backgroundColor = .indigoPrint
        widthAnchor.constraint(equalToConstant: side).isActive = true
        heightAnchor.constraint(equalToConstant: side).isActive = true
        initials.font = .systemFont(ofSize: side * 0.42, weight: .heavy)
        initials.textColor = .paper
        initials.textAlignment = .center
        initials.adjustsFontSizeToFitWidth = true
        photo.contentMode = .scaleAspectFill
        addSubview(initials)
        addSubview(photo)
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        initials.frame = bounds.insetBy(dx: 2, dy: 0)
        photo.frame = bounds
    }

    func show(_ name: String, path next: String?) {
        initials.text = String(name.prefix(1)).uppercased()
        guard next != path else { return }
        request?.cancel()
        photo.image = nil
        path = next
        guard let next, let owner = Cloud.shared.user else { return }
        request = Task { [weak self] in
            guard let image = try? await Cloud.shared.memberPhoto(next, pixels: 160),
                  !Task.isCancelled, self?.path == next, Cloud.shared.user == owner else { return }
            self?.photo.image = image
        }
    }

    deinit { request?.cancel() }
}

struct WalkVisit {
    let room: LiveWalk
    let ticket = UUID()
    let owner: UUID

    @MainActor func update<T: Decodable>(_ action: String, _ payload: [String: String] = [:]) async throws -> T {
        guard Cloud.shared.user == owner else { throw CancellationError() }
        var request = payload
        request["room"] = room.rawValue
        request["visit"] = ticket.uuidString
        let value: T = try await Cloud.shared.liveWalk(action, request)
        guard Cloud.shared.user == owner else { throw CancellationError() }
        return value
    }
}

final class WalkShade: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    init(immersive: Bool) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        let wash = layer as! CAGradientLayer
        wash.colors = [0.69, 0.04, 0.0, 0.51, 0.92].map { UIColor.ink.withAlphaComponent($0).cgColor }
        wash.locations = immersive ? [0, 0.23, 0.58, 0.84, 1] : [0, 0.32, 0.43, 0.81, 1]
    }
    required init?(coder: NSCoder) { nil }
}

@MainActor
private final class RoomAttendance {
    static let shared = RoomAttendance()
    private let posters = NSHashTable<LivePoster>.weakObjects()
    private var refresh: Task<Void, Never>?
    private var account: UUID?
    private var counts: [String: Int]?

    private init() {
        for event in [UIApplication.didBecomeActiveNotification, UIApplication.willResignActiveNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(aboutToChange(_:)), name: event, object: nil)
        }
    }

    @objc private func aboutToChange(_ note: Notification) {
        if note.name == UIApplication.willResignActiveNotification { stop() }
        else { update() }
    }

    func observe(_ poster: LivePoster) {
        if poster.window == nil {
            posters.remove(poster)
            poster.setAttendance(nil)
        } else {
            posters.add(poster)
            if account == Cloud.shared.user { poster.setAttendance(counts?[poster.room.rawValue]) }
        }
        update()
    }

    private func stop() {
        refresh?.cancel()
        refresh = nil
        account = nil
        counts = nil
        for card in posters.allObjects { card.setAttendance(nil) }
    }

    private func update() {
        guard !posters.allObjects.isEmpty, let owner = Cloud.shared.user,
              UIApplication.shared.applicationState == .active else { stop(); return }
        guard account != owner || refresh == nil else { return }
        stop()
        account = owner
        refresh = Task { [weak self] in
            while !Task.isCancelled {
                let counts = try? await Cloud.shared.roomCounts()
                guard !Task.isCancelled else { return }
                guard Cloud.shared.user == owner, self?.posters.allObjects.isEmpty == false else {
                    self?.stop()
                    return
                }
                self?.counts = counts
                for card in self?.posters.allObjects ?? [] {
                    card.setAttendance(counts?[card.room.rawValue])
                }
                try? await Task.sleep(for: .seconds(counts == nil ? 30 : 15))
            }
        }
    }
}

final class LivePoster: UIView {
    let room: LiveWalk
    private let showAttendance: Bool
    private let attendance = Print.text("", size: 13, weight: .bold, color: .white)
    private let photo: ProgramCover
    private let tint = WalkShade(immersive: false)
    private let badge: UIStackView
    private let sticker: UIImageView

    init(_ room: LiveWalk, large: Bool, showAttendance: Bool = false) {
        self.room = room
        self.showAttendance = showAttendance
        let focus: CGFloat
        switch room {
        case .neon: focus = showAttendance ? 0.35 : 0.4
        case .bloom: focus = showAttendance ? 0.21 : 0.4
        case .cafe: focus = large ? 0.22 : 0.4
        }
        photo = ProgramCover(room.cover, tint: .indigoPrint, focus: focus, pixels: 1080)
        badge = Print.inset([Print.text("LIVE CHAT", size: 11, weight: .heavy, color: .white)], on: Shade(rgb: 0xCC1747).color, pad: 8)
        sticker = Print.spot(room == .neon ? "Headphones" : (room == .bloom ? "InstantPrint" : "Camera"), width: 42)
        super.init(frame: .zero)
        clipsToBounds = true
        backgroundColor = .indigoPrint
        addSubview(photo)
        addSubview(tint)
        badge.layer.cornerRadius = 15
        attendance.isHidden = true
        attendance.adjustsFontSizeToFitWidth = true
        attendance.numberOfLines = 1
        attendance.minimumScaleFactor = 0.75
        let top = Print.row([badge, attendance, UIView(), sticker], gap: 9, equal: false)
        top.alignment = .center
        let name = Print.display(room.name, size: large ? 36 : 30, color: .white, design: .serif)
        let prompt = Print.text(showAttendance ? room.prompt : room.topic + " · Join the vote", size: 15, weight: .semibold, color: .paper)
        prompt.lineBreakMode = .byWordWrapping
        prompt.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let join = Print.text("Join", size: 16, weight: .heavy, color: .ink)
        let pill = Print.inset([join], on: .lemonade, pad: 12)
        pill.directionalLayoutMargins = .init(top: 12, leading: 18, bottom: 12, trailing: 18)
        pill.layer.cornerRadius = 20
        join.textAlignment = .center
        pill.widthAnchor.constraint(equalToConstant: 80).withWalkPriority(980).isActive = true
        name.setContentCompressionResistancePriority(.required, for: .vertical)
        prompt.setContentCompressionResistancePriority(.required, for: .vertical)
        name.numberOfLines = 1
        name.adjustsFontSizeToFitWidth = true
        name.minimumScaleFactor = 0.58
        join.setContentCompressionResistancePriority(.required, for: .horizontal)
        let labels = Print.column([name, prompt], gap: 3)
        let row = Print.row([labels, pill], gap: 6, equal: false)
        row.alignment = .bottom
        let air = UIView()
        let copy = Print.column([top, air, row], gap: 8)
        copy.translatesAutoresizingMaskIntoConstraints = false
        addSubview(copy)
        let size = heightAnchor.constraint(equalTo: widthAnchor, multiplier: large ? 0.82 : (showAttendance ? 0.58 : 0.66))
        size.priority = UILayoutPriority(640)
        NSLayoutConstraint.activate([
            copy.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            copy.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            copy.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            copy.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -18),
            air.heightAnchor.constraint(greaterThanOrEqualToConstant: 46),
            size, heightAnchor.constraint(lessThanOrEqualToConstant: 425).withWalkPriority(700)
        ])
        for event in [UIAccessibility.reduceMotionStatusDidChangeNotification,
                      UIApplication.didBecomeActiveNotification, UIApplication.willResignActiveNotification,
                      Notification.Name.NSProcessInfoPowerStateDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(motion), name: event, object: nil)
        }
    }
    required init?(coder: NSCoder) { nil }
    override func layoutSubviews() {
        super.layoutSubviews()
        photo.bounds = bounds
        photo.center = CGPoint(x: bounds.midX, y: bounds.midY)
        tint.frame = bounds
    }
    func setAttendance(_ value: Int?) {
        let caption = value.map { $0 > 0 ? "\($0) here" : "Start the chat" }
        attendance.text = caption
        attendance.isHidden = caption == nil
        superview?.accessibilityValue = [caption, room.prompt].compactMap { $0 }.joined(separator: ". ")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if showAttendance { RoomAttendance.shared.observe(self) }
        motion(nil)
    }

    @objc private func motion(_ note: Notification?) {
        for item in [photo, sticker, badge] { item.layer.removeAnimation(forKey: "walk") }
        guard window != nil, !UIAccessibility.isReduceMotionEnabled, !ProcessInfo.processInfo.isLowPowerModeEnabled,
              note?.name != UIApplication.willResignActiveNotification else { return }
        func drift(_ layer: CALayer, _ path: String, _ start: Double, _ end: Double, _ duration: Double) {
            let change = CABasicAnimation(keyPath: path)
            change.fromValue = start
            change.toValue = end
            change.autoreverses = true
            change.repeatCount = .infinity
            change.duration = duration
            change.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(change, forKey: "walk")
        }
        drift(photo.layer, "transform.scale", 1.0, 1.09, 6.5)
        drift(sticker.layer, "transform.rotation", -0.13, 0.18, 1.4)
        drift(badge.layer, "opacity", 1, 0.9, 1.2)
    }
}

private extension NSLayoutConstraint {
    func withWalkPriority(_ p: Float) -> Self { priority = UILayoutPriority(p); return self }
}

extension WalkPage {
    func addWatchCard(_ room: LiveWalk, to stack: UIStackView, large: Bool = false) {
        let poster = LivePoster(room, large: large, showAttendance: true)
        let control = PrintAction(poster, label: room.name, detail: "Watch together and join live chat. " + room.prompt) { [weak self] in
            self?.push(LiveWalkPage(room))
        }
        poster.layer.cornerRadius = 23
        stack.addArrangedSubview(control)
        let limit = control.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor,
                                                    multiplier: large ? 0.38 : 0.28)
        limit.priority = UILayoutPriority(665)
        limit.isActive = true
    }
}
