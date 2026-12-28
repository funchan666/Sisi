import UIKit

final class LiveWalkPage: MemberPage {
    private let room: LiveWalk
    private let cinema: WalkCinema
    private let opening = UIImageView()
    private var openingTask: Task<Void, Never>?
    private var hintTask: Task<Void, Never>?
    private var reconnecting = false
    private var visit: WalkVisit?
    private var updates: Task<Void, Never>?
    private var submission: Task<Void, Never>?
    private var hostRequest: Task<Void, Never>?
    private var latest: WalkAudience?
    private var quiet = false
    private weak var peopleSheet: WalkPage?
    private weak var roster: UIStackView?
    private weak var recentChat: UIStackView?
    private var arrivalTask: Task<Void, Never>?
    private var arrivalIDs = Set<UUID>()
    private var unresolved: [WalkGift: UUID] = [:]
    private var showingVideo = false
    private var sending = false
    private var pending: (text: String, key: UUID)?
    private var replyPrefix: String?
    private let hint = Print.text("Joining…", size: 14, weight: .semibold, color: .white)
    private let movieStatus = Print.column([], gap: 4)
    private let chat = Print.column([], gap: 5)
    private var visibleMessageCount = 3
    private let reactions = Print.column([], gap: 6)
    private let clockLabel = Print.text("PICK A TWIST", size: 12, weight: .heavy, color: .lemonade, mono: true)
    private let question = Print.text("", size: 18, weight: .bold, color: .white)
    private lazy var options = adaptive([], minimum: 85)
    private var voteControls: [(button: UIButton, tile: UIView, amount: UILabel)] = []
    private weak var passCard: UIButton?
    private var clockTask: Task<Void, Never>?
    private var lastRound: PartyRound?
    private var closesAt: TimeInterval = 0
    private let input = Print.field("Say something")
    private let sky = UIView()
    private let stream = UIView()
    private let effectLayer = UIView()
    private let hostFace = RoomPortrait(side: 40, ring: .lemonade)
    private let hostName = Print.text("Sisi", size: 16, weight: .heavy, color: .white)
    private let role = Print.text("WATCH TOGETHER", size: 10, weight: .bold, color: .lemonade)
    private let faces = Print.row([], gap: -9, equal: false)
    private let count = Print.text("Room", size: 14, weight: .bold, color: .white)
    private let hostActions = Print.row([], gap: 0)
    private let composer = Print.row([], gap: 7, equal: false)
    private let entry = Print.row([], gap: 4, equal: false)
    private lazy var invite = Print.control("Invite", ink: .ink, fill: room.accent) { [weak self] in
        guard let self else { return }
        self.openMessages(invite: .live(self.room))
    }
    private let chatStatus = Print.text("JOINING", size: 11, weight: .heavy, color: .white)
    private lazy var focus = Print.control("Clear", ink: .paper, fill: .ink.withAlphaComponent(0.68)) { [weak self] in
        self?.toggleFocus()
    }
    private let arrival = Print.row([], gap: 6, equal: false)
    private lazy var who: UIButton = {
        let line = Print.row([faces, count], gap: 6, equal: false)
        line.alignment = .center
        let face = Print.inset([line], on: .ink.withAlphaComponent(0.65), pad: 8)
        face.directionalLayoutMargins = .init(top: 8, leading: 8, bottom: 8, trailing: 12)
        let action = PrintAction(face, label: "Room details") { [weak self] in self?.people() }
        face.layer.cornerRadius = 22
        face.layer.cornerCurve = .circular
        return action
    }()
    private lazy var hostButton: UIButton = {
        let title = Print.column([hostName, role], gap: 1)
        let line = Print.row([hostFace, title], gap: 7, equal: false)
        line.alignment = .center
        return PrintAction(line, label: "Room details") { [weak self] in
            guard let self else { return }
            if let host = self.latest?.host { self.push(ProfilePage(host.id)) }
            else { self.people() }
        }
    }()
    private var rows = [UUID: (WalkAudience.Event, UIView)]()
    private lazy var send = Print.control("Send", ink: .ink, fill: .lemonade) { [weak self] in self?.submitMessage() }
    private lazy var flash: UIButton = {
        let label = Print.text("Flash", size: 14, weight: .heavy, color: .ink)
        let line = Print.row([Print.spot("Camera", width: 25), label], gap: 4, equal: false)
        line.alignment = .center
        let face = Print.inset([line], on: room.accent, pad: 9)
        let button = PrintAction(face, label: "Send a free Flash to the room") { [weak self] in
            self?.post("gift", value: WalkGift.camera.rawValue)
        }
        face.layer.cornerRadius = 24
        face.layer.cornerCurve = .circular
        return button
    }()
    private lazy var gift: UIButton = {
        let line = Print.row([Print.spot("Prize", width: 30), Print.text("Gift", size: 16, weight: .heavy, color: .ink)], gap: 5, equal: false)
        line.alignment = .center
        let face = Print.inset([line], on: .lemonade, pad: 10)
        face.directionalLayoutMargins = .init(top: 8, leading: 13, bottom: 8, trailing: 15)
        let button = PrintAction(face, label: "Gift") { [weak self] in self?.gifts() }
        face.layer.cornerRadius = 24
        face.layer.cornerCurve = .circular
        return button
    }()

