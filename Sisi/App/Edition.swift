import UIKit

// Section papers change with the appearance. Real sample colors never do.
extension UIColor {
    static let lemonade = Shade(rgb: 0xFFDB54).color
    static let spearmint = Shade(rgb: 0x91E3C2).color
    static let cornflower = Shade(rgb: 0xAACBFF).color
    static let petal = Shade(rgb: 0xFFB7CF).color
    static let lilac = Shade(rgb: 0xD3C3FF).color
    static let pool = Shade(rgb: 0x8DE0ED).color
    static let indigoPrint = Shade(rgb: 0x28204D).color

    static func stock(_ light: Int, _ dark: Int) -> UIColor {
        let sun = Shade(rgb: light).color
        let night = Shade(rgb: dark).color
        return UIColor { $0.userInterfaceStyle == .dark ? night : sun }
    }
    static let removalInk = stock(0xA03028, 0xFFB5AD)
    static let albumPaper = stock(0xF4EFFF, 0x211D30)
    static let streetPaper = stock(0xEAF6FF, 0x0C2235)
    static let mintPaper = stock(0xE3F7EF, 0x102A25)
    static let peachPaper = stock(0xFFEEE0, 0x302018)
    static let lemonPaper = stock(0xFFF7CD, 0x28251A)
    static let rosePaper = stock(0xFFE9F1, 0x301B29)
}

/// The ink and label move, while the full control remains a stable touch target.
@MainActor
final class PrintAction: UIButton {
    private let face: UIView

    init(_ face: UIView, label: String, detail: String? = nil, action: @escaping () -> Void) {
        self.face = face
        super.init(frame: .zero)
        isAccessibilityElement = true
        accessibilityLabel = label
        accessibilityValue = detail
        face.isUserInteractionEnabled = false
        face.accessibilityElementsHidden = true
        face.layer.cornerCurve = .continuous
        let plain = face is UILabel || (face as? UIStackView)?.arrangedSubviews.first is UILabel && face.backgroundColor == nil
        face.layer.cornerRadius = plain ? 0 : 14
        face.clipsToBounds = true
        face.translatesAutoresizingMaskIntoConstraints = false
        addSubview(face)
        NSLayoutConstraint.activate([
            face.topAnchor.constraint(equalTo: topAnchor),
            face.bottomAnchor.constraint(equalTo: bottomAnchor),
            face.leadingAnchor.constraint(equalTo: leadingAnchor),
            face.trailingAnchor.constraint(equalTo: trailingAnchor),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
        addAction(UIAction { _ in action() }, for: .touchUpInside)
    }
    required init?(coder: NSCoder) { return nil }

    // The pinned face supplies the content size. An empty UIButton title
    // must not compete with its multiline label or the height of a photo.
    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric)
    }

    override var isHighlighted: Bool {
        didSet {
            guard oldValue != isHighlighted else { return }
            let down = isHighlighted
            let reduce = UIAccessibility.isReduceMotionEnabled
            UIView.animate(withDuration: reduce ? 0 : (down ? 0.08 : 0.17), delay: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState, .curveEaseOut]) {
                self.face.alpha = down ? 0.7 : 1
                self.face.transform = down && !reduce ? CGAffineTransform(scaleX: 0.98, y: 0.98) : .identity
            }
        }
    }
}

