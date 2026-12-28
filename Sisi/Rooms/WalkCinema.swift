import AVFoundation
import UIKit

final class WalkCinema: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var screen: AVPlayerLayer { layer as! AVPlayerLayer }
    private let queue = AVQueuePlayer()
    private let room: LiveWalk
    private var offset: TimeInterval?
    private var loading: Task<Void, Never>?
    private var clock: Task<Void, Never>?
    private var source: (asset: AVURLAsset, expires: TimeInterval)?
    private var lastSeek = -Double.infinity
    private var waitingSince: TimeInterval?
    private var failed = false
    private var playing = false
    var changed: ((String?, Bool) -> Void)?

    init(_ room: LiveWalk) {
        self.room = room
        super.init(frame: .zero)
        screen.videoGravity = .resizeAspectFill
        queue.isMuted = true
        queue.allowsExternalPlayback = false
        queue.actionAtItemEnd = .advance
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { nil }

    func prepare() {
        guard !failed, queue.items().isEmpty else { return }
        load()
    }

    func sync(_ seconds: Double) {
        guard !failed else { return }
        offset = seconds - ProcessInfo.processInfo.systemUptime
        guard clock == nil else { return }
        screen.player = queue
        clock = Task { [weak self] in
            while !Task.isCancelled {
                guard self != nil else { break }
                self?.advance()
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
    }

    private func advance() {
        guard let offset, !failed else { return }
        let uptime = ProcessInfo.processInfo.systemUptime
        let phase = (uptime + offset).truncatingRemainder(dividingBy: room.clip.seconds)
        if let item = queue.currentItem {
            if item.status == .failed { fail(); return }
            if item.status == .readyToPlay {
                let drift = abs(item.currentTime().seconds - phase)
                if drift > 1.1 && (drift < room.clip.seconds - 1.1 || !playing) && uptime - lastSeek > 2 {
                    lastSeek = uptime
                    let aim = CMTime(seconds: phase, preferredTimescale: 600)
                    queue.seek(to: aim, toleranceBefore: .zero, toleranceAfter: CMTime(seconds: 0.16, preferredTimescale: 600))
                }
                if queue.rate == 0 { queue.play() }
                if queue.timeControlStatus == .playing && screen.isReadyForDisplay {
                    waitingSince = nil
                    if !playing { playing = true; changed?(nil, false) }
                } else if waitingSince == nil { waitingSince = uptime }
                if queue.items().count == 1 && room.clip.seconds - phase < 5 {
                    load()
                }
            }
        } else {
            load()
        }
        if queue.currentItem?.status != .readyToPlay && waitingSince == nil { waitingSince = uptime }
        if let waitingSince {
            if uptime - waitingSince > 15 { fail() }
            else if uptime - waitingSince > 0.8, playing {
                playing = false
                changed?("Joining room…", false)
            }
        }
    }

    private func load() {
        guard loading == nil else { return }
        if let source, source.expires > ProcessInfo.processInfo.systemUptime {
            enqueue(source.asset)
            return
        }
        let file = room.clip.slug + ".mp4"
        loading = Task { [weak self] in
            do {
                let url = try await ProgramMedia.url(for: file)
                guard !Task.isCancelled, let self else { return }
                self.loading = nil
                let asset = AVURLAsset(url: url)
                self.source = (asset, ProcessInfo.processInfo.systemUptime + 225)
                self.enqueue(asset)
            } catch {
                guard !Task.isCancelled else { return }
                self?.fail(error is MediaLimitError ? error.localizedDescription : "Can’t load the room scene")
            }
        }
    }

    private func enqueue(_ asset: AVURLAsset) {
        let item = AVPlayerItem(asset: asset)
        item.forwardPlaybackEndTime = CMTime(seconds: room.clip.seconds, preferredTimescale: 600)
        item.preferredForwardBufferDuration = 3
        let previous = queue.items().last
        guard queue.canInsert(item, after: previous) else { fail(); return }
        queue.insert(item, after: previous)
    }

    private func clearQueue() {
        loading?.cancel()
        loading = nil
        queue.pause()
        queue.removeAllItems()
        source = nil
        lastSeek = -.infinity
    }

    private func fail(_ message: String = "Can’t load the room scene") {
        stop()
        failed = true
        changed?(message, true)
    }

    func stop() {
        clock?.cancel()
        clock = nil
        clearQueue()
        offset = nil
        playing = false
        failed = false
        waitingSince = nil
        screen.player = nil
    }
}
