import UIKit
import AVFoundation
#if SISI_RESERVED_REGIONS
import AVKit
#endif

enum CallKind {
    case voice, video
    var title: String { self == .voice ? "Voice call" : "Video call" }
    var art: String { self == .voice ? "CallVoice" : "CallVideo" }
}

extension WalkPage {
    func callButtons(_ handle: @escaping (CallKind) -> Void) -> UIStackView {
        adaptive([CallKind.voice, .video].map { kind in
            Print.quickLink(kind.title, art: kind.art, on: kind == .voice ? .spearmint : .cornflower) {
                handle(kind)
            }
        }, minimum: 146)
    }
}

extension MemberPage {
    func startCall(_ kind: CallKind, to id: UUID) {
        guard let me = cloud.user, me != id else { return }
        view.endEditing(true)
        performWork { [weak self] in
            guard let self else { return }
            let person: Photographer = try await self.cloud.rpc("person", ["id": id.uuidString])
            guard self.cloud.user == me, person.id == id, !person.blocked,
                  self.navigationController?.topViewController === self else { return }
            guard person.following, person.follows else {
                if person.following {
                    self.notice("Waiting for a follow back", "You can call once " + person.name + " follows you back.")
                } else {
                    self.notice("Calls between friends", "Follow each other to start a call.",
                                confirm: person.follows ? "Follow back" : "Follow") { [weak self] in
                        guard let self, self.cloud.user == me else { return }
                        self.change("follow", ["id": id.uuidString, "on": true])
                    }
                }
                return
            }
            self.push(CallPage(.member(person), kind: kind))
        }
    }
}

enum CallTarget {
    case member(Photographer)
    case guide(CityGuide)
    case room(Station)

    var name: String {
        switch self {
        case .member(let person): return person.name
        case .guide(let guide): return guide.name
        case .room(let room): return room.name
        }
    }
}

final class CallPage: MemberPage {
    private let target: CallTarget
    private let kind: CallKind
    private let owner: String
    private let status = Print.text("Getting ready…", size: 20, weight: .bold, color: .paper)
    private let commands = Print.column([], gap: 12)
    private lazy var optionsRow = adaptive([])
    private var deadline: Date?
    private var timeout: Task<Void, Never>?
    private let capture = CallCapture()
    private var mirror: CallMirror?
    private let level = Print.text("", size: 14, weight: .semibold, color: .spearmint, mono: true)
    private let access = Print.column([], gap: 6)
    private var permission: Task<Void, Never>?
    private var requested = Set<AVMediaType>()
    private var visible = false
    private var revision = UUID()
    private var directionToken = UUID()
    private var directions: AnyObject?
    private var cameraID: String?
    private var choosingCamera = false
    private var wantsMic = true
    private var wantsVideo: Bool
    private var mic = false
    private var speaker: Bool
    private var video = false
    private var finished = false

