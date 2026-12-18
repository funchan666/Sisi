import UIKit

extension UIColor {
    static let ink = UIColor(red: 0.052, green: 0.093, blue: 0.137, alpha: 1)
    static let paper = UIColor(red: 0.985, green: 0.97, blue: 0.93, alpha: 1)
    static let citrus = UIColor(red: 1, green: 0.44, blue: 0.17, alpha: 1)
    static let sheet = UIColor { $0.userInterfaceStyle == .dark ? .ink : .paper }
    static let printInk = UIColor { $0.userInterfaceStyle == .dark ? .paper : .ink }
}

private final class MultilineLink: UIButton {
    private var measuredWidth: CGFloat = 0
    var padded = false

    private var sideInset: CGFloat { padded ? 10 : 0 }

    override var isEnabled: Bool {
        didSet { if padded { alpha = isEnabled ? 1 : 0.45 } }
    }

    override var isHighlighted: Bool {
        didSet {
            guard padded, isEnabled, oldValue != isHighlighted else { return }
            let pressed = isHighlighted
            UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : (pressed ? 0.08 : 0.17),
                           delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut]) {
                self.alpha = pressed ? 0.7 : 1
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 2 * sideInset, let label = titleLabel else { return }
        let content = bounds.insetBy(dx: sideInset, dy: 0)
        if padded { label.frame = content }
        guard measuredWidth != content.width else { return }
        measuredWidth = content.width
        label.preferredMaxLayoutWidth = measuredWidth
        invalidateIntrinsicContentSize()
    }

    override var intrinsicContentSize: CGSize {
        var size = super.intrinsicContentSize
        if size.width > 0 { size.width += 2 * sideInset }
        if let label = titleLabel, measuredWidth > 0 {
            let limit = CGSize(width: measuredWidth, height: .greatestFiniteMagnitude)
            size.height = max(44, ceil(label.sizeThatFits(limit).height) + (padded ? 14 : 6))
        }
        return size
    }
}

@MainActor
enum Print {
    static func text(_ value: String, size: CGFloat = 17, weight: UIFont.Weight = .regular,
                     color: UIColor = .printInk, mono: Bool = false) -> UILabel {
        let label = UILabel()
        label.text = value
        let font = mono ? UIFont.monospacedSystemFont(ofSize: size, weight: weight)
                        : UIFont.systemFont(ofSize: size, weight: weight)
        let style: UIFont.TextStyle = size >= 30 ? .largeTitle : .body
        label.font = UIFontMetrics(forTextStyle: style).scaledFont(for: font)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = 0
        if size >= 25 { label.accessibilityTraits.insert(.header) }
        return label
    }

