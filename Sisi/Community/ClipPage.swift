import UIKit
import AVFoundation

final class ClipPage: MemberPage {
    private let player: AVPlayer
    private let movie: AVPlayerLayer
    private var post: WallCard?
    private var progress: Any?
    private var first = true
    private var playback: NSKeyValueObservation?
    init(_ url: URL, post: WallCard? = nil) {
        let clip = AVPlayer(url:url)
        player = clip
        movie = AVPlayerLayer(player:clip)
        self.post = post
        super.init(nibName:nil,bundle:nil)
        dark = true
    }
    required init?(coder:NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        movie.videoGravity = .resizeAspectFill
        view.layer.insertSublayer(movie,at:0)
        let controls = Print.column([],gap:5)
        controls.backgroundColor = .ink
        let back = Print.link(" Back", ink:.paper,icon:"Return") { [weak self] in self?.pop() }
        let play = Print.link("Pause",ink:.paper) { [weak self] in
            guard let self else { return }
            if self.player.timeControlStatus == .paused {
                if let duration = self.player.currentItem?.duration.seconds,
                   self.player.currentTime().seconds >= duration-0.1 { self.player.seek(to:.zero) }
                self.player.play()
            } else { self.player.pause() }
        }
        let mute = Print.link("Mute",ink:.paper) {}
        mute.addAction(UIAction { [weak self, weak mute] _ in
            guard let self else { return }
            self.player.isMuted.toggle()
            mute?.setTitle(self.player.isMuted ? "Unmute" : "Mute",for:.normal)
        },for:.touchUpInside)
        controls.addArrangedSubview(adaptive([back,play,mute]))
        let time = Print.text("Loading clip…",size:15,color:.paper,mono:true)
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
        playback = player.observe(\.timeControlStatus,options:[.initial,.new]) { player,_ in
            Task { @MainActor [weak play] in play?.setTitle(player.timeControlStatus == .paused ? "Play" : "Pause", for:.normal) }
        }
        progress = player.addPeriodicTimeObserver(forInterval:CMTime(seconds:0.3,preferredTimescale:600),queue:.main) { [weak self,weak time] now in
            guard let item = self?.player.currentItem else { return }
            if item.status == .failed { time?.text = "Clip unavailable"; return }
            if now.seconds.isFinite && item.duration.seconds.isFinite {
                time?.text = "\(Int(now.seconds)) / \(Int(item.duration.seconds))s"
            }
        }
        NotificationCenter.default.addObserver(self,selector:#selector(stop),name:UIApplication.willResignActiveNotification,object:nil)
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        movie.frame = view.bounds
        CATransaction.commit()
    }
    override func viewDidAppear(_ animated:Bool) {
        super.viewDidAppear(animated)
        if first { first = false; player.play() }
    }
    @objc private func stop() { player.pause() }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stop()
    }
    deinit { if let progress { player.removeTimeObserver(progress) } }
}
