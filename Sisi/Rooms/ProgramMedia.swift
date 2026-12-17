import UIKit

/// A room has a permanent identity. Its current pictures and recordings come
/// from one public directory, separate from all signed member media.
@MainActor
enum ProgramMedia {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpAdditionalHeaders = ["Cache-Control": "no-store"]
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        return URLSession(configuration: config)
    }()
    private static var pending: Task<[String: String], Error>?

    // Concurrent tiles may share an in-flight transfer. There is no cached
    // directory, prior release or bundled copy to serve after a failure.
    private static func directory(in base: URL) async throws -> [String: String] {
        if let pending { return try await pending.value }
        let task = Task {
            let url = base.appendingPathComponent("programs-v3.json")
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.url == url,
                  http.statusCode == 200, http.mimeType == "application/json",
                  data.count < 64 * 1024 else { throw URLError(.badServerResponse) }
            return try JSONDecoder().decode([String: String].self, from: data)
        }
        pending = task
        defer { pending = nil }
        return try await task.value
    }

    static func url(for file: String) async throws -> URL {
        guard let host = Bundle.main.infoDictionary?["CloudHost"] as? String,
              host.hasSuffix(".supabase.co"),
              let base = URL(string: "https://\(host)/storage/v1/object/public/sisi-programs/"),
              base.host == host else { throw URLError(.badURL) }
        let entries = try await directory(in: base)
        try Task.checkCancellation()
        // Remote values can only select a revision of the requested filename.
        let name = file as NSString
        let prefix = name.deletingPathExtension + "-"
        let suffix = "." + name.pathExtension
        guard let key = entries[file], key.hasPrefix(prefix), key.hasSuffix(suffix),
              key.count == prefix.count + 12 + suffix.count,
              key.dropFirst(prefix.count).dropLast(suffix.count).allSatisfy({ $0.isASCII && $0.isHexDigit })
        else { throw URLError(.resourceUnavailable) }
        return base.appendingPathComponent(key)
    }

    static func photo(_ file: String, pixels: CGFloat) async throws -> UIImage {
        let url = try await Self.url(for: file)
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        guard let http = response as? HTTPURLResponse, http.url == url, http.statusCode == 200,
              http.mimeType == "image/jpeg", data.count <= 2 * 1024 * 1024,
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
            let photo = try? await ProgramMedia.photo(request.file, pixels: request.pixels)
            guard !Task.isCancelled else { return }
            Self.pending[request] = nil
            for view in views.allObjects { view.display(photo) }
        }
        Self.pending[request] = (task, views)
    }

    private func display(_ photo: UIImage?) {
        image = photo
        (superview as? ProgramCover)?.setNeedsLayout()
        if photo == nil {
            Self.missing.add(self)
            Self.updateRows()
        }
        message.text = nil
        if isUserInteractionEnabled {
            isAccessibilityElement = photo != nil
            retry.isHidden = photo != nil
        } else if photo == nil { message.text = "Photo unavailable" }
    }
}
