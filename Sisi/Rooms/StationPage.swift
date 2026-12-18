import UIKit
import AVFoundation

final class StationPage: MemberPage {
    private let room: Station
    private let owner: String
    private let transport = Print.column([], gap: 8)
    private var saveRequest: Task<Void, Never>?
    private var saving = false
    private let saveSlot = Print.column([], gap: 0)
    private enum Shelf: String, CaseIterable { case films = "Films", colors = "Colors", city = "People" }
    private var shelf = Shelf.films
    private var filmPage = 0
    private var colorPage = 0
    private let shelfButtons = Print.column([], gap: 0)
    private let shelfItems = Print.column([], gap: 13)
    private let neighbors = Print.column([], gap: 10)
    private var neighborRequest: Task<Void, Never>?
    private lazy var audioButtons = adaptive([])
    private lazy var trackRows: [UIStackView] = stride(from: 0, to: room.tracks.count, by: 2).map { _ in
        self.adaptive([])
    }
    private lazy var timeRow = adaptive([nowPlaying, elapsed])
    private lazy var restart = Print.control("Restart", ink: .paper) { [weak self] in
        self?.stopFollowingClock()
        self?.player?.seek(to: .zero)
    }
    private lazy var steps = adaptive([
        Print.control("Back 15s", ink: .paper) { [weak self] in self?.skip(-15) },
        Print.control("Ahead 15s", ink: .paper) { [weak self] in self?.skip(15) }
    ])
    private var trackIndex = 0
    private var radioRequest: Task<Void, Never>?
    private var syncWhenReady = false
    private var filmRequest: Task<Void, Never>?
    private var trackStatus: NSKeyValueObservation?
    private lazy var play = Print.control("Play", ink: .ink, fill: .lemonade) { [weak self] in self?.toggleAudio() }
    private let nowPlaying = Print.text("", size: 15, weight: .semibold, color: .paper)
    private var player: AVPlayer?
    private var lastStatus: NSKeyValueObservation?
    private var tick: Any?
    private let elapsed = Print.text("", size: 15, weight: .semibold, color: .paper, mono: true)
    private let syncButton = Print.control("Listen together", ink: .ink, fill: .spearmint) {}
    private var followingClock = false
    private var synchronization: Task<Void, Never>?
    private var request = UUID()
    private weak var invitationPicker: InboxPage?

    init(_ room: Station, track: Station.Track? = nil) {
        self.room = room
        self.trackIndex = room.tracks.firstIndex(where: { $0.file == track?.file }) ?? 0
        self.owner = ColorBook.shared.owner
        super.init(nibName: nil, bundle: nil)
        dark = true
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = room.video ? .ink : .indigoPrint
        title = room.name
        let cover = ProgramCover(room.feature.file, tint: room.theme,
                                 focus: room == .blue ? 0.32 : 0.5, label: room.feature.description)
        let aspect = cover.heightAnchor.constraint(equalTo: cover.widthAnchor, multiplier: 0.78)
        aspect.priority = .defaultHigh
        let limit = cover.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor,
                                                  multiplier: 0.48)
        limit.priority = UILayoutPriority(990)
        NSLayoutConstraint.activate([aspect, limit, cover.heightAnchor.constraint(greaterThanOrEqualToConstant: 142)])
        addCover(cover, showsBack: true)
        let name = Print.display(room.name, size: 34, color: .paper, design: .serif)
        let style = Print.text(room.category, size: 15, weight: .bold, color: room.theme)
        let caption = Print.column([name, style], gap: 3)
        let byline = Print.sideBySide(caption, art: room.video ? "CallVideo" : "Headphones", width: 54)
        body.addArrangedSubview(byline)
        body.addArrangedSubview(transport)
        if let episode = room.episode {
            transport.addArrangedSubview(filmCard(episode))
        } else {
            syncButton.addAction(UIAction { [weak self] _ in self?.sync() }, for: .touchUpInside)
            prepareRadio()
        }

