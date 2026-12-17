import UIKit

// Program photos belong to the rooms. Only Supabase members have a user ID,
// a follow relationship or permission to receive a message.
enum Station: String, CaseIterable {
    case blue = "blue-hour"
    case market = "market-light"
    case vinyl = "vinyl-club"
    case rain = "rain-letters"

    var video: Bool { self == .blue || self == .market }
    var name: String {
        switch self {
        case .blue: return "Blue Hour"
        case .market: return "Market Light"
        case .vinyl: return "Vinyl Club"
        case .rain: return "Rain Letters"
        }
    }
    var cover: String {
        switch self {
        case .blue: return "neon-camera.jpg"
        case .market: return "orange-stall.jpg"
        case .vinyl: return "record-crates.jpg"
        case .rain: return "late-night-mic.jpg"
        }
    }

    var feature: (file: String, description: String) {
        switch self {
        case .blue: return ("street-camera.jpg", "A photographer on the street")
        case .market: return ("choosing-citrus.jpg", "Choosing citrus at the market")
        case .vinyl: return ("picking-a-record.jpg", "Browsing the records")
        case .rain: return ("studio-conversation.jpg", "A conversation in the studio")
        }
    }

    struct Film {
        let slug: String
        let title: String
        let length: String
        var landscape = false
        var credits: [Credit] = []
    }

    // Credits and outbound destinations are part of the reviewed client.
    // The remote directory supplies only revisioned media filenames.
    struct Credit {
        let label: String
        let url: String

        static func commons(_ title: String, _ file: String) -> Credit {
            Credit(label: title, url: "https://commons.wikimedia.org/wiki/File:" + file)
        }
        static let attribution = Credit(label: "CC BY 3.0 · Converted to MP4",
                                        url: "https://creativecommons.org/licenses/by/3.0/")

        @MainActor func link() -> UIButton {
            let button = Print.link(label, ink: .spearmint) {
                guard let address = URL(string: url), address.scheme == "https" else { return }
                UIApplication.shared.open(address)
            }
            button.accessibilityHint = "Open source or license in your browser"
            return button
        }
    }

    var features: [Film] {
        switch self {
        case .blue:
            return [Film(slug: "night-notes", title: "City lights, set to music", length: "2:45", landscape: true,
                         credits: [
                            .commons("City at night · youtube.com/user/Editor", "City_at_night.webm"),
                            .commons("City code · takumatakahashi & Shugo Hirao",
                                     "Sonificaton_of_city_night_light_patterns.webm"),
                            Credit(label: "CC BY 3.0 · Two films joined with a musical intro",
                                   url: "https://creativecommons.org/licenses/by/3.0/"),
                            Credit(label: "Intro · Ease into Night by HoliznaCC0",
                                   url: "https://freemusicarchive.org/music/holiznacc0/public-domain-lofi/ease-into-night-lofi-relax-chill/")
                         ])]
        case .market:
            return [
                Film(slug: "market-greens", title: "Keng’s market garden", length: "2:51", landscape: true,
                     credits: [.commons("Fresno Family Farm · Lance Cheung, USDA",
                                        "Fresno_Family_Farm_shareholder_and_individual_producer_Keng_Xiong_USDA_interview.webm")]),
                Film(slug: "market-beads", title: "Sunday in Nairobi", length: "0:32", landscape: true,
                     credits: [.commons("The Maasai Market in Nairobi · The Magic Of Traveling",
                                        "The_Maasai_Market_in_Nairobi_-_we%27re_just_looking.webm"), .attribution])
            ]
        case .vinyl:
            return [Film(slug: "evening-chorus", title: "Karliku", length: "2:33", landscape: true,
                         credits: [.commons("Karliku · WikiOrchestra",
                                            "WikiOrchestra_-_Karliku_(Silesian_folk_song).webm"), .attribution])]
        case .rain: return []
        }
    }

    var episode: Film? {
        switch self {
        case .blue: return Film(slug: rawValue, title: "Neon reflections", length: "0:32")
        case .market: return Film(slug: rawValue, title: "Citrus in the sun", length: "0:44")
        case .vinyl, .rain: return nil
        }
    }

