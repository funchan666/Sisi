import UIKit
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers
import ImageIO

enum MediaLimits {
    static func validSubmission(count: Int, publicCity: String, caption: String) -> Bool {
        count == 3 && publicCity.unicodeScalars.count <= 48 && caption.unicodeScalars.count <= 350
    }

    static func acceptsUpload(_ size: Int, video: Bool) -> Bool {
        size > 0 && size <= (video ? 25_000_000 : 8_000_000)
    }

    static func acceptsDimensions(_ width: Int, _ height: Int) -> Bool {
        (1...16_384).contains(width) && (1...16_384).contains(height) && width * height <= 80_000_000
    }

    static func allowsFile(_ url: URL, maximum: Int) -> Bool {
        guard url.isFileURL, let attributes = try? url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey]),
              attributes.isRegularFile == true, let size = attributes.fileSize else { return false }
        return size > 0 && size <= maximum
    }

    static func photo(_ url: URL) -> Data? {
        guard allowsFile(url, maximum:40_000_000),
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache:false] as CFDictionary),
              let fields = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let width = fields[kCGImagePropertyPixelWidth] as? Int,
              let height = fields[kCGImagePropertyPixelHeight] as? Int,
              acceptsDimensions(width,height) else { return nil }
        // PHPicker revokes the temporary file after this callback, so own the bounded bytes.
        return try? Data(contentsOf:url)
    }
}

class MediaPage: WalkPage, UIImagePickerControllerDelegate, UINavigationControllerDelegate, PHPickerViewControllerDelegate {
    private var selectedPhoto: ((Data) -> Void)?
    private var selectedClip: ((URL) -> Void)?

    private var loading: Progress?
    private var loadingFlag: UIView?
    private var selection = UUID()
    private var requestingCamera = false

    private var readyToPick: Bool {
        !working && !requestingCamera && loading == nil && presentedViewController == nil
            && navigationController?.topViewController === self && viewIfLoaded?.window != nil
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        selection = UUID()
        loading?.cancel()
        finishLoading()
    }

    private func finishLoading() {
        loadingFlag?.removeFromSuperview()
        loadingFlag = nil
        loading = nil
    }

    var importingMedia: Bool {
        loading != nil || requestingCamera || presentedViewController is PHPickerViewController
            || presentedViewController is UIImagePickerController
    }

    func library(photo: @escaping (Data) -> Void) {
        guard readyToPick else { return }
        selectedPhoto = photo
        selectedClip = nil
        showLibrary(video: false)
    }
    func library(clip: @escaping (URL) -> Void) {
        guard readyToPick else { return }
        selectedPhoto = nil
        selectedClip = clip
        showLibrary(video: true)
    }
    private func showLibrary(video: Bool) {
        var options = PHPickerConfiguration()
        options.filter = video ? .videos : .images
        options.selectionLimit = 1
        let picker = PHPickerViewController(configuration: options)
        picker.delegate = self
        present(picker, animated: true)
    }

    func camera(photo: ((Data) -> Void)? = nil, clip: ((URL) -> Void)? = nil) {
        guard readyToPick else { return }
        let media = clip == nil ? UTType.image.identifier : UTType.movie.identifier
        guard UIImagePickerController.isSourceTypeAvailable(.camera),
              UIImagePickerController.availableMediaTypes(for: .camera)?.contains(media) == true else {
            notice("Camera unavailable", "Choose a file from Photos instead.")
            return
        }
        requestingCamera = true
        let token = selection
        Task { [weak self] in
            guard let self else { return }
            defer { self.requestingCamera = false }
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            guard token == self.selection, self.navigationController?.topViewController === self else { return }
            guard allowed else {
                self.permissionDenied("Camera", detail: "Choose from Photos or allow camera access in Settings.")
                return
            }
            if clip != nil {
                guard await AVCaptureDevice.requestAccess(for: .audio) else {
                    self.permissionDenied("Microphone", detail: "Choose an existing clip or allow audio recording in Settings.")
                    return
                }
            }
            guard token == self.selection, self.navigationController?.topViewController === self,
                  self.presentedViewController == nil, self.view.window != nil else { return }
            self.selectedPhoto = photo
            self.selectedClip = clip
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            picker.mediaTypes = [media]
            if clip != nil {
                picker.cameraCaptureMode = .video
                picker.videoMaximumDuration = 20
            }
            picker.delegate = self
            self.present(picker, animated: true)
        }
    }