        let join = room.video ? "Join video" : "Join voice"
        let enter = Print.control(join, ink: .paper) { [weak self] in
            guard let self, self.owner == self.book.owner else { return }
            self.push(CallPage(.room(self.room), kind: self.room.video ? .video : .voice))
        }
        body.addArrangedSubview(adaptive([
            saveSlot, enter,
            Print.quickLink("Invite", art: "FieldMap", on: .spearmint, compact: true) { [weak self] in
                guard let self else { return }
                let tracks = self.room.tracks
                let selected = tracks.indices.contains(self.trackIndex) ? tracks[self.trackIndex] : nil
                let invitation = SocialInvite.room(self.room, track: selected)
                if self.cloud.user == nil { self.openMessages(invite: invitation) }
                else {
                    let page = InboxPage(invite: invitation)
                    self.invitationPicker = page
                    self.push(page)
                }
            }
        ], minimum: 95))
        body.addArrangedSubview(ProgramPhoto.retryRow(ink: room.theme))
        body.addArrangedSubview(shelfButtons)
        body.addArrangedSubview(shelfItems)
        renderShelf()
        body.addArrangedSubview(Print.control("More rooms", ink: .paper) { [weak self] in
            guard let self else { return }
            if self.navigationController?.viewControllers.dropLast().last is StationsPage { self.pop() }
            else { self.push(StationsPage()) }
        })
        NotificationCenter.default.addObserver(self, selector: #selector(pause),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        renderSave()
    }

    private func renderShelf() {
        shelfButtons.arrangedSubviews.forEach { $0.removeFromSuperview() }
        shelfItems.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let buttons = Shelf.allCases.map { item in
            Print.option(item.rawValue, selected: item == shelf, darkAccent: room.theme) { [weak self] in
                guard let self, self.shelf != item else { return }
                self.shelf = item
                self.selectShelfPage()
                self.refresh()
            }
        }
        shelfButtons.addArrangedSubview(adaptive(buttons, minimum: 85))
        switch shelf {
        case .films:
            let films = room.filmShelf
            let slice = pageRange(total: films.count, size: 3, page: filmPage)
            shelfItems.addArrangedSubview(pager("Films", range: slice, total: films.count))
            for film in films[slice] {
                shelfItems.addArrangedSubview(filmCard(film))
            }
        case .colors:
            shelfItems.addArrangedSubview(Print.display(room.topic, size: 24, color: .paper))
            shelfItems.addArrangedSubview(Print.text("Find a shade on your street or invite a friend to look for it.", size: 15, color: .paper))
            shelfItems.addArrangedSubview(huntButton(room.shade))
            let prompts = room.photoShelf
            let slice = pageRange(total: prompts.count, size: 4, page: colorPage)
            shelfItems.addArrangedSubview(pager("Colors", range: slice, total: prompts.count))
            for start in stride(from: slice.lowerBound, to: slice.upperBound, by: 2) {
                let pair = prompts[start..<min(start + 2, slice.upperBound)]
                shelfItems.addArrangedSubview(adaptive(pair.map { colorPrompt($0) }, minimum: 140))
            }
            if room == .vinyl && slice.upperBound == prompts.count {
                let still = ProgramPhoto("window-guitar-14s.jpg", tint: room.theme, ratio: 0.95,
                                         label: "Guitar in window light")
                shelfItems.addArrangedSubview(still)
                shelfItems.addArrangedSubview(Print.text("By the window", size: 15, color: room.theme))
            }
        case .city:
            shelfItems.addArrangedSubview(neighbors)
        }
    }

    private func selectShelfPage() {
        filmRequest?.cancel()
        filmRequest = nil
        renderShelf()
        view.layoutIfNeeded()
        reveal(shelfItems)
        scrollToHeading(shelfButtons, animated: !UIAccessibility.isReduceMotionEnabled)
        UIAccessibility.post(notification: .layoutChanged, argument: shelfItems.arrangedSubviews.first)
    }

    private func pageRange(total: Int, size: Int, page: Int) -> Range<Int> {
        let start = min(max(page, 0) * size, total)
        return start..<min(total, start + size)
    }