    var shorts: [Film] {
        switch self {
        case .blue:
            return [Film(slug: "sofa-wave", title: "A wave from home", length: "0:11")]
        case .market:
            return [Film(slug: "coffee-for-two", title: "Coffee for two", length: "0:10")]
        case .vinyl:
            return [Film(slug: "at-the-turntable", title: "At the turntable", length: "0:34"),
                    Film(slug: "guitar-at-home", title: "Home session", length: "0:12"),
                    Film(slug: "window-guitar", title: "By the window", length: "0:17")]
        case .rain:
            return [Film(slug: "after-hours-studio", title: "After hours", length: "0:25"),
                    Film(slug: "living-room", title: "Lamplight", length: "0:11")]
        }
    }

    struct Track {
        let file: String
        let title: String
        let artist: String
        let option: String
        var credits: [Credit] = []
    }

    var tracks: [Track] {
        switch self {
        case .vinyl:
            return [
                Track(file: "closing-time.m4a", title: "Closing Time", artist: "Neil Fernandes · Porch Songs",
                      option: "Vocal & guitar", credits: [
                        Credit(label: "Closing Time · Neil Fernandes",
                               url: "https://freemusicarchive.org/music/neil-fernandes/porch-songs/closing-time/"),
                        Credit(label: "CC BY 4.0 · Converted to AAC with volume adjustment",
                               url: "https://creativecommons.org/licenses/by/4.0/")
                      ]),
                Track(file: "vinyl-club.m4a", title: "Ease into Night / Peaceful Drift", artist: "HoliznaCC0",
                      option: "Lo-fi pair"),
                Track(file: "well-strings.m4a", title: "Frog in the Well", artist: "Lucas Gonze",
                      option: "Acoustic guitar", credits: [
                        .commons("Frog in the Well · Lucas Gonze", "LucasGonze-FrogInTheWell.ogg"),
                        Credit(label: "CC BY-SA 3.0 · Converted to AAC",
                               url: "https://creativecommons.org/licenses/by-sa/3.0/")
                      ])
            ]
        case .rain:
            return [
                Track(file: "tidal-voices.m4a", title: "Ocean Noise", artist: "Troy Kitch with Dr. Leila Hatch",
                      option: "Ocean talk", credits: [
                        Credit(label: "NOAA Ocean Podcast · Episode 18",
                               url: "https://oceanservice.noaa.gov/podcast/aug18/nop18-ocean-noise.html")
                      ]),
                Track(file: "kelowna-rain.m4a", title: "Rain in Kelowna", artist: "Street recording by Extemporalist",
                      option: "Street rain", credits: [
                        .commons("Urban Street on a Rainy Afternoon · CC0", "Urban_Street_on_a_Rainy_Afternoon.flac")
                      ]),
                Track(file: "rain-letters.m4a", title: "The Rainy Day", artist: "H. W. Longfellow · Read by Drew Johnson",
                      option: "Drew Johnson"),
                Track(file: "rain-letters-alternate.m4a", title: "The Rainy Day",
                      artist: "H. W. Longfellow · Read by Deena Rhoads", option: "Deena Rhoads")
            ]
        case .blue, .market: return []
        }
    }

    struct PhotoPrompt {
        let file: String
        let title: String
        let shade: Shade
        let author: String
    }

    var colorWalks: [PhotoPrompt] {
        switch self {
        case .blue:
            return [
                PhotoPrompt(file: "neon-glass.jpg", title: "Window glow", shade: Shade(rgb: 0x43CEE1), author: "Tris Truong"),
                PhotoPrompt(file: "blue-bokeh.jpg", title: "Fairy lights", shade: Shade(rgb: 0x0183FD), author: "Jobert Enamno")
            ]
        case .market:
            return [
                PhotoPrompt(file: "winter-citrus.jpg", title: "Citrus peel", shade: Shade(rgb: 0xF38E34), author: "Valeria Boltneva"),
                PhotoPrompt(file: "orange-counter.jpg", title: "Market stall", shade: Shade(rgb: 0xCC9259), author: "Kampus Production")
            ]
        case .vinyl:
            return [
                PhotoPrompt(file: "stage-rose.jpg", title: "Stage lights", shade: Shade(rgb: 0xFB125F), author: "Yan Krukau"),
                PhotoPrompt(file: "honey-guitar.jpg", title: "Honey wood", shade: Shade(rgb: 0xE98D45), author: "Viktorya Sergeeva")
            ]
        case .rain:
            return [
                PhotoPrompt(file: "rain-arcade.jpg", title: "Wet lawns", shade: Shade(rgb: 0x3E5B28), author: "Michael Obstoj"),
                PhotoPrompt(file: "rain-cup.jpg", title: "Wool hat", shade: Shade(rgb: 0x292E41), author: "Ron Lach")
            ]
        }
    }

