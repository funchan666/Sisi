import UIKit
import AVFoundation

final class ClipPage: MemberPage {
    private let player: AVPlayer
    private let movie: AVPlayerLayer
    private let screen = UIView()
    private var post: WallCard?
    private var progress: Any?
    private var first = true
    private var playback: NSKeyValueObservation?
    private var readiness: NSKeyValueObservation?
    private let program: Station.Film?
    private let source: URL
    private var replacing: Task<Void, Never>?
    private var interrupted = false
    private var resumeTime: Double?
    private var lastPosition: Double = 0
    private let time = Print.text("Loading clip…", size: 15, color: .paper, mono: true)
    private lazy var play = Print.control("Pause", ink: .ink, fill: .lemonade) { [weak self] in self?.togglePlayback() }

    init(_ url: URL, post: WallCard? = nil, program: Station.Film? = nil) {
        let clip = AVPlayer(url:url)
        self.source = url
        player = clip
        movie = AVPlayerLayer(player:clip)
        self.post = post
        self.program = program
        super.init(nibName:nil,bundle:nil)
        dark = true
    }
    required init?(coder:NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        movie.videoGravity = .resizeAspect
        let controls = Print.column([], gap: 5)
        controls.backgroundColor = .ink
        var buttons = [play]
        title = program?.title ?? post?.hue ?? "Your clip"
        screen.isAccessibilityElement = true
        screen.accessibilityLabel = title
        screen.layer.addSublayer(movie)
        addCover(screen, showsBack: true)
        let ratio: CGFloat = program?.landscape == true ? 9.0 / 16.0 : 16.0 / 9.0
        let natural = screen.heightAnchor.constraint(equalTo: screen.widthAnchor, multiplier: ratio)
        natural.priority = UILayoutPriority(740)
        let limit = screen.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor,
                                                   multiplier: 0.74)
        limit.priority = UILayoutPriority(990)
        NSLayoutConstraint.activate([natural, limit])
        let silent = program?.silent == true
        if program != nil {
            let kind = Print.text(silent ? "Silent short" : "Replay", size: 16, weight: .bold, color: .lemonade)
            kind.textAlignment = .center
            controls.addArrangedSubview(kind)
        }
        if !silent {
            let mute = Print.control("Mute", ink: .paper) {}
            mute.addAction(UIAction { [weak self, weak mute] _ in
                guard let self else { return }
                self.player.isMuted.toggle()
                mute?.setTitle(self.player.isMuted ? "Unmute" : "Mute",for:.normal)
            },for:.touchUpInside)
            buttons.append(mute)
        }
        controls.addArrangedSubview(adaptive(buttons))
        time.textAlignment = .center
        let seek: (Double) -> Void = { [weak self] delta in
            guard let self, let duration = self.player.currentItem?.duration.seconds, duration.isFinite else { return }
            self.player.seek(to:CMTime(seconds:min(duration,max(0,self.player.currentTime().seconds+delta)),preferredTimescale:600))
        }
        time.textAlignment = .center
        controls.addArrangedSubview(time)
        controls.addArrangedSubview(adaptive([
            Print.control("Back 5s", ink: .paper) { seek(-5) },
            Print.control("Ahead 5s", ink: .paper) { seek(5) }
        ]))
        if let post, post.status == "approved" {
            let like = Print.control(post.liked ? "Unlike" : "Like", ink: .paper) {}
            like.addAction(UIAction { [weak self, weak like] _ in
                self?.performWork { [weak self, weak like] in
                    guard let self, let current = self.post else { return }
                    try await self.cloud.apply("like",["id":post.id.uuidString,"on":!current.liked])
                    let list: [WallCard] = try await self.cloud.rpc("wall",["id":post.id.uuidString])
                    self.post = list.first
                    like?.setTitle(self.post?.liked == true ? "Unlike" : "Like",for:.normal)
                }
            },for:.touchUpInside)
            var items: [UIView] = [like, Print.control("Discuss", ink: .paper) { [weak self] in self?.push(DiscussionPage(post.id)) }]
            if post.author != cloud.user {
                items.append(Print.control("Report", ink: .paper) { [weak self] in
                    self?.player.pause()
                    self?.report("post", id: post.id, author: post.author)
                })
            }
            controls.addArrangedSubview(adaptive(items))
        }
        body.addArrangedSubview(controls)
        if let program, !program.credits.isEmpty {
            let heading = Print.text("Credits", weight: .bold, color: .paper)
            heading.accessibilityTraits.insert(.header)
            let credits = Print.column([heading], gap: 3)
            for credit in program.credits { credits.addArrangedSubview(credit.link()) }
            body.addArrangedSubview(credits)
        }
        observeItem()
        playback = player.observe(\.timeControlStatus,options:[.initial,.new]) { [weak self] _,_ in
            Task { @MainActor [weak self] in self?.displayState() }
        }
        progress = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.3, preferredTimescale: 600),
                                                  queue: .main) { [weak self] now in
            Task { @MainActor [weak self] in
                guard let self, !self.interrupted, self.replacing == nil, self.resumeTime == nil,
                      let item = self.player.currentItem, item.status == .readyToPlay,
                      now.seconds.isFinite, item.duration.seconds.isFinite else { return }
                self.lastPosition = now.seconds
                let duration = Int(item.duration.seconds.rounded())
                let position = min(duration, max(0, Int(now.seconds.rounded())))
                self.time.text = String(format: "%d:%02d / %d:%02d", position / 60, position % 60,
                                        duration / 60, duration % 60)
            }
        }
        NotificationCenter.default.addObserver(self,selector:#selector(stop),name:UIApplication.willResignActiveNotification,object:nil)
    }

    private func observeItem() {
        NotificationCenter.default.removeObserver(self, name: AVPlayerItem.failedToPlayToEndTimeNotification, object: nil)
        guard let item = player.currentItem else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(playbackFailed(_:)),
                                               name: AVPlayerItem.failedToPlayToEndTimeNotification, object: item)
        readiness = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                guard let self, self.player.currentItem === item else { return }
                if item.status == .readyToPlay, let at = self.resumeTime {
                    self.resumeTime = nil
                    if at > 0, at < item.duration.seconds {
                        self.player.seek(to: CMTime(seconds: at, preferredTimescale: 600))
                    }
                }
                self.displayState()
            }
        }
    }

    @objc nonisolated private func playbackFailed(_ note: Notification) {
        guard let item = note.object as? AVPlayerItem else { return }
        Task { @MainActor [weak self] in
            guard let self, self.player.currentItem === item else { return }
            self.interrupted = true
            self.player.pause()
            self.displayState()
        }
    }

    private func displayState() {
        if replacing != nil {
            play.setTitle("Cancel", for: .normal)
            time.text = "Opening clip…"
        } else if interrupted || player.currentItem?.status == .failed {
            play.setTitle("Retry", for: .normal)
            time.text = "Clip unavailable"
        } else {
            play.setTitle(player.timeControlStatus == .paused ? "Play" : "Pause", for: .normal)
        }
    }

    private func retry() {
        let owner = cloud.user
        // A private wall link can expire while paused. Request a new signed
        // link under the same member, or re-resolve the public room directory.
        replacing = Task { [weak self] in
            guard let self else { return }
            defer {
                if !Task.isCancelled { self.replacing = nil; self.displayState() }
            }
            do {
                let url: URL
                if let program { url = try await ProgramMedia.url(for: program.slug + ".mp4") }
                else if let path = post?.video { url = try await cloud.stream(path) }
                else if source.isFileURL, post == nil { url = source }
                else { return }
                guard !Task.isCancelled, owner == cloud.user, viewIfLoaded?.window != nil,
                      navigationController?.topViewController === self,
                      UIApplication.shared.applicationState == .active else { return }
                resumeTime = lastPosition
                interrupted = false
                readiness?.invalidate()
                player.replaceCurrentItem(with: AVPlayerItem(url: url))
                observeItem()
                time.text = "Loading clip…"
                player.play()
            } catch {
                if !Task.isCancelled { interrupted = true }
            }
        }
        displayState()
    }

    private func togglePlayback() {
        if replacing != nil { stop(); return }
        if interrupted || player.currentItem?.status == .failed { retry(); return }
        if player.timeControlStatus != .paused {
            player.pause()
            return
        } else if let duration = player.currentItem?.duration.seconds, duration.isFinite,
                  player.currentTime().seconds >= duration - 0.1 {
            player.seek(to: .zero)
        }
        player.play()
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        movie.frame = screen.bounds
        CATransaction.commit()
    }
    override func viewDidAppear(_ animated:Bool) {
        super.viewDidAppear(animated)
        guard first else { return }
        first = false
        if UIApplication.shared.applicationState == .active { player.play() }
    }
    @objc private func stop() {
        replacing?.cancel()
        replacing = nil
        player.pause()
        displayState()
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stop()
    }
    deinit { if let progress { player.removeTimeObserver(progress) } }
}