    private func permissionDenied(_ title: String, detail: String) {
        notice(title + " access is off", detail, confirm: "Open Settings") {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        let photoHandler = selectedPhoto
        let clipHandler = selectedClip
        selectedPhoto = nil
        selectedClip = nil
        picker.dismiss(animated: true) { [weak self] in
            guard let self, self.readyToPick, let item = results.first?.itemProvider else { return }
            let token = UUID()
            self.selection = token
            if let photoHandler {
                self.loadingFlag = self.activityFlag("Opening photo…")
                self.loading = item.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] url, _ in
                    let data = url.flatMap { MediaLimits.photo($0) }
                    Task { @MainActor in
                        guard let self, self.selection == token else { return }
                        self.finishLoading()
                        guard self.readyToPick else { return }
                        if let data { photoHandler(data) }
                        else { self.notice("Photo unavailable", "Choose a photo under 40 MB and 80 megapixels, or download it in Photos first.") }
                    }
                }
            } else if let clipHandler {
                self.loadingFlag = self.activityFlag("Opening video…")
                self.loading = item.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { [weak self] url, _ in
                    let copy = url.flatMap { Self.copyClip($0) }
                    Task { @MainActor in
                        guard let self, self.selection == token else {
                            if let copy { try? FileManager.default.removeItem(at: copy) }
                            return
                        }
                        self.finishLoading()
                        guard self.readyToPick else {
                            if let copy { try? FileManager.default.removeItem(at: copy) }
                            return
                        }
                        if let copy { clipHandler(copy) }
                        else { self.notice("Clip unavailable", "Choose a video up to 20 seconds and 200 MB, or download it in Photos first.") }
                    }
                }
            }
        }
    }
    nonisolated private static func copyClip(_ url: URL) -> URL? {
        guard MediaLimits.allowsFile(url, maximum:200_000_000) else { return nil }
        let to = URL.temporaryDirectory.appending(path: UUID().uuidString).appendingPathExtension(url.pathExtension)
        // The picker only keeps the URL alive during the callback. Link when supported to avoid a large copy.
        do { try FileManager.default.linkItem(at:url, to:to); return to }
        catch {
            do { try FileManager.default.copyItem(at:url, to:to); return to }
            catch { try? FileManager.default.removeItem(at:to); return nil }
        }
    }
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        selectedPhoto = nil
        selectedClip = nil
        picker.dismiss(animated: true)
    }
    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        let photo = info[.originalImage] as? UIImage
        let file = (info[.mediaURL] as? URL).flatMap { Self.copyClip($0) }
        let photoHandler = selectedPhoto
        let clipHandler = selectedClip
        selectedPhoto = nil
        selectedClip = nil
        picker.dismiss(animated: true) { [weak self] in
            guard let self, self.readyToPick else {
                if let file { try? FileManager.default.removeItem(at: file) }
                return
            }
            if let file, let clipHandler { clipHandler(file) }
            else if let photo, let photoHandler, let pixels = photo.cgImage,
                    MediaLimits.acceptsDimensions(pixels.width, pixels.height),
                    let data = photo.jpegData(compressionQuality: 0.98), data.count <= 40_000_000 { photoHandler(data) }
            else {
                if let file { try? FileManager.default.removeItem(at: file) }
                self.notice("Capture unavailable", "Try again or choose a file from Photos.")
            }
        }
    }
}

class HuntPage: MediaPage {
    func sources(for walk: Walk) -> UIStackView {
        let owner = book.owner
        let receive: (Data) -> Void = { [weak self] data in
            self?.readPhoto(data, for: walk, owner: owner)
        }
        return adaptive([
            Print.shortcut("Camera", art: "Camera", on: .lemonade) { [weak self] in self?.camera(photo: receive) },
            Print.shortcut("Photos", art: "Prints", on: .pool) { [weak self] in self?.library(photo: receive) }
        ], minimum: 125)
    }

    private func readPhoto(_ data: Data, for walk: Walk, owner: String) {
        guard book.owner == owner else { return }
        performWork("Reading colors…") { [weak self] in
            let sample = try await ColorSample.read(data)
            guard let self, self.book.owner == owner, self.navigationController?.topViewController === self else { return }
            if walk.finds.contains(where: { $0.digest == sample.digest }) {
                self.notice("Already on this walk", "Choose a different photo for your next find.",
                            confirm: "Choose another photo") { [weak self] in
                    self?.library(photo: { [weak self] data in self?.readPhoto(data, for: walk, owner: owner) })
                }
                return
            }
            self.push(SamplePage(walk: walk, photo: sample))
        }
    }
}
