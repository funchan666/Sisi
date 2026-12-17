import UIKit
import AVFoundation

final class SamplePage: WalkPage {
    private let walk: Walk
    private let photo: ColorSample
    private let image = UIImageView()
    private let marker = UIImageView(image: UIImage(named: "Focus"))
    private let picked = Print.swatch(Shade(rgb: 0), name: "Picked")
    private let message = Print.text("", color: .paper)
    private let match = Print.text("", size: 16, weight: .bold, color: .lemonade)
    private lazy var saveButton = Print.button(walk.finds.count == 2 ? "Save & finish card" :
        "Save photo \(walk.finds.count + 1) of 3", orange: true) { [weak self] in self?.save() }
    private var point: CGPoint? {
        didSet {
            saveButton.isEnabled = point != nil
            saveButton.alpha = point == nil ? 0.55 : 1
        }
    }
    private var revision = 0
    private var saved = false
    private let owner: String
    private let reusedPhoto: Bool

    init(walk: Walk, photo: ColorSample) {
        self.walk = walk
        self.photo = photo
        owner = ColorBook.shared.owner
        reusedPhoto = ColorBook.shared.walks.contains { page in
            page.finds.contains { $0.digest == photo.digest }
        }
        super.init(nibName: nil, bundle: nil)
        dark = true
    }
    required init?(coder: NSCoder) { return nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        header("Pick a color")
        body.addArrangedSubview(Print.text("Tap a spot that looks like \(walk.quest.name.lowercased()), or let Sisi suggest one.", size: 16, color: .paper))
        image.image = photo.image
        image.contentMode = .scaleAspectFit
        image.isUserInteractionEnabled = true
        image.isAccessibilityElement = true
        image.accessibilityLabel = "Your photo. Use Suggest a point to find \(walk.quest.name)."
        image.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        image.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        image.heightAnchor.constraint(equalTo: image.widthAnchor, multiplier: min(1.28,max(0.55,photo.image.size.height / photo.image.size.width))).isActive = true
        image.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(pick(_:))))
        marker.frame.size = CGSize(width: 39, height: 39)
        marker.isHidden = true
        image.addSubview(marker)
        body.addArrangedSubview(image)
        picked.text = "Picked\nTap photo"
        picked.backgroundColor = .ink
        picked.textColor = .paper
        body.addArrangedSubview(adaptive([Print.swatch(walk.quest.target, name: "Target"), picked]))
        let feedback = Print.column([message, match], gap: 5)
        match.isHidden = true
        message.isHidden = true
        body.addArrangedSubview(feedback)
        point = nil
        let suggest = Print.control("Suggest a point", ink: .paper) { [weak self] in
            guard let self else { return }
            let version = self.revision
            self.performWork("Finding the closest shade…") { [weak self] in
                guard let self else { return }
                let location = await self.photo.suggestion(for: self.walk.quest.target)
                if version == self.revision { self.update(location) }
            }
        }
        body.addArrangedSubview(suggest)
        body.addArrangedSubview(saveButton)
    }

    private var rect: CGRect { AVMakeRect(aspectRatio: photo.image.size, insideRect: image.bounds) }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        positionMarker()
    }

    private func positionMarker() {
        guard let p = point else { return }
        let frame = rect
        marker.center = CGPoint(x: frame.minX + p.x * frame.width, y: frame.minY + p.y * frame.height)
        marker.isHidden = false
    }

    @objc private func pick(_ gesture: UITapGestureRecognizer) {
        let p = gesture.location(in: image)
        let box = rect
        guard box.contains(p), !box.isEmpty else { return }
        update(CGPoint(x: (p.x - box.minX)/box.width, y: (p.y - box.minY)/box.height))
    }

    private func update(_ p: CGPoint) {
        revision += 1
        message.isHidden = false
        match.isHidden = true
        guard let value = photo.sample(at: p) else {
            message.text = "Choose a solid area in this photo."
            point = nil
            marker.isHidden = true
            picked.text = "No sample"
            picked.backgroundColor = .ink
            picked.textColor = .paper
            image.accessibilityValue = nil
            UIAccessibility.post(notification: .announcement, argument: message.text)
            return
        }
        point = p
        positionMarker()
        let distance = value.distance(to: walk.quest.target)
        picked.text = "Picked\n" + value.hex
        image.accessibilityValue = value.hex
        picked.backgroundColor = value.color
        picked.textColor = value.foreground
        marker.image = UIImage(named: "Focus")?.withRenderingMode(.alwaysTemplate)
        marker.tintColor = value.foreground
        switch distance {
        case ..<0.055: message.text = "Very close to \(walk.quest.name)."
        case ..<0.14: message.text = "A nearby shade of \(walk.quest.name)."
        default: message.text = "A different shade. Try another spot or keep this one."
        }
        match.isHidden = false
        if let stamp = StreetStamps.nearest(value) {
            match.text = "Passport match · \(stamp.name)"
            if reusedPhoto { match.text?.append("\nOnly the closest match for this photo counts.") }
        } else {
            match.text = "No passport match. You can still save this find."
        }
        UIAccessibility.post(notification: .announcement, argument: [message.text, match.text].compactMap { $0 }.joined(separator: " "))
    }

    private func save() {
        guard !saved, owner == book.owner, navigationController?.topViewController === self,
              navigationController?.transitionCoordinator == nil else { return }
        guard let point else { message.text = "Tap the photo or choose Suggest a point first."; return }
        do {
            let updated = try book.add(photo, at: point, to: walk)
            saved = true
            guard let nav = navigationController else { return }
            var stack = Array(nav.viewControllers.dropLast())
            if stack.last is CardPage {
                nav.popViewController(animated: true)
                return
            }
            if updated.complete || updated.quest.day != ColorQuest.today().day || stack.last is BookPage {
                stack.append(CardPage(updated))
            }
            nav.setViewControllers(stack, animated: true)
        } catch { notice("Find not saved", error.localizedDescription) }
    }
}
