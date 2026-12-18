import UIKit

/// A room has a permanent identity. Its current pictures and recordings come
/// from one private directory, separate from all signed member media.
@MainActor
enum ProgramMedia {
    // Share only in-flight requests. Never read a prior directory or a bundled copy.
    static func url(for file: String) async throws -> URL {
        let key = try await revision(of: file)
        return try await Cloud.shared.stream(key, program: true)
    }

    private static func revision(of file: String) async throws -> String {
        let data = try await Cloud.shared.photo("programs-v3.json", program: true)
        guard data.count < 65536 else { throw URLError(.badServerResponse) }
        let entries = try JSONDecoder().decode([String: String].self, from: data)
        try Task.checkCancellation()
        // Remote values can only select a revision of the requested filename.
        let name = file as NSString
        let prefix = name.deletingPathExtension + "-"
        let suffix = "." + name.pathExtension
        guard let key = entries[file], key.hasPrefix(prefix), key.hasSuffix(suffix),
              key.count == prefix.count + 12 + suffix.count,
              key.dropFirst(prefix.count).dropLast(suffix.count).allSatisfy({ $0.isASCII && $0.isHexDigit })
        else { throw URLError(.resourceUnavailable) }
        return key
    }

    static func photo(_ file: String, pixels: CGFloat) async throws -> UIImage {
        let key = try await revision(of: file)
        let data = try await Cloud.shared.photo(key, program: true)
        try Task.checkCancellation()
        guard data.starts(with: [0xff, 0xd8]),
              let image = await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: pixels, height: pixels))
        else { throw URLError(.cannotDecodeContentData) }
        return image
    }
}

// Keep the subject of a portrait in frame when a room uses a wider cover.
// Loading and retry UI always use the visible bounds of the cover.
final class ProgramCover: UIView {
    private let photo: ProgramPhoto
    private let verticalFocus: CGFloat

    init(_ file: String, tint: UIColor, focus: CGFloat = 0.5, label: String? = nil) {
        photo = ProgramPhoto(file, tint: tint, pixels: 1280, label: label)
        verticalFocus = focus
        super.init(frame: .zero)
        clipsToBounds = true
        addSubview(photo)
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let image = photo.image, image.size.width > 0 else {
            photo.frame = bounds
            return
        }
        let height = max(bounds.height, bounds.width * image.size.height / image.size.width)
        photo.frame = CGRect(x: 0, y: (bounds.height - height) * verticalFocus,
                             width: bounds.width, height: height)
    }
}

final class ProgramPhoto: UIImageView {
    private struct Request: Hashable {
        let file: String
        let pixels: CGFloat
    }
    // Several invitations can show the same room in a single thread.
    private typealias Batch = (task: Task<Void, Never>, views: NSHashTable<ProgramPhoto>)
    private static var pending: [Request: Batch] = [:]
    private static let missing = NSHashTable<ProgramPhoto>.weakObjects()
    private static let retryRows = NSHashTable<PhotoRetryRow>.weakObjects()

    static func retryRow(ink: UIColor) -> UIView {
        let row = PhotoRetryRow(ink: ink)
        retryRows.add(row)
        return row
    }

    private static func updateRows() {
        for row in retryRows.allObjects { row.update() }
    }

    // Card images keep the tap target for opening a film or starting a walk.
    // Offer one separate retry action only while that screen has missing art.
    private final class PhotoRetryRow: UIStackView {
        private let ink: UIColor

        init(ink: UIColor) {
            self.ink = ink
            super.init(frame: .zero)
            axis = .vertical
            isHidden = true
        }

        required init(coder: NSCoder) {
            ink = .pool
            super.init(coder: coder)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            update()
        }

        func update() {
            let show = window != nil && ProgramPhoto.missing.allObjects.contains {
                $0.window === self.window && !$0.isUserInteractionEnabled
            }
            if show && arrangedSubviews.isEmpty {
                addArrangedSubview(Print.control("Retry missing photos", ink: ink) { [weak self] in
                    if let window = self?.window { ProgramPhoto.retryVisible(in: window) }
                })
                isHidden = false
            } else if !show && !arrangedSubviews.isEmpty {
                arrangedSubviews.forEach { $0.removeFromSuperview() }
                isHidden = true
            }
        }
    }

