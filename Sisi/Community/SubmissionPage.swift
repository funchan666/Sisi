import UIKit
import AVFoundation

final class SubmissionPage: MediaPage {
    private let walk: Walk
    private var clip: URL?
    private let caption = Print.field("What caught your eye?")
    private let preview = Print.column([])
    private var submissionID = UUID()
    private var delivered = false
    private var uploaded = Set<String>()
    init(_ walk: Walk) {
        self.walk = walk
        super.init(nibName:nil,bundle:nil)
    }
    required init?(coder:NSCoder) { return nil }
    deinit { if let clip { try? FileManager.default.removeItem(at:clip) } }

    override func viewDidLoad() {
        super.viewDidLoad()
        header("Post to wall")
        body.addArrangedSubview(triptych(walk, compact:true))
        guard cloud.user != nil else {
            body.addArrangedSubview(Print.text(cloud.configured ? "Sign in before starting a walk to publish it. Your guest book stays private." : Cloud.offline))
            if cloud.configured { body.addArrangedSubview(Print.link("Account") { [weak self] in self?.push(AccountPage()) }) }
            return
        }
        body.addArrangedSubview(Print.text("Your three photos, shades, date, city, caption and optional clip go to review. Approved posts are visible to City wall members."))
        body.addArrangedSubview(caption)
        body.addArrangedSubview(preview)
        videoControls()
        body.addArrangedSubview(Print.button("Submit for review", orange:true) { [weak self] in self?.submit() })
    }

    private func videoControls() {
        preview.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if let clip {
            preview.addArrangedSubview(Print.link("Watch clip") { [weak self] in self?.push(ClipPage(clip)) })
            preview.addArrangedSubview(Print.link("Remove clip") { [weak self] in
                try? FileManager.default.removeItem(at: clip)
                self?.clip = nil
                self?.submissionID = UUID()
                self?.videoControls()
            })
        } else {
            let use: (URL) -> Void = { [weak self] url in self?.prepare(url) }
            preview.addArrangedSubview(adaptive([
                Print.link("Film clip") { [weak self] in self?.camera(clip: use) },
                Print.link("Add clip") { [weak self] in self?.library(clip: use) }
            ]))
        }
    }

    private func prepare(_ url: URL) {
        performWork { [weak self] in
            defer { try? FileManager.default.removeItem(at:url) }
            let asset = AVURLAsset(url:url)
            let duration = try await asset.load(.duration).seconds
            guard duration > 0, duration <= 20.1,
                  let export = AVAssetExportSession(asset:asset,presetName:AVAssetExportPreset1280x720) else {
                throw ServiceError("Choose a video up to 20 seconds long.")
            }
            guard export.supportedFileTypes.contains(.mp4) else {
                throw ServiceError("This video format can’t be shared. Choose another clip.")
            }
            let out = URL.temporaryDirectory.appending(path:UUID().uuidString + ".mp4")
            export.outputURL = out
            export.outputFileType = .mp4
            export.metadata = []
            export.metadataItemFilter = .forSharing()
            await export.export()
            guard export.status == .completed, self != nil else {
                try? FileManager.default.removeItem(at: out)
                throw ServiceError("Try a different video.")
            }
            self?.clip = out
            self?.submissionID = UUID()
            self?.videoControls()
        }
    }

    private func submit() {
        guard let owner = cloud.user, !delivered else { return }
        let prefix = owner.uuidString.lowercased() + "/" + submissionID.uuidString.lowercased() + "/"
        let text = caption.text ?? ""
        guard text.unicodeScalars.count <= 350 else { notice("Caption too long", "Keep it under 351 characters."); return }
        performWork { [weak self] in
            guard let self else { return }
            self.body.isUserInteractionEnabled = false
            defer { self.body.isUserInteractionEnabled = true }
            let exists: Bool = try await self.cloud.rpc("exists", ["id":self.submissionID.uuidString])
            if !exists {
                for (i, find) in self.walk.finds.enumerated() {
                    let key = prefix + "\(i).jpg"
                    if self.uploaded.contains(key) { continue }
                    try await self.cloud.upload(Data(contentsOf:self.book.file(find)), path:key)
                    self.uploaded.insert(key)
                }
                let path = prefix + "clip.mp4"
                if let clip = self.clip, !self.uploaded.contains(path) {
                    let data = try Data(contentsOf:clip,options:.mappedIfSafe)
                    guard data.count < 25_000_000 else { throw ServiceError("Choose a shorter clip under 25 MB.") }
                    try await self.cloud.upload(data,path:path,video:true)
                    self.uploaded.insert(path)
                }
                try await self.cloud.apply("submit", ["id":self.submissionID.uuidString,
                    "day":self.walk.quest.day, "hue":self.walk.quest.name, "city":self.walk.city,
                    "colors":self.walk.finds.map { $0.shade.rgb }, "caption":text, "video":self.clip != nil])
            }
            self.delivered = true
            self.notice("Submitted", "Your card is private until approved. Find it in your profile.")
        }
    }
}