    var theme: UIColor {
        switch self {
        case .blue: return .pool
        case .market: return .lemonade
        case .vinyl: return .petal
        case .rain: return .spearmint
        }
    }
    var category: String {
        switch self {
        case .blue: return "Video · Street photography"
        case .market: return "Video · Market walks"
        case .vinyl: return "Voice · Music"
        case .rain: return "Voice · Night radio"
        }
    }
    var topic: String {
        switch self {
        case .blue: return "What color does your street turn after sunset?"
        case .market: return "Hunt for a little orange between the stalls."
        case .vinyl: return "Which record belongs on a late train home?"
        case .rain: return "What can you hear from your window tonight?"
        }
    }
    var shade: Shade {
        switch self {
        case .blue: return Shade(rgb: 0x3456C9)
        case .market: return Shade(rgb: 0xFF702C)
        case .vinyl: return Shade(rgb: 0xF985AB)
        case .rain: return Shade(rgb: 0x249980)
        }
    }
    var invitation: String { "Join me in \(name) · Sisi Rooms" }
}

// Invitations travel through the existing text thread. No media paths or
// arbitrary deep links are interpreted from messages.
enum SocialInvite {
    case room(Station, track: Station.Track? = nil)
    case color(Shade)

    private static let prefix = "Find this color with me · Sisi #"

    var name: String {
        switch self {
        case .room(let room, let track): return track.map { room.name + " · " + $0.option } ?? room.name
        case .color(let shade): return "Walk together · " + shade.hex
        }
    }

    var invitation: String {
        switch self {
        case .room(let room, let track):
            guard let track else { return room.invitation }
            return "Let’s listen to \(track.title) (\(track.option)). " + room.invitation
        case .color(let shade): return Self.prefix + String(shade.hex.dropFirst())
        }
    }

    static func read(_ text: String) -> SocialInvite? {
        if let room = Station.allCases.first(where: { text.hasSuffix($0.invitation) }) {
            let track = room.tracks.first { text.hasSuffix(SocialInvite.room(room, track: $0).invitation) }
            return .room(room, track: track)
        }
        let suffix = text.suffix(prefix.count + 6)
        let digits = suffix.suffix(6)
        guard suffix.hasPrefix(prefix), digits.count == 6, digits.allSatisfy({ $0.isASCII && $0.isHexDigit }),
              let rgb = Int(digits, radix: 16) else { return nil }
        return .color(Shade(rgb: rgb))
    }

    @MainActor func heading() -> UIView {
        switch self {
        case .room(let room, let track):
            let title = Print.display(room.name, size: 23, color: .ink, design: .serif)
            let detail = track.map { $0.title + " · " + $0.option } ?? room.category
            let copy = Print.column([title, Print.text(detail, size: 15, color: .ink)], gap: 4)
            let cover = ProgramPhoto(room.cover, tint: room.theme, ratio: 1, pixels: 300)
            cover.widthAnchor.constraint(equalToConstant: 66).isActive = true
            let row = Print.row([cover, copy], equal: false)
            row.alignment = .center
            return Print.inset([row], on: room.theme, pad: 10)
        case .color(let shade):
            let code = Print.display(shade.hex, size: 24, color: shade.foreground)
            let text = Print.text("Walk together", size: 16, weight: .bold, color: shade.foreground)
            return Print.inset([Print.sideBySide(Print.column([text, code], gap: 3),
                                                 art: "FieldMap", width: 64)], on: shade.color)
        }
    }
}

extension WalkPage {
    func inviteToWalk(_ shade: Shade) -> UIButton {
        Print.link("Invite a friend to find this color", ink: ink) { [weak self] in
            self?.openMessages(invite: .color(shade))
        }
    }

