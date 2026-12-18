import UIKit

@MainActor
class WalkPage: UIViewController {
    let scroll = UIScrollView()
    let body = Print.column([], gap: 16)
    let book = ColorBook.shared
    let cloud = Cloud.shared
    var dark = false
    var stock: UIColor { .sheet }
    // Art can reach either physical edge. Controls use the narrower body column.
    let artwork = UILayoutGuide()
    private var artworkLeft: NSLayoutConstraint!
    private var artworkRight: NSLayoutConstraint!
    private let statusShade = CAGradientLayer()
    private let dockShade = CAGradientLayer()
    private var obscuredTop: CGFloat = 0
    private var obscuredBottom: CGFloat = 0
    private var start: NSLayoutConstraint!
    private var end: NSLayoutConstraint!
    private var top: NSLayoutConstraint!
    private var bottom: NSLayoutConstraint!
    private var centered: NSLayoutConstraint!
    private weak var coverView: UIView?
    private weak var backTop: NSLayoutConstraint?
    private weak var printClearance: NSLayoutConstraint?
    var homeSection: HomeSection?
    private var scrollStart: NSLayoutConstraint!
    private var pinnedStart: NSLayoutConstraint?
    private var scrollEnd: NSLayoutConstraint!
    private var footerEnd: NSLayoutConstraint?
    private weak var footer: UIView?
    private struct Row {
        weak var view: UIStackView?
        let minimum: CGFloat
    }
    private var rows = [Row]()
    private(set) var working = false