    private let request: Request
    private let message = Print.text("", size: 14, weight: .semibold, color: .ink)
    private lazy var retry = Print.control("Reload photos", ink: .ink, fill: .paper) { [weak self] in
        guard let window = self?.window else { return }
        ProgramPhoto.retryVisible(in: window)
    }

    init(_ file: String, tint: UIColor, ratio: CGFloat? = nil, pixels: CGFloat = 880,
         label: String? = nil) {
        request = Request(file: file, pixels: pixels)
        super.init(frame: .zero)
        contentMode = .scaleAspectFill
        clipsToBounds = true
        backgroundColor = tint
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        if let ratio { heightAnchor.constraint(equalTo: widthAnchor, multiplier: ratio).isActive = true }
        isAccessibilityElement = label != nil
        accessibilityLabel = label
        message.textAlignment = .center
        message.adjustsFontSizeToFitWidth = true
        message.minimumScaleFactor = 0.72
        message.numberOfLines = 1
        message.translatesAutoresizingMaskIntoConstraints = false
        addSubview(message)
        NSLayoutConstraint.activate([
            message.centerXAnchor.constraint(equalTo: centerXAnchor),
            message.centerYAnchor.constraint(equalTo: centerYAnchor),
            message.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.92)
        ])
        isUserInteractionEnabled = label != nil
        if label != nil {
            // Standalone photographs support retry. Card artwork leaves taps
            // to its room or episode button, including while offline.
            retry.isHidden = true
            retry.translatesAutoresizingMaskIntoConstraints = false
            addSubview(retry)
            NSLayoutConstraint.activate([
                retry.centerXAnchor.constraint(equalTo: centerXAnchor),
                retry.centerYAnchor.constraint(equalTo: centerYAnchor),
                retry.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor)
            ])
        }
        NotificationCenter.default.addObserver(self, selector: #selector(discard),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reloadIfNeeded),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
    }
    required init?(coder: NSCoder) { return nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil || UIApplication.shared.applicationState == .background {
            discard()
        } else {
            reload()
        }
    }

    // Cached controllers and suspended scenes must fetch fresh images on
    // return. Detach only this view if a sibling still needs the transfer.
    @objc private func discard() {
        image = nil
        Self.missing.remove(self)
        Self.updateRows()
        if let batch = Self.pending[request] {
            batch.views.remove(self)
            if batch.views.allObjects.isEmpty {
                batch.task.cancel()
                Self.pending[request] = nil
            }
        }
    }

    static func retryVisible(in window: UIWindow) {
        for photo in missing.allObjects where photo.window === window { photo.reloadIfNeeded() }
    }

    @objc private func reloadIfNeeded() {
        if window != nil, image == nil { reload() }
    }

    private func reload() {
        Self.missing.remove(self)
        Self.updateRows()
        if isUserInteractionEnabled {
            retry.isHidden = true
            isAccessibilityElement = true
        }
        image = nil
        (superview as? ProgramCover)?.setNeedsLayout()
        message.text = "Loading…"
        if let batch = Self.pending[request] {
            batch.views.add(self)
            return
        }
        let views = NSHashTable<ProgramPhoto>.weakObjects()
        views.add(self)
        let task = Task { [request] in
            var photo: UIImage?
            var limited = false
            do { photo = try await ProgramMedia.photo(request.file, pixels: request.pixels) }
            catch { limited = error is MediaLimitError }
            guard !Task.isCancelled else { return }
            Self.pending[request] = nil
            for view in views.allObjects { view.display(photo, limited:limited) }
        }
        Self.pending[request] = (task, views)
    }

    private func display(_ photo: UIImage?, limited: Bool = false) {
        image = photo
        (superview as? ProgramCover)?.setNeedsLayout()
        if photo == nil {
            Self.missing.add(self)
            Self.updateRows()
        }
        if limited {
            message.text = "Media limit · Resets at midnight UTC"
            if isUserInteractionEnabled { retry.isHidden = true }
            return
        }
        message.text = nil
        if isUserInteractionEnabled {
            isAccessibilityElement = photo != nil
            retry.isHidden = photo != nil
        } else if photo == nil { message.text = "Photo unavailable" }
    }
}