    // Create views for this page only. Turning pages releases the previous
    // network images without changing the room, audio track or invite state.
    private func pager(_ section: String, range: Range<Int>, total: Int) -> UIView {
        let position = "\(range.lowerBound + 1)–\(range.upperBound) of \(total)"
        let count = Print.text(position, size: 14, weight: .bold, color: .paper, mono: true)
        count.textAlignment = .center
        count.accessibilityLabel = "\(section) \(position)"
        func turn(_ text: String, by delta: Int, enabled: Bool) -> UIButton {
            let button = Print.control(text, ink: room.theme) { [weak self] in
                guard let self else { return }
                switch self.shelf {
                case .films: self.filmPage += delta
                case .colors: self.colorPage += delta
                case .city: return
                }
                self.selectShelfPage()
            }
            button.accessibilityLabel = text + " " + section.lowercased()
            button.isEnabled = enabled
            return button
        }
        return adaptive([turn("Previous", by: -1, enabled: range.lowerBound > 0), count,
                         turn("Next", by: 1, enabled: range.upperBound < total)], minimum: 90)
    }

    private func colorPrompt(_ prompt: Station.PhotoPrompt) -> UIView {
        let photo = ProgramPhoto(prompt.file, tint: .paper, ratio: 1.05)
        let title = Print.text(prompt.title, size: 17, weight: .bold, color: prompt.shade.foreground)
        let hex = Print.text(prompt.shade.hex, size: 15, color: prompt.shade.foreground, mono: true)
        let label = Print.inset([title, hex], on: prompt.shade.color, pad: 10, gap: 3)
        let walk = PrintAction(Print.column([photo, label], gap: 0), label: "Find " + prompt.title,
                               detail: prompt.shade.hex) { [weak self] in self?.hunt(prompt.shade) }
        walk.accessibilityHint = "Start or resume this color walk"
        let invite = Print.quickLink("Invite a friend", art: "FieldMap", on: .spearmint, compact: true) { [weak self] in
            self?.openMessages(invite: .color(prompt.shade))
        }
        invite.accessibilityLabel = "Invite a friend to find " + prompt.title
        let credit = Print.text("Photo by " + prompt.author, size: 14, color: .paper)
        return Print.column([walk, invite, credit], gap: 4)
    }

    private func filmCard(_ film: Station.Film) -> UIView {
        let ratio: CGFloat = film.landscape ? 9.0 / 16.0 : 1.55
        let photo = ProgramPhoto(film.slug + ".jpg", tint: room.theme, ratio: ratio,
                                 pixels: film.landscape ? 960 : 560)
        let label = Print.display(film.title, size: 21, color: .ink)
        let action = film.silent ? "Play silent short" : "Play episode"
        let cue = Print.text(action + "  ·  " + film.length, size: 15, weight: .bold, color: .ink)
        let card: UIStackView
        if film.landscape {
            card = Print.column([photo, Print.inset([label, cue], on: room.theme, pad: 12)], gap: 0)
        } else {
            let line = Print.row([photo, Print.column([label, cue], gap: 7)], gap: 14, equal: false)
            line.alignment = .center
            photo.widthAnchor.constraint(equalTo: line.widthAnchor, multiplier: 0.28).isActive = true
            card = Print.inset([line], on: film.silent || film.slug == room.episode?.slug ? .paper : room.theme, pad: 10)
        }
        return PrintAction(card, label: film.title, detail: cue.text) { [weak self] in
            self?.openFilm(film, cue: cue)
        }
    }

