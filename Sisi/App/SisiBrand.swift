import UIKit

final class SisiPrint: UIView {
    private let photo = UIImageView(image: UIImage(named: "SisiMark"))
    private let side: CGFloat
    var margin: CGFloat { side / 15 }

    init(side: CGFloat, tilt: CGFloat = 0) {
        self.side = side
        super.init(frame: .zero)
        backgroundColor = UIColor(named: "LaunchPaper") ?? .white
        layer.cornerRadius = side * 0.045
        layer.cornerCurve = .continuous
        layer.shadowColor = Shade(rgb: 0x76320D).color.cgColor
        layer.shadowOpacity = 0.18
        layer.shadowOffset = CGSize(width: 0, height: side * 0.05)
        layer.shadowRadius = side * 0.085
        photo.contentMode = .scaleAspectFit
        addSubview(photo)
        transform = CGAffineTransform(rotationAngle: tilt)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = [.image, .header]
        accessibilityLabel = "Sisi"
        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)
    }

    required init?(coder: NSCoder) { return nil }

    override var intrinsicContentSize: CGSize {
        CGSize(width: side + margin * 2, height: side + margin * 4)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        photo.frame = CGRect(x: margin, y: margin, width: side, height: side)
    }
}

final class SisiDots: UIView {
    private var dots = [UILabel]()
    override var intrinsicContentSize: CGSize { CGSize(width: 33, height: 18) }
    override var isHidden: Bool {
        didSet { if oldValue != isHidden { updateMotion() } }
    }

    init(ink: UIColor? = nil) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        setContentCompressionResistancePriority(UILayoutPriority(999), for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
        for value in [0xFF5522, 0xFF9212, 0xFFCB27] {
            let dot = UILabel()
            dot.text = "•"
            dot.font = .systemFont(ofSize: 20, weight: .black)
            dot.textColor = ink ?? Shade(rgb: value).color
            dot.textAlignment = .center
            addSubview(dot)
            dots.append(dot)
        }
        for event in [UIAccessibility.reduceMotionStatusDidChangeNotification,
                      UIApplication.didBecomeActiveNotification, UIApplication.didEnterBackgroundNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(updateMotion), name: event, object: nil)
        }
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        let step = bounds.width / 3
        for (index, dot) in dots.enumerated() {
            dot.frame = CGRect(x: CGFloat(index) * step, y: bounds.midY - 12, width: step, height: 24)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateMotion()
    }

    @objc private func updateMotion() {
        let animate = window != nil && !isHidden && !UIAccessibility.isReduceMotionEnabled
            && UIApplication.shared.applicationState != .background
        let start = CACurrentMediaTime()
        for (index, dot) in dots.enumerated() {
            dot.layer.removeAnimation(forKey: "hop")
            guard animate else { continue }
            let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
            hop.values = [0, -4, 0, 0]
            hop.keyTimes = [0, 0.2, 0.4, 1]
            hop.timingFunctions = [CAMediaTimingFunction(name: .easeOut),
                                   CAMediaTimingFunction(name: .easeIn), CAMediaTimingFunction(name: .linear)]
            hop.duration = 0.9
            hop.beginTime = dot.layer.convertTime(start, from: nil) + Double(index) * 0.105
            hop.repeatCount = .infinity
            dot.layer.add(hop, forKey: "hop")
        }
    }
}

extension Print {
    static func loading(_ title: String, color: UIColor = .printInk) -> UIView {
        let label = text(title.hasSuffix("…") ? String(title.dropLast()) : title,
                         size: 15, weight: .semibold, color: color)
        let line = row([label, SisiDots()], gap: 4, equal: false)
        line.alignment = .center
        let slot = column([line], gap: 0)
        slot.alignment = .center
        return slot
    }
}

final class SisiLaunchView: UIView {
    private let card = SisiPrint(side: 156)
    private let dots = SisiDots()
    private let glow = UIView()
    private let sunlight = CAGradientLayer()
    private weak var destinationMark: SisiPrint?
    private var departureSize: CGSize?

