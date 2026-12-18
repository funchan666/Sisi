import UIKit

@MainActor
enum ProgramMedia {
    private static var coverHints = [
        Station.blue.cover: "f2a461cb5a11",
        Station.vinyl.cover: "cf4e58c81263",
        Station.rain.cover: "8c708b469c45",
        Station.market.cover: "b772ba8a692d"
    ]

    static func url(for file: String) async throws -> URL {
        let key = try await revision(of: file)
        return try await Cloud.shared.stream(key, program: true)
    }

    private static func revision(of file: String) async throws -> String {
        let data = try await Cloud.shared.photo("programs-v3.json", program: true)
        guard data.count < 65536 else { throw URLError(.badServerResponse) }
        let entries = try JSONDecoder().decode([String: String].self, from: data)
        try Task.checkCancellation()
        let name = file as NSString
        let prefix = name.deletingPathExtension + "-"
        let suffix = "." + name.pathExtension
        guard let key = entries[file], key.hasPrefix(prefix), key.hasSuffix(suffix),
              key.count == prefix.count + 12 + suffix.count,
              key.dropFirst(prefix.count).dropLast(suffix.count).allSatisfy({ $0.isASCII && $0.isHexDigit })
        else { throw URLError(.resourceUnavailable) }
        return key
    }

    private static func photoData(_ file: String) async throws -> Data {
        try Task.checkCancellation()
        let cloud = Cloud.shared
        guard let owner = cloud.user else { throw CancellationError() }
        let key: String
        if let digest = coverHints[file] {
            let hint = (file as NSString).deletingPathExtension + "-" + digest + ".jpg"
            async let early = cloud.photo(hint, program: true)
            key = try await revision(of: file)
            guard cloud.user == owner else { throw CancellationError() }
            if key == hint { return try await early }
            coverHints[file] = nil
        } else {
            key = try await revision(of: file)
        }
        guard cloud.user == owner else { throw CancellationError() }
        return try await cloud.photo(key, program: true)
    }

    static func photo(_ file: String, pixels: CGFloat) async throws -> UIImage {
        let data = try await photoData(file)
        try Task.checkCancellation()
        guard data.starts(with: [0xff, 0xd8]),
              let image = await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: pixels, height: pixels))
        else { throw URLError(.cannotDecodeContentData) }
        return image
    }
}

final class ProgramCover: UIView {
    private let photo: ProgramPhoto
    private let verticalFocus: CGFloat

    init(_ file: String, tint: UIColor, focus: CGFloat = 0.5, pixels: CGFloat = 1280, label: String? = nil) {
        photo = ProgramPhoto(file, tint: tint, pixels: pixels, label: label)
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
    private var loading = false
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
        for name in [UIAccessibility.reduceMotionStatusDidChangeNotification,
                     UIAccessibility.reduceTransparencyStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(updateLoading), name: name, object: nil)
        }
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

    @objc private func discard() {
        loading = false
        updateLoading()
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

    @objc private func updateLoading() {
        layer.removeAnimation(forKey: "programLoading")
        guard loading else {
            accessibilityValue = nil
            return
        }
        let still = UIAccessibility.isReduceMotionEnabled || UIAccessibility.isReduceTransparencyEnabled
        message.text = still ? "Loading…" : nil
        accessibilityValue = "Loading photo"
        guard !still else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1
        pulse.toValue = 0.76
        pulse.duration = 0.85
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(pulse, forKey: "programLoading")
    }

    private func reload() {
        guard !loading else { return }
        Self.missing.remove(self)
        Self.updateRows()
        if isUserInteractionEnabled {
            retry.isHidden = true
            isAccessibilityElement = true
        }
        image = nil
        (superview as? ProgramCover)?.setNeedsLayout()
        loading = true
        updateLoading()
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
        loading = false
        updateLoading()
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