    init(_ target: CallTarget, kind: CallKind) {
        self.target = target
        self.kind = kind
        self.owner = ColorBook.shared.owner
        self.speaker = kind == .video
        self.wantsVideo = kind == .video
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
            portrait = UIImageView(image: UIImage(named: "Walker"))
            portrait.contentMode = .scaleAspectFit
            if let avatar = person.avatar { photo(avatar, in: portrait) }
        case .guide(let guide):
            title = kind.title
            portrait = ProgramPhoto(guide.portrait, tint: guide.room.theme, label: guide.name)
            status.text = "Sisi guide · No live connection"
        case .room(let station):
            title = kind == .video ? "Video room" : "Voice room"
            portrait = ProgramPhoto(station.cover, tint: station.theme, label: station.name)
        }
        portrait.clipsToBounds = true
        portrait.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        portrait.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        self.title = title
        let type = Print.text(title, size: 16, weight: .semibold, color: .cornflower)
        type.accessibilityTraits.insert(.header)
        backRow(type)
        portrait.layer.cornerRadius = 12
        body.addArrangedSubview(portrait)
        let scale: CGFloat
        if case .room = target { scale = 0.93 }
        else { scale = kind == .voice ? 0.53 : 0.93 }
        let height = portrait.heightAnchor.constraint(equalTo: portrait.widthAnchor, multiplier: scale)
        height.priority = UILayoutPriority(740)
        NSLayoutConstraint.activate([height, portrait.heightAnchor.constraint(
            lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor, multiplier: kind == .video ? 0.42 : 0.34)])
        if kind == .video {
            let mirror = CallMirror(session: capture.session)
            self.mirror = mirror
            mirror.translatesAutoresizingMaskIntoConstraints = false
            portrait.addSubview(mirror)
            NSLayoutConstraint.activate([
                mirror.topAnchor.constraint(equalTo: portrait.topAnchor),
                mirror.bottomAnchor.constraint(equalTo: portrait.bottomAnchor),
                mirror.leadingAnchor.constraint(equalTo: portrait.leadingAnchor),
                mirror.trailingAnchor.constraint(equalTo: portrait.trailingAnchor)
            ])
        }
        let name = Print.display(target.name, size: 33, color: .paper)
        name.textAlignment = .center
        status.textAlignment = .center
        level.textAlignment = .center
        level.isHidden = true
        body.addArrangedSubview(Print.column([name, status, level], gap: 5))
        access.isHidden = true
        body.addArrangedSubview(access)
        body.addArrangedSubview(commands)
        waitingControls()
        if case let .member(person) = target, let safety = safetyActions(.profile(person.id, name: person.name)) {
            body.addArrangedSubview(safety)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(updateMotion),
                                               name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(sceneLeaving(_:)), name: UIScene.willDeactivateNotification, object: nil)
        center.addObserver(self, selector: #selector(sceneReturning(_:)), name: UIScene.didActivateNotification, object: nil)
        center.addObserver(self, selector: #selector(interrupted), name: AVCaptureSession.wasInterruptedNotification, object: capture.session)
        center.addObserver(self, selector: #selector(interrupted), name: AVCaptureSession.runtimeErrorNotification, object: capture.session)
        center.addObserver(self, selector: #selector(interruptionEnded), name: AVCaptureSession.interruptionEndedNotification, object: capture.session)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard owner == book.owner else { pop(); return }
        visible = true
        resumeCapture()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        visible = false
        permission?.cancel()
        permission = nil
        requested.removeAll()
        suspendCapture()
    }

    @objc private func sceneLeaving(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene, scene === viewIfLoaded?.window?.windowScene else { return }
        suspendCapture()
    }

    @objc private func sceneReturning(_ notification: Notification) {
        guard let scene = notification.object as? UIWindowScene, scene === viewIfLoaded?.window?.windowScene else { return }
        resumeCapture()
    }

    private func suspendCapture() {
        timeout?.cancel()
        timeout = nil
        stopInputs()
        status.layer.removeAllAnimations()
        status.alpha = 1
    }

    private var canCapture: Bool {
        visible && !finished && owner == book.owner && navigationController?.topViewController === self
            && viewIfLoaded?.window?.windowScene?.activationState == .foregroundActive
    }

    private func stopInputs() {
        revision = UUID()
        stopWatchingCamera()
        mic = false
        video = false
        level.isHidden = true
        capture.stop()
    }

    private func stopWatchingCamera() {
        directionToken = UUID()
        directions = nil
        choosingCamera = false
        cameraID = nil
        mirror?.display(nil)
    }

    private func resumeCapture() {
        guard canCapture, permission == nil else { return }
        if let deadline, deadline <= Date() { finish(); return }
        let inputs: [AVMediaType] = (wantsVideo ? [.video] : []) + (wantsMic ? [.audio] : [])
        for input in inputs where AVCaptureDevice.authorizationStatus(for: input) == .notDetermined {
            guard !requested.contains(input) else { continue }
            permission = Task { [weak self] in
                guard !Task.isCancelled else { return }
                guard self?.canCapture == true else { self?.permission = nil; return }
                self?.requested.insert(input)
                _ = await AVCaptureDevice.requestAccess(for: input)
                guard !Task.isCancelled, let self else { return }
                self.permission = nil
                self.resumeCapture()
            }
            return
        }
        if deadline == nil { deadline = Date().addingTimeInterval(25) }
        if case .guide = target {
            status.text = "Sisi guide · No live connection"
        } else {
            status.text = "Waiting to connect…"
        }
        scheduleTimeout()
        if wantsVideo && AVCaptureDevice.authorizationStatus(for: .video) == .authorized {
            watchCamera()
        } else { stopWatchingCamera() }
        configureInputs()
    }

    private func watchCamera() {
        #if SISI_RESERVED_REGIONS
        if #available(iOS 27.1, *) {
            guard let viewport = mirror?.superview, directions == nil else { return }
            let token = directionToken
            choosingCamera = true
            directions = AVCaptureDeviceDirectionCoordinator(view: viewport, deviceTypes: [
                .builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTrueDepthCamera,
                .builtInInnerUltraWideCamera, .builtInOuterUltraWideCamera
            ]) { [weak self] map in
                let ids = map.forwardFacingDeviceDescriptors.filter { $0.position == .front }.map(\.uniqueID)
                Task { @MainActor in
                    guard let self, self.directionToken == token, self.canCapture else { return }
                    self.choosingCamera = false
                    if let current = self.cameraID, ids.contains(current) { return }
                    self.cameraID = ids.first
                    self.mirror?.display(nil)
                    self.configureInputs()
                }
            }
            return
        }
        #endif
        cameraID = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)?.uniqueID
    }

    private func configureInputs() {
        guard canCapture else { return }
        let token = UUID()
        revision = token
        let audio = wantsMic && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        let camera = wantsVideo && AVCaptureDevice.authorizationStatus(for: .video) == .authorized ? cameraID : nil
        if !audio { level.isHidden = true }
        capture.configure(camera: camera, audio: audio, level: { [weak self] power in
            guard let self, self.revision == token, self.canCapture, self.mic else { return }
            self.level.text = "Mic level  \(power) dB"
        }, ready: { [weak self] device, measuring in
            guard let self, self.revision == token, self.canCapture else { return }
            self.mirror?.display(device)
            self.video = device != nil
            self.mic = measuring
            self.level.isHidden = !measuring
            self.level.text = measuring ? "Mic level  —" : ""
            self.waitingControls()
            self.updateAccess()
        })
    }

    private func updateAccess() {
        access.arrangedSubviews.forEach { $0.removeFromSuperview() }
        var missing: [AVMediaType] = []
        if wantsVideo && !video && !choosingCamera { missing.append(.video) }
        if wantsMic && !mic { missing.append(.audio) }
        access.isHidden = missing.isEmpty
        guard !missing.isEmpty else { return }
        var settings = false
        var retry = false
        for input in missing {
            let title = input == .video ? "Front camera" : "Microphone"
            let message: String
            switch AVCaptureDevice.authorizationStatus(for: input) {
            case .denied:
                settings = true
                message = title + " access is off."
            case .restricted:
                message = title + " access is restricted."
            default:
                retry = true
                message = title + " unavailable."
            }
            let hint = Print.text(message, size: 15, weight: .semibold, color: .lemonade)
            hint.textAlignment = .center
            access.addArrangedSubview(hint)
        }
        if settings {
            access.addArrangedSubview(Print.control("Open Settings", ink: .ink, fill: .cornflower) {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            })
        }
        if retry {
            access.addArrangedSubview(Print.control("Retry devices", ink: .paper) { [weak self] in
                self?.requested.removeAll()
                self?.resumeCapture()
            })
        }
    }

    private func toggleInput(_ input: AVMediaType) {
        guard canCapture, permission == nil else { return }
        if AVCaptureDevice.authorizationStatus(for: input) == .denied {
            let name = input == .video ? "Camera" : "Microphone"
            notice(name + " access is off", "Allow access in Settings to turn it on.", confirm: "Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            return
        }
        if input == .video { wantsVideo = !video }
        else { wantsMic = !mic }
        requested.remove(input)
        resumeCapture()
    }

    @objc private nonisolated func interrupted() {
        Task { @MainActor [weak self] in
            guard let self, self.canCapture else { return }
            self.stopInputs()
            self.waitingControls()
            self.updateAccess()
        }
    }

    @objc private nonisolated func interruptionEnded() {
        Task { @MainActor [weak self] in self?.resumeCapture() }
    }

    @objc private func updateMotion() {
        status.layer.removeAllAnimations()
        status.alpha = 1
        guard canCapture, deadline != nil, !UIAccessibility.isReduceMotionEnabled else { return }
        UIView.animate(withDuration: 1.1, delay: 0, options: [.repeat, .autoreverse, .allowUserInteraction]) {
            self.status.alpha = 0.68
        }
    }

    private func scheduleTimeout() {
        timeout?.cancel()
        guard let deadline else { return }
        updateMotion()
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
        return control
    }

    private func waitingControls() {
        commands.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let output = option(speaker ? "Speaker" : "Earpiece", art: "CallSpeaker", active: speaker) { [weak self] in
            self?.speaker.toggle()
            self?.waitingControls()
        }
        output.accessibilityHint = "Choose the audio output for a connection"
        var toggles = [
            option(mic ? "Mic on" : "Mic off", art: "CallMic", active: mic) { [weak self] in
                self?.toggleInput(.audio)
            },
            output
        ]
        if kind == .video {
            toggles.append(option(video ? "Video on" : "Video off", art: "CallVideo", active: video) {
                [weak self] in self?.toggleInput(.video)
            })
        }
        optionsRow.arrangedSubviews.forEach { $0.removeFromSuperview() }
        toggles.forEach { optionsRow.addArrangedSubview($0) }
        commands.addArrangedSubview(optionsRow)
        let stop = Print.text("Hang up", size: 19, weight: .heavy, color: .ink)
        let stopFace = Print.sideBySide(stop, art: "CallEnd", width: 53, leading: true)
        commands.addArrangedSubview(PrintAction(Print.inset([stopFace], on: .petal, pad: 7), label: "Hang up") {
            [weak self] in self?.endCall()
        })
        let note = Print.text(kind == .video ? "Only you can see your video. Nothing is sent or saved." :
                              "Your mic level is visible only to you. No audio is sent or saved.", size: 15, color: .paper)
        note.textAlignment = .center
        commands.addArrangedSubview(note)
    }

    private func endCall() {
        pop()
    }

    private func finish() {
        finished = true
        suspendCapture()
        access.isHidden = true
        updateMotion()
        let again: String
        if case .guide = target {
            status.text = kind == .video ? "Camera check ended" : "Mic check ended"
            again = "Check again"
        } else {
            status.text = "Couldn’t connect"
            again = "Try again"
        }
        commands.arrangedSubviews.forEach { $0.removeFromSuperview() }
        commands.addArrangedSubview(Print.button(again, orange: true) { [weak self] in
            self?.retry()
        })
        let closeTitle: String
        if case .room = target { closeTitle = "Close" } else { closeTitle = "Back to profile" }
        commands.addArrangedSubview(Print.control(closeTitle, ink: .paper) { [weak self] in self?.endCall() })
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
            self.deadline = nil
            self.status.text = "Getting ready…"
            self.waitingControls()
            self.resumeCapture()
        }
    }
}
