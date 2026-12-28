import UIKit
import AVFoundation

final class CallCapture: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "call.capture", qos: .userInitiated)
    private var video: AVCaptureDeviceInput?
    private var microphone: AVCaptureDeviceInput?
    private let meter = AVCaptureAudioDataOutput()
    private var levelHandler: (@MainActor @Sendable (Int) -> Void)?
    private var lastReading: TimeInterval?
    @MainActor private var pending: DispatchWorkItem?

    @MainActor func configure(camera: String?, audio: Bool,
                              level: @escaping @MainActor @Sendable (Int) -> Void,
                              ready: @escaping @MainActor @Sendable (String?, Bool) -> Void) {
        pending?.cancel()
        let work = DispatchWorkItem { @Sendable [weak self] in
            guard let self else { return }
            self.update(camera: camera, audio: audio)
            self.levelHandler = self.microphone == nil ? nil : level
            let running = self.session.isRunning && !self.session.isInterrupted
            let cameraID = running ? self.video?.device.uniqueID : nil
            let measuring = running && self.microphone != nil && self.meter.connection(with: .audio) != nil
            DispatchQueue.main.async { ready(cameraID, measuring) }
        }
        pending = work
        queue.async(execute: work)
    }

    @MainActor func stop() {
        pending?.cancel()
        pending = nil
        queue.async { [self] in
            levelHandler = nil
            update(camera: nil, audio: false)
        }
    }

    private func update(camera: String?, audio: Bool) {
        if camera == nil && !audio && session.isRunning { session.stopRunning() }
        session.beginConfiguration()
        if video?.device.uniqueID != camera {
            if let video { session.removeInput(video) }
            video = nil
            if let camera, let device = AVCaptureDevice(uniqueID: camera),
               let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
                video = input
            }
        }
        if audio && microphone == nil {
            if let device = AVCaptureDevice.default(for: .audio),
               let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                session.addInput(input)
                if session.canAddOutput(meter) {
                    session.addOutput(meter)
                    meter.setSampleBufferDelegate(self, queue: queue)
                    microphone = input
                } else {
                    session.removeInput(input)
                }
            }
        } else if !audio, let input = microphone {
            meter.setSampleBufferDelegate(nil, queue: nil)
            session.removeOutput(meter)
            session.removeInput(input)
            microphone = nil
            lastReading = nil
        }
        session.commitConfiguration()
        if video == nil && microphone == nil {
            if session.isRunning { session.stopRunning() }
        } else if !session.isRunning && !session.isInterrupted {
            session.startRunning()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let now = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        if let lastReading, now >= lastReading, now - lastReading < 0.15 { return }
        guard now.isFinite, let levelHandler,
              let power = connection.audioChannels.first?.averagePowerLevel, power.isFinite else { return }
        lastReading = now
        let decibels = Int(max(-80, min(0, power)).rounded())
        DispatchQueue.main.async { levelHandler(decibels) }
    }
}

final class CallMirror: UIControl {
    private let preview = AVCaptureVideoPreviewLayer()
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var angles: NSKeyValueObservation?
    private var frames: NSKeyValueObservation?
    private var cameraID: String?

    init(session: AVCaptureSession) {
        super.init(frame: .zero)
        isHidden = true
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "Your camera"
        accessibilityHint = "Moves your camera view to the other side."
        clipsToBounds = true
        layer.cornerRadius = 18
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor
        backgroundColor = .ink
        preview.videoGravity = .resizeAspectFill
        preview.session = session
        layer.addSublayer(preview)
        let label = Print.text("You", size: 12, weight: .semibold, color: .white)
        label.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(
            for: .systemFont(ofSize: 12, weight: .semibold), maximumPointSize: 16)
        label.numberOfLines = 1
        label.adjustsFontSizeToFitWidth = true
        let badge = Print.inset([label], on: .black.withAlphaComponent(0.5), pad: 0)
        badge.directionalLayoutMargins = .init(top: 3, leading: 7, bottom: 3, trailing: 7)
        badge.layer.cornerRadius = 10
        badge.isUserInteractionEnabled = false
        badge.translatesAutoresizingMaskIntoConstraints = false
        addSubview(badge)
        let badgeLimit = badge.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8)
        badgeLimit.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            badge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            badge.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            badgeLimit
        ])
        frames = preview.observe(\.isPreviewing, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.displayFrames() }
        }
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !bounds.isEmpty else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.frame = bounds
        CATransaction.commit()
    }

    func display(_ id: String?) {
        if id != cameraID {
            isHidden = true
            angles = nil
            rotation = nil
            cameraID = nil
            if let id, let device = AVCaptureDevice(uniqueID: id) {
                cameraID = id
                let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: preview)
                rotation = coordinator
                angles = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] _, _ in
                    Task { @MainActor in self?.displayFrames() }
                }
            }
        }
        displayFrames()
    }

    private func displayFrames() {
        guard let rotation, let connection = preview.connection else { isHidden = true; return }
        let angle = rotation.videoRotationAngleForHorizonLevelPreview
        if connection.isVideoRotationAngleSupported(angle), connection.videoRotationAngle != angle {
            connection.videoRotationAngle = angle
        }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            if !connection.isVideoMirrored { connection.isVideoMirrored = true }
        }
        isHidden = !preview.isPreviewing
    }
}
