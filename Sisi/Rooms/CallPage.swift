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
    private lazy var status = Print.text("Getting ready…", size: kind == .video ? 15 : 20,
                                         weight: kind == .video ? .medium : .bold, color: .paper)
    private let commands = Print.column([], gap: 12)
    private lazy var optionsRow = adaptive([])
    private var deadline: Date?
    private var timeout: Task<Void, Never>?
    private let capture = CallCapture()
    private var mirror: CallMirror?
    private let level = Print.text("", size: 14, weight: .semibold, color: .spearmint, mono: true)
    private weak var micRing: UIView?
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
            if kind == .video {
                portrait = memberBackdrop(person)
            } else {
                portrait = UIImageView(image: UIImage(named: "Walker"))
                portrait.contentMode = .scaleAspectFit
                if let avatar = person.avatar { photo(avatar, in: portrait) }
            }
        case .guide(let guide):
            title = kind.title
            portrait = ProgramPhoto(guide.portrait, tint: guide.room.theme, label: kind == .voice ? guide.name : nil)
            status.text = "Sisi guide · No live connection"
        case .room(let station):
            title = kind == .video ? "Video room" : "Voice room"
            portrait = ProgramPhoto(station.cover, tint: station.theme, label: kind == .voice ? station.name : nil)
        }
        portrait.clipsToBounds = true
        portrait.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        portrait.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        self.title = title
        if kind == .video {
            buildVideo(portrait)
        } else {
            buildVoice(portrait, title: title)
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

    private func buildVoice(_ portrait: UIImageView, title: String) {
        let type = Print.text(title, size: 16, weight: .semibold, color: .cornflower)
        type.accessibilityTraits.insert(.header)
        backRow(type)
        portrait.layer.cornerRadius = 12
        body.addArrangedSubview(portrait)
        let scale: CGFloat
        if case .room = target { scale = 0.93 }
        else { scale = 0.53 }
        let height = portrait.heightAnchor.constraint(equalTo: portrait.widthAnchor, multiplier: scale)
        height.priority = UILayoutPriority(740)
        NSLayoutConstraint.activate([height, portrait.heightAnchor.constraint(
            lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor, multiplier: 0.34)])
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
    }

    private func memberBackdrop(_ person: Photographer) -> UIImageView {
        let backdrop = UIImageView()
        backdrop.backgroundColor = .indigoPrint
        guard let path = person.avatar, let user = cloud.user else { return backdrop }
        Task { [weak self, weak backdrop] in
            guard self != nil, Cloud.shared.user == user,
                  let image = try? await Cloud.shared.memberPhoto(path, pixels: 1440),
                  let self, self.owner == self.book.owner, self.cloud.user == user else { return }
            backdrop?.image = image
        }
        return backdrop
    }

    private func buildVideo(_ backdrop: UIImageView) {
        backdrop.contentMode = .scaleAspectFill
        backdrop.isAccessibilityElement = false
        let surfaces: [UIView] = [backdrop, WalkShade(immersive: true)]
        for surface in surfaces {
            view.insertSubview(surface, belowSubview: scroll)
            surface.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                surface.topAnchor.constraint(equalTo: view.topAnchor),
                surface.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                surface.leadingAnchor.constraint(equalTo: artwork.leadingAnchor),
                surface.trailingAnchor.constraint(equalTo: artwork.trailingAnchor)
            ])
        }
        scroll.alwaysBounceVertical = false
        scroll.showsVerticalScrollIndicator = false
        let name = Print.text(target.name, size: 23, weight: .bold, color: .white)
        for line in [name, status] {
            line.shadowColor = .black.withAlphaComponent(0.6)
            line.shadowOffset = CGSize(width: 0, height: 1)
        }
        name.accessibilityTraits.insert(.header)
        name.numberOfLines = 2
        name.lineBreakMode = .byTruncatingTail
        let detail = Print.column([name, status], gap: 3)
        detail.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        var items: [UIView] = [detail]
        if case .member(let person) = target {
            let more = memberOptions(person.id, name: person.name, ink: .white)
            more.backgroundColor = .black.withAlphaComponent(0.52)
            more.layer.cornerRadius = 22
            items.append(more)
        }
        let row = Print.row(items, gap: 12, equal: false)
        row.alignment = .center
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 54).isActive = true
        body.addArrangedSubview(row)
        access.isHidden = true
        access.backgroundColor = .ink.withAlphaComponent(0.84)
        access.layer.cornerRadius = 16
        access.isLayoutMarginsRelativeArrangement = true
        access.directionalLayoutMargins = .init(top: 12, leading: 14, bottom: 12, trailing: 14)
        body.addArrangedSubview(access)
        installSelfView()
        let container = UIView()
        commands.spacing = 14
        container.addSubview(commands)
        commands.translatesAutoresizingMaskIntoConstraints = false
        let wide = commands.widthAnchor.constraint(equalTo: container.widthAnchor)
        wide.priority = .defaultHigh
        NSLayoutConstraint.activate([
            commands.widthAnchor.constraint(lessThanOrEqualTo: container.widthAnchor),
            commands.widthAnchor.constraint(lessThanOrEqualToConstant: 410),
            wide,
            commands.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            commands.topAnchor.constraint(equalTo: container.topAnchor, constant: 8),
            commands.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -12)
        ])
        installFooter(container)
        waitingControls()
    }

    private func installSelfView() {
        let mirror = CallMirror(session: capture.session)
        self.mirror = mirror
        let dock = UIView()
        body.addArrangedSubview(dock)
        mirror.translatesAutoresizingMaskIntoConstraints = false
        dock.addSubview(mirror)
        let left = mirror.leftAnchor.constraint(equalTo: dock.leftAnchor)
        let right = mirror.rightAnchor.constraint(equalTo: dock.rightAnchor)
        let width = mirror.widthAnchor.constraint(equalTo: dock.widthAnchor, multiplier: 0.28)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            right, width,
            mirror.topAnchor.constraint(equalTo: dock.topAnchor),
            mirror.bottomAnchor.constraint(equalTo: dock.bottomAnchor),
            mirror.widthAnchor.constraint(lessThanOrEqualToConstant: 136),
            mirror.heightAnchor.constraint(equalTo: mirror.widthAnchor, multiplier: 1.24),
            mirror.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor, multiplier: 0.28)
        ])
        mirror.addAction(UIAction { [weak dock] _ in
            guard let dock else { return }
            dock.layoutIfNeeded()
            if right.isActive {
                right.isActive = false
                left.isActive = true
            } else {
                left.isActive = false
                right.isActive = true
            }
            UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.22,
                           delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
                dock.layoutIfNeeded()
            }
        }, for: .touchUpInside)
    }

    private func videoControl(_ title: String, art: String, enabled: Bool, ending: Bool = false,
                              action: @escaping () -> Void) -> UIControl {
        let key = UIControl()
        key.isAccessibilityElement = true
        key.accessibilityLabel = title
        key.accessibilityTraits = [.button]
        if enabled && !ending { key.accessibilityTraits.insert(.selected) }
        let ring = UIView()
        if art == "CallMic" { micRing = ring }
        ring.backgroundColor = ending ? Shade(rgb: 0xF43146).color :
            (enabled ? .white.withAlphaComponent(0.94) : .black.withAlphaComponent(0.64))
        ring.layer.borderWidth = ending ? 0 : 1
        ring.layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor
        let image = UIImageView(image: UIImage(named: art)?.withRenderingMode(ending ? .alwaysTemplate : .alwaysOriginal))
        image.contentMode = .scaleAspectFit
        image.tintColor = .white
        image.alpha = enabled || ending ? 1 : 0.7
        image.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        image.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        let label = Print.text(title, size: 13, weight: .semibold, color: .white)
        label.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13, weight: .semibold),
                                                                     maximumPointSize: 18)
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        label.numberOfLines = 1
        label.textAlignment = .center
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        key.addSubview(ring)
        ring.addSubview(image)
        key.addSubview(label)
        for child in [ring, image, label] {
            child.translatesAutoresizingMaskIntoConstraints = false
            child.isUserInteractionEnabled = false
        }
        let diameter: CGFloat = 60
        ring.layer.cornerRadius = diameter / 2
        NSLayoutConstraint.activate([
            ring.topAnchor.constraint(equalTo: key.topAnchor),
            ring.centerXAnchor.constraint(equalTo: key.centerXAnchor),
            ring.widthAnchor.constraint(equalToConstant: diameter),
            ring.heightAnchor.constraint(equalTo: ring.widthAnchor),
            image.centerXAnchor.constraint(equalTo: ring.centerXAnchor),
            image.centerYAnchor.constraint(equalTo: ring.centerYAnchor),
            image.widthAnchor.constraint(equalToConstant: ending ? 34 : 30),
            image.heightAnchor.constraint(equalTo: image.widthAnchor),
            label.topAnchor.constraint(equalTo: ring.bottomAnchor, constant: 7),
            label.leftAnchor.constraint(equalTo: key.leftAnchor),
            label.rightAnchor.constraint(equalTo: key.rightAnchor),
            label.bottomAnchor.constraint(equalTo: key.bottomAnchor)
        ])
        key.addAction(UIAction { [weak ring] _ in ring?.alpha = 0.68 }, for: [.touchDown, .touchDragEnter])
        key.addAction(UIAction { [weak ring] _ in ring?.alpha = 1 }, for: [.touchDragExit, .touchUpInside, .touchUpOutside, .touchCancel])
        key.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return key
    }

    private func videoControls() {
        let sound = videoControl(mic ? "Mic on" : "Mic off", art: "CallMic", enabled: mic) { [weak self] in
            self?.toggleInput(.audio)
        }
        let output = videoControl(speaker ? "Speaker" : "Earpiece", art: "CallSpeaker", enabled: speaker) { [weak self] in
            self?.speaker.toggle()
            self?.waitingControls()
        }
        output.accessibilityHint = "Choose the audio output for a connection"
        let camera = videoControl(video ? "Video on" : "Video off", art: "CallVideo", enabled: video) { [weak self] in
            self?.toggleInput(.video)
        }
        let hangup = videoControl("End", art: "CallEnd", enabled: true, ending: true) { [weak self] in self?.endCall() }
        hangup.accessibilityLabel = "Hang up"
        let note = Print.text(video ? "Only you can see your video" : "Your camera is off", size: 13, weight: .medium, color: .white)
        note.textAlignment = .center
        note.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13, weight: .medium), maximumPointSize: 17)
        note.accessibilityHint = "Nothing is sent or recorded."
        let deck = Print.row([sound, output, camera, hangup], gap: 0, equal: true)
        commands.addArrangedSubview(deck)
        commands.addArrangedSubview(note)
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
            status.text = kind == .video ? "Video call · Waiting…" : "Waiting to connect…"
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
            guard let viewport = viewIfLoaded, directions == nil else { return }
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
            if self.kind == .video {
                self.micRing?.superview?.accessibilityValue = "\(power) dB"
                guard !UIAccessibility.isReduceMotionEnabled else { return }
                let strength = min(1, max(0, CGFloat(power + 55) / 45))
                self.micRing?.layer.borderWidth = 1 + 3 * strength
                self.micRing?.layer.borderColor = UIColor.spearmint.withAlphaComponent(strength).cgColor
            } else {
                self.level.text = "Mic level  \(power) dB"
            }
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
        if kind == .video { videoControls(); return }
        let output = option(speaker ? "Speaker" : "Earpiece", art: "CallSpeaker", active: speaker) { [weak self] in
            self?.speaker.toggle()
            self?.waitingControls()
        }
        output.accessibilityHint = "Choose the audio output for a connection"
        let toggles = [
            option(mic ? "Mic on" : "Mic off", art: "CallMic", active: mic) { [weak self] in
                self?.toggleInput(.audio)
            },
            output
        ]
        optionsRow.arrangedSubviews.forEach { $0.removeFromSuperview() }
        toggles.forEach { optionsRow.addArrangedSubview($0) }
        commands.addArrangedSubview(optionsRow)
        let stop = Print.text("Hang up", size: 19, weight: .heavy, color: .ink)
        let stopFace = Print.sideBySide(stop, art: "CallEnd", width: 53, leading: true)
        commands.addArrangedSubview(PrintAction(Print.inset([stopFace], on: .petal, pad: 7), label: "Hang up") {
            [weak self] in self?.endCall()
        })
        let note = Print.text("Your mic level is visible only to you. No audio is sent or saved.", size: 15, color: .paper)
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