    private func openFilm(_ film: Station.Film, cue: UILabel) {
        guard filmRequest == nil, UIApplication.shared.applicationState == .active else { return }
        pause()
        let title = cue.text
        cue.text = "Opening…"
        filmRequest = Task { [weak self, weak cue] in
            defer {
                cue?.text = title
                if !Task.isCancelled { self?.filmRequest = nil }
            }
            do {
                let url = try await ProgramMedia.url(for: film.slug + ".mp4")
                guard let self, !Task.isCancelled, self.viewIfLoaded?.window != nil,
                      UIApplication.shared.applicationState == .active,
                      self.owner == self.book.owner else { return }
                self.push(ClipPage(url, program: film))
            } catch {
                guard let self, !Task.isCancelled else { return }
                if error is MediaLimitError {
                    self.notice("Daily media limit", error.localizedDescription)
                    return
                }
                self.cloud.report("media")
                self.notice("Film unavailable", "Check your connection and try again.", confirm: "Retry") {
                    [weak self, weak cue] in
                    if let cue { self?.openFilm(film, cue: cue) }
                }
            }
        }
    }

    // Curate real, approved photographs by color. Authors are never presented
    // as listeners, hosts or participants in the room.
    override func refresh() {
        neighborRequest?.cancel()
        neighbors.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard shelf == .city else { return }
        let hue = ColorQuest.custom(room.shade).name
        neighbors.addArrangedSubview(Print.display(hue + " on City wall", size: 23, color: .paper))
        guard let member = cloud.user else {
            neighbors.addArrangedSubview(Print.control("Sign in to meet photographers", ink: room.theme) { [weak self] in
                self?.push(AccountPage())
            })
            return
        }
        neighbors.addArrangedSubview(Print.quickLink("Find friends", art: "Walker", on: .cornflower, compact: true) { [weak self] in
            self?.push(PeoplePage(.find))
        })
        let busy = Print.text("Finding color cards…", size: 15, color: .paper)
        neighbors.addArrangedSubview(busy)
        neighborRequest = Task { [weak self] in
            defer { busy.removeFromSuperview() }
            do {
                let posts: [WallCard] = try await Cloud.shared.rpc("wall", ["hue": hue])
                guard let self, !Task.isCancelled, self.cloud.user == member, self.owner == self.book.owner else { return }
                var authors = Set<UUID>()
                for post in posts where post.status == "approved" && post.hue == hue {
                    guard let path = post.photos.first, authors.insert(post.author).inserted else { continue }
                    let photo = Print.art(nil, ratio: 1)
                    photo.widthAnchor.constraint(equalToConstant: 72).isActive = true
                    photo.backgroundColor = self.room.shade.color
                    self.photo(path, in: photo)
                    let label = Print.text(post.name, size: 19, weight: .heavy, color: .ink)
                    let place = Print.text(post.city.isEmpty ? post.day : post.city, size: 15, color: .ink)
                    let row = Print.row([photo, Print.column([label, place], gap: 3)], gap: 12, equal: false)
                    row.alignment = .center
                    let author = PrintAction(Print.inset([row], on: .paper, pad: 9), label: post.name,
                                             detail: place.text) { [weak self] in
                        self?.push(ProfilePage(post.author))
                    }
                    author.accessibilityHint = "Open photographer profile"
                    self.neighbors.addArrangedSubview(author)
                    self.neighbors.addArrangedSubview(Print.control("View walk and comments", ink: self.room.theme) {
                        [weak self] in self?.push(DiscussionPage(post.id))
                    })
                    if authors.count == 3 { break }
                }
                if authors.isEmpty {
                    self.neighbors.addArrangedSubview(self.huntButton(self.room.shade))
                    self.neighbors.addArrangedSubview(Print.text("No cards in this color yet. Start with three photos.",
                                                                  size: 16, color: .paper))
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.neighbors.addArrangedSubview(Print.control("Reload color cards", ink: self.room.theme) { [weak self] in
                    self?.refresh()
                })
            }
        }
    }

    private func renderSave(setting desired: Bool? = nil) {
        guard !saving, owner == book.owner else { return }
        saveRequest?.cancel()
        saving = desired != nil
        saveSlot.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let busy = Print.text(saving ? "Saving…" : "Checking…", size: 15, color: .paper)
        busy.textAlignment = .center
        busy.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        saveSlot.addArrangedSubview(busy)
        saveRequest = Task { [weak self] in
            guard let self else { return }
            defer {
                busy.removeFromSuperview()
                if desired != nil { self.saving = false }
            }
            do {
                let keys = try await cloud.savedRooms(setting: desired == nil ? nil : room, saved: desired == true)
                try Task.checkCancellation()
                let saved = keys.contains(room.rawValue)
                let save = Print.control(saved ? "Unsave" : "Save room", ink: saved ? .ink : .paper,
                                         fill: saved ? room.theme : nil) { [weak self] in
                    self?.renderSave(setting: !saved)
                }
                if saved { save.accessibilityTraits.insert(.selected) }
                saveSlot.addArrangedSubview(save)
                if desired != nil {
                    UIAccessibility.post(notification: .announcement, argument: saved ? "Room saved" : "Removed from saved")
                }
            } catch {
                guard !Task.isCancelled, owner == book.owner else { return }
                saveSlot.addArrangedSubview(Print.control("Retry", ink: room.theme) { [weak self] in
                    self?.renderSave(setting: desired)
                })
                if desired != nil { notice("Couldn’t update saved rooms", error.localizedDescription) }
            }
        }
    }

    private func prepareRadio() {
        let muted = self.player?.isMuted ?? false
        releasePlayer()
        transport.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let tracks = room.tracks
        guard tracks.indices.contains(trackIndex) else { return }
        let selected = tracks[trackIndex]
        let track = Print.text(selected.title, size: 21, weight: .bold, color: room.theme)
        transport.addArrangedSubview(Print.column([track, Print.text(selected.artist, size: 16, color: .paper)], gap: 3))
        if tracks.count > 1 {
            for row in trackRows {
                row.arrangedSubviews.forEach { $0.removeFromSuperview() }
                transport.addArrangedSubview(row)
            }
            for (index, item) in tracks.enumerated() {
                let choice = Print.option(item.option, selected: index == trackIndex, darkAccent: room.theme) { [weak self] in
                    guard let self, self.trackIndex != index else { return }
                    self.trackIndex = index
                    self.prepareRadio()
                    UIAccessibility.post(notification: .layoutChanged, argument: self.play)
                }
                choice.accessibilityValue = item.title
                trackRows[index / 2].addArrangedSubview(choice)
            }
        }
        nowPlaying.text = "Up next"
        elapsed.textAlignment = .right
        elapsed.text = "0:00"
        transport.addArrangedSubview(timeRow)
        play.setTitle("Play", for: .normal)
        let sound = Print.control(muted ? "Unmute" : "Mute", ink: .paper) {}
        sound.addAction(UIAction { [weak sound, weak self] _ in
            guard let player = self?.player else { return }
            player.isMuted.toggle()
            sound?.setTitle(player.isMuted ? "Unmute" : "Mute", for: .normal)
        }, for: .touchUpInside)
        audioButtons.arrangedSubviews.forEach { $0.removeFromSuperview() }
        [play, restart, sound].forEach { audioButtons.addArrangedSubview($0) }
        enableSeeking(false)
        transport.addArrangedSubview(audioButtons)
        transport.addArrangedSubview(steps)
        transport.addArrangedSubview(syncButton)
        let how = Print.text("Invite a friend to this track. Both tap Listen together to match the clock.",
                             size: 15, color: .paper)
        how.textAlignment = .center
        transport.addArrangedSubview(how)
        if !selected.credits.isEmpty {
            transport.addArrangedSubview(Print.link("Track credits", ink: room.theme) { [weak self] in
                guard let self else { return }
                let page = WalkPage()
                page.dark = true
                page.loadViewIfNeeded()
                page.body.addArrangedSubview(Print.display(selected.title, size: 26, color: .paper))
                for credit in selected.credits { page.body.addArrangedSubview(credit.link()) }
                page.body.addArrangedSubview(Print.control("Close", ink: .paper) { [weak page] in page?.dismiss(animated: true) })
                page.sheetPresentationController?.detents = [.medium(), .large()]
                self.present(page, animated: true)
            })
        }
        let player = AVPlayer()
        player.isMuted = muted
        self.player = player
        lastStatus = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            Task { @MainActor [weak self] in
                guard let self, self.player === player, self.radioRequest == nil,
                      let item = player.currentItem, item.status != .failed else { return }
                let title: String
                switch player.timeControlStatus {
                case .paused:
                    title = "Play"
                    self.nowPlaying.text = player.currentTime().seconds > 0 ? "Paused" : "Up next"
                case .waitingToPlayAtSpecifiedRate:
                    title = "Cancel"
                    self.nowPlaying.text = "Loading track…"
                default:
                    title = "Pause"
                    self.nowPlaying.text = "Now playing"
                }
                self.play.setTitle(title, for: .normal)
            }
        }
        tick = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
                                               queue: .main) { [weak self, weak player] time in
            Task { @MainActor [weak self, weak player] in
                guard let self, let player, self.player === player, time.seconds.isFinite else { return }
                let current = self.timestamp(time.seconds)
                if let end = player.currentItem?.duration.seconds, end.isFinite {
                    self.elapsed.text = current + " / " + self.timestamp(end)
                } else { self.elapsed.text = current }
            }
        }
    }

    private func enableSeeking(_ ready: Bool) {
        for control in [restart] + steps.arrangedSubviews.compactMap({ $0 as? UIButton }) {
            control.isEnabled = ready
        }
    }

    private func skip(_ seconds: Double) {
        guard let player, let item = player.currentItem, item.status == .readyToPlay,
              item.duration.seconds.isFinite, player.currentTime().seconds.isFinite else { return }
        stopFollowingClock()
        let target = min(item.duration.seconds, max(0, player.currentTime().seconds + seconds))
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
    }

    // Switching tracks cancels the previous load and its clock alignment.
    private func loadTrack(together: Bool) {
        guard let player, radioRequest == nil else { return }
        let file = room.tracks[trackIndex].file
        syncWhenReady = together
        if together { syncButton.setTitle("Tuning in…", for: .normal) }
        nowPlaying.text = "Loading track…"
        play.setTitle("Cancel", for: .normal)
        radioRequest = Task { [weak self, weak player] in
            do {
                let url = try await ProgramMedia.url(for: file)
                guard let self, let player, self.player === player, !Task.isCancelled else { return }
                self.radioRequest = nil
                self.detachTrack()
                let item = AVPlayerItem(url: url)
                player.replaceCurrentItem(with: item)
                self.trackStatus = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.player?.currentItem === item else { return }
                        self.enableSeeking(item.status == .readyToPlay)
                        if item.status == .failed { self.showTrackError() }
                    }
                }
                NotificationCenter.default.addObserver(self, selector: #selector(ended(_:)),
                                                       name: AVPlayerItem.didPlayToEndTimeNotification, object: item)
                NotificationCenter.default.addObserver(self, selector: #selector(trackFailed(_:)),
                                                       name: AVPlayerItem.failedToPlayToEndTimeNotification, object: item)
                if self.syncWhenReady {
                    self.syncWhenReady = false
                    self.nowPlaying.text = "Up next"
                    self.play.setTitle("Play", for: .normal)
                    self.sync()
                } else { player.play() }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.radioRequest = nil
                self.showTrackError()
                if error is MediaLimitError { self.notice("Daily media limit", error.localizedDescription) }
                else { self.cloud.report("media") }
            }
        }
    }

    private func detachTrack() {
        trackStatus?.invalidate()
        trackStatus = nil
        if let item = player?.currentItem {
            NotificationCenter.default.removeObserver(self, name: AVPlayerItem.didPlayToEndTimeNotification, object: item)
            NotificationCenter.default.removeObserver(self, name: AVPlayerItem.failedToPlayToEndTimeNotification, object: item)
        }
    }

    @objc nonisolated private func trackFailed(_ note: Notification) {
        guard let item = note.object as? AVPlayerItem else { return }
        Task { @MainActor [weak self] in
            guard let self, self.player?.currentItem === item else { return }
            self.showTrackError()
        }
    }

    private func showTrackError() {
        stopFollowingClock()
        detachTrack()
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        enableSeeking(false)
        elapsed.text = "—"
        nowPlaying.text = "Track unavailable"
        play.setTitle("Retry", for: .normal)
    }

    private func timestamp(_ seconds: Double) -> String {
        let value = Int(max(0, seconds))
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    private func toggleAudio() {
        stopFollowingClock()
        guard let current = player else { return }
        if radioRequest != nil { pause(); return }
        if current.currentItem == nil || current.currentItem?.status == .failed {
            loadTrack(together: false)
            return
        }
        if current.timeControlStatus == .paused { current.play() }
        else { current.pause() }
    }

    // Shared playhead only. No presence, voice channel or synchronized control messages.
    private func sync() {
        guard let player else { return }
        if radioRequest != nil {
            syncWhenReady = true
            syncButton.setTitle("Tuning in…", for: .normal)
            return
        }
        guard let item = player.currentItem, item.status != .failed else {
            loadTrack(together: true)
            return
        }
        let asset = item.asset
        stopFollowingClock()
        let token = request
        syncButton.setTitle("Tuning in…", for: .normal)
        synchronization = Task { [weak self, weak player] in
            do {
                let duration = try await asset.load(.duration).seconds
                guard duration.isFinite, duration > 1 else { throw ServiceError("This track is unavailable.") }
                guard let self, let player, self.request == token, self.player === player, !Task.isCancelled else { return }
                let at = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: duration)
                let time = CMTime(seconds: at, preferredTimescale: 600)
                let ready: Bool = await player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
                guard self.request == token, self.player === player, !Task.isCancelled else { return }
                guard ready, player.currentItem?.status != .failed else { throw ServiceError("Please try again.") }
                self.followingClock = true
                self.syncButton.setTitle("Sync again", for: .normal)
                player.play()
            } catch {
                guard let self, self.request == token, !Task.isCancelled else { return }
                self.stopFollowingClock()
                self.notice("Couldn’t tune in", "Try playing the track from the beginning.")
            }
        }
    }

    private func stopFollowingClock() {
        syncWhenReady = false
        followingClock = false
        request = UUID()
        synchronization?.cancel()
        synchronization = nil
        syncButton.setTitle("Listen together", for: .normal)
    }

    @objc nonisolated private func ended(_ note: Notification) {
        guard let item = note.object as? AVPlayerItem else { return }
        Task { @MainActor [weak self] in
            guard let self, self.player?.currentItem === item else { return }
            if self.followingClock { self.sync() }
            else { self.player?.seek(to: .zero) }
        }
    }
    @objc private func pause() {
        filmRequest?.cancel()
        filmRequest = nil
        if let radioRequest {
            radioRequest.cancel()
            self.radioRequest = nil
            nowPlaying.text = "Up next"
            play.setTitle("Play", for: .normal)
        }
        stopFollowingClock()
        player?.pause()
    }

    private func releasePlayer() {
        pause()
        detachTrack()
        if let tick { player?.removeTimeObserver(tick) }
        tick = nil
        lastStatus?.invalidate()
        lastStatus = nil
        player = nil
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        neighborRequest?.cancel()
        let next = transitionCoordinator?.viewController(forKey: .to) ?? navigationController?.topViewController
        if let picker = invitationPicker, next === picker, followingClock {
            picker.radio = self
        } else { pause() }
    }

    func stopRadio() { pause() }

    func stopControl() -> UIButton? {
        guard followingClock else { return nil }
        let stop = Print.control("Stop " + room.name) {}
        stop.addAction(UIAction { [weak self, weak stop] _ in
            self?.pause()
            stop?.removeFromSuperview()
        }, for: .touchUpInside)
        return stop
    }

    deinit {
        filmRequest?.cancel()
        radioRequest?.cancel()
        synchronization?.cancel()
        player?.pause()
        if let tick { player?.removeTimeObserver(tick) }
    }
}
