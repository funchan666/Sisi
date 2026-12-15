import UIKit

// The four covers are editorial artwork. Only Supabase members have a user ID,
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
        case .blue: return "BlueHour"
        case .market: return "CitrusMarket"
        case .vinyl: return "NightVinyl"
        case .rain: return "WindowRadio"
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
    var trackTitle: String { self == .vinyl ? "Vinyl Lights" : "Night Window" }
    var shade: Shade {
        switch self {
        case .blue: return Shade(rgb: 0x3456C9)
        case .market: return Shade(rgb: 0xFF702C)
        case .vinyl: return Shade(rgb: 0xF985AB)
        case .rain: return Shade(rgb: 0x249980)
        }
    }
    var invitation: String { "Join me in \(name) · Sisi Rooms" }

    // A supplied recording is a program, never a signal that someone is connected.
    var recording: URL? {
        if let file = Bundle.main.url(forResource: "Programs", withExtension: "plist"),
           let bytes = try? Data(contentsOf: file),
           let sources = try? PropertyListDecoder().decode([String:String].self, from: bytes),
           let value = sources[rawValue], let url = URL(string: value),
           let host = Bundle.main.infoDictionary?["CloudHost"] as? String,
           url.scheme == "https", url.host == host, url.user == nil, url.password == nil,
           url.path.hasPrefix("/storage/v1/object/public/"), url.query == nil, url.fragment == nil {
            return url
        }
        if video { return Bundle.main.url(forResource: rawValue, withExtension: "mp4") }
        return Bundle.main.url(forResource: self == .vinyl ? "VinylLights" : "NightWindow", withExtension: "m4a")
    }
}

extension WalkPage {
    func stationTile(_ station: Station, compact: Bool) -> PrintAction {
        let art = Print.art(UIImage(named: station.cover), ratio: compact ? 0.87 : 1.18)
        let name = Print.display(station.name, size: compact ? 19 : 23, color: .ink)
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

    func openMessages() {
        if cloud.user == nil { push(AccountPage()) }
        else { push(InboxPage()) }
    }
}

final class StationsPage: WalkPage {
    private enum Section: String, CaseIterable { case all = "All", video = "Video", voice = "Voice", saved = "Saved" }
    private var selected = Section.all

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
        clear()
        header("Rooms")
        let intro = Print.display("City sessions", size: 38, color: .paper, design: .serif)
        body.addArrangedSubview(Print.sideBySide(intro, art: "Headphones", width: 74))
        let choices = Section.allCases.map { section in
            Print.option(section.rawValue, selected: selected == section) { [weak self] in
                guard let self, self.selected != section else { return }
                self.selected = section
                self.render()
            }
        }
        body.addArrangedSubview(adaptive(choices))
        var list = Station.allCases
        switch selected {
        case .all: list = [.blue, .vinyl, .rain, .market]
        case .voice: list = list.filter { !$0.video }
        case .video: list = list.filter(\.video)
        case .saved:
            do {
                let keys = try book.log().savedRooms ?? []
                list = list.filter { keys.contains($0.rawValue) }
            } catch {
                body.addArrangedSubview(Print.text("Couldn’t open your saved rooms.", color: .paper))
                return
            }
        }
        if list.isEmpty {
            body.addArrangedSubview(Print.text("Open a room and tap Save room to come back to it here.", color: .paper))
        }
        for index in stride(from: 0, to: list.count, by: 2) {
            let pair = list[index..<min(list.count, index+2)]
            if pair.count == 1 {
                let item = list[index]
                let title = Print.display(item.name, size: 24, color: .ink)
                let caption = Print.text(item.category, size: 16, color: .ink)
                let face = Print.column([Print.art(UIImage(named: item.cover), ratio: 0.76),
                                         Print.inset([title, caption], on: item.theme)], gap: 0)
                body.addArrangedSubview(PrintAction(face, label: item.name, detail: item.category) { [weak self] in
                    self?.push(StationPage(item))
                })
            } else {
                body.addArrangedSubview(adaptive(pair.map { stationTile($0, compact: false) }))
            }
        }
        body.addArrangedSubview(Print.link("Messages", ink: .paper) { [weak self] in self?.openMessages() })
    }
}