    override init(frame: CGRect) {
        super.init(frame: frame)
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        isOpaque = false
        backgroundColor = card.backgroundColor
        sunlight.colors = [0xFFE482, 0xFFF1CE, 0xFFB583].map { Shade(rgb: $0).color.cgColor }
        sunlight.startPoint = CGPoint(x: 0.05, y: 0)
        sunlight.endPoint = CGPoint(x: 0.85, y: 1)
        glow.alpha = 0
        glow.layer.addSublayer(sunlight)
        addSubview(glow)
        card.layer.shadowOpacity = 0
        addSubview(card)
        card.addSubview(dots)
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let departureSize {
            if departureSize != bounds.size { finishTransition() }
            return
        }
        guard !bounds.isEmpty else { return }
        glow.frame = bounds
        sunlight.frame = glow.bounds
        let size = card.intrinsicContentSize
        var area = safeAreaLayoutGuide.layoutFrame
        #if SISI_RESERVED_REGIONS
        if #available(iOS 27.1, *) {
            let regions = Array(reservedRegions(kind: .division)) + Array(reservedRegions(kind: .occlusion))
            for region in regions where region.isActive && region.frame.intersects(area) {
                let cut = region.frame.intersection(area)
                let center = CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2,
                                    width: size.width, height: size.height)
                guard cut.intersects(center), cut != area else { continue }
                if cut.height > cut.width {
                    let left = cut.minX - area.minX
                    let right = area.maxX - cut.maxX
                    area = area.divided(atDistance: max(left, right), from: left > right ? .minXEdge : .maxXEdge).slice
                } else {
                    let above = cut.minY - area.minY
                    let below = area.maxY - cut.maxY
                    area = area.divided(atDistance: max(above, below), from: above > below ? .minYEdge : .maxYEdge).slice
                }
            }
        }
        #endif
        guard !area.isEmpty else { return }
        let scale = min(1, area.width / (size.width + 24), area.height / (size.height + 32))
        card.bounds.size = size
        card.transform = CGAffineTransform(scaleX: scale, y: scale)
        let anchor = area == safeAreaLayoutGuide.layoutFrame ? bounds : area
        card.center = CGPoint(x: anchor.midX, y: anchor.midY + card.margin * scale)
        dots.bounds.size = dots.intrinsicContentSize
        dots.center = CGPoint(x: size.width / 2, y: size.height - card.margin * 1.5)
    }

    func waitForLoginOptions() {
        accessibilityElementsHidden = false
        isAccessibilityElement = true
        accessibilityLabel = "Preparing sign-in"
        accessibilityViewIsModal = true
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.24) {
            self.glow.alpha = 1
            self.card.layer.shadowOpacity = 0.18
        }
    }

    func reveal(_ target: SisiPrint?) {
        layoutIfNeeded()
        accessibilityViewIsModal = false
        accessibilityElementsHidden = true
        guard departureSize == nil else { return }
        guard !UIAccessibility.isReduceMotionEnabled, !UIAccessibility.isReduceTransparencyEnabled,
              let target, let window, target.window === window, !target.bounds.isEmpty, !card.bounds.isEmpty else {
            removeFromSuperview()
            return
        }
        let destination = target.convert(CGPoint(x: target.bounds.midX, y: target.bounds.midY), to: self)
        let finish = target.bounds.width / card.bounds.width
        departureSize = bounds.size
        destinationMark = target
        target.alpha = 0
        UIView.animateKeyframes(withDuration: 0.68, delay: 0, options: [.calculationModeLinear]) {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.4) {
                self.glow.alpha = 1
                self.card.layer.shadowOpacity = 0.18
                self.card.transform = self.card.transform.rotated(by: -0.09).scaledBy(x: 1.04, y: 1.04)
            }
            UIView.addKeyframe(withRelativeStartTime: 0.42, relativeDuration: 0.5) {
                self.backgroundColor = .clear
                self.glow.alpha = 0
                self.dots.alpha = 0
            }
            UIView.addKeyframe(withRelativeStartTime: 0.4, relativeDuration: 0.6) {
                self.card.center = destination
                self.card.transform = target.transform.scaledBy(x: finish, y: finish)
            }
        } completion: { _ in self.finishTransition() }
    }

    private func finishTransition() {
        destinationMark?.alpha = 1
        destinationMark = nil
        removeFromSuperview()
    }
}