    func stationTile(_ station: Station, compact: Bool) -> PrintAction {
        let art = ProgramPhoto(station.cover, tint: station.theme, ratio: compact ? 0.89 : 1.04)
        let name = Print.display(station.name, size: compact ? 18 : 20, color: .ink)
        let kind = Print.text(station.video ? "Video room" : "Voice room", size: 14, weight: .medium, color: .ink)
        let caption = Print.inset([name, kind], on: station.theme, pad: 10, gap: 3)
        let face = Print.column([art, caption], gap: 0)
        return PrintAction(face, label: station.name, detail: station.category) { [weak self] in
            self?.push(StationPage(station))
        }
    }

    func openToday() {
        if let nav = navigationController, let existing = nav.viewControllers.first(where: { $0 is TodayPage }) {
            nav.popToViewController(existing, animated: true)
        } else {
            push(TodayPage())
        }
    }

    func openMessages(invite: SocialInvite? = nil) {
        if cloud.user == nil {
            let account = AccountPage()
            account.inboxAfterSignIn = true
            account.invitationAfterSignIn = invite
            push(account)
        } else { push(InboxPage(invite: invite)) }
    }
}

final class StationsPage: WalkPage {
    private enum Section: String, CaseIterable { case all = "All", video = "Video", voice = "Voice", saved = "Saved" }
    private var selected = Section.all
    private var savedRequest: Task<Void, Never>?

    override func viewDidLoad() {
        dark = true
        super.viewDidLoad()
        view.backgroundColor = .indigoPrint
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
    }

    private func render() {
        savedRequest?.cancel()
        clear()
        if homeSection == nil { header("Rooms") }
        let intro = Print.display("City sessions", size: 33, color: .paper, design: .serif)
        body.addArrangedSubview(Print.sideBySide(intro, art: "Headphones", width: 56))
        let choices = Section.allCases.map { section in
            let option = Print.option(section.rawValue, selected: selected == section) { [weak self] in
                guard let self, self.selected != section else { return }
                self.selected = section
                self.render()
            }
            if selected == section {
                option.layer.borderColor = UIColor.lemonade.cgColor
                option.layer.borderWidth = 2
                option.layer.cornerRadius = 7
            }
            return option
        }
        body.addArrangedSubview(adaptive(choices, minimum: 74))
        var list = Station.allCases
        switch selected {
        case .all: list = [.blue, .vinyl, .rain, .market]
        case .voice: list = list.filter { !$0.video }
        case .video: list = list.filter(\.video)
        case .saved:
            let busy = Print.text("Opening saved rooms…", color: .paper)
            body.addArrangedSubview(busy)
            savedRequest = Task { [weak self] in
                defer { busy.removeFromSuperview() }
                do {
                    let keys = try await Cloud.shared.savedRooms()
                    guard !Task.isCancelled, let self else { return }
                    self.rooms(Station.allCases.filter { keys.contains($0.rawValue) })
                } catch {
                    guard !Task.isCancelled, let self else { return }
                    self.body.addArrangedSubview(Print.link("Retry saved rooms", ink: .paper) { [weak self] in self?.render() })
                }
            }
            return
        }
        rooms(list)
    }

    private func rooms(_ list: [Station]) {
        if list.isEmpty {
            body.addArrangedSubview(Print.text("Open a room and tap Save room to come back to it here.", color: .paper))
        }
        for index in stride(from: 0, to: list.count, by: 2) {
            let pair = list[index..<min(list.count, index+2)]
            if pair.count == 1 {
                let item = list[index]
                let title = Print.display(item.name, size: 24, color: .ink)
                let caption = Print.text(item.category, size: 16, color: .ink)
                let face = Print.column([ProgramPhoto(item.cover, tint: item.theme, ratio: 0.94),
                                         Print.inset([title, caption], on: item.theme)], gap: 0)
                body.addArrangedSubview(PrintAction(face, label: item.name, detail: item.category) { [weak self] in
                    self?.push(StationPage(item))
                })
            } else {
                body.addArrangedSubview(adaptive(pair.map { stationTile($0, compact: false) }))
            }
        }
        if homeSection == nil {
            body.addArrangedSubview(Print.link("Messages", ink: .paper) { [weak self] in self?.openMessages() })
        }
    }
}
