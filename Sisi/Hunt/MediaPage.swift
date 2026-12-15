import UIKit
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers

class MediaPage: WalkPage, UIImagePickerControllerDelegate, UINavigationControllerDelegate, PHPickerViewControllerDelegate {
    private var selectedPhoto: ((Data) -> Void)?
    private var selectedClip: ((URL) -> Void)?

    func library(photo: @escaping (Data) -> Void) {
        selectedPhoto = photo
        selectedClip = nil
        showLibrary(video: false)
    }
    func library(clip: @escaping (URL) -> Void) {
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
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            notice("Camera unavailable", "Choose a file from Photos instead.")
            return
        }
        Task { [weak self] in
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            guard let self, self.navigationController?.topViewController === self else { return }
            guard allowed else {
                self.notice("Camera access is off", "Choose a file from Photos or allow camera access in Settings.")
                return
            }
            if clip != nil {
                guard await AVCaptureDevice.requestAccess(for: .audio) else {
                    self.notice("Microphone access is off", "Select an existing clip or allow audio recording in Settings.")
                    return
                }
            }
            guard self.presentedViewController == nil, self.view.window != nil else { return }
            self.selectedPhoto = photo
            self.selectedClip = clip
            let picker = UIImagePickerController()
            picker.sourceType = .camera
            picker.mediaTypes = [clip == nil ? UTType.image.identifier : UTType.movie.identifier]
            if clip != nil {
                picker.cameraCaptureMode = .video
                picker.videoMaximumDuration = 20
            }
            picker.delegate = self
            self.present(picker, animated: true)
        }
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true) { [weak self] in
            guard let self, let item = results.first?.itemProvider else { return }
            if let completion = self.selectedPhoto {
                item.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] data, _ in
                    Task { @MainActor in
                        if let data { completion(data) }
                        else { self?.notice("Photo unavailable", "Try downloading it in Photos first.") }
                    }
                }
            } else if let completion = self.selectedClip {
                item.loadFileRepresentation(forTypeIdentifier: UTType.movie.identifier) { [weak self] url, _ in
                    let copy = url.flatMap { Self.copyClip($0) }
                    Task { @MainActor in
                        if let copy { completion(copy) }
                        else { self?.notice("Clip unavailable", "Try a shorter video or download it in Photos first.") }
                    }
                }
            }
        }
    }
    nonisolated private static func copyClip(_ url: URL) -> URL? {
        let to = URL.temporaryDirectory.appending(path: UUID().uuidString).appendingPathExtension(url.pathExtension)
        do { try FileManager.default.copyItem(at: url, to: to); return to }
        catch { return nil }
    }
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { picker.dismiss(animated: true) }
    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        let photo = info[.originalImage] as? UIImage
        let file = (info[.mediaURL] as? URL).flatMap { Self.copyClip($0) }
        picker.dismiss(animated: true) { [weak self] in
            if let file { self?.selectedClip?(file) }
            else if let data = photo?.jpegData(compressionQuality: 0.98) { self?.selectedPhoto?(data) }
            else { self?.notice("Capture unavailable", "Try again or choose a file from Photos.") }
        }
    }
}

class HuntPage: MediaPage {
    func sources(for walk: Walk) -> UIStackView {
        let owner = book.owner
        let receive: (Data) -> Void = { [weak self] data in
            guard let self, self.book.owner == owner else { return }
            self.performWork { [weak self] in
                let sample = try await ColorSample.read(data)
                guard self?.book.owner == owner else { return }
                self?.push(SamplePage(walk: walk, photo: sample))
            }
        }
        return adaptive([
            Print.link(" Camera", icon: "Camera") { [weak self] in self?.camera(photo: receive) },
            Print.link(" Photos", icon: "Prints") { [weak self] in self?.library(photo: receive) }
        ])
    }
}