    static func field(_ placeholder: String, value: String = "") -> UITextField {
        let f = UITextField()
        f.text = value
        f.attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [
            .foregroundColor: UIColor.ink.withAlphaComponent(0.72)
        ])
        f.accessibilityLabel = placeholder
        f.font = .preferredFont(forTextStyle: .body)
        f.adjustsFontForContentSizeCategory = true
        f.textColor = .ink
        f.tintColor = .ink
        f.backgroundColor = .paper
        f.layer.borderColor = UIColor.ink.withAlphaComponent(0.24).cgColor
        f.layer.borderWidth = 1
        f.addAction(UIAction { [weak f] _ in
            f?.layer.borderColor = UIColor.indigoPrint.cgColor
            f?.layer.borderWidth = 2
        }, for: .editingDidBegin)
        f.addAction(UIAction { [weak f] _ in
            f?.layer.borderColor = UIColor.ink.withAlphaComponent(0.24).cgColor
            f?.layer.borderWidth = 1
        }, for: .editingDidEnd)
        f.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        f.leftViewMode = .always
        f.layer.cornerRadius = 14
        f.layer.cornerCurve = .continuous
        f.heightAnchor.constraint(greaterThanOrEqualToConstant: 52).isActive = true
        f.returnKeyType = .done
        f.addAction(UIAction { [weak f] _ in f?.resignFirstResponder() }, for: .editingDidEndOnExit)
        return f
    }

    static func button(_ title: String, orange: Bool = false, action: @escaping () -> Void) -> UIButton {
        let label = text(title, size: 20, weight: .heavy, color: orange ? .ink : .paper)
        label.textAlignment = .center
        let face = inset([label], on: .clear, pad: 14)
        let art = UIImage(named: orange ? "OrangePress" : "InkPress")
        let image = UIImageView(image: art?.resizableImage(withCapInsets: UIEdgeInsets(top: 9, left: 14, bottom: 9, right: 14),
                                                           resizingMode: .stretch))
        image.translatesAutoresizingMaskIntoConstraints = false
        image.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        image.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        face.insertSubview(image, at: 0)
        NSLayoutConstraint.activate([
            image.topAnchor.constraint(equalTo: face.topAnchor),
            image.bottomAnchor.constraint(equalTo: face.bottomAnchor),
            image.leadingAnchor.constraint(equalTo: face.leadingAnchor),
            image.trailingAnchor.constraint(equalTo: face.trailingAnchor)
        ])
        let b = PrintAction(face, label: title, action: action)
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: 56).isActive = true
        return b
    }

    static func link(_ title: String, ink: UIColor = .printInk, icon: String? = nil,
                     action: @escaping () -> Void) -> UIButton {
        if let icon {
            let image = spot(icon, width: icon == "Return" ? 28 : 32)
            let caption = title.trimmingCharacters(in: .whitespaces)
            if !caption.isEmpty {
                let label = text(caption, size: 17, weight: .bold, color: ink)
                let line = row([image, label], gap: 6, equal: false)
                line.alignment = .center
                return PrintAction(line, label: caption, action: action)
            }
            let face = inset([image], on: .paper, pad: 6, gap: 0)
            face.alignment = .center
            return PrintAction(face, label: caption, action: action)
        }
        return textButton(title, ink: ink, fill: nil, action: action)
    }

    // Secondary actions share the same live title as plain links, including
    // playback state, retry labels and counts updated after a server response.
    static func control(_ title: String, ink: UIColor = .printInk, fill: UIColor? = nil,
                        action: @escaping () -> Void) -> UIButton {
        textButton(title, ink: ink, fill: fill ?? ink.withAlphaComponent(0.11), action: action)
    }

    private static func textButton(_ title: String, ink: UIColor, fill: UIColor?,
                                   action: @escaping () -> Void) -> UIButton {
        let b = MultilineLink(frame: .zero)
        if let fill {
            b.padded = true
            b.backgroundColor = fill
            b.layer.cornerRadius = 12
            b.layer.cornerCurve = .continuous
        }
        b.setTitle(title, for: .normal)
        b.setTitleColor(ink, for: .normal)
        if fill == nil { b.setTitleColor(ink.withAlphaComponent(0.55), for: .highlighted) }
        else { b.titleLabel?.lineBreakMode = .byWordWrapping }
        let font = UIFont.systemFont(ofSize: fill == nil ? 17 : 15, weight: .bold)
        b.titleLabel?.font = UIFontMetrics.default.scaledFont(for: font)
        b.titleLabel?.numberOfLines = 0
        b.titleLabel?.adjustsFontForContentSizeCategory = true
        b.titleLabel?.textAlignment = .center
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        b.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        b.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return b
    }

    // Let adaptive stacks own the column width without stretching a short action.
    static func trailing(_ action: UIButton) -> UIStackView {
        let slot = column([action], gap: 0)
        slot.alignment = .trailing
        return slot
    }

    static func row(_ items: [UIView], gap: CGFloat = 8, equal: Bool = true) -> UIStackView {
        let row = UIStackView(arrangedSubviews: items)
        row.axis = .horizontal
        row.distribution = equal ? .fillEqually : .fill
        row.alignment = .fill
        row.spacing = gap
        return row
    }

    static func column(_ items: [UIView], gap: CGFloat = 12) -> UIStackView {
        let col = UIStackView(arrangedSubviews: items)
        col.axis = .vertical
        col.alignment = .fill
        col.distribution = .fill
        col.spacing = gap
        return col
    }

    static func art(_ image: UIImage?, ratio: CGFloat, label: String? = nil, fit: Bool = false,
                    aspectPriority: UILayoutPriority = .required) -> UIImageView {
        let view = UIImageView(image: image)
        view.contentMode = fit ? .scaleAspectFit : .scaleAspectFill
        view.clipsToBounds = true
        view.isAccessibilityElement = label != nil
        view.accessibilityLabel = label
        let aspect = view.heightAnchor.constraint(equalTo: view.widthAnchor, multiplier: ratio)
        aspect.priority = aspectPriority
        aspect.isActive = true
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    static func swatch(_ shade: Shade, name: String = "") -> UILabel {
        let title = (name.isEmpty ? "" : name + "\n") + shade.hex
        let l = text(title, size: 15, weight: .bold, color: shade.foreground, mono: true)
        l.backgroundColor = shade.color
        l.textAlignment = .center
        l.heightAnchor.constraint(greaterThanOrEqualToConstant: name.isEmpty ? 48 : 72).isActive = true
        return l
    }
}
