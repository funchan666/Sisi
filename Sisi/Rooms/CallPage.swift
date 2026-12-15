import UIKit

enum CallKind {
    case voice, video
    var title: String { self == .voice ? "Voice call" : "Video call" }
    var art: String { self == .voice ? "CallVoice" : "CallVideo" }
}

extension MemberPage {
    func callButtons(for peer: UUID) -> UIStackView {
        adaptive([CallKind.voice, .video].map { kind in
            let caption = Print.text(kind.title, size: 16, weight: .heavy, color: .ink)
            let line = Print.sideBySide(caption, art: kind.art, width: 38, leading: true)
            let face = Print.inset([line], on: kind == .voice ? .spearmint : .cornflower, pad: 10)
            return PrintAction(face, label: kind.title) { [weak self] in self?.startCall(kind, to: peer) }
        })
    }

    private func startCall(_ kind: CallKind, to id: UUID) {
        guard let me = cloud.user, me != id else { return }
        view.endEditing(true)
        performWork { [weak self] in
            guard let self else { return }
            let person: Photographer = try await self.cloud.rpc("person", ["id": id.uuidString])
            guard self.cloud.user == me, person.id == id, !person.blocked else { return }
            guard person.following, person.follows else {
                self.notice("Calls between friends", "You can call after you both follow each other.")
                return
            }
            self.push(CallPage(.member(person), kind: kind))
        }
    }
}

enum CallTarget {
    case member(Photographer)
    case room(Station)

    var name: String {
        switch self {
        case .member(let person): return person.name
        case .room(let room): return room.name
        }
    }
}

/// Waiting is the last nonterminal state until a transport supplies a real answer.
/// The controls hold join preferences and must not start capture or notify a peer.
final class CallPage: MemberPage {
    private let target: CallTarget
    private let kind: CallKind
    private let owner: String
    private let status = Print.text("Waiting to connect…", size: 20, weight: .bold, color: .paper)
    private let commands = Print.column([], gap: 12)
    private var deadline: Date?
    private var timeout: Task<Void, Never>?
    private var mic = false
    private var speaker: Bool
    private var videoOnJoin = false
    private var finished = false

    init(_ target: CallTarget, kind: CallKind) {
        self.target = target
        self.kind = kind
        self.owner = ColorBook.shared.owner
        self.speaker = kind == .video
        super.init(nibName: nil, bundle: nil)
        dark = true
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = kind == .video ? .ink : .indigoPrint
        let portrait: UIImageView
        let title: String
        switch target {
        case .member(let person):
            title = kind.title
            portrait = Print.art(UIImage(named: "Walker"), ratio: kind == .voice ? 0.46 : 0.71, fit: true)
            if let avatar = person.avatar { photo(avatar, in: portrait) }
        case .room(let station):
            title = kind == .video ? "Video room" : "Voice room"
            portrait = Print.art(UIImage(named: station.cover), ratio: kind == .voice ? 0.68 : 0.94)
        }
        header(title)
        portrait.layer.cornerRadius = 12
        body.addArrangedSubview(portrait)
        let name = Print.display(target.name, size: 33, color: .paper)
        name.textAlignment = .center
        status.textAlignment = .center
        body.addArrangedSubview(Print.column([name, status], gap: 5))
        body.addArrangedSubview(commands)
        waitingControls()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard owner == book.owner else { pop(); return }
        guard !finished else { return }
        if deadline == nil { deadline = Date().addingTimeInterval(25) }
        scheduleTimeout()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timeout?.cancel()
        timeout = nil
    }

    private func scheduleTimeout() {
        timeout?.cancel()
        guard let deadline else { return }
        let wait = max(0, deadline.timeIntervalSinceNow)
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(wait)) }
            catch { return }
            guard let self, !Task.isCancelled, self.owner == self.book.owner,
                  self.navigationController?.topViewController === self else { return }
            self.finish()
        }
    }

    private func option(_ name: String, art: String, active: Bool,
                        action: @escaping () -> Void) -> UIButton {
        let control = Print.shortcut(name, art: art, on: active ? .spearmint : .paper, action: action)
        if active { control.accessibilityTraits.insert(.selected) }
        control.accessibilityHint = "Set for when the call connects"
        return control
    }

    private func waitingControls() {
        commands.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let mode = Print.text("Join settings", size: 15, weight: .bold, color: .cornflower)
        mode.textAlignment = .center
        commands.addArrangedSubview(mode)
        var toggles = [
            option(mic ? "Mic on" : "Mic off", art: "CallMic", active: mic) { [weak self] in
                self?.mic.toggle()
                self?.waitingControls()
            },
            option(speaker ? "Speaker" : "Earpiece", art: "CallSpeaker", active: speaker) { [weak self] in
                self?.speaker.toggle()
                self?.waitingControls()
            }
        ]
        if kind == .video {
            toggles.append(option(videoOnJoin ? "Video on" : "Video off", art: "CallVideo", active: videoOnJoin) {
                [weak self] in self?.videoOnJoin.toggle(); self?.waitingControls()
            })
        }
        commands.addArrangedSubview(Print.row(toggles, gap: 8))
        let stop = Print.text("Hang up", size: 19, weight: .heavy, color: .ink)
        let stopFace = Print.sideBySide(stop, art: "CallEnd", width: 53, leading: true)
        commands.addArrangedSubview(PrintAction(Print.inset([stopFace], on: .petal, pad: 7), label: "Hang up") {
            [weak self] in self?.endCall()
        })
        let note = Print.text("Nothing is shared until the connection opens.", size: 15, color: .paper)
        note.textAlignment = .center
        commands.addArrangedSubview(note)
    }

    private func endCall() {
        timeout?.cancel()
        pop()
    }

    private func finish() {
        finished = true
        status.text = "Couldn’t connect"
        commands.arrangedSubviews.forEach { $0.removeFromSuperview() }
        commands.addArrangedSubview(Print.button("Try again", orange: true) { [weak self] in
            self?.retry()
        })
        if case let .member(person) = target {
            commands.addArrangedSubview(Print.link("Send a message", ink: .paper) { [weak self] in
                guard let self, let nav = self.navigationController, self.owner == self.book.owner else { return }
                var pages = Array(nav.viewControllers.dropLast())
                if !(pages.last is ChatPage) { pages.append(ChatPage(person.id, person.name)) }
                nav.setViewControllers(pages, animated: true)
            })
        }
        commands.addArrangedSubview(Print.link("Close", ink: .paper) { [weak self] in self?.endCall() })
        reveal(commands)
        UIAccessibility.post(notification: .announcement, argument: status.text)
    }

    private func retry() {
        guard owner == book.owner else { return }
        performWork { [weak self] in
            guard let self else { return }
            if case let .member(old) = self.target {
                let person: Photographer = try await self.cloud.rpc("person", ["id": old.id.uuidString])
                guard person.id == old.id, person.following, person.follows, !person.blocked else {
                    throw ServiceError("Calls are available between mutual followers.")
                }
            }
            guard self.owner == self.book.owner, self.navigationController?.topViewController === self else { return }
            self.finished = false
            self.deadline = Date().addingTimeInterval(25)
            self.status.text = "Waiting to connect…"
            self.waitingControls()
            self.scheduleTimeout()
        }
    }
}