    var ink: UIColor { dark ? .paper : .printInk }
    override var preferredStatusBarStyle: UIStatusBarStyle {
        dark || coverView != nil ? .lightContent : .default
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = dark ? .ink : stock
        view.addLayoutGuide(artwork)
        artworkLeft = artwork.leftAnchor.constraint(equalTo: view.leftAnchor)
        artworkRight = artwork.rightAnchor.constraint(equalTo: view.rightAnchor)
        view.addSubview(scroll)
        view.layer.addSublayer(statusShade)
        view.registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitAccessibilityContrast.self]) {
            (page: UIView, _: UITraitCollection) in page.setNeedsLayout()
        }
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.automaticallyAdjustsScrollIndicatorInsets = false
        scroll.keyboardDismissMode = .interactive
        scroll.alwaysBounceVertical = true
        scroll.addSubview(body)
        body.translatesAutoresizingMaskIntoConstraints = false
        let safe = view.safeAreaLayoutGuide
        let content = scroll.contentLayoutGuide
        let frame = scroll.frameLayoutGuide
        start = body.leftAnchor.constraint(greaterThanOrEqualTo: safe.leftAnchor, constant: 18)
        end = body.rightAnchor.constraint(lessThanOrEqualTo: safe.rightAnchor, constant: -18)
        centered = body.centerXAnchor.constraint(equalTo: safe.centerXAnchor)
        top = body.topAnchor.constraint(equalTo: content.topAnchor)
        bottom = body.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        // Scroll to both edges. Apply clearance to the first and last controls.
        scrollStart = scroll.topAnchor.constraint(equalTo: view.topAnchor)
        view.keyboardLayoutGuide.usesBottomSafeArea = false
        scrollEnd = scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        let wide = body.widthAnchor.constraint(equalTo: frame.widthAnchor)
        // Pin the readable column before sizing multi-line labels and artwork.
        wide.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            artworkLeft, artworkRight,
            artwork.topAnchor.constraint(equalTo: view.topAnchor),
            artwork.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollStart,
            scrollEnd,
            content.widthAnchor.constraint(equalTo: frame.widthAnchor),
            start, end, centered, top, bottom, wide,
            body.widthAnchor.constraint(lessThanOrEqualToConstant: 640)
        ])
        if let section = homeSection {
            title = section.rawValue
            view.layer.addSublayer(dockShade)
            installFooter(navigationStrip(section))
        }
        let dismiss = UITapGestureRecognizer(target: self, action: #selector(endTyping))
        dismiss.cancelsTouchesInView = false
        dismiss.delegate = self
        scroll.addGestureRecognizer(dismiss)
        for event in [UIResponder.keyboardDidShowNotification, UIResponder.keyboardDidChangeFrameNotification,
                      UITextField.textDidBeginEditingNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(revealField), name: event, object: nil)
        }
    }

    func installHeader(_ strip: UIView) {
        view.addSubview(strip)
        strip.translatesAutoresizingMaskIntoConstraints = false
        scrollStart.isActive = false
        let edge = strip.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor)
        pinnedStart = edge
        NSLayoutConstraint.activate([
            edge,
            strip.leadingAnchor.constraint(equalTo: body.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: body.trailingAnchor),
            strip.bottomAnchor.constraint(equalTo: scroll.topAnchor)
        ])
    }

    // The tab strip floats over the page. Chat keeps a separate message viewport
    // between its header and composer so visibility still means read.
    func installFooter(_ strip: UIView) {
        precondition(footer == nil)
        footer = strip
        view.addSubview(strip)
        strip.translatesAutoresizingMaskIntoConstraints = false
        if homeSection == nil {
            view.keyboardLayoutGuide.usesBottomSafeArea = true
            scrollEnd.isActive = false
            scroll.bottomAnchor.constraint(equalTo: strip.topAnchor).isActive = true
        }
        let end = strip.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        footerEnd = end
        NSLayoutConstraint.activate([
            strip.leadingAnchor.constraint(equalTo: body.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: body.trailingAnchor),
            end
        ])
    }

    private func navigationStrip(_ section: HomeSection) -> UIView {
        let items = HomeSection.allCases.map { destination -> UIView in
            let active = destination == section
            let image = UIImageView(image: UIImage(named: destination.art))
            image.contentMode = .scaleAspectFit
            image.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            image.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
            image.heightAnchor.constraint(equalToConstant: active ? 30 : 26).isActive = true
            let label = Print.text(destination.rawValue, size: 12, weight: active ? .heavy : .semibold,
                                   color: .ink)
            label.numberOfLines = 1
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.65
            label.textAlignment = .center
            let face = Print.inset([image, label], on: active ? .lemonade : .clear, pad: 4, gap: 2)
            face.directionalLayoutMargins = .init(top: active ? 4 : 6, leading: 2,
                                                   bottom: active ? 4 : 6, trailing: 2)
            let control = PrintAction(face, label: destination.rawValue) { [weak self] in
                (self?.navigationController as? WalkNavigation)?.select(destination)
            }
            if active { control.accessibilityTraits.insert(.selected) }
            control.showsLargeContentViewer = true
            control.largeContentTitle = destination.rawValue
            control.largeContentImage = image.image
            return control
        }
        // Artwork is drawn in navy ink. Keep a light paper backing in every section.
        let dock = Print.inset([Print.row(items, gap: 1)], on: .paper, pad: 4)
        dock.layer.cornerCurve = .continuous
        dock.layer.cornerRadius = 18
        dock.layer.borderColor = UIColor.ink.withAlphaComponent(0.12).cgColor
        dock.layer.borderWidth = 1
        let strip = Print.inset([dock], on: .clear, pad: 0)
        strip.directionalLayoutMargins = .init(top: 4, leading: 0, bottom: 4, trailing: 0)
        strip.addInteraction(UILargeContentViewerInteraction(delegate: nil))
        strip.accessibilityTraits.insert(.tabBar)
        return strip
    }

    @objc private func endTyping() { view.endEditing(true) }
    @objc private func revealField() {
        func active(in parent: UIView) -> UIView? {
            if parent.isFirstResponder { return parent }
            for child in parent.subviews {
                if let field = active(in: child) { return field }
            }
            return nil
        }
        guard viewIfLoaded?.window != nil, !scroll.isDragging, let f = active(in: body) else { return }
        view.layoutIfNeeded()
        ensureVisible(f, padding: 16)
    }

    func ensureVisible(_ item: UIView, padding: CGFloat = 0) {
        var rect = item.convert(item.bounds, to: scroll)
        rect.origin.y -= obscuredTop + padding
        rect.size.height += obscuredTop + obscuredBottom + 2 * padding
        scroll.scrollRectToVisible(rect, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func scrollToHeading(_ heading: UIView, animated: Bool) {
        let y = heading.convert(heading.bounds, to: scroll).minY - obscuredTop - 12
        let limit = scroll.contentSize.height - scroll.bounds.height
        scroll.setContentOffset(CGPoint(x: 0, y: max(0, min(limit, y))), animated: animated)
    }

    // Noninteractive contrast behind the system text and tab strip. Do not tint
    // the image itself or the pixels used by the color picker.
    private func updateEdgeContrast() {
        let base = (view.backgroundColor ?? stock).resolvedColor(with: traitCollection)
        let height = pinnedStart == nil ? view.safeAreaInsets.top : 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        statusShade.isHidden = height <= 0
        if height > 0 {
            let color: UIColor
            switch preferredStatusBarStyle {
            case .lightContent: color = .ink
            case .darkContent: color = .white
            default: color = base
            }
            let strong = UIAccessibility.isDarkerSystemColorsEnabled || UIAccessibility.isReduceTransparencyEnabled
            let opacity: CGFloat = preferredStatusBarStyle == .default ? 0.95 : (strong ? 0.82 : 0.56)
            let tint = color.withAlphaComponent(opacity).cgColor
            statusShade.frame = CGRect(x: view.bounds.minX, y: view.bounds.minY,
                                       width: view.bounds.width, height: height + 8)
            statusShade.locations = [0, 0.62, 1]
            statusShade.colors = [tint, tint, color.withAlphaComponent(0).cgColor]
        }
        if homeSection != nil, let footer {
            let start = footer.frame.minY - 18
            dockShade.frame = CGRect(x: view.bounds.minX, y: start, width: view.bounds.width,
                                     height: max(1, scroll.frame.maxY - start))
            dockShade.locations = [0, NSNumber(value: Double(min(1, 30 / dockShade.bounds.height))), 1]
            dockShade.colors = [base.withAlphaComponent(0).cgColor, base.withAlphaComponent(0.88).cgColor, base.cgColor]
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.safeAreaLayoutGuide.layoutFrame
        var bounds = safe
        var y = safe.minY
        var foot: CGFloat = 24
        #if SISI_RESERVED_REGIONS
        if #available(iOS 27.1, *) {
            for cut in view.reservedRegions(kind: .division) where cut.isActive && cut.frame.intersects(bounds) {
                let f = cut.frame
                if f.height > f.width {
                    let left = f.minX - safe.minX
                    let right = safe.maxX - f.maxX
                    if max(left,right) > 260 {
                        bounds.size.width = max(left,right)
                        if right > left { bounds.origin.x = f.maxX }
                    }
                } else {
                    // Keep a continuous scroll axis with room to scroll controls clear of the fold.
                    foot = max(foot, f.height + 48)
                    if f.minY < y + 56, f.maxY > y { y = f.maxY }
                }
            }
            for region in view.reservedRegions(kind: .occlusion) where region.isActive {
                let header = CGRect(x: bounds.minX, y: y, width: bounds.width, height: 56)
                if region.frame.intersects(header) { y = max(y, region.frame.maxY) }
            }
        }
        #endif
        let padding = min(20, max(8, bounds.width * 0.05))
        start.constant = bounds.minX - safe.minX + padding
        end.constant = bounds.maxX - safe.maxX - padding
        centered.constant = bounds.midX - safe.midX
        // Extend past a cutout at the outer edge, but not across an active division.
        artworkLeft.constant = bounds.minX > safe.minX ? bounds.minX - view.bounds.minX : 0
        artworkRight.constant = bounds.maxX < safe.maxX ? bounds.maxX - view.bounds.maxX : 0
        pinnedStart?.constant = y - safe.minY
        obscuredTop = pinnedStart == nil ? max(0, y - view.bounds.minY) : 0
        top.constant = coverView == nil ? obscuredTop + (homeSection == nil ? 8 : 12) : 0
        backTop?.constant = obscuredTop + 12
        printClearance?.constant = obscuredTop
        let keyboardEdge = view.keyboardLayoutGuide.layoutFrame.minY
        let edge = min(safe.maxY, keyboardEdge)
        var lift: CGFloat = 0
        #if SISI_RESERVED_REGIONS
        if #available(iOS 27.1, *), let footer {
            let region = CGRect(x: bounds.minX, y: edge - footer.bounds.height, width: bounds.width,
                                height: footer.bounds.height)
            let cuts = Array(view.reservedRegions(kind: .division)) + Array(view.reservedRegions(kind: .occlusion))
            for cut in cuts where cut.isActive && cut.frame.intersects(region) {
                if cut.frame.minY > y + footer.bounds.height + 72 {
                    lift = max(lift, edge - cut.frame.minY + 6)
                }
            }
        }
        #endif
        footerEnd?.constant = edge - keyboardEdge - lift
        let visibleEnd = edge - lift - (footer?.bounds.height ?? 0)
        obscuredBottom = pinnedStart == nil ? max(0, scroll.frame.maxY - visibleEnd) : 0
        bottom.constant = -(foot + obscuredBottom)
        let indicators = UIEdgeInsets(top: obscuredTop, left: bounds.minX - view.bounds.minX,
            bottom: obscuredBottom, right: view.bounds.maxX - bounds.maxX)
        if scroll.verticalScrollIndicatorInsets != indicators { scroll.verticalScrollIndicatorInsets = indicators }
        updateEdgeContrast()
        let available = min(640, bounds.width - padding * 2)
        rows.removeAll { $0.view == nil }
        for entry in rows {
            guard let row = entry.view else { continue }
            let count = CGFloat(row.arrangedSubviews.count)
            let width = min(available, row.superview?.bounds.width ?? available)
            let large = traitCollection.preferredContentSizeCategory >= .extraExtraExtraLarge
            let stack = count > 1 && (large || width < entry.minimum * count + (count - 1) * row.spacing)
            let axis: NSLayoutConstraint.Axis = stack ? .vertical : .horizontal
            if row.axis != axis {
                row.distribution = .fill
                row.axis = axis
                if !stack { row.distribution = .fillEqually }
            }
        }
    }

    func adaptive(_ items: [UIView], minimum: CGFloat = 106) -> UIStackView {
        let r = Print.row(items)
        rows.append(Row(view: r, minimum: minimum))
        return r
    }

    func clear() {
        coverView?.removeFromSuperview()
        coverView = nil
        backTop = nil
        printClearance = nil
        rows.removeAll()
        body.arrangedSubviews.forEach { $0.removeFromSuperview() }
    }

    private func backControl() -> UIButton {
        let back = Print.link("", icon: "Return") { [weak self] in self?.pop() }
        back.accessibilityLabel = "Back"
        back.widthAnchor.constraint(equalToConstant: 44).isActive = true
        back.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return back
    }

    func header(_ title: String) {
        self.title = title
        guard homeSection == nil else { return }
        backRow(Print.display(title, size: 27, color: ink))
    }

    func backRow(_ content: UIView) {
        content.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let row = Print.row([backControl(), content], gap: 13, equal: false)
        row.alignment = .center
        body.addArrangedSubview(row)
    }

    // The slot reserves the cover's height in the stack. Its wider sibling
    // receives taps even outside the readable column, including on Play.
    func addCover(_ media: UIView, showsBack: Bool, panorama: UIImageView? = nil) {
        let slot = UIView()
        slot.isUserInteractionEnabled = false
        body.addArrangedSubview(slot)
        let cover = UIView()
        cover.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(cover)
        coverView = cover
        cover.addSubview(media)
        media.translatesAutoresizingMaskIntoConstraints = false
        setNeedsStatusBarAppearanceUpdate()
        NSLayoutConstraint.activate([
            cover.leftAnchor.constraint(equalTo: artwork.leftAnchor),
            cover.rightAnchor.constraint(equalTo: artwork.rightAnchor),
            cover.topAnchor.constraint(equalTo: slot.topAnchor),
            cover.bottomAnchor.constraint(equalTo: slot.bottomAnchor),
            media.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            media.trailingAnchor.constraint(equalTo: cover.trailingAnchor),
            media.topAnchor.constraint(equalTo: cover.topAnchor),
            media.bottomAnchor.constraint(equalTo: cover.bottomAnchor)
        ])
        // Short windows still need room for the first actions below a wide print.
        if let image = panorama ?? (media as? UIImageView) {
            let limit = image.heightAnchor.constraint(lessThanOrEqualTo: view.heightAnchor, multiplier: 0.58)
            limit.priority = UILayoutPriority(990)
            let clearance = image.heightAnchor.constraint(greaterThanOrEqualToConstant: 0)
            printClearance = clearance
            NSLayoutConstraint.activate([limit, clearance])
        }
        if showsBack {
            let back = backControl()
            back.translatesAutoresizingMaskIntoConstraints = false
            cover.addSubview(back)
            let backEdge = back.topAnchor.constraint(equalTo: cover.topAnchor, constant: 12)
            backTop = backEdge
            NSLayoutConstraint.activate([
                back.leadingAnchor.constraint(equalTo: slot.leadingAnchor),
                backEdge,
                back.bottomAnchor.constraint(lessThanOrEqualTo: cover.bottomAnchor, constant: -12)
            ])
        }
    }

    func push(_ vc: UIViewController) {
        guard navigationController?.topViewController === self, navigationController?.transitionCoordinator == nil else { return }
        navigationController?.pushViewController(vc, animated: true)
    }
    func allowsBackNavigation() -> Bool { true }

    func pop() {
        guard navigationController?.topViewController === self, navigationController?.transitionCoordinator == nil,
              allowsBackNavigation() else { return }
        navigationController?.popViewController(animated: true)
    }

    func notice(_ title: String, _ detail: String, confirm: String? = nil,
                dismissTitle: String? = nil, action: (() -> Void)? = nil) {
        guard presentedViewController == nil, viewIfLoaded?.window != nil,
              navigationController == nil || navigationController?.topViewController === self else { return }
        view.endEditing(true)
        let page = WalkPage()
        page.loadViewIfNeeded()
        let copy = Print.column([Print.display(title, size: 27), Print.text(detail)], gap: 10)
        copy.isLayoutMarginsRelativeArrangement = true
        copy.directionalLayoutMargins = .init(top: 18, leading: 0, bottom: 4, trailing: 0)
        page.body.addArrangedSubview(copy)
        if let confirm {
            page.body.addArrangedSubview(Print.button(confirm, orange: true) { [weak page] in
                page?.dismiss(animated: true, completion: action)
            })
        }
        let dismissal = dismissTitle ?? (confirm == nil ? "Close" : "Cancel")
        page.body.addArrangedSubview(Print.control(dismissal) { [weak page] in
            page?.dismiss(animated: true)
        })
        page.sheetPresentationController?.detents = [.medium(), .large()]
        present(page, animated: true)
    }

    func activityFlag(_ title: String) -> UIView {
        let status = Print.text(title, size: 14, weight: .bold, color: .ink)
        status.textAlignment = .center
        let flag = Print.inset([status], on: .lemonade, pad: 9)
        flag.isUserInteractionEnabled = false
        flag.layer.cornerRadius = 12
        flag.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(flag)
        NSLayoutConstraint.activate([
            flag.centerXAnchor.constraint(equalTo: body.centerXAnchor),
            flag.widthAnchor.constraint(lessThanOrEqualTo: body.widthAnchor),
            flag.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10)
        ])
        let anchor = flag.bottomAnchor.constraint(equalTo: footer?.topAnchor ?? scroll.bottomAnchor, constant: -10)
        anchor.priority = UILayoutPriority(999)
        anchor.isActive = true
        UIAccessibility.post(notification: .announcement, argument: status.text)
        return flag
    }

    func performWork(_ title: String = "Working…", _ block: @escaping @MainActor () async throws -> Void) {
        guard !working else { return }
        working = true
        let flag = activityFlag(title)
        Task { [weak self] in
            defer { self?.working = false; flag.removeFromSuperview() }
            do { try await block() }
            catch is CancellationError { }
            catch {
                guard let self, self.navigationController == nil || self.navigationController?.topViewController === self else { return }
                self.notice("Couldn’t finish", error.localizedDescription)
            }
        }
    }
}

extension WalkPage: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var v = touch.view
        while let node = v {
            if node is UIControl || node is UITextView { return false }
            if node !== scroll, node.gestureRecognizers?.contains(where: { $0 is UITapGestureRecognizer }) == true {
                return false
            }
            v = node.superview
        }
        return true
    }
}
