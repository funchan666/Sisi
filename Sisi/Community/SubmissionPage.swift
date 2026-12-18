import UIKit
import AVFoundation

final class SubmissionPage: MediaPage {
    private let walk: Walk
    private var clip: URL?
    private let caption = Print.field("What caught your eye?")
    private let preview = Print.column([])
    private let locationChoice = Print.column([], gap: 6)
    private var includeCity = false
    private enum Phase { case editing, uploading, committing, checkingReceipt, unconfirmed, delivered, leaving }
    private var phase = Phase.editing
    private var submissionID = UUID()
    private let actions = Print.column([], gap: 10)
    private let counter = Print.text("0 / 350", size: 14, weight: .medium, mono: true)
    private var upload: Task<Void, Never>?
    private var uploaded = Set<String>()
    init(_ walk: Walk) {
        self.walk = walk
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder:NSCoder) { return nil }
    deinit { if let clip { try? FileManager.default.removeItem(at:clip) } }

    override func viewDidLoad() {
        super.viewDidLoad()
        header("Post to City wall")
        body.addArrangedSubview(triptych(walk, compact:true))
        guard cloud.user != nil else {
            body.addArrangedSubview(Print.text(cloud.configured ? "Sign in before starting a walk to publish it. Your guest book stays private." : Cloud.offline))
            if cloud.configured { body.addArrangedSubview(Print.control("Account") { [weak self] in self?.push(AccountPage()) }) }
            return
        }
        body.addArrangedSubview(Print.display("\(walk.quest.name) · \(walk.quest.day)", size: 21))
        body.addArrangedSubview(Print.text("After review, members can see your photos, colors, date and anything you add. Share only work you have permission to post. Check for faces, addresses and license plates.", size: 16))
        if !walk.city.isEmpty {
            body.addArrangedSubview(locationChoice)
            renderLocation()
        }
        counter.textAlignment = .right
        caption.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            let count = self.caption.text?.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.count ?? 0
            self.counter.text = "\(count) / 350"
            self.counter.textColor = count > 350 ? .stock(0xA03028, 0xFFB5AD) : .printInk
        }, for: .editingChanged)
        body.addArrangedSubview(Print.column([caption, counter], gap: 5))
        body.addArrangedSubview(Print.text("Optional video · Up to 20 seconds and under 25 MB", size: 15))
        body.addArrangedSubview(preview)
        videoControls()
        body.addArrangedSubview(actions)
        enableSubmit()
    }

    private func renderLocation() {
        locationChoice.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let title = Print.text("City · " + walk.city, size: 17, weight: .bold)
        locationChoice.addArrangedSubview(title)
        let options = [false, true].map { show in
            Print.option(show ? "Show city" : "Hide city", selected: show == includeCity) { [weak self] in
                guard let self, self.phase == .editing, self.includeCity != show else { return }
                self.includeCity = show
                self.renderLocation()
                UIAccessibility.post(notification: .announcement,
                                     argument: show ? "City included on this post" : "City stays in My book")
            }
        }
        locationChoice.addArrangedSubview(adaptive(options, minimum: 135))
    }

    private func setEditable(_ enabled: Bool) {
        caption.isEnabled = enabled
        for group in [locationChoice, preview] {
            group.isUserInteractionEnabled = enabled
            group.accessibilityElementsHidden = !enabled
            group.alpha = enabled ? 1 : 0.6
        }
    }

    private func videoControls() {
        preview.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if let clip {
            preview.addArrangedSubview(Print.text("Your clip includes any recorded sound. Check for private conversations before posting.", size: 15, weight: .medium))
            preview.addArrangedSubview(Print.quickLink("Watch clip", art: "FilmRoll", on: .cornflower, compact: true) { [weak self] in self?.push(ClipPage(clip)) })
            preview.addArrangedSubview(Print.control("Remove clip") { [weak self] in
                try? FileManager.default.removeItem(at: clip)
                self?.clip = nil
                self?.submissionID = UUID()
                self?.videoControls()
            })
        } else {
            let use: (URL) -> Void = { [weak self] url in self?.prepare(url) }
            preview.addArrangedSubview(adaptive([
                Print.quickLink("Film clip", art: "CallVideo", on: .pool, compact: true) { [weak self] in self?.camera(clip: use) },
                Print.quickLink("Add clip", art: "FilmRoll", on: .cornflower, compact: true) { [weak self] in self?.library(clip: use) }
            ], minimum: 126))
        }
    }

    private func prepare(_ url: URL) {
        performWork("Preparing video…") { [weak self] in
            defer { try? FileManager.default.removeItem(at:url) }
            let asset = AVURLAsset(url:url)
            let duration = try await asset.load(.duration).seconds
            let tracks = try await asset.loadTracks(withMediaType: .video)
            guard duration.isFinite, duration > 0, duration <= 20.1, !tracks.isEmpty,
                  let export = AVAssetExportSession(asset:asset,presetName:AVAssetExportPreset1280x720) else {
                throw ServiceError("Choose a video up to 20 seconds long.")
            }
            guard export.supportedFileTypes.contains(.mp4) else {
                throw ServiceError("This video format can’t be shared. Choose another clip.")
            }
            let out = URL.temporaryDirectory.appending(path:UUID().uuidString + ".mp4")
            export.fileLengthLimit = 24_999_999
            export.outputURL = out
            export.outputFileType = .mp4
            export.metadata = []
            export.metadataItemFilter = .forSharing()
            await export.export()
            guard export.status == .completed, self != nil else {
                try? FileManager.default.removeItem(at: out)
                throw ServiceError("Try a different video.")
            }
            guard let bytes = try? out.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  bytes > 0, bytes < 25_000_000 else {
                try? FileManager.default.removeItem(at: out)
                throw ServiceError("Choose a shorter video under 25 MB.")
            }
            self?.clip = out
            self?.submissionID = UUID()
            self?.videoControls()
        }
    }

    private func enableSubmit(error: String? = nil) {
        phase = .editing
        setEditable(true)
        actions.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if let error { actions.addArrangedSubview(Print.text(error, size: 16, weight: .semibold)) }
        actions.addArrangedSubview(Print.button(error == nil ? "Submit for review" : "Retry submission", orange: true) {
            [weak self] in self?.submit()
        })
    }

    override func allowsBackNavigation() -> Bool {
        if phase == .delivered || phase == .leaving { return true }
        if phase == .committing {
            notice("Checking your submission", "Wait for your receipt before leaving so you can see whether your post was received.")
            return false
        }
        if phase == .unconfirmed || phase == .checkingReceipt {
            notice("Check later?", "Your post may already be in review. Reopen the card to check. Leaving discards the draft and video, and won’t withdraw a received post.",
                   confirm: "Check later") { [weak self] in
                guard let self, self.phase != .delivered else { return }
                self.phase = .leaving
                self.upload?.cancel()
                self.pop()
            }
            return false
        }
        guard upload != nil || clip != nil || working || importingMedia || includeCity ||
                !(caption.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return true }
        let stopped = upload != nil
        upload?.cancel()
        let title = stopped ? "Upload stopped. Leave this post?" : "Discard this draft?"
        let note = "The card stays in My book. Leaving discards your caption and any attached video."
        notice(title, note, confirm: "Discard draft") { [weak self] in
            guard let self, self.phase == .editing || self.phase == .uploading else { return }
            self.phase = .leaving
            self.pop()
        }
        return false
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if phase == .uploading || phase == .leaving { upload?.cancel() }
    }

    private func submit() {
        guard let owner = cloud.user, owner.uuidString == book.owner, upload == nil, phase == .editing else { return }
        guard !working, !importingMedia else {
            notice("Preparing video", "Wait for the clip to appear before submitting.")
            return
        }
        view.endEditing(true)
        let text = (caption.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.unicodeScalars.count <= 350 else {
            notice("Caption too long", "Use up to 350 characters.")
            return
        }
        let publicCity = includeCity ? walk.city : ""
        guard MediaLimits.validSubmission(count:walk.finds.count, publicCity:publicCity, caption:text) else {
            notice("Check your card", "Use three photos and a city name of up to 48 characters, or hide the city.")
            return
        }
        phase = .uploading
        setEditable(false)
        actions.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let progress = Print.text("Checking submission…", size: 17, weight: .bold, color: .ink)
        let cancel = Print.control("Stop upload") { [weak self] in self?.upload?.cancel() }
        actions.addArrangedSubview(Print.inset([progress], on: .lemonade))
        actions.addArrangedSubview(cancel)
        view.layoutIfNeeded()
        ensureVisible(actions)
        upload = Task { [weak self] in
            guard let self else { return }
            defer { self.upload = nil }
            do {
                let exists: Bool = try await cloud.rpc("exists", ["id": submissionID.uuidString])
                try Task.checkCancellation()
                if !exists {
                    try await transfer(owner: owner, progress: progress)
                    try Task.checkCancellation()
                    guard owner == cloud.user else { throw CancellationError() }
                    try book.recordSubmission(submissionID, state: .sending, for: walk, owner: owner)
                    phase = .committing
                    cancel.removeFromSuperview()
                    progress.text = "Sending to review…"
                    try await cloud.apply("submit", ["id": submissionID.uuidString,
                        "day": walk.quest.day, "hue": walk.quest.name, "city": publicCity,
                        "colors": walk.finds.map { $0.shade.rgb }, "caption": text, "video": clip != nil])
                }
                guard cloud.user == owner else { return }
                showReceipt(existing: exists, owner: owner)
            } catch {
                guard cloud.user == owner, phase != .leaving else { return }
                if !Task.isCancelled { cloud.report("post") }
                if phase == .committing {
                    await checkReceipt(owner: owner, ifMissing: error.localizedDescription)
                    return
                }
                let explanation = Task.isCancelled ? "Upload stopped. You can resume here." : error.localizedDescription
                enableSubmit(error: explanation)
            }
        }
    }

    // A lookup is read-only. A timeout must never lead directly to another upload.
    private func checkReceipt(owner: UUID, ifMissing message: String) async {
        guard cloud.user == owner, phase == .committing || phase == .unconfirmed else { return }
        phase = .checkingReceipt
        actions.arrangedSubviews.forEach { $0.removeFromSuperview() }
        actions.addArrangedSubview(Print.text("Checking whether your post arrived…", size: 16))
        do {
            let received: Bool = try await cloud.rpc("exists", ["id": submissionID.uuidString])
            guard cloud.user == owner, phase == .checkingReceipt else { return }
            if received {
                showReceipt(existing: true, owner: owner)
            } else {
                try book.recordSubmission(submissionID, state: .absent, for: walk, owner: owner)
                enableSubmit(error: message)
            }
        } catch {
            guard cloud.user == owner, phase == .checkingReceipt else { return }
            phase = .unconfirmed
            actions.arrangedSubviews.forEach { $0.removeFromSuperview() }
            actions.addArrangedSubview(Print.text("We couldn’t confirm delivery. Check again here or from your card in My book.", size: 16))
            actions.addArrangedSubview(Print.button("Check submission", orange: true) { [weak self] in
                guard let self, self.upload == nil else { return }
                self.upload = Task { [weak self] in
                    guard let self else { return }
                    defer { self.upload = nil }
                    await self.checkReceipt(owner: owner, ifMissing: "No post was received. You can retry the submission.")
                }
            })
        }
    }

    private func transfer(owner: UUID, progress: UILabel) async throws {
        let prefix = owner.uuidString.lowercased() + "/" + submissionID.uuidString.lowercased() + "/"
        var files = walk.finds.enumerated().map { (name: "\($0.offset).jpg", url: book.file($0.element)) }
        if let clip { files.append(("clip.mp4", clip)) }
        for (index, file) in files.enumerated() {
            try Task.checkCancellation()
            guard owner == cloud.user, owner.uuidString == book.owner else { throw CancellationError() }
            let path = prefix + file.name
            if uploaded.contains(path) { continue }
            let video = file.name == "clip.mp4"
            progress.text = "Uploading \(video ? "video" : "photo") · \(index + 1) of \(files.count)"
            let url = file.url
            let data = try await Task.detached(priority: .userInitiated) {
                guard MediaLimits.allowsFile(url, maximum:video ? 25_000_000 : 8_000_000) else {
                    throw ServiceError("Check that the photo is under 8 MB or the clip is under 25 MB.")
                }
                return try Data(contentsOf: url, options: .mappedIfSafe)
            }.value
            try Task.checkCancellation()
            guard owner == cloud.user else { throw CancellationError() }
            try await cloud.upload(data, path: path, video: video)
            uploaded.insert(path)
        }
    }

    private func showReceipt(existing: Bool, owner: UUID) {
        phase = .delivered
        clear()
        header("Your submission")
        body.addArrangedSubview(triptych(walk, compact: true))
        let title = Print.display(existing ? "Submission confirmed" : "Sent for review", size: 28, color: .ink)
        var message = existing ? "Your submission was received. No second copy was posted." :
            "Only you can see this post until it’s approved."
        do {
            try book.recordSubmission(submissionID, state: .received, for: walk, owner: owner)
            message += " Check its status from this card in My book."
        } catch {
            message += " We couldn’t save the link in My book. Find this post in Me under your profile."
        }
        let note = Print.text(message, size: 16, color: .ink)
        let receipt = Print.inset([title, note], on: .spearmint, pad: 18)
        receipt.layer.cornerRadius = 16
        body.addArrangedSubview(receipt)
        body.addArrangedSubview(Print.button("Check post status", orange: true) { [weak self] in
            guard let self else { return }
            guard let nav = self.navigationController, nav.topViewController === self, nav.transitionCoordinator == nil else { return }
            let stack = Array(nav.viewControllers.dropLast()) + [DiscussionPage(self.submissionID)]
            nav.setViewControllers(stack, animated: true)
        })
        body.addArrangedSubview(Print.control("Back to my card") { [weak self] in self?.pop() })
        scroll.setContentOffset(.zero, animated: false)
        UIAccessibility.post(notification: .screenChanged, argument: title)
    }
}