    init(_ room: LiveWalk) {
        self.room = room
        self.cinema = WalkCinema(room)
        super.init(nibName: nil, bundle: nil)
        dark = true
    }
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = room.name
        view.backgroundColor = .ink
        opening.contentMode = .scaleAspectFill
        opening.clipsToBounds = true
        for layerView in [cinema, opening, WalkShade(immersive: true)] {
            view.insertSubview(layerView, belowSubview: scroll)
            layerView.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                layerView.topAnchor.constraint(equalTo: view.topAnchor),
                layerView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                layerView.leadingAnchor.constraint(equalTo: artwork.leadingAnchor),
                layerView.trailingAnchor.constraint(equalTo: artwork.trailingAnchor)
            ])
        }
        let back = Print.link("", icon: "Return") { [weak self] in self?.pop() }
        back.accessibilityLabel = "Back"
        back.widthAnchor.constraint(equalToConstant: 44).isActive = true
        back.layer.cornerRadius = 22
        back.clipsToBounds = true
        for label in [hostName, role, count] {
            label.numberOfLines = 1
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.65
        }
        count.setContentCompressionResistancePriority(.required, for: .horizontal)
        hostName.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        role.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        updatePeople(nil)
        hostActions.addArrangedSubview(invite)
        let width = hostActions.widthAnchor.constraint(equalToConstant: 70)
        width.priority = UILayoutPriority(880)
        width.isActive = true
        invite.titleLabel?.numberOfLines = 1
        invite.titleLabel?.adjustsFontSizeToFitWidth = true
        invite.titleLabel?.minimumScaleFactor = 0.65
        invite.layer.cornerRadius = 22
        invite.layer.cornerCurve = .circular
        let channel = Print.row([hostButton, hostActions], gap: 4, equal: false)
        channel.isLayoutMarginsRelativeArrangement = true
        channel.directionalLayoutMargins = .init(top: 3, leading: 5, bottom: 3, trailing: 3)
        channel.backgroundColor = .ink.withAlphaComponent(0.62)
        channel.layer.cornerRadius = 25
        let bar = Print.row([back, channel, who], gap: 7, equal: false)
        bar.alignment = .center
        bar.isLayoutMarginsRelativeArrangement = true
        bar.directionalLayoutMargins = .init(top: 6, leading: 0, bottom: 5, trailing: 0)
        who.accessibilityHint = "Room details, people and recent chat"
        installHeader(bar)

        body.spacing = 9
        let badge = Print.inset([chatStatus], on: Shade(rgb: 0xCE1747).color, pad: 7)
        badge.layer.cornerRadius = 14
        let name = Print.text(room.name, size: 14, weight: .bold, color: .white)
        let roomTag = Print.inset([name], on: .ink.withAlphaComponent(0.55), pad: 7)
        roomTag.layer.cornerRadius = 14
        let tags = Print.row([badge, roomTag], gap: 5, equal: false)
        tags.alignment = .center
        let info = PrintAction(tags, label: "\(room.name), how to play and invite friends") { [weak self] in
            self?.people()
        }
        focus.layer.cornerRadius = 22
        focus.accessibilityLabel = "Hide chat and voting"
        let topic = adaptive([info, Print.trailing(focus)], minimum: 131, equal: false)
        body.addArrangedSubview(topic)
        sky.addSubview(stream)
        stream.clipsToBounds = true
        stream.isUserInteractionEnabled = false
        stream.accessibilityElementsHidden = true
        effectLayer.isUserInteractionEnabled = false
        effectLayer.accessibilityElementsHidden = true
        effectLayer.clipsToBounds = true
        sky.addSubview(effectLayer)
        arrival.alignment = .center
        arrival.isLayoutMarginsRelativeArrangement = true
        arrival.directionalLayoutMargins = .init(top: 4, leading: 4, bottom: 4, trailing: 12)
        arrival.backgroundColor = .ink.withAlphaComponent(UIAccessibility.isReduceTransparencyEnabled ? 1 : 0.78)
        arrival.layer.cornerRadius = 18
        arrival.isUserInteractionEnabled = false
        arrival.isHidden = true
        sky.addSubview(arrival)
        arrival.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            arrival.leadingAnchor.constraint(equalTo: sky.leadingAnchor),
            arrival.trailingAnchor.constraint(lessThanOrEqualTo: sky.trailingAnchor),
            arrival.bottomAnchor.constraint(equalTo: sky.bottomAnchor)
        ])
        movieStatus.alignment = .center
        body.addArrangedSubview(movieStatus)
        body.addArrangedSubview(sky)
        body.addArrangedSubview(chat)
        let height = body.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor, constant: -34)
        height.priority = UILayoutPriority(700)
        NSLayoutConstraint.activate([height, sky.heightAnchor.constraint(greaterThanOrEqualToConstant: 42)])
        reactions.isLayoutMarginsRelativeArrangement = true
        reactions.directionalLayoutMargins = .init(top: 10, leading: 11, bottom: 11, trailing: 11)
        reactions.layer.cornerRadius = 21
        reactions.backgroundColor = .ink.withAlphaComponent(0.79)
        reactions.addArrangedSubview(clockLabel)
        reactions.addArrangedSubview(question)
        reactions.addArrangedSubview(options)
        reactions.isHidden = true
        body.addArrangedSubview(reactions)
        hint.textAlignment = .center
        hint.numberOfLines = 0
        body.addArrangedSubview(hint)
        input.accessibilityLabel = "Add your line to the room"
        input.returnKeyType = .send
        input.enablesReturnKeyAutomatically = true
        input.layer.borderWidth = 0
        input.attributedPlaceholder = NSAttributedString(string: "Add your line…", attributes: [.foregroundColor: UIColor.white.withAlphaComponent(0.8)])
        input.backgroundColor = .clear
        input.textColor = .white
        input.tintColor = .lemonade
        input.addAction(UIAction { [weak self] _ in self?.submitMessage() }, for: .editingDidEndOnExit)
        input.addAction(UIAction { [weak self] _ in self?.updateSend() }, for: .editingChanged)
        input.addAction(UIAction { [weak self] _ in self?.refreshVisibility() }, for: [.editingDidBegin, .editingDidEnd])
        input.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        input.setContentHuggingPriority(UILayoutPriority(215), for: .horizontal)
        send.layer.cornerRadius = 22
        send.layer.cornerCurve = .circular
        let sendSize = send.widthAnchor.constraint(equalToConstant: 65)
        sendSize.priority = UILayoutPriority(890)
        sendSize.isActive = true
        send.isHidden = true
        let box = entry
        box.addArrangedSubview(input)
        box.alignment = .center
        box.backgroundColor = .ink.withAlphaComponent(UIAccessibility.isReduceTransparencyEnabled ? 1 : 0.76)
        box.layer.borderWidth = 1
        box.layer.borderColor = UIColor.white.withAlphaComponent(0.32).cgColor
        box.layer.cornerRadius = 26
        box.isLayoutMarginsRelativeArrangement = true
        box.directionalLayoutMargins = .init(top: 0, leading: 5, bottom: 0, trailing: 4)
        composer.addArrangedSubview(box)
        composer.addArrangedSubview(gift)
        composer.alignment = .center
        let giftSize = gift.widthAnchor.constraint(equalToConstant: 97)
        giftSize.priority = UILayoutPriority(755)
        giftSize.isActive = true
        composer.isLayoutMarginsRelativeArrangement = true
        composer.directionalLayoutMargins = .init(top: 0, leading: 0, bottom: 7, trailing: 0)
        installFooter(composer)
        cinema.changed = { [weak self] message, retry in self?.videoState(message, retry: retry) }
        for (name, selector) in [(UIApplication.didEnterBackgroundNotification, #selector(stop)),
                                 (UIApplication.didBecomeActiveNotification, #selector(start)),
                                 (UIAccessibility.reduceMotionStatusDidChangeNotification, #selector(clearMotion))] {
            NotificationCenter.default.addObserver(self, selector: selector, name: name, object: nil)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        stream.frame = sky.bounds
        effectLayer.frame = sky.bounds
        let messageCount = input.isFirstResponder ? 1 : (view.safeAreaLayoutGuide.layoutFrame.height < 710 ? 2 : 3)
        if visibleMessageCount != messageCount {
            visibleMessageCount = messageCount
            renderEvents()
        }
        let narrow = body.bounds.width < 325 || traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        let hideFaces = faces.arrangedSubviews.isEmpty || body.bounds.width < 350 || traitCollection.preferredContentSizeCategory >= .extraExtraLarge
        if faces.isHidden != hideFaces { faces.isHidden = hideFaces }
        let showFlash = !narrow && send.isHidden && !input.isFirstResponder && !quiet &&
            traitCollection.preferredContentSizeCategory < .extraExtraLarge
        if showFlash && flash.superview == nil { composer.insertArrangedSubview(flash, at: 1) }
        if !showFlash && flash.superview != nil { flash.removeFromSuperview() }
        if narrow && !send.isHidden {
            if gift.superview != nil { gift.removeFromSuperview() }
        } else if gift.superview == nil {
            composer.addArrangedSubview(gift)
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        start()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if presentedViewController != nil && !isMovingFromParent && !isBeingDismissed { return }
        stop()
    }

    @objc private func start() {
        guard viewIfLoaded?.window != nil, navigationController?.topViewController === self,
              let owner = cloud.user, visit == nil, UIApplication.shared.applicationState != .background else { return }
        let current = WalkVisit(room: room, owner: owner)
        visit = current
        reconnecting = false
        chatStatus.text = "JOINING"
        showHint(nil)
        updateSend()
        videoState("Joining room…", retry: false)
        cinema.prepare()
        openingTask = Task { [weak self] in
            let photo = try? await ProgramMedia.photo(current.room.cover, pixels: 1080)
            guard let self, self.visit?.ticket == current.ticket, !Task.isCancelled, !self.showingVideo else { return }
            self.opening.image = photo
        }
        updates = Task { [weak self] in
            var joining = true
            var misses = 0
            while !Task.isCancelled {
                let previousTime = self?.latest?.now
                do {
                    let snapshot: WalkAudience = try await current.update(joining ? "join" : "sync")
                    guard !Task.isCancelled, self?.visit?.ticket == current.ticket else { break }
                    self?.accept(snapshot)
                    joining = false
                    misses = 0
                } catch {
                    guard !Task.isCancelled, self?.visit?.ticket == current.ticket else { break }
                    if Cloud.shared.user != owner {
                        self?.offline()
                        break
                    }
                    if self?.latest?.now == previousTime {
                        self?.offline()
                        joining = true
                        misses += 1
                    }
                }
                let delay = misses == 0 ? (self?.refreshDelay ?? 2.4) : Double(min(misses, 4)) * 3
                try? await Task.sleep(for: .seconds(delay))
            }
        }
    }

    @objc private func stop() {
        updates?.cancel()
        updates = nil
        submission?.cancel()
        submission = nil
        sending = false
        clearRoom()
        guard let current = visit else { return }
        visit = nil
        Task { let _: Bool? = try? await current.update("leave") }
    }

    private func clearRoom() {
        resetHostAction()
        hintTask?.cancel()
        cinema.stop()
        openingTask?.cancel()
        openingTask = nil
        opening.image = nil
        showingVideo = false
        clearMotion()
        clearRound()
        latest = nil
        updatePeople(nil)
        fillRecentChat()
        rows.removeAll()
        chat.arrangedSubviews.forEach { $0.removeFromSuperview() }
    }

    private func offline() {
        clearRoom()
        reconnecting = true
        chatStatus.text = "OFFLINE"
        videoState("Reconnecting…", retry: true)
        showHint("Live chat paused. Check your connection.")
        updateSend()
    }

    private func videoState(_ message: String?, retry: Bool) {
        showingVideo = message == nil
        movieStatus.arrangedSubviews.forEach { $0.removeFromSuperview() }
        movieStatus.isHidden = message == nil
        guard let message else {
            openingTask?.cancel()
            openingTask = nil
            let duration = UIAccessibility.isReduceMotionEnabled ? 0.0 : 0.22
            UIView.transition(with: opening, duration: duration, options: .transitionCrossDissolve) {
                self.opening.image = nil
            }
            return
        }
        if retry {
            movieStatus.addArrangedSubview(Print.text(message, size: 16, color: .paper))
            movieStatus.addArrangedSubview(Print.control("Reconnect", ink: .ink, fill: .lemonade) { [weak self] in
                self?.stop()
                self?.start()
            })
        } else {
            let pill = Print.inset([Print.loading(message, color: .white)], on: .ink.withAlphaComponent(0.55), pad: 11)
            pill.layer.cornerRadius = 19
            movieStatus.addArrangedSubview(pill)
        }
    }

    private var refreshDelay: TimeInterval {
        guard lastRound != nil else { return 2.4 }
        return min(2.4, max(0.35, closesAt - ProcessInfo.processInfo.systemUptime + 0.05))
    }

    private func clearRound() {
        clockTask?.cancel()
        clockTask = nil
        lastRound = nil
        closesAt = 0
        reactions.isHidden = true
        passCard?.removeFromSuperview()
        options.arrangedSubviews.forEach { $0.removeFromSuperview() }
        voteControls.removeAll()
    }

    private func updateRound(_ state: WalkAudience) {
        guard let round = state.round, let remaining = round.remaining(at: state.now) else {
            clearRound()
            return
        }
        let deadline = ProcessInfo.processInfo.systemUptime + remaining
        let samePhase = lastRound?.id == round.id && lastRound?.open == round.open
        closesAt = samePhase ? min(closesAt, deadline) : deadline
        if lastRound != round {
            let changed = !samePhase
            lastRound = round
            let scene = room.scene(round.id)
            question.text = round.open ? scene.question : round.result(in: scene)
            if changed {
                options.arrangedSubviews.forEach { $0.removeFromSuperview() }
                voteControls.removeAll()
                for (index, option) in scene.options.enumerated() {
                    let title = Print.text(option.label, size: 15, weight: .bold, color: .ink)
                    let number = Print.text("", size: 13, weight: .semibold, color: .ink)
                    title.textAlignment = .center
                    number.textAlignment = .center
                    let tile = Print.inset([title, number], on: .paper, pad: 7, gap: 2)
                    let button = PrintAction(tile, label: option.label) { [weak self] in
                        self?.vote(index, roundID: round.id)
                    }
                    options.addArrangedSubview(button)
                    voteControls.append((button, tile, number))
                }
                passCard?.removeFromSuperview()
                if !round.open {
                    let share = Print.quickLink("Send this twist to a friend", art: "MatchPair", on: .lilac, compact: true) { [weak self] in
                        guard let self, self.lastRound?.id == round.id, self.cloud.user != nil,
                              self.closesAt > ProcessInfo.processInfo.systemUptime, !self.sending else { return }
                        self.openMessages(invite: .twist(scene))
                    }
                    passCard = share
                    reactions.addArrangedSubview(share)
                }
                if !UIAccessibility.isReduceMotionEnabled {
                    reactions.alpha = 0.45
                    UIView.animate(withDuration: 0.24) { self.reactions.alpha = 1 }
                }
            }
            for (index, item) in voteControls.enumerated() {
                let picked = round.choice == index
                let winner = !round.open && round.total > 0 && round.votes[index] == round.votes.max()
                let count = round.votes[index]
                let amount = count == 1 ? "1 vote" : "\(count) votes"
                item.amount.text = picked ? "You · \(count)" : amount
                item.button.accessibilityValue = winner ? "Winner, " + amount : amount
                item.button.accessibilityTraits = picked ? [.button, .selected] : .button
                item.tile.backgroundColor = winner || (round.open && picked) ? .lemonade : Shade(rgb: room.colors[index].rgb).color
                item.tile.layer.borderWidth = winner || (round.open && picked) ? 3 : 0
                item.tile.layer.borderColor = UIColor.white.cgColor
            }
            if changed && !round.open {
                UIAccessibility.post(notification: .announcement, argument: question.text)
            }
        }
        updateClock()
        clockTask?.cancel()
        let end = closesAt
        clockTask = Task { [weak self] in
            let dates = round.open && round.choice == nil ? [end - 5, end] : [end]
            for date in dates {
                let delay = date - ProcessInfo.processInfo.systemUptime
                if delay > 0 {
                    do { try await Task.sleep(for: .seconds(delay)) } catch { return }
                }
                guard !Task.isCancelled else { return }
                self?.updateClock()
            }
        }
    }

    private func updateClock() {
        guard let round = lastRound else { return }
        let remaining = closesAt - ProcessInfo.processInfo.systemUptime
        let text = round.stageLabel(remaining: remaining)
        if clockLabel.text != text { clockLabel.text = text }
        passCard?.isEnabled = remaining > 0 && !sending
        let available = round.open && round.choice == nil && remaining > 0 && !sending
        for item in voteControls where item.button.isEnabled != available { item.button.isEnabled = available }
    }

    private func vote(_ index: Int, roundID: Int) {
        guard let current = visit, !sending, let round = lastRound, round.open,
              round.id == roundID, round.choice == nil, closesAt > ProcessInfo.processInfo.systemUptime else { return }
        sending = true
        updateSend()
        showHint(nil)
        submission = Task { [weak self] in
            defer {
                if self?.visit?.ticket == current.ticket {
                    self?.sending = false
                    self?.updateSend()
                }
            }
            do {
                let state: WalkAudience = try await current.update("vote", ["round": String(roundID), "choice": String(index)])
                guard let self, !Task.isCancelled, self.visit?.ticket == current.ticket else { return }
                guard self.latest != nil else { return }
                self.accept(state)
                if self.lastRound?.id == roundID, self.lastRound?.choice != nil {
                    self.successFeedback()
                    UIAccessibility.post(notification: .announcement, argument: "Vote locked")
                } else if let latest = self.lastRound, latest.id != roundID || !latest.open {
                    self.showHint("Voting closed. Try the next round.")
                } else {
                    self.showHint("Vote unconfirmed. Check the tally before trying again.")
                }
            } catch {
                guard !Task.isCancelled, self?.visit?.ticket == current.ticket else { return }
                if self?.lastRound?.id == roundID, self?.lastRound?.choice == nil {
                    self?.showHint("Vote unconfirmed. Check the tally before trying again.")
                }
            }
        }
    }

    private func resetHostAction() {
        hostRequest?.cancel()
        hostRequest = nil
        guard invite.superview == nil else { return }
        hostActions.arrangedSubviews.forEach { $0.removeFromSuperview() }
        hostActions.addArrangedSubview(invite)
    }

    private func checkHost(_ host: WalkAudience.Viewer?) {
        resetHostAction()
        guard let host, let current = visit, host.id != current.owner else { return }
        hostRequest = Task { [weak self] in
            guard let person = try? await Cloud.shared.profile(host.id), !Task.isCancelled,
                  person.id == host.id, !person.following, !person.blocked,
                  let self, self.visit?.ticket == current.ticket, self.cloud.user == current.owner,
                  self.latest?.host?.id == host.id else { return }
            let action = Print.control("Follow", ink: .ink, fill: self.room.accent) { [weak self] in
                self?.followHost(host, in: current)
            }
            action.accessibilityLabel = "Follow chat host " + person.name
            action.titleLabel?.numberOfLines = 1
            action.titleLabel?.adjustsFontSizeToFitWidth = true
            action.titleLabel?.minimumScaleFactor = 0.65
            action.layer.cornerRadius = 22
            action.layer.cornerCurve = .circular
            self.invite.removeFromSuperview()
            self.hostActions.addArrangedSubview(action)
        }
    }

    private func followHost(_ host: WalkAudience.Viewer, in current: WalkVisit) {
        guard visit?.ticket == current.ticket, cloud.user == current.owner, latest?.host?.id == host.id,
              let action = hostActions.arrangedSubviews.first as? UIButton, action !== invite, action.isEnabled else { return }
        action.isEnabled = false
        action.setTitle("…", for: .normal)
        hostRequest = Task { [weak self, weak action] in
            do {
                try Task.checkCancellation()
                guard Cloud.shared.user == current.owner else { return }
                try await Cloud.shared.apply("follow", ["id": host.id.uuidString, "on": true])
                guard !Task.isCancelled, let self, self.visit?.ticket == current.ticket,
                      self.cloud.user == current.owner, self.latest?.host?.id == host.id else { return }
                self.showHint("Following " + host.name, briefly: true)
                self.resetHostAction()
            } catch {
                guard !Task.isCancelled, self?.visit?.ticket == current.ticket, self?.cloud.user == current.owner else { return }
                action?.isEnabled = true
                action?.setTitle("Follow", for: .normal)
                self?.showHint("Couldn’t confirm. Check the host’s profile.")
            }
        }
    }

    private func updatePeople(_ state: WalkAudience?) {
        let host = state?.host
        let own = host != nil && host?.id == cloud.user
        let name = host?.name ?? "Sisi"
        hostName.text = own ? "You" : name
        hostFace.show(name, path: host?.avatar)
        role.text = host == nil ? "WATCH TOGETHER" : "CHAT HOST"
        hostButton.accessibilityLabel = host == nil ? "Room details" : "\(name), chat host, view profile"
        count.text = state.map { "\($0.total) here" } ?? "Room"
        who.accessibilityLabel = (count.text ?? "") + ". Room details, participants and chat"
        let peers = state?.viewers.filter { $0.id != host?.id }.prefix(2) ?? []
        while faces.arrangedSubviews.count > peers.count { faces.arrangedSubviews.last?.removeFromSuperview() }
        for (index, member) in peers.enumerated() {
            if index >= faces.arrangedSubviews.count {
                faces.addArrangedSubview(RoomPortrait(side: 27, ring: .paper))
            }
            (faces.arrangedSubviews[index] as? RoomPortrait)?.show(member.name, path: member.avatar)
        }
        fillRoster()
        view.setNeedsLayout()
    }

    private func accept(_ state: WalkAudience) {
        guard state.now.isFinite, state.now >= (latest?.now ?? 0) else { return }
        let previous = latest
        latest = state
        if previous == nil {
            chatStatus.text = "LIVE CHAT"
            if reconnecting {
                reconnecting = false
                videoState("Joining room…", retry: false)
            }
        }
        updateRound(state)
        refreshVisibility()
        cinema.sync(state.now)
        if previous?.host?.id != state.host?.id { checkHost(state.host) }
        if previous?.host != state.host || previous?.total != state.total || previous?.viewers != state.viewers {
            updatePeople(state)
            if !arrivalIDs.isSubset(of: Set(state.viewers.map(\.id))) { clearArrival() }
            if let previous { welcome(state.arrivals(after: previous)) }
        }
        if previous?.events != state.events || previous?.host?.id != state.host?.id {
            if previous?.host?.id != state.host?.id { rows.removeAll() }
            renderEvents()
            fillRecentChat()
            if let previous {
                let seen = Set(previous.events.map(\.id))
                for event in state.uniqueEvents.filter({ !seen.contains($0.id) }).suffix(2) { animate(event) }
            }
        }
        if previous == nil { showHint(nil) }
        updateSend()
    }

    private func showHint(_ message: String?, briefly: Bool = false) {
        hintTask?.cancel()
        hint.text = message
        hint.isHidden = message == nil
        if let message { UIAccessibility.post(notification: .announcement, argument: message) }
        if briefly {
            hintTask = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
                self?.showHint(nil)
            }
        }
    }

    private func updateSend() {
        let canSend = latest != nil && !sending
        let empty = (input.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        send.isEnabled = canSend && !empty
        send.isHidden = empty
        if empty && send.superview != nil { send.removeFromSuperview() }
        if !empty && send.superview == nil { entry.addArrangedSubview(send) }
        view.setNeedsLayout()
        gift.isEnabled = canSend
        gift.alpha = canSend ? 1 : 0.6
        flash.isEnabled = canSend
        flash.alpha = canSend ? 1 : 0.6
        reactions.isUserInteractionEnabled = canSend
        updateClock()
        input.isEnabled = !sending
        send.setTitle(sending ? "…" : "Send", for: .normal)
    }

    private func submitMessage() {
        let value = (input.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if let replyPrefix, value == replyPrefix.trimmingCharacters(in: .whitespaces) {
            showHint("Write your reply first.", briefly: true)
            return
        }
        guard value.unicodeScalars.count <= 80 else { showHint("Use up to 80 characters."); return }
        post("message", value: value)
    }

    private func reply(to event: WalkAudience.Event) {
        guard !sending, latest?.events.contains(where: { $0.id == event.id }) == true else {
            showHint("That message is no longer available.", briefly: true)
            return
        }
        var draft = input.text ?? ""
        if let replyPrefix, draft.hasPrefix(replyPrefix) {
            draft.removeFirst(replyPrefix.count)
        }
        let prefix = event.name + ", "
        guard prefix.unicodeScalars.count + draft.unicodeScalars.count < 80 else {
            showHint("Shorten your draft before adding a name.")
            return
        }
        replyPrefix = prefix
        input.text = prefix + draft
        if quiet { toggleFocus() }
        updateSend()
        input.becomeFirstResponder()
    }

    private func post(_ kind: String, value: String) {
        guard let current = visit, !sending, latest != nil else { return }
        view.endEditing(true)
        sending = true
        updateSend()
        let key = kind == "message" && pending?.text == value ? pending?.key ?? UUID() : UUID()
        if kind == "message" { pending = (value, key) }
        showHint(nil)
        submission = Task { [weak self] in
            do {
                let state: WalkAudience = try await current.update("send", ["id": key.uuidString, "kind": kind, "body": value])
                guard !Task.isCancelled, let self, self.visit?.ticket == current.ticket else { return }
                if kind == "message" { self.input.text = nil; self.pending = nil; self.replyPrefix = nil }
                if self.latest != nil { self.accept(state) }
                if self.quiet || kind == "gift" {
                    self.showHint(kind == "gift" ? "Flash sent · Free" : "Sent to the room.", briefly: true)
                }
            } catch {
                guard !Task.isCancelled, self?.visit?.ticket == current.ticket else { return }
                self?.showHint(error.localizedDescription)
            }
            self?.sending = false
            self?.updateSend()
        }
    }

    private func toggleFocus() {
        view.endEditing(true)
        quiet.toggle()
        if quiet { clearMotion() }
        focus.setTitle(quiet ? "Show all" : "Clear", for: .normal)
        focus.accessibilityLabel = quiet ? "Show chat and voting" : "Hide chat and voting"
        refreshVisibility()
    }

    private func refreshVisibility() {
        chat.isHidden = quiet
        reactions.isHidden = lastRound == nil || quiet || input.isFirstResponder
        input.layer.borderWidth = 0
        if input.isFirstResponder { clearArrival() }
        view.setNeedsLayout()
    }

    private func renderEvents() {
        guard let latest else { return }
        let visible = latest.uniqueEvents.suffix(visibleMessageCount)
        rows = rows.filter { _, pair in visible.contains(pair.0) }
        for view in chat.arrangedSubviews where !rows.values.contains(where: { $0.1 === view }) {
            view.removeFromSuperview()
        }
        for (index, event) in visible.enumerated() {
            let row = rows[event.id]?.1 ?? bubble(event, hosted: event.author == latest.host?.id)
            rows[event.id] = (event, row)
            if chat.arrangedSubviews.indices.contains(index), chat.arrangedSubviews[index] === row { continue }
            chat.insertArrangedSubview(row, at: index)
        }
    }

    private func bubble(_ event: WalkAudience.Event, hosted: Bool) -> UIView {
        let mine = event.author == cloud.user
        let name = mine ? "You" : event.name
        let text = event.caption(in: room)
        let shade: UIColor
        if let index = Int(event.body), event.kind == "color", room.colors.indices.contains(index) {
            shade = Shade(rgb: room.colors[index].rgb).color
        } else {
            shade = event.gift != nil ? .lemonade : (hosted ? room.accent : .pool)
        }
        let portrait = RoomPortrait(side: 32, ring: shade)
        portrait.show(event.name, path: event.avatar)
        let author = Print.text(name, size: 13, weight: .bold, color: shade)
        author.numberOfLines = 1
        let title = Print.row([author], gap: 6, equal: false)
        title.alignment = .center
        if hosted {
            let tag = Print.text("HOST", size: 10, weight: .heavy, color: .ink)
            let badge = Print.inset([tag], on: room.accent, pad: 0)
            badge.directionalLayoutMargins = .init(top: 1, leading: 5, bottom: 1, trailing: 5)
            badge.layer.cornerRadius = 5
            title.addArrangedSubview(badge)
            tag.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        title.addArrangedSubview(UIView())
        let line = Print.text(text, size: 15, weight: .medium, color: .white)
        line.numberOfLines = 2
        let copy = Print.column([title, line], gap: 1)
        let content = Print.row([portrait, copy], gap: 8, equal: false)
        content.alignment = .center
        if let art = event.gift?.art { content.addArrangedSubview(Print.spot(art, width: 34)) }
        let fill: UIColor = event.gift == nil ? .ink : .indigoPrint
        let face = Print.inset([content], on: fill.withAlphaComponent(UIAccessibility.isReduceTransparencyEnabled ? 1 : 0.68), pad: 7)
        face.directionalLayoutMargins = .init(top: 7, leading: 8, bottom: 7, trailing: 13)
        let button = PrintAction(face, label: name + (hosted ? ", chat host, " : ", ") + text) { [weak self] in self?.eventMenu(event) }
        face.layer.cornerRadius = 20
        if event.gift != nil {
            face.layer.borderWidth = 1
            face.layer.borderColor = UIColor.lemonade.withAlphaComponent(0.7).cgColor
        }
        button.accessibilityHint = mine ? "Message options" : "Reply, profile, report or block"
        let row = Print.column([button], gap: 0)
        row.alignment = .leading
        button.widthAnchor.constraint(lessThanOrEqualTo: row.widthAnchor, multiplier: 0.94).isActive = true
        return row
    }

    private func clearArrival() {
        arrivalTask?.cancel()
        arrivalTask = nil
        arrivalIDs.removeAll()
        arrival.layer.removeAllAnimations()
        arrival.isHidden = true
        arrival.arrangedSubviews.forEach { $0.removeFromSuperview() }
    }

    private func welcome(_ people: [WalkAudience.Viewer]) {
        guard let person = people.first, !quiet, !input.isFirstResponder, presentedViewController == nil,
              sky.bounds.height >= 56, !traitCollection.preferredContentSizeCategory.isAccessibilityCategory else { return }
        clearArrival()
        arrivalIDs = Set(people.map(\.id))
        let portrait = RoomPortrait(side: 28, ring: room.accent)
        portrait.show(person.name, path: person.avatar)
        let title = people.count == 1 ? person.name + " joined" : "\(people.count) people joined"
        let label = Print.text(title, size: 14, weight: .semibold, color: .white)
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        arrival.addArrangedSubview(portrait)
        arrival.addArrangedSubview(label)
        arrival.isHidden = false
        arrival.alpha = 1
        arrival.transform = .identity
        if !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled {
            arrival.alpha = 0
            arrival.transform = CGAffineTransform(translationX: -10, y: 0)
            UIView.animate(withDuration: 0.22) {
                self.arrival.alpha = 1
                self.arrival.transform = .identity
            }
        }
        arrivalTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2.6)) } catch { return }
            self?.clearArrival()
        }
    }

    @objc private func clearMotion() {
        clearArrival()
        stream.subviews.forEach { $0.removeFromSuperview() }
        effectLayer.subviews.forEach { $0.removeFromSuperview() }
    }

    private func animate(_ event: WalkAudience.Event) {
        guard !UIAccessibility.isReduceMotionEnabled, !UIAccessibility.isVoiceOverRunning,
              !ProcessInfo.processInfo.isLowPowerModeEnabled, sky.bounds.height > 58 else { return }
        if quiet {
            if event.author == cloud.user, let gift = event.gift { celebrate(gift) }
            return
        }
        if let row = rows[event.id]?.1 {
            row.alpha = 0
            row.transform = CGAffineTransform(translationX: 0, y: 14)
            UIView.animate(withDuration: 0.28, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                row.alpha = 1
                row.transform = .identity
            }
        }
        if let present = event.gift { celebrate(present) }
        guard event.kind == "color", let index = Int(event.body), room.colors.indices.contains(index) else { return }
        let swatch = room.colors[index]
        let label = Print.text(swatch.name, size: 14, weight: .bold, color: .ink)
        label.numberOfLines = 1
        label.adjustsFontSizeToFitWidth = true
        let chip = Print.inset([label], on: Shade(rgb: swatch.rgb).color, pad: 10)
        chip.layer.cornerRadius = 18
        let width = min(stream.bounds.width, label.intrinsicContentSize.width + 20)
        chip.frame = CGRect(x: stream.bounds.width - width, y: stream.bounds.height - 38, width: width, height: 38)
        stream.addSubview(chip)
        let shift = min(110, stream.bounds.height - 40)
        UIView.animateKeyframes(withDuration: 2.1, delay: 0, options: .allowUserInteraction) {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 1) {
                chip.transform = CGAffineTransform(translationX: -12, y: -shift)
            }
            UIView.addKeyframe(withRelativeStartTime: 0.65, relativeDuration: 0.35) { chip.alpha = 0 }
        } completion: { _ in chip.removeFromSuperview() }
    }

    private func celebrate(_ item: WalkGift) {
        let count = item == .camera ? 1 : (item == .postcard ? 5 : 9)
        let origin = CGPoint(x: effectLayer.bounds.midX, y: effectLayer.bounds.maxY)
        let area = effectLayer.bounds.insetBy(dx: 36, dy: 30)
        guard area.width > 0, area.height > 0 else { return }
        for index in 0..<count {
            let stamp = UIImageView(image: UIImage(named: item.art))
            let progress = count == 1 ? 0.5 : CGFloat(index) / CGFloat(count - 1)
            let arc = sin(progress * .pi)
            let distance = item == .trophy ? CGFloat((index * 7) % 9) / 10 : 0.06 + 0.21 * arc
            let target = CGPoint(x: area.minX + progress * area.width, y: area.maxY - distance * area.height)
            let side: CGFloat = index == count / 2 ? 94 : 48
            stamp.contentMode = .scaleAspectFit
            stamp.bounds.size = CGSize(width: side, height: side)
            stamp.center = item == .trophy ? CGPoint(x: target.x, y: 0) : origin
            stamp.alpha = 0
            stamp.transform = CGAffineTransform(scaleX: 0.35, y: 0.35)
            effectLayer.addSubview(stamp)
            UIView.animateKeyframes(withDuration: 2.5, delay: Double(index) * 0.08, options: [.allowUserInteraction]) {
                UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.33) {
                    stamp.alpha = 1
                    stamp.center = target
                    stamp.transform = CGAffineTransform(rotationAngle: (progress - 0.5) * 0.86)
                }
                UIView.addKeyframe(withRelativeStartTime: 0.64, relativeDuration: 0.36) {
                    stamp.alpha = 0
                    stamp.center.y += item == .trophy ? 48 : -38
                }
            } completion: { _ in stamp.removeFromSuperview() }
        }
    }

    private func panel(_ name: String, giftHeight: CGFloat? = nil, exit: String = "Done") -> WalkPage {
        let night = giftHeight != nil
        view.endEditing(true)
        let page = WalkPage()
        page.dark = night
        page.loadViewIfNeeded()
        page.body.spacing = 14
        let close = Print.control(exit, ink: night ? .white : .printInk) { [weak page] in page?.dismiss(animated: true) }
        let closeSize = close.widthAnchor.constraint(equalToConstant: 74)
        closeSize.priority = UILayoutPriority(950)
        closeSize.isActive = true
        close.layer.cornerRadius = 21
        let heading = Print.row([Print.display(name, size: 26, color: night ? .white : .printInk), close], gap: 8, equal: false)
        heading.alignment = .center
        close.setContentCompressionResistancePriority(.required, for: .horizontal)
        page.body.addArrangedSubview(heading)
        if let depth = giftHeight {
            let preferred = UISheetPresentationController.Detent.custom { min($0.maximumDetentValue, depth) }
            page.sheetPresentationController?.detents = traitCollection.preferredContentSizeCategory >= .extraExtraExtraLarge ? [.large()] : [preferred, .large()]
        } else {
            page.sheetPresentationController?.detents = [.medium(), .large()]
        }
        page.sheetPresentationController?.prefersEdgeAttachedInCompactHeight = true
        page.sheetPresentationController?.prefersGrabberVisible = true
        return page
    }

    private func giftRow(_ items: [UIView]) -> UIStackView {
        if traitCollection.preferredContentSizeCategory >= .extraExtraExtraLarge || body.bounds.width < 295 {
            return Print.column(items, gap: 10)
        }
        return Print.row(items, gap: 7)
    }

    private func gifts() {
        guard let visit, latest != nil, !sending, presentedViewController == nil else { return }
        let sheet = panel("Room gifts", giftHeight: 427)
        sheet.body.spacing = 12
        let wallet = PrintAction(CoinMeter(compact: true), label: "City Coins, top up and see costs") { [weak self, weak sheet] in
            sheet?.dismiss(animated: true) { self?.push(CoinPage()) }
        }
        let choices = WalkGift.allCases.enumerated().map { index, item -> UIView in
            let tint: UIColor = [.pool, .petal, .lemonade][index]
            let name = Print.text(item.name, size: 16, weight: .bold, color: .white)
            let price = Print.text(item.priceLabel, size: 14, weight: .bold, color: tint)
            name.textAlignment = .center
            price.textAlignment = .center
            let art = Print.art(UIImage(named: item.art), ratio: 1, fit: true, aspectPriority: .defaultLow)
            art.heightAnchor.constraint(equalToConstant: 73).isActive = true
            let face = Print.inset([art, name, price], on: tint.withAlphaComponent(0.13), pad: 9, gap: 6)
            face.layer.borderWidth = 1
            face.layer.borderColor = tint.withAlphaComponent(0.38).cgColor
            let action = PrintAction(face, label: item.name + ", " + item.priceLabel) { [weak self, weak sheet] in
                sheet?.dismiss(animated: true) {
                    guard let self, self.visit?.ticket == visit.ticket else { return }
                    if item.price == 0 { self.post("gift", value: item.rawValue) }
                    else { self.confirmGift(item, visit: visit) }
                }
            }
            face.layer.cornerRadius = 23
            return action
        }
        sheet.body.addArrangedSubview(giftRow(choices))
        sheet.body.addArrangedSubview(wallet)
        sheet.body.addArrangedSubview(Print.text("Flash is free. Confirm the cost before sending other gifts. Each plays once for the room. Nobody receives coins or cash.", size: 14, color: .paper))
        present(sheet, animated: true)
    }

    private func insufficient(_ item: WalkGift, balance: Int) {
        notice("Not enough coins", "\(item.name) costs \(item.price) coins. You have \(balance) coins. Nothing was spent.",
               confirm: "Top up", dismissTitle: "Cancel") { [weak self] in self?.push(CoinPage()) }
    }

    private func confirmGift(_ item: WalkGift, visit: WalkVisit) {
        let wallet = CityWallet.shared
        guard !sending, showingVideo, latest != nil, !wallet.offline, let balance = wallet.balance else {
            notice("Not ready yet", "Wait for the room and balance to sync. Nothing was spent.")
            return
        }
        if balance < item.price { insufficient(item, balance: balance); return }
        let test = wallet.sandbox
        let key = unresolved[item] ?? UUID()
        let effect = item == .postcard ? "a fan of postcards" : "a shower of trophies"
        let retry = unresolved[item] != nil
        let detail = retry ? "Check the last request for \(item.name). If it hasn’t gone through, this will send it once." :
            "Share \(effect) in \(room.name) once. This is a room effect, with no payout."
        let sheet = panel(retry ? "Check gift" : "Send gift", giftHeight: 364, exit: "Cancel")
        let tone: UIColor = item == .postcard ? .petal : .lemonade
        let heading = Print.display(item.name, size: 26, color: .ink, design: .serif)
        let copy = Print.column([heading, Print.text(detail, size: 15, weight: .medium, color: .ink)], gap: 5)
        let preview = Print.inset([Print.sideBySide(copy, art: item.art, width: 84, leading: true)], on: tone, pad: 16)
        preview.layer.cornerRadius = 22
        sheet.body.addArrangedSubview(preview)
        func amount(_ label: String, _ count: Int, _ color: UIColor) -> UIView {
            let value = Print.display(count.formatted(), size: 24, color: color)
            let caption = Print.text(label, size: 13, weight: .semibold, color: .paper)
            let block = Print.column([caption, value], gap: 5)
            block.alignment = .center
            return block
        }
        sheet.body.addArrangedSubview(giftRow([amount("Balance", balance, .white), amount("Cost", item.price, tone),
                                                     amount("After gift", balance - item.price, .lemonade)]))
        let deliver = { [weak self] in
            guard let self, self.visit?.ticket == visit.ticket, self.showingVideo, self.latest != nil, !self.sending else { return }
            self.sending = true
            self.unresolved[item] = key
            self.updateSend()
            self.showHint("Sending \(item.name)…")
            Task { [weak self] in
                do {
                    let result = try await wallet.sendGift(item, visit: visit, key: key, quoted: balance, test: test)
                    self?.unresolved[item] = nil
                    guard let self, self.visit?.ticket == visit.ticket else { return }
                    self.sending = false
                    if self.latest != nil { self.accept(result) }
                    switch result.wallet?.result {
                    case "sent":
                        self.successFeedback()
                        self.showHint("\(item.name) sent · \(item.price) coins spent")
                    case "duplicate": self.showHint("Already sent. No additional charge.")
                    case "short": self.insufficient(item, balance: wallet.balance ?? 0)
                    default: self.showHint("Balance changed. Please check it and try again.")
                    }
                    self.updateSend()
                } catch {
                    await wallet.refresh()
                    guard let self, self.visit?.ticket == visit.ticket else { return }
                    self.sending = false
                    self.updateSend()
                    self.showHint("Gift unconfirmed. Check City Coins & history before retrying.")
                }
            }
        }
        let button = Print.control("Send · \(item.price) coins", ink: .ink, fill: .lemonade) { [weak sheet] in
            sheet?.dismiss(animated: true, completion: deliver)
        }
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 54).isActive = true
        button.layer.cornerRadius = 26
        sheet.body.addArrangedSubview(button)
        present(sheet, animated: true)
    }

    private func fillRoster() {
        guard let sheet = peopleSheet, let roster else { return }
        roster.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let latest, let current = visit else {
            roster.addArrangedSubview(Print.text("Waiting for the room…", size: 16))
            return
        }
        roster.addArrangedSubview(Print.display("\(latest.total) here · Including you", size: 20))
        if latest.host?.id == current.owner {
            roster.addArrangedSubview(Print.text("You’re the chat host. Ask the room which twist they picked.", size: 15, weight: .semibold))
        }
        if latest.total > latest.viewers.count + 1 {
            roster.addArrangedSubview(Print.text("Showing \(latest.viewers.count) other members", size: 14))
        }
        for viewer in latest.viewers {
            let person = Photographer(id: viewer.id, name: viewer.name, avatar: viewer.avatar,
                                      pendingAvatar: nil, following: false, follows: false, blocked: false)
            let role = viewer.id == latest.host?.id ? "Chat host · View profile" : "View profile"
            let face = sheet.identity(person, note: role, size: 42, textColor: .printInk)
            let open = PrintAction(face, label: viewer.name + ", " + role) { [weak self, weak sheet] in
                sheet?.dismiss(animated: true) {
                    guard let self, self.visit?.ticket == current.ticket else { return }
                    self.push(ProfilePage(viewer.id))
                }
            }
            let more = Print.control("More") { [weak self, weak sheet] in
                sheet?.dismiss(animated: true) {
                    guard let self, self.visit?.ticket == current.ticket else { return }
                    self.showMemberOptions(viewer.id, name: viewer.name, post: nil)
                }
            }
            more.accessibilityLabel = "Report or block " + viewer.name
            roster.addArrangedSubview(sheet.adaptive([open, Print.trailing(more)], minimum: 128, equal: false))
        }
    }

    private func fillRecentChat() {
        guard let sheet = peopleSheet, let recentChat else { return }
        recentChat.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard let current = visit, let latest, !latest.events.isEmpty else { return }
        recentChat.addArrangedSubview(Print.display("Recent chat", size: 21))
        for event in latest.uniqueEvents.reversed() {
            let title = event.name + " · " + event.caption(in: room)
            recentChat.addArrangedSubview(Print.control(title) { [weak self, weak sheet] in
                sheet?.dismiss(animated: true) {
                    guard let self, self.visit?.ticket == current.ticket else { return }
                    self.eventMenu(event)
                }
            })
        }
    }

    private func people() {
        guard presentedViewController == nil else { return }
        let sheet = panel(room.name)
        peopleSheet = sheet
        sheet.sheetPresentationController?.detents = [.large()]
        sheet.body.addArrangedSubview(Print.text("Watch the same looping scene together. The chat host is a member of the room. Vote for a twist and the top picks become the story’s ending. Chat, voting and Flash are free.", size: 16))
        let invite = Print.quickLink("Invite a friend", art: "Mailbox", on: room.accent) { [weak self, weak sheet] in
            sheet?.dismiss(animated: true) {
                guard let self else { return }
                self.openMessages(invite: .live(self.room))
            }
        }
        let toggle = Print.control(quiet ? "Show all" : "Clear screen") { [weak self, weak sheet] in
            self?.toggleFocus()
            sheet?.dismiss(animated: true)
        }
        sheet.body.addArrangedSubview(sheet.adaptive([invite, toggle], minimum: 146))
        let members = Print.column([], gap: 12)
        let messages = Print.column([], gap: 8)
        sheet.body.addArrangedSubview(members)
        sheet.body.addArrangedSubview(messages)
        roster = members
        recentChat = messages
        fillRoster()
        fillRecentChat()
        sheet.body.addArrangedSubview(Print.display("Color reactions", size: 21))
        for (index, sample) in room.colors.enumerated() {
            let shade = Shade(rgb: sample.rgb)
            sheet.body.addArrangedSubview(Print.control("Share " + sample.name + " in chat", ink: shade.foreground, fill: shade.color) { [weak sheet, weak self] in
                sheet?.dismiss(animated: true) { self?.post("color", value: String(index)) }
            })
        }
        sheet.body.addArrangedSubview(Print.display("Scene credits", size: 21))
        let sources = room.sources
        for (index, slug) in sources.pages.enumerated() {
            sheet.body.addArrangedSubview(Print.control("\(sources.credit) · Pexels \(index + 1)") {
                if let url = URL(string: "https://www.pexels.com/video/\(slug)/") { UIApplication.shared.open(url) }
            })
        }
        sheet.body.addArrangedSubview(Print.control("Report scene", ink: .removalInk) { [weak sheet, room] in
            let address = SitePage.support
            var url = URLComponents()
            url.scheme = "mailto"
            url.path = address
            url.queryItems = [URLQueryItem(name: "subject", value: "Scene report · " + room.name)]
            if let url = url.url, UIApplication.shared.canOpenURL(url) { UIApplication.shared.open(url) }
            else { sheet?.notice("Report scene", "Email " + address + " with the room name and your concern.", confirm: "Copy email") { UIPasteboard.general.string = address } }
        })
        present(sheet, animated: true)
    }

    private func eventMenu(_ event: WalkAudience.Event) {
        guard let current = visit, presentedViewController == nil else { return }
        let sheet = panel(event.name)
        sheet.body.addArrangedSubview(Print.text(event.caption(in: room), size: 17))
        func option(_ title: String, danger: Bool = false, action: @escaping (LiveWalkPage) -> Void) {
            sheet.body.addArrangedSubview(Print.control(title, ink: danger ? .removalInk : .printInk) { [weak self, weak sheet] in
                sheet?.dismiss(animated: true) {
                    guard let self, self.visit?.ticket == current.ticket else { return }
                    action(self)
                }
            })
        }
        if event.author == current.owner {
            option("Remove from room", danger: true) { page in
                page.notice("Remove this item?", "This hides it for everyone. Spent coins won’t be returned.", confirm: "Remove") { [weak page] in
                    page?.moderateEvent(event, in: current, reason: nil)
                }
            }
        } else {
            option("Reply in chat") { $0.reply(to: event) }
            option("View profile") { $0.push(ProfilePage(event.author)) }
            option("Report this item", danger: true) { page in
                page.chooseReportReason(kind: "room item", name: event.name, owner: current.owner,
                                        effect: "This item will be hidden from you and sent for review.") { [weak page] reason in
                    page?.moderateEvent(event, in: current, reason: reason)
                }
            }
            option("Block user", danger: true) { $0.block(event.author, name: event.name) }
        }
        present(sheet, animated: true)
    }

    private func moderateEvent(_ event: WalkAudience.Event, in current: WalkVisit, reason: String?) {
        performWork(reason == nil ? "Removing…" : "Sending report…") { [weak self] in
            var data = ["id": event.id.uuidString]
            if let reason { data["reason"] = reason }
            let _: Bool = try await current.update(reason == nil ? "remove" : "report", data)
            guard let self, self.visit?.ticket == current.ticket else { return }
            self.stop()
            self.start()
            self.notice(reason == nil ? "Removed" : "Report sent", reason == nil ? "The item has been hidden." : "Thanks for helping keep this room safe.")
        }
    }
}
