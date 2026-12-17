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
    private let silent: Bool
    private let time = Print.text("Loading clip…", size: 15, color: .paper, mono: true)
    private lazy var play = Print.link("Pause", ink: .paper) { [weak self] in self?.togglePlayback() }

    init(_ url: URL, post: WallCard? = nil, program: Station.Film? = nil, silent: Bool = false) {
        let clip = AVPlayer(url:url)
        self.source = url
        self.silent = silent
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
        movie.videoGravity = program == nil ? .resizeAspectFill : .resizeAspect
        let controls = Print.column([],gap:5)
        controls.backgroundColor = .ink
        var buttons = [play]
        if let program {
            header(program.title)
            // Changing the container never replaces the item or its playhead.
            screen.layer.addSublayer(movie)
            body.addArrangedSubview(screen)
            let ratio: CGFloat = program.landscape ? 9.0 / 16.0 : 16.0 / 9.0
            let natural = screen.heightAnchor.constraint(equalTo: screen.widthAnchor, multiplier: ratio)
            natural.priority = UILayoutPriority(740)
            NSLayoutConstraint.activate([
                natural, screen.heightAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.heightAnchor,
                                                        multiplier: 0.66)
            ])
            let kind = Print.text(silent ? "Silent short" : "Replay", size: 16, weight: .bold, color: .lemonade)
            kind.textAlignment = .center
            controls.addArrangedSubview(kind)
        } else {
            view.layer.insertSublayer(movie, at: 0)
            let back = Print.link(" Back", ink: .paper, icon: "Return") { [weak self] in self?.pop() }
            buttons.insert(back, at: 0)
        }
        if !silent {
            let mute = Print.link("Mute",ink:.paper) {}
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
        controls.addArrangedSubview(adaptive([
            Print.link("Back 5s",ink:.paper) { seek(-5) }, time, Print.link("Ahead 5s",ink:.paper) { seek(5) }
        ]))
        if let post {
            let like = Print.link(post.liked ? "Unlike" : "Like",ink:.paper) {}
            like.addAction(UIAction { [weak self, weak like] _ in
                self?.performWork { [weak self, weak like] in
                    guard let self, let current = self.post else { return }
                    try await self.cloud.apply("like",["id":post.id.uuidString,"on":!current.liked])
                    let list: [WallCard] = try await self.cloud.rpc("wall",["id":post.id.uuidString])
                    self.post = list.first
                    like?.setTitle(self.post?.liked == true ? "Unlike" : "Like",for:.normal)
                }
            },for:.touchUpInside)
            var items: [UIView] = [like, Print.link("Discuss",ink:.paper) { [weak self] in self?.push(DiscussionPage(post.id)) }]
            if post.author != cloud.user {
                items.append(Print.link("Report",ink:.paper) { [weak self] in self?.player.pause(); self?.report("post",id:post.id) })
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
                guard let self, let item = self.player.currentItem, item.status == .readyToPlay,
                      now.seconds.isFinite, item.duration.seconds.isFinite else { return }
                let duration = Int(item.duration.seconds.rounded())
                let position = min(duration, max(0, Int(now.seconds.rounded())))
                self.time.text = String(format: "%d:%02d / %d:%02d", position / 60, position % 60,
                                        duration / 60, duration % 60)
            }
        }
        NotificationCenter.default.addObserver(self,selector:#selector(stop),name:UIApplication.willResignActiveNotification,object:nil)
    }

    private func observeItem() {
        readiness = player.currentItem?.observe(\.status, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.displayState() }
        }
    }

    private func displayState() {
        if player.currentItem?.status == .failed {
            play.setTitle("Retry", for: .normal)
            time.text = "Clip unavailable"
        } else {
            play.setTitle(player.timeControlStatus == .paused ? "Play" : "Pause", for: .normal)
        }
    }

    private func togglePlayback() {
        if player.currentItem?.status == .failed {
            time.text = "Loading clip…"
            player.replaceCurrentItem(with: AVPlayerItem(url: source))
            observeItem()
        } else if player.timeControlStatus != .paused {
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
        movie.frame = program == nil ? view.bounds : screen.bounds
        CATransaction.commit()
    }
    override func viewDidAppear(_ animated:Bool) {
        super.viewDidAppear(animated)
        guard first else { return }
        first = false
        if UIApplication.shared.applicationState == .active { player.play() }
    }
    @objc private func stop() { player.pause() }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stop()
    }
    deinit { if let progress { player.removeTimeObserver(progress) } }
}