extension Print {
    static func display(_ title: String, size: CGFloat = 36, color: UIColor = .printInk,
                        design: UIFontDescriptor.SystemDesign = .rounded) -> UILabel {
        let label = text(title, size: size, weight: .black, color: color)
        let font = UIFont.systemFont(ofSize: size, weight: .black)
        if let descriptor = font.fontDescriptor.withDesign(design) {
            label.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: UIFont(descriptor: descriptor, size: size))
        }
        label.accessibilityTraits.insert(.header)
        label.lineBreakMode = .byWordWrapping
        return label
    }

    static func inset(_ views: [UIView], on stock: UIColor, pad: CGFloat = 14,
                      gap: CGFloat = 6) -> UIStackView {
        let block = column(views, gap: gap)
        block.backgroundColor = stock
        block.insetsLayoutMarginsFromSafeArea = false
        block.isLayoutMarginsRelativeArrangement = true
        block.directionalLayoutMargins = NSDirectionalEdgeInsets(top: pad, leading: pad, bottom: pad, trailing: pad)
        return block
    }

    static func panorama(_ name: String, fullWidth: Bool = false) -> UIImageView {
        art(UIImage(named: name), ratio: 332.0 / 760.0, aspectPriority: fullWidth ? .defaultHigh : .required)
    }

    static func spot(_ asset: String, width: CGFloat) -> UIImageView {
        let image = art(UIImage(named: asset), ratio: 1, fit: true)
        let requested = image.widthAnchor.constraint(equalToConstant: width)
        requested.priority = UILayoutPriority(765)
        requested.isActive = true
        return image
    }

    static func sideBySide(_ content: UIView, art name: String, width: CGFloat = 88,
                           leading: Bool = false) -> UIStackView {
        let picture = spot(name, width: width)
        let line = row(leading ? [picture, content] : [content, picture], gap: 12, equal: false)
        line.alignment = .center
        content.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        picture.widthAnchor.constraint(lessThanOrEqualTo: line.widthAnchor, multiplier: 0.32).isActive = true
        return line
    }

    // Keep utility actions compact so real messages and photographs stay in view.
    static func quickLink(_ title: String, art name: String, on paper: UIColor, compact: Bool = false,
                          action: @escaping () -> Void) -> PrintAction {
        let titleLabel = text(title, size: compact ? 15 : 16, weight: .bold, color: .ink)
        let line = sideBySide(titleLabel, art: name, width: compact ? 28 : 38, leading: true)
        line.spacing = 7
        let face = inset([line], on: paper, pad: compact ? 8 : 10)
        return PrintAction(face, label: title, action: action)
    }

    static func shortcut(_ title: String, art name: String, on paper: UIColor,
                         action: @escaping () -> Void) -> PrintAction {
        let image = UIImageView(image: UIImage(named: name))
        image.contentMode = .scaleAspectFit
        image.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        image.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        let size = image.heightAnchor.constraint(equalTo: image.widthAnchor, multiplier: 0.52)
        size.priority = UILayoutPriority(740)
        NSLayoutConstraint.activate([
            size,
            image.heightAnchor.constraint(greaterThanOrEqualToConstant: 40),
            image.heightAnchor.constraint(lessThanOrEqualToConstant: 88)
        ])
        let label = text(title, size: 16, weight: .heavy, color: .ink)
        label.textAlignment = .center
        let block = inset([image, label], on: paper, pad: 9, gap: 4)
        return PrintAction(block, label: title, action: action)
    }

    static func story(_ title: String, note: String, scene: String, paper: UIColor,
                      action: @escaping () -> Void) -> PrintAction {
        let line = inset([display(title, size: 28, color: .ink),
                          text(note, size: 16, weight: .medium, color: .ink)], on: paper, pad: 14, gap: 3)
        return PrintAction(column([panorama(scene), line], gap: 0), label: title, detail: note, action: action)
    }

    static func option(_ label: String, selected: Bool, darkAccent: UIColor? = nil,
                       action: @escaping () -> Void) -> UIButton {
        let ink: UIColor
        let fill: UIColor
        if let darkAccent {
            ink = selected ? .ink : .paper
            fill = selected ? darkAccent : UIColor.paper.withAlphaComponent(0.12)
        } else {
            ink = selected ? .paper : .printInk
            fill = selected ? .stock(0x28204D, 0x58438E) : UIColor.printInk.withAlphaComponent(0.07)
        }
        let title = text(label, size: 15, weight: selected ? .heavy : .semibold, color: ink)
        title.textAlignment = .center
        let face = inset([title], on: fill, pad: 6)
        let button = PrintAction(face, label: label, action: action)
        if selected { button.accessibilityTraits.insert(.selected) }
        return button
    }
}

extension WalkPage {
    /// Used only for user-initiated changes inside the current page.
    func reveal(_ section: UIView) {
        guard !UIAccessibility.isReduceMotionEnabled, viewIfLoaded?.window != nil else { return }
        section.alpha = 0.55
        section.transform = CGAffineTransform(translationX: 0, y: 7)
        UIView.animate(withDuration: 0.23, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
            section.alpha = 1
            section.transform = .identity
        }
    }
}
